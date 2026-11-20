// B5b: notifikasi (BAGIAN 1, users/{uid}/notifikasi).
const {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  query,
  where,
  serverTimestamp,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, sewa } = require('./fixtures');

// Sama dengan notifikasiBaru() di firebase_notification_mapper.dart.
const notif = (ubah = {}) => ({
  tipe: 'pengajuanBaru',
  judul: 'Pengajuan sewa baru',
  isi: 'Gregorian ingin menyewa barangmu.',
  tanggal: serverTimestamp(),
  sudahDibaca: false,
  tautan: '/sewa/bkg-1',
  bookingId: 'bkg-1',
  laporanId: null,
  dihapusPada: null,
  ...ubah,
});
const kirim = (dari, ke, id, data) =>
  setDoc(doc(h.sebagai(dari), `users/${ke}/notifikasi/${id}`), data);

describe('B5b — notifikasi', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      for (const [uid, nama] of [['greg', 'Gregorian'], ['rizky', 'Rizky'], ['dimas', 'Dimas']]) {
        await db.doc(`users/${uid}`).set(profil(nama));
      }
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('bookings/bkg-1').set(sewa({ ubah: { dibuatPada: new Date() } }));
      await db.doc('laporan/lap-1').set({ pelaporId: 'rizky', terlaporId: 'greg' });
      await db.doc('users/greg/notifikasi/ntf-1').set({
        ...notif({ tipe: 'pengajuanDisetujui', bookingId: 'bkg-1' }),
        tanggal: new Date(),
      });
    });
  });

  describe('membuat', () => {
    it('ke lawan di sewa yang sama diizinkan', () =>
      h.assertSucceeds(kirim('greg', 'rizky', 'n1', notif())));
    it('ke orang yang bukan pihak sewa ditolak', () =>
      h.assertFails(kirim('greg', 'dimas', 'n1', notif())));
    it('oleh orang luar sewa ditolak', () =>
      h.assertFails(kirim('dimas', 'rizky', 'n1', notif())));
    it('ke diri sendiri dengan tipe kejadian sewa ditolak', () =>
      h.assertFails(kirim('greg', 'greg', 'n1', notif())));
    it('tanpa sewa atau laporan ditolak', () =>
      h.assertFails(kirim('greg', 'rizky', 'n1', notif({ bookingId: null }))));
    it('ke lawan di laporan yang sama diizinkan', () =>
      h.assertSucceeds(
        kirim('rizky', 'greg', 'n1', notif({ tipe: 'laporanBaru', bookingId: null, laporanId: 'lap-1' })),
      ));
    it('ke orang di luar laporan ditolak', () =>
      h.assertFails(
        kirim('rizky', 'dimas', 'n1', notif({ tipe: 'laporanBaru', bookingId: null, laporanId: 'lap-1' })),
      ));

    it('pengingat untuk diri sendiri diizinkan', () =>
      h.assertSucceeds(
        kirim('greg', 'greg', 'ntf-pengingatAmbil-bkg-1-20261121', notif({ tipe: 'pengingatAmbil' })),
      ));
    it('pengingat untuk lawan sewa ditolak (tipe pribadi)', () =>
      h.assertFails(
        kirim('greg', 'rizky', 'ntf-terlambat-bkg-1-20261121', notif({ tipe: 'terlambat' })),
      ));
    it('hasil verifikasi untuk orang lain ditolak', () =>
      h.assertFails(
        kirim('greg', 'rizky', 'n1', notif({ tipe: 'verifikasiDisetujui', bookingId: null })),
      ));

    it('sudah dibaca saat dibuat ditolak', () =>
      h.assertFails(kirim('greg', 'rizky', 'n1', notif({ sudahDibaca: true }))));
    it('tanggal bukan waktu server ditolak', () =>
      h.assertFails(kirim('greg', 'rizky', 'n1', notif({ tanggal: new Date(2026, 0, 1) }))));
    it('tipe tidak dikenal ditolak', () =>
      h.assertFails(kirim('greg', 'rizky', 'n1', notif({ tipe: 'promo' }))));
    it('field tambahan ditolak', () =>
      h.assertFails(kirim('greg', 'rizky', 'n1', notif({ prioritas: 1 }))));
  });

  describe('membaca', () => {
    it('pemilik notifikasi bisa membaca', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('greg'), 'users/greg/notifikasi/ntf-1'))));
    it('pemilik bisa membuat daftar', () =>
      h.assertSucceeds(
        getDocs(query(collection(h.sebagai('greg'), 'users/greg/notifikasi'), where('dihapusPada', '==', null))),
      ));
    it('lawan sewa tidak bisa membaca', () =>
      h.assertFails(getDoc(doc(h.sebagai('rizky'), 'users/greg/notifikasi/ntf-1'))));
    it('orang lain tidak bisa membuat daftar', () =>
      h.assertFails(getDocs(collection(h.sebagai('dimas'), 'users/greg/notifikasi'))));
  });

  describe('mengubah', () => {
    const ubah = (uid, data) => updateDoc(doc(h.sebagai(uid), 'users/greg/notifikasi/ntf-1'), data);

    it('pemilik menandai dibaca diizinkan', () => h.assertSucceeds(ubah('greg', { sudahDibaca: true })));
    it('pemilik menghapus (dihapusPada = waktu server) diizinkan', () =>
      h.assertSucceeds(ubah('greg', { dihapusPada: serverTimestamp() })));
    it('pemilik mengurungkan hapus diizinkan', async () => {
      await h.seed((db) => db.doc('users/greg/notifikasi/ntf-1').update({ dihapusPada: new Date() }));
      await h.assertSucceeds(ubah('greg', { dihapusPada: null }));
    });
    it('orang lain menandai dibaca ditolak', () => h.assertFails(ubah('rizky', { sudahDibaca: true })));
    it('mengubah judul ditolak', () => h.assertFails(ubah('greg', { judul: 'Diubah' })));
    it('mengubah tipe ditolak', () => h.assertFails(ubah('greg', { tipe: 'terlambat' })));
    it('mengubah tautan ditolak', () => h.assertFails(ubah('greg', { tautan: '/profil' })));
    it('sudahDibaca bukan boolean ditolak', () => h.assertFails(ubah('greg', { sudahDibaca: 'ya' })));
    it('dihapusPada bukan waktu server ditolak', () =>
      h.assertFails(ubah('greg', { dihapusPada: new Date(2026, 0, 1) })));
    it('hapus permanen ditolak', () =>
      h.assertFails(deleteDoc(doc(h.sebagai('greg'), 'users/greg/notifikasi/ntf-1'))));
  });
});
