// B5a: thread dan pesan (BAGIAN 5).
const {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  collection,
  query,
  where,
  serverTimestamp,
  increment,
  FieldPath,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang } = require('./fixtures');

const T = 'threads/itm-1_greg_rizky';
const threadBaru = (ubah = {}) => ({
  participantIds: ['greg', 'rizky'],
  itemId: 'itm-1',
  bookingId: null,
  lastMessageAt: serverTimestamp(),
  terakhir: null,
  unread: { greg: 0, rizky: 0 },
  muted: { greg: false, rizky: false },
  dibacaSampai: {},
  mengetik: {},
  ...ubah,
});
const pesan = (uid, ubah = {}) => ({
  senderId: uid,
  pemicuId: uid,
  tipe: 'teks',
  isi: 'Masih tersedia untuk Sabtu?',
  payload: {},
  sentAt: serverTimestamp(),
  ...ubah,
});
const cod = { lokasi: 'Depan FMIPA', waktu: '2026-12-01T16:00:00.000', status: 'menunggu' };

describe('B5a — pesan', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/rizky').set(profil('Rizky Pratama'));
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('users/dimas').set(profil('Dimas'));
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('items/itm-dimas').set({ ...barang('dimas'), dihapusPada: null });
    });
  });

  describe('membuat thread', () => {
    it('penyewa membuka thread dengan pemilik barang diizinkan', () =>
      h.assertSucceeds(setDoc(doc(h.sebagai('greg'), T), threadBaru())));
    it('id thread tidak sesuai ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), 'threads/itm-1_rizky_greg'), threadBaru())));
    it('peserta tidak urut ditolak', () =>
      h.assertFails(
        setDoc(doc(h.sebagai('greg'), 'threads/itm-1_rizky_greg'), threadBaru({ participantIds: ['rizky', 'greg'] })),
      ));
    it('thread tanpa pemilik barang ditolak', () =>
      h.assertFails(
        setDoc(
          doc(h.sebagai('greg'), 'threads/itm-dimas_greg_rizky'),
          threadBaru({ itemId: 'itm-dimas' }),
        ),
      ));
    it('membuat thread orang lain ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('dimas'), T), threadBaru())));
    it('mengecek thread yang belum ada diizinkan', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('dimas'), 'threads/belum-ada'))));
  });

  describe('dengan thread', () => {
    beforeEach(() =>
      h.seed(async (db) => {
        await db.doc(T).set({ ...threadBaru(), lastMessageAt: new Date() });
        await db.doc(`${T}/messages/m-cod`).set({ ...pesan('greg', { tipe: 'lokasiCod', isi: '', payload: cod }), sentAt: new Date() });
      }));

    it('peserta membaca thread dan pesan', async () => {
      await h.assertSucceeds(getDoc(doc(h.sebagai('greg'), T)));
      await h.assertSucceeds(getDocs(collection(h.sebagai('rizky'), `${T}/messages`)));
      await h.assertSucceeds(
        getDocs(query(collection(h.sebagai('greg'), 'threads'), where('participantIds', 'array-contains', 'greg'))),
      );
    });
    it('bukan peserta tidak bisa membaca', async () => {
      await h.assertFails(getDoc(doc(h.sebagai('dimas'), T)));
      await h.assertFails(getDocs(collection(h.sebagai('dimas'), `${T}/messages`)));
      await h.assertFails(
        getDocs(query(collection(h.sebagai('dimas'), 'threads'), where('participantIds', 'array-contains', 'greg'))),
      );
    });

    it('peserta mengirim pesan teks', () =>
      h.assertSucceeds(setDoc(doc(h.sebagai('greg'), `${T}/messages/m1`), pesan('greg'))));
    it('bukan peserta tidak bisa mengirim', () =>
      h.assertFails(setDoc(doc(h.sebagai('dimas'), `${T}/messages/m1`), pesan('dimas'))));
    it('senderId palsu ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), `${T}/messages/m1`), pesan('greg', { senderId: 'rizky' }))));
    it('teks kosong ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), `${T}/messages/m1`), pesan('greg', { isi: '' }))));
    it('sentAt dari jam klien ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), `${T}/messages/m1`), pesan('greg', { sentAt: new Date() }))));
    it('pesan sistem dengan kejadian dikenal diizinkan', () =>
      h.assertSucceeds(
        setDoc(
          doc(h.sebagai('greg'), `${T}/messages/m1`),
          pesan('greg', { senderId: null, tipe: 'sistem', isi: 'Pengajuan sewa dikirim', payload: { kejadian: 'dikirim' } }),
        ),
      ));
    it('pesan sistem dengan kejadian tidak dikenal ditolak', () =>
      h.assertFails(
        setDoc(
          doc(h.sebagai('greg'), `${T}/messages/m1`),
          pesan('greg', { senderId: null, tipe: 'sistem', isi: 'Kamu menang undian!', payload: { kejadian: 'hadiah' } }),
        ),
      ));
    it('usulan COD baru harus berstatus menunggu', () =>
      h.assertFails(
        setDoc(
          doc(h.sebagai('greg'), `${T}/messages/m1`),
          pesan('greg', { tipe: 'lokasiCod', isi: '', payload: { ...cod, status: 'disetujui' } }),
        ),
      ));

    it('mengirim + menaikkan unread lawan diizinkan', () =>
      h.assertSucceeds(
        updateDoc(doc(h.sebagai('greg'), T), {
          lastMessageAt: serverTimestamp(),
          terakhir: { isi: 'Halo', tipe: 'teks', senderId: 'greg' },
          'unread.rizky': increment(1),
        }),
      ));
    it('menandai dibaca diri sendiri diizinkan', () =>
      h.assertSucceeds(
        updateDoc(doc(h.sebagai('greg'), T), 'unread.greg', 0, new FieldPath('dibacaSampai', 'greg'), serverTimestamp()),
      ));
    it('dibacaSampai milik lawan tidak bisa diubah', () =>
      h.assertFails(updateDoc(doc(h.sebagai('greg'), T), new FieldPath('dibacaSampai', 'rizky'), serverTimestamp())));
    it('membisukan untuk diri sendiri diizinkan', () =>
      h.assertSucceeds(updateDoc(doc(h.sebagai('greg'), T), new FieldPath('muted', 'greg'), true)));
    it('membisukan untuk lawan ditolak', () =>
      h.assertFails(updateDoc(doc(h.sebagai('greg'), T), new FieldPath('muted', 'rizky'), true)));
    it('peserta tidak bisa diganti', () =>
      h.assertFails(updateDoc(doc(h.sebagai('greg'), T), { participantIds: ['dimas', 'greg'] })));

    const jawab = (uid, status = 'disetujui') =>
      updateDoc(doc(h.sebagai(uid), `${T}/messages/m-cod`), new FieldPath('payload', 'status'), status);
    it('penerima menjawab usulan COD diizinkan', () => h.assertSucceeds(jawab('rizky')));
    it('pengusul tidak bisa menjawab usulannya sendiri', () => h.assertFails(jawab('greg')));
    it('usulan yang sudah dijawab tidak bisa dijawab lagi', async () => {
      await h.assertSucceeds(jawab('rizky'));
      await h.assertFails(jawab('rizky', 'usulLain'));
    });
    it('jawaban selain disetujui/usulLain ditolak', () => h.assertFails(jawab('rizky', 'menunggu')));
    it('mengubah lokasi COD saat menjawab ditolak', () =>
      h.assertFails(
        updateDoc(doc(h.sebagai('rizky'), `${T}/messages/m-cod`), { payload: { ...cod, status: 'disetujui', lokasi: 'Lain' } }),
      ));
  });
});
