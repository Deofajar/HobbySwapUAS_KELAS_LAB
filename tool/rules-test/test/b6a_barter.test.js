// B6a: barter (BAGIAN 3: barterBaru, setujuiCounter, counterBarter).
const { doc, setDoc, updateDoc, writeBatch, serverTimestamp, FieldPath } = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, jadwal, sewa } = require('./fixtures');

const dibuat = { dibuatPada: new Date() };
const HARI = h.daftarHari(1, 2);

/** Tawaran barter greg: itm-1 (rizky) ditukar itm-2 (greg), besok 2 hari. */
const barter = (ubah = {}) =>
  sewa({ mulai: 1, lama: 2, harga: 0, ubah: { jenis: 'barter', itemTawaranId: 'itm-2', ...ubah } });

/** Pengajuan sewa orang lain ke barang [itemId] milik [pemilikId]. */
const sewaLain = (penyewaId, itemId, pemilikId, mulai = 2) =>
  sewa({ mulai, lama: 1, ubah: { ...dibuat, penyewaId, itemId, pemilikId, pihak: [penyewaId, pemilikId] } });

/**
 * Batch persetujuan seperti FirebaseBookingRepository._setujui: kunci jadwal
 * kedua barang + status + snapshot denda, lalu [tambahan] (auto-tolak).
 */
function setujui(db, { olehPengaju = false, tawaran = 'itm-2', kunci = ['itm-1', tawaran], dendaTawaran = 10000, tambahan } = {}) {
  const b = writeBatch(db);
  for (const id of kunci) {
    const k = [];
    for (const t of HARI) k.push(new FieldPath('hari', t), 'bkg-b');
    b.update(doc(db, `jadwal/${id}`), ...k, 'oleh', 'bkg-b', 'diperbarui', serverTimestamp());
  }
  b.update(doc(db, 'bookings/bkg-b'), {
    status: 'disetujui',
    ...(olehPengaju ? { perluTanggapanPengaju: false } : {}),
    disetujuiPada: serverTimestamp(),
    dendaPerHariSnapshot: 22500,
    dendaTawaranPerHariSnapshot: dendaTawaran,
  });
  if (tambahan) tambahan(b);
  return b.commit();
}
const tolakOtomatis = (db, ...ids) => (b) => {
  for (const id of ids) {
    b.update(doc(db, `bookings/${id}`), {
      status: 'ditolak',
      alasanTolak: 'Tanggal sudah diambil penyewa lain',
      ditolakPada: serverTimestamp(),
    });
  }
};
const counter = (uid, itemTawaranId) =>
  updateDoc(doc(h.sebagai(uid), 'bookings/bkg-b'), { itemTawaranId, perluTanggapanPengaju: true });

describe('B6a — barter', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      for (const [uid, nama] of [['rizky', 'Rizky'], ['greg', 'Gregorian'], ['dimas', 'Dimas'], ['sarah', 'Sarah']]) {
        await db.doc(`users/${uid}`).set(profil(nama));
      }
      const barangDan = async (id, owner, ubah = {}) => {
        await db.doc(`items/${id}`).set({ ...barang(owner, ubah), dihapusPada: null });
        await db.doc(`jadwal/${id}`).set(jadwal(owner));
      };
      await barangDan('itm-1', 'rizky', { bisaBarter: true });
      await barangDan('itm-2', 'greg', { judul: 'Tenda Dome', dendaPerHari: 10000 });
      await barangDan('itm-3', 'greg', { judul: 'Carrier Eiger', dendaPerHari: 15000 });
      await barangDan('itm-4', 'dimas', { judul: 'GoPro' });
      await barangDan('itm-5', 'rizky', { bisaBarter: false });
    });
  });

  describe('membuat tawaran', () => {
    const buat = (data) => setDoc(doc(h.sebagai('greg'), 'bookings/bkg-b'), data);

    it('tawaran barang sendiri ke barang yang menerima barter diizinkan', () =>
      h.assertSucceeds(buat(barter())));
    it('barang yang tidak menerima barter ditolak', () =>
      h.assertFails(buat(barter({ itemId: 'itm-5' }))));
    it('menawarkan barang orang lain ditolak', () =>
      h.assertFails(buat(barter({ itemTawaranId: 'itm-4' }))));
    it('totalHarga bukan 0 ditolak', () => h.assertFails(buat(barter({ totalHarga: 1000 }))));
    it('hargaPerHariSnapshot bukan 0 ditolak', () =>
      h.assertFails(buat(barter({ hargaPerHariSnapshot: 45000 }))));
    it('tanggal sudah terkunci di barang tawaran ditolak', async () => {
      await h.seed((db) => db.doc('jadwal/itm-2').update({ hari: { [HARI[0]]: 'bkg-lain' } }));
      await h.assertFails(buat(barter()));
    });
    it('barang tawaran nonaktif ditolak', async () => {
      await h.seed((db) => db.doc('items/itm-2').update({ aktif: false }));
      await h.assertFails(buat(barter()));
    });
  });

  describe('pemilik menyetujui', () => {
    beforeEach(() =>
      h.seed(async (db) => {
        await db.doc('bookings/bkg-b').set(barter(dibuat));
        await db.doc('bookings/bkg-s').set(sewaLain('dimas', 'itm-1', 'rizky'));
      }));

    it('mengunci jadwal kedua barang + auto-tolak diizinkan', () => {
      const db = h.sebagai('rizky');
      return h.assertSucceeds(setujui(db, { tambahan: tolakOtomatis(db, 'bkg-s') }));
    });
    it('tanpa mengunci jadwal barang tawaran ditolak', () =>
      h.assertFails(setujui(h.sebagai('rizky'), { kunci: ['itm-1'] })));
    it('snapshot denda barang tawaran salah ditolak', () =>
      h.assertFails(setujui(h.sebagai('rizky'), { dendaTawaran: 0 })));
    it('pengaju tidak bisa menyetujui tawarannya sendiri', () =>
      h.assertFails(setujui(h.sebagai('greg'))));
  });

  describe('counter (pemilik meminta barang lain)', () => {
    beforeEach(() => h.seed((db) => db.doc('bookings/bkg-b').set(barter(dibuat))));

    it('meminta barang lain milik pengaju diizinkan', () => h.assertSucceeds(counter('rizky', 'itm-3')));
    it('meminta barang bukan milik pengaju ditolak', () => h.assertFails(counter('rizky', 'itm-4')));
    it('meminta barang yang sama ditolak', () => h.assertFails(counter('rizky', 'itm-2')));
    it('pengaju tidak bisa membuat counter', () => h.assertFails(counter('greg', 'itm-3')));
    it('barang yang diminta sudah terpakai di tanggal itu ditolak', async () => {
      await h.seed((db) => db.doc('jadwal/itm-3').update({ hari: { [HARI[1]]: 'bkg-lain' } }));
      await h.assertFails(counter('rizky', 'itm-3'));
    });
    it('counter pada sewa biasa ditolak', async () => {
      await h.seed((db) => db.doc('bookings/bkg-b').set(sewa({ ubah: dibuat })));
      await h.assertFails(counter('rizky', 'itm-3'));
    });
  });

  describe('menunggu tanggapan pengaju', () => {
    beforeEach(() =>
      h.seed((db) =>
        db.doc('bookings/bkg-b').set(barter({ ...dibuat, itemTawaranId: 'itm-3', perluTanggapanPengaju: true }))));

    it('pemilik tidak bisa menyetujui', () =>
      h.assertFails(setujui(h.sebagai('rizky'), { tawaran: 'itm-3', dendaTawaran: 15000 })));
    it('pemilik tidak bisa menolak', () =>
      h.assertFails(
        updateDoc(doc(h.sebagai('rizky'), 'bookings/bkg-b'), {
          status: 'ditolak',
          alasanTolak: 'Tidak jadi',
          ditolakPada: serverTimestamp(),
        }),
      ));
    it('pemilik tidak bisa counter lagi', () => h.assertFails(counter('rizky', 'itm-2')));

    it('pengaju menyetujui counter (kunci kedua jadwal) diizinkan', () =>
      h.assertSucceeds(
        setujui(h.sebagai('greg'), { olehPengaju: true, tawaran: 'itm-3', dendaTawaran: 15000 }),
      ));
    it('pengaju menyetujui tanpa menurunkan perluTanggapanPengaju ditolak', () =>
      h.assertFails(setujui(h.sebagai('greg'), { tawaran: 'itm-3', dendaTawaran: 15000 })));
    it('pengaju membatalkan tawaran diizinkan', () =>
      h.assertSucceeds(
        updateDoc(doc(h.sebagai('greg'), 'bookings/bkg-b'), {
          status: 'dibatalkan',
          dibatalkanOleh: 'greg',
          dibatalkanPada: serverTimestamp(),
        }),
      ));

    it('transaksi penuh (setujui counter + 3 auto-tolak + tarik tawaran sendiri) '
      + 'tidak melewati batas panggilan rules', async () => {
      await h.seed(async (db) => {
        await db.doc('bookings/bkg-l1').set(sewaLain('dimas', 'itm-3', 'greg', 1));
        await db.doc('bookings/bkg-l2').set(sewaLain('sarah', 'itm-3', 'greg', 2));
        await db.doc('bookings/bkg-l3').set(sewaLain('rizky', 'itm-3', 'greg', 2));
        await db.doc('bookings/bkg-tarik').set(
          barter({ ...dibuat, itemId: 'itm-4', pemilikId: 'dimas', pihak: ['greg', 'dimas'], itemTawaranId: 'itm-3' }),
        );
      });
      const db = h.sebagai('greg');
      await h.assertSucceeds(
        setujui(db, {
          olehPengaju: true,
          tawaran: 'itm-3',
          dendaTawaran: 15000,
          tambahan: (b) => {
            tolakOtomatis(db, 'bkg-l1', 'bkg-l2', 'bkg-l3')(b);
            b.update(doc(db, 'bookings/bkg-tarik'), {
              status: 'dibatalkan',
              dibatalkanOleh: 'greg',
              dibatalkanPada: serverTimestamp(),
              alasanBatal: 'Tanggal sudah diambil penyewa lain',
            });
          },
        }),
      );
    });
  });

  describe('menyetujui counter tanpa counter', () => {
    beforeEach(() => h.seed((db) => db.doc('bookings/bkg-b').set(barter(dibuat))));

    it('setujuiCounter saat tidak ada counter ditolak', () =>
      h.assertFails(setujui(h.sebagai('greg'), { olehPengaju: true })));
  });
});
