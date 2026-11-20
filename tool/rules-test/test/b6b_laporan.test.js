// B6b: laporan dan bantuan (BAGIAN 6).
const {
  doc,
  getDoc,
  getDocs,
  setDoc,
  addDoc,
  updateDoc,
  collection,
  query,
  where,
  serverTimestamp,
  arrayUnion,
  Timestamp,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, sewa } = require('./fixtures');

const entri = (judul, oleh) => ({ waktu: Timestamp.now(), judul, isi: null, olehUserId: oleh });

// Sama dengan laporanBaru() di firebase_laporan_mapper.dart.
// rizky (pemilik) melaporkan kerusakan oleh greg (penyewa bkg-1).
const kerusakan = (ubah = {}) => ({
  bookingId: 'bkg-1',
  pelaporId: 'rizky',
  terlaporId: 'greg',
  jenis: 'kerusakan',
  itemChecklistBermasalah: ['Lensa bersih, tanpa jamur'],
  deskripsi: 'Ada goresan baru di lensa setelah dikembalikan.',
  fotoBukti: [],
  usulan: 'gantiRugi',
  nominal: 50000,
  status: 'menungguTanggapan',
  riwayat: [entri('Laporan dikirim', 'rizky')],
  terlihatOleh: ['rizky', 'greg'],
  dibuatPada: serverTimestamp(),
  ...ubah,
});
const perilaku = (ubah = {}) => ({
  bookingId: null,
  pelaporId: 'greg',
  terlaporId: 'dimas',
  jenis: 'perilaku',
  itemChecklistBermasalah: [],
  deskripsi: 'Mengirim pesan kasar berkali-kali di chat.',
  fotoBukti: [],
  usulan: null,
  nominal: null,
  status: 'menungguTanggapan',
  riwayat: [entri('Laporan dikirim', 'greg'), entri('Diteruskan ke tim HobbySwap untuk ditinjau', null)],
  terlihatOleh: ['greg'],
  dibuatPada: serverTimestamp(),
  ...ubah,
});
const buat = (uid, data, id = 'lpr-baru') => setDoc(doc(h.sebagai(uid), `laporan/${id}`), data);
const ubahStatus = (uid, status, judul = 'Usulan diterima', id = 'lpr-1') =>
  updateDoc(doc(h.sebagai(uid), `laporan/${id}`), { status, riwayat: arrayUnion(entri(judul, uid)) });

describe('B6b — laporan dan bantuan', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      for (const [uid, nama] of [['greg', 'Gregorian'], ['rizky', 'Rizky'], ['dimas', 'Dimas']]) {
        await db.doc(`users/${uid}`).set(profil(nama));
      }
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('bookings/bkg-1').set(sewa({ mulai: -3, ubah: { dibuatPada: new Date(), status: 'selesai' } }));
      await db.doc('laporan/lpr-1').set({ ...kerusakan(), dibuatPada: new Date() });
      await db.doc('laporan/lpr-p').set({ ...perilaku(), dibuatPada: new Date() });
    });
  });

  describe('membuat laporan', () => {
    it('kerusakan oleh pihak sewa diizinkan', () => h.assertSucceeds(buat('rizky', kerusakan())));
    it('perilaku tanpa sewa diizinkan', () => h.assertSucceeds(buat('greg', perilaku())));
    it('oleh bukan pihak sewa ditolak', () =>
      h.assertFails(buat('dimas', kerusakan({ pelaporId: 'dimas', terlihatOleh: ['dimas', 'greg'] }))));
    it('terlapor bukan pihak sewa ditolak', () =>
      h.assertFails(buat('rizky', kerusakan({ terlaporId: 'dimas', terlihatOleh: ['rizky', 'dimas'] }))));
    it('melapor diri sendiri ditolak', () =>
      h.assertFails(buat('rizky', kerusakan({ terlaporId: 'rizky', terlihatOleh: ['rizky', 'rizky'] }))));
    it('atas nama orang lain ditolak', () => h.assertFails(buat('greg', kerusakan())));
    it('deskripsi kurang dari 20 karakter ditolak', () =>
      h.assertFails(buat('rizky', kerusakan({ deskripsi: 'Lensa tergores.' }))));
    it('ganti rugi tanpa nominal ditolak', () => h.assertFails(buat('rizky', kerusakan({ nominal: null }))));
    it('kerusakan tanpa item bermasalah ditolak', () =>
      h.assertFails(buat('rizky', kerusakan({ itemChecklistBermasalah: [] }))));
    it('kerusakan tanpa sewa ditolak', () => h.assertFails(buat('rizky', kerusakan({ bookingId: null }))));
    it('terlihatOleh tidak sesuai jenis ditolak', () =>
      h.assertFails(buat('greg', perilaku({ terlihatOleh: ['greg', 'dimas'] }))));
    it('status awal selain menungguTanggapan ditolak', () =>
      h.assertFails(buat('greg', perilaku({ status: 'dibanding' }))));
    it('riwayat awal perilaku tanpa "diteruskan" ditolak', () =>
      h.assertFails(buat('greg', perilaku({ riwayat: [entri('Laporan dikirim', 'greg')] }))));
  });

  describe('membaca', () => {
    it('terlapor laporan kerusakan bisa membaca', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('greg'), 'laporan/lpr-1'))));
    it('terlapor tidak bisa melihat laporan perilaku', () =>
      h.assertFails(getDoc(doc(h.sebagai('dimas'), 'laporan/lpr-p'))));
    it('pelapor perilaku bisa membaca', () => h.assertSucceeds(getDoc(doc(h.sebagai('greg'), 'laporan/lpr-p'))));
    it('daftar laporanku (terlihatOleh) diizinkan', () =>
      h.assertSucceeds(
        getDocs(query(collection(h.sebagai('greg'), 'laporan'), where('terlihatOleh', 'array-contains', 'greg'))),
      ));
    it('orang luar tidak bisa membaca', () => h.assertFails(getDoc(doc(h.sebagai('dimas'), 'laporan/lpr-1'))));
  });

  describe('menanggapi dan menyelesaikan', () => {
    it('terlapor menerima usulan diizinkan', () => h.assertSucceeds(ubahStatus('greg', 'diterima')));
    it('terlapor mengajukan banding diizinkan', () =>
      h.assertSucceeds(ubahStatus('greg', 'dibanding', 'Banding diajukan')));
    it('pelapor tidak bisa menanggapi laporannya sendiri', () =>
      h.assertFails(ubahStatus('rizky', 'diterima')));
    it('terlapor langsung menandai selesai ditolak', () => h.assertFails(ubahStatus('greg', 'selesai')));
    it('pelapor menandai selesai sebelum diterima ditolak', () =>
      h.assertFails(ubahStatus('rizky', 'selesai', 'Laporan selesai')));
    it('pelapor menandai selesai setelah diterima diizinkan', async () => {
      await h.seed((db) =>
        db.doc('laporan/lpr-1').update({ status: 'diterima', riwayat: [kerusakan().riwayat[0], entri('Usulan diterima', 'greg')] }));
      await h.assertSucceeds(ubahStatus('rizky', 'selesai', 'Laporan selesai'));
    });
    it('banding yang sudah diterima tidak bisa diubah lagi', async () => {
      await h.seed((db) => db.doc('laporan/lpr-1').update({ status: 'diterima' }));
      await h.assertFails(ubahStatus('greg', 'dibanding', 'Banding diajukan'));
    });
    it('riwayat tidak bertambah satu ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('greg'), 'laporan/lpr-1'), { status: 'diterima' })));
    it('riwayat bertambah dua ditolak', () =>
      h.assertFails(
        updateDoc(doc(h.sebagai('greg'), 'laporan/lpr-1'), {
          status: 'diterima',
          riwayat: arrayUnion(entri('a', 'greg'), entri('b', 'greg')),
        }),
      ));
    it('mengubah nominal saat menanggapi ditolak', () =>
      h.assertFails(
        updateDoc(doc(h.sebagai('greg'), 'laporan/lpr-1'), {
          status: 'diterima',
          nominal: 1,
          riwayat: arrayUnion(entri('Usulan diterima', 'greg')),
        }),
      ));
    it('terlapor perilaku tidak bisa menanggapi', () =>
      h.assertFails(ubahStatus('dimas', 'dibanding', 'Banding diajukan', 'lpr-p')));
  });

  describe('bantuan (supportTickets)', () => {
    const tiket = (ubah = {}) => ({
      userId: 'greg',
      kategori: 'aplikasiError',
      deskripsi: 'Aplikasi keluar sendiri saat membuka chat.',
      dibuatPada: serverTimestamp(),
      ...ubah,
    });
    const kirim = (uid, data) => addDoc(collection(h.sebagai(uid), 'supportTickets'), data);

    it('laporan bantuan valid diizinkan', () => h.assertSucceeds(kirim('greg', tiket())));
    it('atas nama orang lain ditolak', () => h.assertFails(kirim('dimas', tiket())));
    it('kategori tidak dikenal ditolak', () => h.assertFails(kirim('greg', tiket({ kategori: 'promo' }))));
    it('deskripsi terlalu pendek ditolak', () => h.assertFails(kirim('greg', tiket({ deskripsi: 'Error' }))));
    it('field tambahan ditolak', () => h.assertFails(kirim('greg', tiket({ prioritas: 'tinggi' }))));
    it('pengguna tidak bisa membaca tiket', async () => {
      await h.seed((db) => db.doc('supportTickets/t1').set({ ...tiket(), dibuatPada: new Date() }));
      await h.assertFails(getDoc(doc(h.sebagai('greg'), 'supportTickets/t1')));
    });
  });
});
