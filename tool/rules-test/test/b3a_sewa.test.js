// B3a: mengajukan sewa, membaca sewa, tolak kedaluwarsa, dan jejak kejadian
// (notifikasi + pesan sistem) yang ditulis kejadian_writer.dart.
const {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  collection,
  query,
  where,
  writeBatch,
  serverTimestamp,
  increment,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, jadwal, sewa } = require('./fixtures');

describe('B3a — ajukan dan baca sewa', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/rizky').set(profil('Rizky Pratama'));
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('users/aulia').set(profil('Aulia Putri', 'belum'));
      await db.doc('users/dimas').set(profil('Dimas'));
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('jadwal/itm-1').set(jadwal('rizky'));
      await db.doc('items/itm-greg').set({ ...barang('greg'), dihapusPada: null });
      await db.doc('jadwal/itm-greg').set(jadwal('greg'));
    });
  });

  const ajukan = (data, uid = 'greg', id = 'bkg-1') => setDoc(doc(h.sebagai(uid), `bookings/${id}`), data);

  describe('membuat', () => {
    it('pengajuan lengkap dari Dart diizinkan', () => h.assertSucceeds(ajukan(sewa())));
    it('totalHarga palsu ditolak', () => h.assertFails(ajukan(sewa({ ubah: { totalHarga: 5000 } }))));
    it('hargaPerHariSnapshot palsu ditolak', () =>
      h.assertFails(ajukan(sewa({ harga: 5000 }))));
    it('pemilikId palsu ditolak', () =>
      h.assertFails(ajukan(sewa({ ubah: { pemilikId: 'dimas', pihak: ['greg', 'dimas'] } }))));
    it('pihak tidak sesuai ditolak', () =>
      h.assertFails(ajukan(sewa({ ubah: { pihak: ['greg', 'dimas'] } }))));
    it('penyewaId orang lain ditolak', () =>
      h.assertFails(ajukan(sewa({ ubah: { penyewaId: 'dimas', pihak: ['dimas', 'rizky'] } }))));
    it('tanggal lampau ditolak', () => h.assertFails(ajukan(sewa({ mulai: -2 }))));
    it('lebih dari 14 hari ditolak', () => h.assertFails(ajukan(sewa({ lama: 15 }))));
    it('hari tidak konsisten dengan lama ditolak', () =>
      h.assertFails(ajukan(sewa({ ubah: { hari: h.daftarHari(1, 3) } }))));
    it('status awal disetujui ditolak', () =>
      h.assertFails(ajukan(sewa({ ubah: { status: 'disetujui' } }))));
    it('dibuatPada dari jam klien ditolak', () =>
      h.assertFails(ajukan(sewa({ ubah: { dibuatPada: new Date() } }))));
    it('field tak dikenal ditolak', () => h.assertFails(ajukan(sewa({ ubah: { diskon: 10 } }))));

    it('barang nonaktif ditolak', async () => {
      await h.seed((db) => db.doc('items/itm-1').update({ aktif: false }));
      await h.assertFails(ajukan(sewa()));
    });
    it('barang yang sudah dihapus ditolak', async () => {
      await h.seed((db) => db.doc('items/itm-1').update({ dihapusPada: new Date() }));
      await h.assertFails(ajukan(sewa()));
    });
    it('barang milik sendiri ditolak', () =>
      h.assertFails(
        ajukan(sewa({ ubah: { itemId: 'itm-greg', pemilikId: 'greg', pihak: ['greg', 'greg'] } })),
      ));
    it('akun belum terverifikasi ditolak', () =>
      h.assertFails(ajukan(sewa({ ubah: { penyewaId: 'aulia', pihak: ['aulia', 'rizky'] } }), 'aulia')));
    it('email belum kampus ditolak', () =>
      h.assertFails(
        setDoc(doc(h.sebagai('greg', { email: 'greg@gmail.com' }), 'bookings/bkg-1'), sewa()),
      ));

    it('tanggal mulai sudah terkunci sewa lain ditolak', async () => {
      await h.seed((db) => db.doc('jadwal/itm-1').update({ hari: { [h.daftarHari(1, 1)[0]]: 'bkg-lain' } }));
      await h.assertFails(ajukan(sewa()));
    });
    it('tanggal kembali ditutup pemilik ditolak', async () => {
      await h.seed((db) => db.doc('jadwal/itm-1').update({ blokir: { [h.daftarHari(2, 1)[0]]: true } }));
      await h.assertFails(ajukan(sewa()));
    });
    // Rules tidak bisa perulangan: hari di tengah baru dijaga saat approve (B3b).
    it('hari tengah terkunci masih bisa diajukan (dijaga saat disetujui)', async () => {
      await h.seed((db) => db.doc('jadwal/itm-1').update({ hari: { [h.daftarHari(2, 1)[0]]: 'bkg-lain' } }));
      await h.assertSucceeds(ajukan(sewa({ lama: 3 })));
    });
  });

  describe('membaca', () => {
    beforeEach(() => h.seed((db) => db.doc('bookings/bkg-1').set(sewa({ ubah: { dibuatPada: new Date() } }))));

    it('penyewa dan pemilik bisa membaca', async () => {
      await h.assertSucceeds(getDoc(doc(h.sebagai('greg'), 'bookings/bkg-1')));
      await h.assertSucceeds(getDoc(doc(h.sebagai('rizky'), 'bookings/bkg-1')));
    });
    it('orang lain tidak bisa membaca', () =>
      h.assertFails(getDoc(doc(h.sebagai('dimas'), 'bookings/bkg-1'))));
    it('sewa yang tidak ada boleh dicek (hasilnya kosong)', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('dimas'), 'bookings/tidak-ada'))));
    it('tamu tidak bisa mengecek sewa', () => h.assertFails(getDoc(doc(h.tamu(), 'bookings/tidak-ada'))));
    it('daftar dengan filter penyewaId/pemilikId saya diizinkan', async () => {
      const g = h.sebagai('greg');
      await h.assertSucceeds(getDocs(query(collection(g, 'bookings'), where('penyewaId', '==', 'greg'))));
      const r = h.sebagai('rizky');
      await h.assertSucceeds(getDocs(query(collection(r, 'bookings'), where('pemilikId', '==', 'rizky'))));
    });
    it('daftar tanpa filter pihak ditolak', async () => {
      await h.assertFails(getDocs(collection(h.sebagai('greg'), 'bookings')));
      await h.assertFails(
        getDocs(query(collection(h.sebagai('dimas'), 'bookings'), where('itemId', '==', 'itm-1'))),
      );
    });
  });

  describe('tolak kedaluwarsa', () => {
    const tutup = (uid, alasan = 'Kedaluwarsa') =>
      updateDoc(doc(h.sebagai(uid), 'bookings/bkg-1'), {
        status: 'ditolak',
        alasanTolak: alasan,
        ditolakPada: serverTimestamp(),
      });
    const seedMulai = (mulai) =>
      h.seed((db) => db.doc('bookings/bkg-1').set(sewa({ mulai, ubah: { dibuatPada: new Date() } })));

    it('penyewa menutup pengajuan yang mulainya kemarin diizinkan', async () => {
      await seedMulai(-1);
      await h.assertSucceeds(tutup('greg'));
    });
    it('pemilik juga boleh menutupnya', async () => {
      await seedMulai(-1);
      await h.assertSucceeds(tutup('rizky'));
    });
    it('pengajuan yang mulai hari ini belum kedaluwarsa', async () => {
      await seedMulai(0);
      await h.assertFails(tutup('greg'));
    });
    it('alasan selain Kedaluwarsa ditolak', async () => {
      await seedMulai(-1);
      await h.assertFails(tutup('greg', 'Saya batal'));
    });
    it('orang lain tidak bisa menutupnya', async () => {
      await seedMulai(-1);
      await h.assertFails(tutup('dimas'));
    });
  });

  describe('jejak kejadian dikirim', () => {
    const thread = 'threads/itm-1_greg_rizky';
    const threadBaru = () => ({
      participantIds: ['greg', 'rizky'],
      itemId: 'itm-1',
      bookingId: 'bkg-1',
      lastMessageAt: serverTimestamp(),
      terakhir: null,
      unread: { greg: 0, rizky: 0 },
      muted: { greg: false, rizky: false },
      dibacaSampai: {},
      mengetik: {},
    });
    beforeEach(() => h.seed((db) => db.doc('bookings/bkg-1').set(sewa({ ubah: { dibuatPada: new Date() } }))));

    it('thread baru lalu pesan sistem + notifikasi ke pemilik diizinkan', async () => {
      const db = h.sebagai('greg');
      await h.assertSucceeds(setDoc(doc(db, thread), threadBaru()));
      await h.assertSucceeds(
        writeBatch(db)
          .set(doc(db, `${thread}/messages/m1`), {
            senderId: null,
            pemicuId: 'greg',
            tipe: 'sistem',
            isi: 'Pengajuan sewa dikirim',
            payload: { kejadian: 'dikirim', bookingId: 'bkg-1' },
            sentAt: serverTimestamp(),
          })
          .update(doc(db, thread), {
            bookingId: 'bkg-1',
            lastMessageAt: serverTimestamp(),
            terakhir: { isi: 'Pengajuan sewa dikirim', tipe: 'sistem', senderId: null },
            'unread.rizky': increment(1),
          })
          .set(doc(db, 'users/rizky/notifikasi/n1'), {
            tipe: 'pengajuanBaru',
            judul: 'Pengajuan baru untuk Sony A6400',
            isi: 'Gregorian ingin menyewa 2 hari. Cek dan jawab, ya.',
            tanggal: serverTimestamp(),
            sudahDibaca: false,
            tautan: '/pengajuan',
            bookingId: 'bkg-1',
            laporanId: null,
            dihapusPada: null,
          })
          .commit(),
      );
    });
    it('notifikasi ke orang di luar sewa ditolak', () =>
      h.assertFails(
        setDoc(doc(h.sebagai('greg'), 'users/dimas/notifikasi/n1'), {
          tipe: 'pengajuanBaru',
          judul: 'Spam',
          isi: 'Bukan pihak sewa',
          tanggal: serverTimestamp(),
          sudahDibaca: false,
          bookingId: 'bkg-1',
        }),
      ));
    it('thread dengan id yang tidak cocok ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), 'threads/itm-1_rizky_greg'), threadBaru())));
    it('orang di luar sewa tidak bisa membuat thread pasangan lain', () =>
      h.assertFails(setDoc(doc(h.sebagai('dimas'), thread), threadBaru())));
  });
});
