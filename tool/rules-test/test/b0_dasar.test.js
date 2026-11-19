// B0: helper tanggal (tglStr/hariIni), pembuatan users, dan path tak dikenal.
const {
  doc,
  setDoc,
  getDoc,
  writeBatch,
  serverTimestamp,
  Timestamp,
} = require('firebase/firestore');
const h = require('./helpers');
const { seedSewaDasar, barang, jadwal } = require('./fixtures');

describe('B0 — dasar rules', () => {
  before(h.lingkungan);
  beforeEach(h.kosongkan);

  describe('tanggal WIB lewat pembuatan sewa', () => {
    beforeEach(() => h.seed(seedSewaDasar));

    function sewa({ mulai = 1, lama = 2, ubah = {} } = {}) {
      const hari = h.daftarHari(mulai, lama);
      return {
        itemId: 'itm-1',
        penyewaId: 'greg',
        pemilikId: 'rizky',
        pihak: ['greg', 'rizky'],
        jenis: 'sewa',
        mulai: hari[0],
        kembali: hari[hari.length - 1],
        mulaiTs: h.tengahMalamWib(h.hariWib(mulai)),
        kembaliTs: h.tengahMalamWib(h.hariWib(mulai + lama - 1)),
        lama,
        hari,
        hargaPerHariSnapshot: 45000,
        totalHarga: 45000 * lama,
        status: 'menunggu',
        dibuatPada: serverTimestamp(),
        statusBayar: 'belum',
        dendaPerHariSnapshot: 0,
        dendaTerlambat: 0,
        perluTanggapanPengaju: false,
        dendaTawaranPerHariSnapshot: 0,
        dendaTawaran: 0,
        ...ubah,
      };
    }
    const buat = (data) => setDoc(doc(h.sebagai('greg'), 'bookings/bkg-1'), data);

    it('mulai hari ini (WIB) diizinkan', () =>
      h.assertSucceeds(buat(sewa({ mulai: 0, lama: 1 }))));
    it('rentang 14 hari diizinkan', () => h.assertSucceeds(buat(sewa({ lama: 14 }))));

    it('mulai kemarin ditolak', () => h.assertFails(buat(sewa({ mulai: -1 }))));
    it('lebih dari 14 hari ditolak', () => h.assertFails(buat(sewa({ lama: 15 }))));
    it('teks mulai tidak sama dengan mulaiTs ditolak', () =>
      h.assertFails(buat(sewa({ ubah: { mulai: h.tglStr(h.hariWib(2)) } }))));
    it('mulaiTs bukan tengah malam WIB ditolak', () => {
      const geser = h.tengahMalamWib(h.hariWib(1)).toMillis() + 3600 * 1000;
      return h.assertFails(buat(sewa({ ubah: { mulaiTs: Timestamp.fromMillis(geser) } })));
    });
    it('mulaiTs tengah malam UTC (bukan WIB) ditolak', () => {
      const { y, m, d } = h.hariWib(1);
      const utc = Timestamp.fromMillis(Date.UTC(y, m - 1, d));
      return h.assertFails(buat(sewa({ ubah: { mulaiTs: utc } })));
    });
    it('kembaliTs tidak cocok dengan lama ditolak', () =>
      h.assertFails(buat(sewa({ ubah: { kembaliTs: h.tengahMalamWib(h.hariWib(5)) } }))));
    it('daftar hari tidak konsisten ditolak', () =>
      h.assertFails(buat(sewa({ ubah: { hari: [h.tglStr(h.hariWib(1))] } }))));
    it('totalHarga palsu ditolak', () =>
      h.assertFails(buat(sewa({ ubah: { totalHarga: 1000 } }))));

    // B0 mengubah `allow create` supaya dasarBaru dievaluasi sekali: sebelumnya
    // barter yang valid ditolak karena melewati batas 1000 ekspresi rules.
    describe('cabang jenis (batas ekspresi)', () => {
      beforeEach(() =>
        h.seed(async (db) => {
          await db.doc('items/itm-1').update({ bisaBarter: true });
          await db.doc('items/itm-2').set(barang('greg', { judul: 'Raket Yonex' }));
          await db.doc('jadwal/itm-2').set(jadwal('greg'));
          await db.doc('items/itm-3').set(barang('rizky', { judul: 'Tenda Dome' }));
          await db.doc('jadwal/itm-3').set(jadwal('rizky'));
        }));
      const barter = (ubah = {}) =>
        sewa({
          ubah: { jenis: 'barter', totalHarga: 0, hargaPerHariSnapshot: 0, itemTawaranId: 'itm-2', ...ubah },
        });

      it('barter valid diizinkan', () => h.assertSucceeds(buat(barter())));
      it('barter dengan barang tawaran milik orang lain ditolak', () =>
        h.assertFails(buat(barter({ itemTawaranId: 'itm-3' }))));
      it('jenis tak dikenal ditolak', () =>
        h.assertFails(buat(sewa({ ubah: { jenis: 'hibah' } }))));
    });
  });

  describe('pembuatan users', () => {
    function daftar(db, uid, { nim = '220401087', email = `${uid}@students.usu.ac.id` } = {}) {
      return writeBatch(db)
        .set(doc(db, `users/${uid}`), {
          nama: 'Gregorian',
          warnaAvatar: 'hijau',
          statusVerifikasi: 'belum',
          totalBintang: 0,
          jumlahUlasan: 0,
          jumlahBatalMendadak: 0,
          dibuatPada: serverTimestamp(),
        })
        .set(doc(db, `users/${uid}/privat/akun`), { nim, email })
        .set(doc(db, `nim/${nim}`), { uid })
        .commit();
    }

    it('email kampus diizinkan', () => h.assertSucceeds(daftar(h.sebagai('greg'), 'greg')));
    it('email kampus huruf besar diizinkan (disimpan huruf kecil)', () =>
      h.assertSucceeds(daftar(
        h.sebagai('greg', { email: 'Greg@Students.USU.ac.id' }),
        'greg',
        { email: 'greg@students.usu.ac.id' },
      )));
    it('email non-kampus ditolak', () =>
      h.assertFails(daftar(
        h.sebagai('greg', { email: 'greg@gmail.com' }),
        'greg',
        { email: 'greg@gmail.com' },
      )));
    it('token tanpa email ditolak', () =>
      h.assertFails(daftar(h.sebagai('greg', { email: null }), 'greg')));
    it('membuat profil orang lain ditolak', () =>
      h.assertFails(daftar(h.sebagai('greg'), 'aulia')));
    it('tanpa login ditolak', () => h.assertFails(daftar(h.tamu(), 'greg')));
  });

  describe('path tak dikenal', () => {
    it('baca ditolak', () => h.assertFails(getDoc(doc(h.sebagai('greg'), 'rahasia/x'))));
    it('tulis ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), 'rahasia/x'), { a: 1 })));
    it('tulis config ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), 'config/app'), { aiAktif: true })));
  });
});
