// B7a: foto base64 (BAGIAN 7: fotos, fotoPrivat).
const { doc, getDoc, setDoc, updateDoc, deleteDoc, serverTimestamp } = require('firebase/firestore');
const h = require('./helpers');
const { profil } = require('./fixtures');

const DATA = 'iVBORw0KGgo'.repeat(10);
const umum = (ubah = {}) => ({ pemilikId: 'greg', tujuan: 'barang', data: DATA, dibuatPada: serverTimestamp(), ...ubah });
const privat = (ubah = {}) => ({ jenis: 'ktm', data: DATA, dibuatPada: serverTimestamp(), ...ubah });
const buatUmum = (uid, data) => setDoc(doc(h.sebagai(uid), 'fotos/f-baru'), data);
const buatPrivat = (uid, pemilik, data) => setDoc(doc(h.sebagai(uid), `fotoPrivat/${pemilik}/foto/f-baru`), data);

describe('B7a — foto base64', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      for (const [uid, nama] of [['greg', 'Gregorian'], ['aulia', 'Aulia'], ['admin1', 'Admin']]) {
        await db.doc(`users/${uid}`).set(profil(nama));
      }
      await db.doc('admins/admin1').set({});
      await db.doc('fotos/f-1').set({ ...umum(), dibuatPada: new Date() });
      await db.doc('fotoPrivat/aulia/foto/k-1').set({ ...privat(), dibuatPada: new Date() });
    });
  });

  describe('foto umum (barang, checklist, pesan, laporan)', () => {
    it('pemilik mengunggah diizinkan', () => h.assertSucceeds(buatUmum('greg', umum())));
    for (const tujuan of ['checklist', 'pesan', 'laporan']) {
      it(`tujuan ${tujuan} diizinkan`, () => h.assertSucceeds(buatUmum('greg', umum({ tujuan }))));
    }
    it('atas nama orang lain ditolak', () => h.assertFails(buatUmum('aulia', umum())));
    it('tujuan ktm di koleksi umum ditolak', () => h.assertFails(buatUmum('greg', umum({ tujuan: 'ktm' }))));
    it('data kosong ditolak', () => h.assertFails(buatUmum('greg', umum({ data: '' }))));
    it('data lebih dari 450.000 karakter ditolak', () =>
      h.assertFails(buatUmum('greg', umum({ data: 'A'.repeat(450001) }))));
    it('data tepat 450.000 karakter diizinkan', () =>
      h.assertSucceeds(buatUmum('greg', umum({ data: 'A'.repeat(450000) }))));
    it('field tambahan ditolak', () => h.assertFails(buatUmum('greg', umum({ judul: 'x' }))));
    it('tanggal bukan waktu server ditolak', () =>
      h.assertFails(buatUmum('greg', umum({ dibuatPada: new Date(2026, 0, 1) }))));
    it('tamu tidak bisa membaca', () => h.assertFails(getDoc(doc(h.tamu(), 'fotos/f-1'))));
    it('pengguna lain yang masuk bisa membaca', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('aulia'), 'fotos/f-1'))));
    it('mengubah foto ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('greg'), 'fotos/f-1'), { data: 'AAAA' })));
    it('menghapus foto ditolak', () => h.assertFails(deleteDoc(doc(h.sebagai('greg'), 'fotos/f-1'))));
  });

  describe('foto privat (KTM, selfie)', () => {
    it('pemilik mengunggah KTM diizinkan', () => h.assertSucceeds(buatPrivat('aulia', 'aulia', privat())));
    it('pemilik mengunggah selfie diizinkan', () =>
      h.assertSucceeds(buatPrivat('aulia', 'aulia', privat({ jenis: 'selfie' }))));
    it('mengunggah ke folder orang lain ditolak', () => h.assertFails(buatPrivat('greg', 'aulia', privat())));
    it('jenis lain ditolak', () => h.assertFails(buatPrivat('aulia', 'aulia', privat({ jenis: 'barang' }))));
    it('terlalu besar ditolak', () =>
      h.assertFails(buatPrivat('aulia', 'aulia', privat({ data: 'A'.repeat(450001) }))));
    it('pemilik bisa membaca', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('aulia'), 'fotoPrivat/aulia/foto/k-1'))));
    it('admin bisa membaca', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('admin1'), 'fotoPrivat/aulia/foto/k-1'))));
    it('pengguna lain tidak bisa membaca', () =>
      h.assertFails(getDoc(doc(h.sebagai('greg'), 'fotoPrivat/aulia/foto/k-1'))));
    it('menghapus ditolak', () =>
      h.assertFails(deleteDoc(doc(h.sebagai('aulia'), 'fotoPrivat/aulia/foto/k-1'))));
  });
});
