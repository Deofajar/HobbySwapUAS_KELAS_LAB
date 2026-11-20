// B3c: batal setelah disetujui (lepas kunci + catatan batal mendadak),
// catat pembayaran COD, dan catat denda.
const {
  doc,
  updateDoc,
  writeBatch,
  serverTimestamp,
  increment,
  deleteField,
  FieldPath,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, jadwal, sewa } = require('./fixtures');

/** Sewa disetujui milik greg atas itm-1 (rizky), mulai hari ini + [mulai]. */
async function seedDisetujui({ mulai = 2, lama = 2, ubah = {} } = {}) {
  const hari = h.daftarHari(mulai, lama);
  await h.seed(async (db) => {
    await db.doc('bookings/bkg-1').set(
      sewa({
        mulai,
        lama,
        ubah: {
          dibuatPada: new Date(),
          status: 'disetujui',
          disetujuiPada: new Date(),
          dendaPerHariSnapshot: 22500,
          ...ubah,
        },
      }),
    );
    await db.doc('jadwal/itm-1').set(jadwal('rizky', { hari: Object.fromEntries(hari.map((t) => [t, 'bkg-1'])), oleh: 'bkg-1' }));
  });
  return hari;
}

describe('B3c — batal, bayar, denda', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/rizky').set(profil('Rizky Pratama'));
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('users/dimas').set(profil('Dimas'));
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
    });
  });

  /** Batch batal seperti FirebaseBookingRepository.batalkanSewa. */
  function batal(uid, hari, { lepas = true, mendadak = false, ubah = {} } = {}) {
    const db = h.sebagai(uid);
    const b = writeBatch(db).update(doc(db, 'bookings/bkg-1'), {
      status: 'dibatalkan',
      dibatalkanOleh: uid,
      dibatalkanPada: serverTimestamp(),
      alasanBatal: 'Ada urusan keluarga mendadak.',
      ...ubah,
    });
    if (lepas) {
      const hapus = [];
      for (const t of hari) hapus.push(new FieldPath('hari', t), deleteField());
      b.update(doc(db, 'jadwal/itm-1'), ...hapus, 'oleh', 'bkg-1', 'diperbarui', serverTimestamp());
    }
    if (mendadak) b.update(doc(db, `users/${uid}`), { jumlahBatalMendadak: increment(1) });
    return b.commit();
  }

  describe('batal setelah disetujui', () => {
    it('H-1 tanpa catatan mendadak diizinkan', async () => {
      const hari = await seedDisetujui({ mulai: 1 });
      await h.assertSucceeds(batal('greg', hari));
    });
    it('pemilik juga boleh membatalkan', async () => {
      const hari = await seedDisetujui({ mulai: 1 });
      await h.assertSucceeds(batal('rizky', hari));
    });
    it('hari H tanpa menaikkan jumlahBatalMendadak ditolak', async () => {
      const hari = await seedDisetujui({ mulai: 0 });
      await h.assertFails(batal('greg', hari));
    });
    it('hari H dengan jumlahBatalMendadak + 1 diizinkan', async () => {
      const hari = await seedDisetujui({ mulai: 0 });
      await h.assertSucceeds(batal('greg', hari, { mendadak: true }));
    });
    it('lewat tanggal kembali (tidak pernah diambil) tanpa catatan diizinkan', async () => {
      const hari = await seedDisetujui({ mulai: -3, lama: 2 });
      await h.assertSucceeds(batal('greg', hari));
    });
    it('tanpa melepas kunci jadwal ditolak', async () => {
      const hari = await seedDisetujui({ mulai: 1 });
      await h.assertFails(batal('greg', hari, { lepas: false }));
    });
    it('melepas sebagian kunci ditolak', async () => {
      const hari = await seedDisetujui({ mulai: 1, lama: 3 });
      await h.assertFails(batal('greg', hari.slice(0, 2)));
    });
    it('tanpa alasan ditolak', async () => {
      const hari = await seedDisetujui({ mulai: 1 });
      await h.assertFails(batal('greg', hari, { ubah: { alasanBatal: '' } }));
    });
    it('sewa berlangsung tidak bisa dibatalkan', async () => {
      const hari = await seedDisetujui({ mulai: 0, ubah: { status: 'berlangsung' } });
      await h.assertFails(batal('greg', hari, { mendadak: true }));
    });
    it('orang lain tidak bisa membatalkan', async () => {
      const hari = await seedDisetujui({ mulai: 1 });
      await h.assertFails(batal('dimas', hari));
    });
  });

  describe('catat pembayaran', () => {
    const bayar = (uid, ubah = {}) =>
      updateDoc(doc(h.sebagai(uid), 'bookings/bkg-1'), {
        statusBayar: 'lunas',
        metodeBayar: 'tunai',
        dibayarPada: serverTimestamp(),
        ...ubah,
      });

    it('pemilik mencatat lunas diizinkan', async () => {
      await seedDisetujui();
      await h.assertSucceeds(bayar('rizky'));
    });
    it('penyewa tidak bisa mencatat pembayaran', async () => {
      await seedDisetujui();
      await h.assertFails(bayar('greg'));
    });
    it('lunas tanpa metode ditolak', async () => {
      await seedDisetujui();
      await h.assertFails(bayar('rizky', { metodeBayar: null }));
    });
    it('barter tidak memakai pembayaran', async () => {
      await seedDisetujui({ ubah: { jenis: 'barter', totalHarga: 0, hargaPerHariSnapshot: 0 } });
      await h.assertFails(bayar('rizky'));
    });
    it('pengajuan yang belum disetujui ditolak', async () => {
      await seedDisetujui({ ubah: { status: 'menunggu' } });
      await h.assertFails(bayar('rizky'));
    });
    it('lunas → belum sebelum checklist awal disetujui pemilik diizinkan', async () => {
      await seedDisetujui({ ubah: { statusBayar: 'lunas', metodeBayar: 'tunai', dibayarPada: new Date() } });
      await h.assertSucceeds(bayar('rizky', { statusBayar: 'belum', dibayarPada: null }));
    });
    it('lunas → belum setelah checklist awal disetujui pemilik ditolak', async () => {
      await seedDisetujui({ ubah: { statusBayar: 'lunas', metodeBayar: 'tunai', dibayarPada: new Date() } });
      await h.seed((db) => db.doc('bookings/bkg-1/checklists/awal_itm-1').set({ disetujuiPemilik: true }));
      await h.assertFails(bayar('rizky', { statusBayar: 'belum', dibayarPada: null }));
    });
    it('lunas → belum saat berlangsung ditolak', async () => {
      await seedDisetujui({
        ubah: { status: 'berlangsung', statusBayar: 'lunas', metodeBayar: 'tunai', dibayarPada: new Date() },
      });
      await h.assertFails(bayar('rizky', { statusBayar: 'belum', dibayarPada: null }));
    });
  });

  describe('catat denda', () => {
    const denda = (uid, data) => updateDoc(doc(h.sebagai(uid), 'bookings/bkg-1'), data);

    it('pemilik mencatat denda saat berlangsung diizinkan', async () => {
      await seedDisetujui({ mulai: -3, ubah: { status: 'berlangsung' } });
      await h.assertSucceeds(denda('rizky', { dendaTerlambat: 22500 }));
    });
    it('di luar berlangsung ditolak', async () => {
      await seedDisetujui({ mulai: -3 });
      await h.assertFails(denda('rizky', { dendaTerlambat: 22500 }));
    });
    it('penyewa sewa biasa tidak bisa mencatat denda', async () => {
      await seedDisetujui({ mulai: -3, ubah: { status: 'berlangsung' } });
      await h.assertFails(denda('greg', { dendaTerlambat: 0 }));
    });
    it('denda negatif ditolak', async () => {
      await seedDisetujui({ mulai: -3, ubah: { status: 'berlangsung' } });
      await h.assertFails(denda('rizky', { dendaTerlambat: -1 }));
    });
  });
});
