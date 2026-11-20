// B3b: menyetujui (kunci jadwal + auto-tolak), menolak, dan batal pengaju.
const {
  doc,
  updateDoc,
  writeBatch,
  serverTimestamp,
  FieldPath,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, jadwal, sewa } = require('./fixtures');

const dibuat = { dibuatPada: new Date() };

describe('B3b — setujui, tolak, batal pengaju', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/rizky').set(profil('Rizky Pratama'));
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('users/dimas').set(profil('Dimas'));
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('jadwal/itm-1').set(jadwal('rizky'));
      // bkg-1: greg, besok 2 hari. bkg-2: dimas, lusa 2 hari (bertumpuk 1 hari).
      await db.doc('bookings/bkg-1').set(sewa({ mulai: 1, lama: 2, ubah: dibuat }));
      await db.doc('bookings/bkg-2').set(
        sewa({ mulai: 2, lama: 2, ubah: { ...dibuat, penyewaId: 'dimas', pihak: ['dimas', 'rizky'] } }),
      );
    });
  });

  /** Batch approve seperti FirebaseBookingRepository.approve. */
  function setujui(db, id, { hari, denda = 22500, ubahSewa = {}, tambahan } = {}) {
    const b = writeBatch(db);
    const kunci = [];
    for (const t of hari) kunci.push(new FieldPath('hari', t), id);
    b.update(doc(db, 'jadwal/itm-1'), ...kunci, 'oleh', id, 'diperbarui', serverTimestamp());
    b.update(doc(db, `bookings/${id}`), {
      status: 'disetujui',
      disetujuiPada: serverTimestamp(),
      dendaPerHariSnapshot: denda,
      dendaTawaranPerHariSnapshot: 0,
      ...ubahSewa,
    });
    if (tambahan) tambahan(b);
    return b.commit();
  }
  const tolakOtomatis = (db, id) => (b) =>
    b.update(doc(db, `bookings/${id}`), {
      status: 'ditolak',
      alasanTolak: 'Tanggal sudah diambil penyewa lain',
      ditolakPada: serverTimestamp(),
    });

  describe('menyetujui', () => {
    it('pemilik mengunci jadwal + tolak otomatis yang bertumpuk diizinkan', () => {
      const db = h.sebagai('rizky');
      return h.assertSucceeds(
        setujui(db, 'bkg-1', { hari: h.daftarHari(1, 2), tambahan: tolakOtomatis(db, 'bkg-2') }),
      );
    });
    it('tanpa mengunci jadwal ditolak', () =>
      h.assertFails(
        updateDoc(doc(h.sebagai('rizky'), 'bookings/bkg-1'), {
          status: 'disetujui',
          disetujuiPada: serverTimestamp(),
          dendaPerHariSnapshot: 22500,
          dendaTawaranPerHariSnapshot: 0,
        }),
      ));
    it('kunci yang ditambah tidak sama dengan booking.hari ditolak', () =>
      h.assertFails(setujui(h.sebagai('rizky'), 'bkg-1', { hari: h.daftarHari(1, 1) })));
    it('kunci lebih dari booking.hari ditolak', () =>
      h.assertFails(setujui(h.sebagai('rizky'), 'bkg-1', { hari: h.daftarHari(1, 3) })));
    it('snapshot denda tidak sama dengan barang ditolak', () =>
      h.assertFails(setujui(h.sebagai('rizky'), 'bkg-1', { hari: h.daftarHari(1, 2), denda: 0 })));
    it('menimpa kunci milik sewa lain ditolak', async () => {
      await h.seed((db) => db.doc('jadwal/itm-1').update({ hari: { [h.daftarHari(2, 1)[0]]: 'bkg-lain' } }));
      await h.assertFails(setujui(h.sebagai('rizky'), 'bkg-1', { hari: h.daftarHari(1, 2) }));
    });
    it('dua approve bertumpuk: yang kedua ditolak', async () => {
      await h.assertSucceeds(setujui(h.sebagai('rizky'), 'bkg-1', { hari: h.daftarHari(1, 2) }));
      await h.assertFails(setujui(h.sebagai('rizky'), 'bkg-2', { hari: h.daftarHari(2, 2) }));
    });
    it('pengajuan kedaluwarsa tidak bisa disetujui', async () => {
      await h.seed((db) => db.doc('bookings/bkg-1').set(sewa({ mulai: -1, lama: 2, ubah: dibuat })));
      await h.assertFails(setujui(h.sebagai('rizky'), 'bkg-1', { hari: h.daftarHari(-1, 2) }));
    });
    it('penyewa tidak bisa menyetujui pengajuannya sendiri', () =>
      h.assertFails(setujui(h.sebagai('greg'), 'bkg-1', { hari: h.daftarHari(1, 2) })));
    it('orang lain tidak bisa menyetujui', () =>
      h.assertFails(setujui(h.sebagai('dimas'), 'bkg-1', { hari: h.daftarHari(1, 2) })));
    it('barang yang sudah dihapus tidak bisa disetujui', async () => {
      await h.seed((db) => db.doc('items/itm-1').update({ dihapusPada: new Date(), aktif: false }));
      await h.assertFails(setujui(h.sebagai('rizky'), 'bkg-1', { hari: h.daftarHari(1, 2) }));
    });
  });

  describe('menolak', () => {
    const tolak = (uid, ubah = {}) =>
      updateDoc(doc(h.sebagai(uid), 'bookings/bkg-1'), {
        status: 'ditolak',
        alasanTolak: 'Barangnya mau dipakai sendiri.',
        ditolakPada: serverTimestamp(),
        ...ubah,
      });

    it('pemilik menolak dengan alasan diizinkan', () => h.assertSucceeds(tolak('rizky')));
    it('tanpa alasan ditolak', () => h.assertFails(tolak('rizky', { alasanTolak: null })));
    it('alasan terlalu pendek ditolak', () => h.assertFails(tolak('rizky', { alasanTolak: 'no' })));
    it('penyewa tidak bisa menolak', () => h.assertFails(tolak('greg')));
    it('orang lain tidak bisa menolak', () => h.assertFails(tolak('dimas')));
    it('sewa yang sudah disetujui tidak bisa ditolak', async () => {
      await h.seed((db) => db.doc('bookings/bkg-1').update({ status: 'disetujui' }));
      await h.assertFails(tolak('rizky'));
    });
    it('counter barter yang menunggu pengaju tidak bisa ditolak pemilik', async () => {
      await h.seed((db) => db.doc('bookings/bkg-1').update({ perluTanggapanPengaju: true }));
      await h.assertFails(tolak('rizky'));
    });
  });

  describe('batal oleh pengaju', () => {
    const batal = (uid, ubah = {}) =>
      updateDoc(doc(h.sebagai(uid), 'bookings/bkg-1'), {
        status: 'dibatalkan',
        dibatalkanOleh: uid,
        dibatalkanPada: serverTimestamp(),
        ...ubah,
      });

    it('pengaju membatalkan pengajuan menunggu diizinkan', () => h.assertSucceeds(batal('greg')));
    it('pemilik tidak bisa memakai batal pengaju', () => h.assertFails(batal('rizky')));
    it('dibatalkanOleh orang lain ditolak', () => h.assertFails(batal('greg', { dibatalkanOleh: 'rizky' })));
    it('pengajuan yang sudah disetujui tidak bisa dibatalkan dengan cara ini', async () => {
      await h.seed((db) => db.doc('bookings/bkg-1').update({ status: 'disetujui' }));
      await h.assertFails(batal('greg'));
    });
  });
});
