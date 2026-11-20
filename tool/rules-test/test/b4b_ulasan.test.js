// B4b: ulasan + kenaikan rating penerima dalam satu batch.
const { doc, setDoc, updateDoc, writeBatch, serverTimestamp, increment } = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, sewa } = require('./fixtures');

const ulasan = (ubah = {}) => ({
  bookingId: 'bkg-1',
  dariUserId: 'greg',
  keUserId: 'rizky',
  itemId: 'itm-1',
  peran: 'penyewaMenilaiPemilik',
  bintang: 5,
  teks: 'Kameranya mulus, pemiliknya ramah.',
  tag: ['Sesuai foto', 'Pemilik ramah'],
  tanggal: serverTimestamp(),
  ...ubah,
});

/** Batch seperti FirebaseReviewRepository.submit. */
function kirim(uid, { data = ulasan(), rid = `bkg-1_${uid}`, ke = data.keUserId, rating } = {}) {
  const db = h.sebagai(uid);
  const b = writeBatch(db).set(doc(db, `reviews/${rid}`), data);
  if (rating !== null) {
    b.update(doc(db, `users/${ke}`), rating ?? {
      totalBintang: increment(data.bintang),
      jumlahUlasan: increment(1),
      ulasanTerakhir: rid,
    });
  }
  return b.commit();
}

describe('B4b — ulasan dan rating', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/rizky').set({ ...profil('Rizky Pratama'), totalBintang: 9, jumlahUlasan: 2 });
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('users/dimas').set(profil('Dimas'));
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('bookings/bkg-1').set(sewa({ mulai: -3, ubah: { dibuatPada: new Date(), status: 'selesai' } }));
    });
  });

  it('penyewa menilai pemilik + rating naik diizinkan', () => h.assertSucceeds(kirim('greg')));
  it('pemilik menilai penyewa diizinkan', () =>
    h.assertSucceeds(
      kirim('rizky', {
        data: ulasan({
          dariUserId: 'rizky',
          keUserId: 'greg',
          peran: 'pemilikMenilaiPenyewa',
          tag: ['Tepat waktu', 'Barang dijaga baik'],
        }),
      }),
    ));
  it('ulasan sebelum sewa selesai ditolak', async () => {
    await h.seed((db) => db.doc('bookings/bkg-1').update({ status: 'berlangsung' }));
    await h.assertFails(kirim('greg'));
  });
  it('ulasan ganda ditolak', async () => {
    await h.assertSucceeds(kirim('greg'));
    await h.assertFails(kirim('greg'));
  });
  it('ulasan tanpa kenaikan rating ditolak', () => h.assertFails(kirim('greg', { rating: null })));
  it('jumlahUlasan + 2 ditolak', () =>
    h.assertFails(
      kirim('greg', {
        rating: { totalBintang: increment(5), jumlahUlasan: increment(2), ulasanTerakhir: 'bkg-1_greg' },
      }),
    ));
  it('totalBintang berbeda dari bintang ulasan ditolak', () =>
    h.assertFails(
      kirim('greg', {
        data: ulasan({ bintang: 3 }),
        rating: { totalBintang: increment(5), jumlahUlasan: increment(1), ulasanTerakhir: 'bkg-1_greg' },
      }),
    ));
  it('menaikkan rating tanpa membuat ulasan ditolak', () =>
    h.assertFails(
      updateDoc(doc(h.sebagai('greg'), 'users/rizky'), {
        totalBintang: increment(5),
        jumlahUlasan: increment(1),
        ulasanTerakhir: 'bkg-1_greg',
      }),
    ));
  it('bintang 2 tanpa cerita minimal 10 karakter ditolak', () =>
    h.assertFails(kirim('greg', { data: ulasan({ bintang: 2, teks: 'Kurang.' }) })));
  it('bintang 2 dengan cerita diizinkan', () =>
    h.assertSucceeds(kirim('greg', { data: ulasan({ bintang: 2, teks: 'Lensa berjamur sedikit.' }) })));
  it('bintang 6 ditolak', () => h.assertFails(kirim('greg', { data: ulasan({ bintang: 6 }) })));
  it('tag tidak dikenal ditolak', () =>
    h.assertFails(kirim('greg', { data: ulasan({ tag: ['Sesuai foto', 'Murah banget'] }) })));
  it('tag barter diizinkan', () =>
    h.assertSucceeds(kirim('greg', { data: ulasan({ tag: ['Barangnya terawat', 'Tukar yang adil'] }) })));
  it('peran palsu ditolak', () =>
    h.assertFails(kirim('greg', { data: ulasan({ peran: 'pemilikMenilaiPenyewa' }) })));
  it('penerima palsu ditolak', () =>
    h.assertFails(kirim('greg', { data: ulasan({ keUserId: 'dimas' }), ke: 'dimas' })));
  it('menilai diri sendiri ditolak', () =>
    h.assertFails(kirim('greg', { data: ulasan({ keUserId: 'greg' }), ke: 'greg' })));
  it('id ulasan bukan bookingId_saya ditolak', () =>
    h.assertFails(kirim('greg', { rid: 'bkg-1_rizky' })));
  it('orang di luar sewa tidak bisa mengulas', () =>
    h.assertFails(kirim('dimas', { data: ulasan({ dariUserId: 'dimas' }) })));
  it('ulasan tidak bisa diubah', async () => {
    await h.assertSucceeds(kirim('greg'));
    await h.assertFails(updateDoc(doc(h.sebagai('greg'), 'reviews/bkg-1_greg'), { bintang: 1 }));
  });
  it('tanggal dari jam klien ditolak', () =>
    h.assertFails(kirim('greg', { data: ulasan({ tanggal: new Date() }) })));
});
