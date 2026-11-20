// B2a: barang dan jadwal (BAGIAN 2).
const {
  doc,
  getDoc,
  updateDoc,
  deleteDoc,
  writeBatch,
  serverTimestamp,
  deleteField,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, jadwal } = require('./fixtures');

/** Barang + jadwal dalam satu batch, seperti FirebaseItemRepository.create. */
function buat(db, uid, { id = 'itm-baru', ubah = {}, denganJadwal = true, ubahJadwal = {} } = {}) {
  const b = writeBatch(db).set(doc(db, `items/${id}`), {
    sedangDipinjam: null,
    dipinjamSampai: null,
    dipinjamJenis: null,
    transaksiTerakhir: null,
    dihapusPada: null,
    ...barang(uid, ubah),
  });
  if (denganJadwal) {
    b.set(doc(db, `jadwal/${id}`), { ...jadwal(uid), oleh: null, ...ubahJadwal });
  }
  return b.commit();
}

describe('B2a — barang dan jadwal', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/rizky').set(profil('Rizky Pratama'));
      await db.doc('users/aulia').set(profil('Aulia Putri', 'belum'));
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('jadwal/itm-1').set(jadwal('rizky'));
    });
  });

  describe('membuat', () => {
    it('akun terverifikasi + jadwal diizinkan', () => h.assertSucceeds(buat(h.sebagai('rizky'), 'rizky')));
    it('akun belum terverifikasi ditolak', () => h.assertFails(buat(h.sebagai('aulia'), 'aulia')));
    it('tanpa jadwal ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { denganJadwal: false })));
    it('jadwal saja tanpa barang ditolak', () => {
      const db = h.sebagai('rizky');
      return h.assertFails(writeBatch(db).set(doc(db, 'jadwal/itm-x'), jadwal('rizky')).commit());
    });
    it('jadwal baru dengan hari terkunci ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubahJadwal: { hari: { '2026-12-01': 'bkg-1' } } })));
    it('ownerId orang lain ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'greg')));
    it('judul 2 huruf ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubah: { judul: 'TV' } })));
    it('deskripsi kurang dari 20 huruf ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubah: { deskripsi: 'Kamera bagus.' } })));
    it('harga di bawah Rp5.000 ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubah: { hargaPerHari: 4000 } })));
    it('harga di atas Rp1.000.000 ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubah: { hargaPerHari: 1000001 } })));
    it('kategori tidak dikenal ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubah: { kategori: 'elektronik' } })));
    it('lebih dari 8 foto ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubah: { daftarFoto: Array(9).fill('f') } })));
    it('jumlahDisewa awal palsu ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubah: { jumlahDisewa: 12 } })));
    it('langsung sedang dipinjam ditolak', () =>
      h.assertFails(buat(h.sebagai('rizky'), 'rizky', { ubah: { sedangDipinjam: 'bkg-1' } })));
  });

  describe('mengubah', () => {
    it('pemilik mengubah judul, harga, kataKunci diizinkan', () =>
      h.assertSucceeds(
        updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), {
          judul: 'Sony A6400 + lensa 50mm',
          hargaPerHari: 55000,
          kataKunci: ['sony', 'a6400', 'lensa', '50mm'],
        }),
      ));
    it('pemilik menonaktifkan diizinkan', () =>
      h.assertSucceeds(updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { aktif: false })));
    it('bukan pemilik ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('greg'), 'items/itm-1'), { hargaPerHari: 5000 })));
    it('pemilik mengubah jumlahDisewa ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { jumlahDisewa: 99 })));
    it('pemilik mengubah sedangDipinjam ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { sedangDipinjam: 'bkg-1' })));
    it('pemilik mengubah ownerId ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { ownerId: 'greg' })));
    it('harga tidak valid saat mengubah ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { hargaPerHari: 100 })));
  });

  describe('menghapus', () => {
    it('hapus lunak (dihapusPada + nonaktif) diizinkan', () =>
      h.assertSucceeds(
        updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { dihapusPada: serverTimestamp(), aktif: false }),
      ));
    it('hapus lunak tapi tetap aktif ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { dihapusPada: serverTimestamp() })));
    it('hapus lunak dengan waktu klien ditolak', () =>
      h.assertFails(
        updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { dihapusPada: new Date(0), aktif: false }),
      ));
    it('membatalkan hapus lunak ditolak', async () => {
      await h.seed((db) => db.doc('items/itm-1').update({ dihapusPada: new Date(), aktif: false }));
      await h.assertFails(
        updateDoc(doc(h.sebagai('rizky'), 'items/itm-1'), { dihapusPada: deleteField(), aktif: true }),
      );
    });
    it('hapus keras barang ditolak', () => h.assertFails(deleteDoc(doc(h.sebagai('rizky'), 'items/itm-1'))));
    it('hapus keras jadwal ditolak', () => h.assertFails(deleteDoc(doc(h.sebagai('rizky'), 'jadwal/itm-1'))));
  });

  describe('jadwal', () => {
    it('pemilik mengubah blokir diizinkan', () =>
      h.assertSucceeds(
        updateDoc(doc(h.sebagai('rizky'), 'jadwal/itm-1'), {
          blokir: { '2026-12-24': true },
          diperbarui: serverTimestamp(),
        }),
      ));
    it('bukan pemilik mengubah blokir ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('greg'), 'jadwal/itm-1'), { blokir: { '2026-12-24': true } })));
    it('pemilik mengisi hari langsung ditolak', () =>
      h.assertFails(
        updateDoc(doc(h.sebagai('rizky'), 'jadwal/itm-1'), { hari: { '2026-12-24': 'bkg-palsu' } }),
      ));
    it('pemilik mengosongkan hari terkunci ditolak', async () => {
      await h.seed((db) => db.doc('jadwal/itm-1').update({ hari: { '2026-12-24': 'bkg-1' } }));
      await h.assertFails(updateDoc(doc(h.sebagai('rizky'), 'jadwal/itm-1'), { hari: {} }));
    });
  });

  describe('membaca', () => {
    it('pengguna masuk bisa membaca barang dan jadwal', async () => {
      await h.assertSucceeds(getDoc(doc(h.sebagai('greg'), 'items/itm-1')));
      await h.assertSucceeds(getDoc(doc(h.sebagai('greg'), 'jadwal/itm-1')));
    });
    it('tamu ditolak', () => h.assertFails(getDoc(doc(h.tamu(), 'items/itm-1'))));
  });
});
