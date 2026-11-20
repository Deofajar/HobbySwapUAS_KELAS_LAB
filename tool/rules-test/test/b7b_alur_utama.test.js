// B7b: alur utama berurutan dengan data yang sama dari awal sampai akhir:
// ajukan → setujui (kunci jadwal) → bayar → checklist awal → berlangsung →
// checklist akhir → selesai → ulasan dua arah. Setiap langkah ditulis
// seperti repository Firebase menulisnya.
const {
  doc,
  setDoc,
  updateDoc,
  writeBatch,
  serverTimestamp,
  increment,
  FieldPath,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, jadwal, sewa } = require('./fixtures');

const LABEL = ['Body mulus', 'Lensa bersih', 'Baterai', 'Kartu memori', 'Tas'];
const kondisi = () => LABEL.map((label, i) => ({ label, dicek: true, foto: i < 2 ? `foto://f${i}` : null }));
const checklistBaru = (tahap) => ({
  tahap,
  itemId: 'itm-1',
  pemilikBarangId: 'rizky',
  peminjamId: 'greg',
  daftarKondisi: LABEL.map((label) => ({ label, dicek: false, foto: null })),
  catatan: null,
  disetujuiPemilik: false,
  disetujuiPenyewa: false,
  disetujuiPemilikPada: null,
  disetujuiPenyewaPada: null,
});
const HARI = h.daftarHari(0, 2);

describe('B7b — alur utama berurutan', () => {
  before(h.lingkungan);
  before(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/rizky').set(profil('Rizky Pratama'));
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('users/dimas').set(profil('Dimas'));
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('jadwal/itm-1').set(jadwal('rizky'));
    });
  });

  const greg = () => h.sebagai('greg');
  const rizky = () => h.sebagai('rizky');
  const cl = (db, tahap) => doc(db, `bookings/bkg-1/checklists/${tahap}_itm-1`);

  it('1. penyewa mengajukan sewa hari ini selama 2 hari', () =>
    h.assertSucceeds(setDoc(doc(greg(), 'bookings/bkg-1'), sewa({ mulai: 0, lama: 2 }))));

  it('2. orang luar tidak bisa menyetujui; pemilik menyetujui + kunci jadwal', async () => {
    const setujui = (db) => {
      const kunci = [];
      for (const t of HARI) kunci.push(new FieldPath('hari', t), 'bkg-1');
      return writeBatch(db)
        .update(doc(db, 'jadwal/itm-1'), ...kunci, 'oleh', 'bkg-1', 'diperbarui', serverTimestamp())
        .update(doc(db, 'bookings/bkg-1'), {
          status: 'disetujui',
          disetujuiPada: serverTimestamp(),
          dendaPerHariSnapshot: 22500,
          dendaTawaranPerHariSnapshot: 0,
        })
        .commit();
    };
    await h.assertFails(setujui(h.sebagai('dimas')));
    await h.assertSucceeds(setujui(rizky()));
  });

  it('3. pengajuan lain di tanggal yang sama tidak bisa disetujui lagi', async () => {
    await h.assertFails(
      setDoc(doc(h.sebagai('dimas'), 'bookings/bkg-2'), {
        ...sewa({ mulai: 0, lama: 1 }),
        penyewaId: 'dimas',
        pihak: ['dimas', 'rizky'],
      }),
    );
  });

  it('4. pemilik mencatat pembayaran tunai', () =>
    h.assertSucceeds(
      updateDoc(doc(rizky(), 'bookings/bkg-1'), {
        statusBayar: 'lunas',
        metodeBayar: 'tunai',
        dibayarPada: serverTimestamp(),
      }),
    ));

  it('5. checklist awal: dibuat, diisi, disetujui kedua pihak → berlangsung', async () => {
    await h.assertSucceeds(setDoc(cl(greg(), 'awal'), checklistBaru('awal')));
    await h.assertFails(
      updateDoc(cl(greg(), 'awal'), { disetujuiPenyewa: true, disetujuiPenyewaPada: serverTimestamp() }),
    );
    await h.assertSucceeds(
      updateDoc(cl(greg(), 'awal'), {
        daftarKondisi: kondisi(),
        catatan: null,
        disetujuiPemilik: false,
        disetujuiPenyewa: false,
        disetujuiPemilikPada: null,
        disetujuiPenyewaPada: null,
      }),
    );
    await h.assertSucceeds(
      updateDoc(cl(rizky(), 'awal'), { disetujuiPemilik: true, disetujuiPemilikPada: serverTimestamp() }),
    );
    const db = greg();
    await h.assertSucceeds(
      writeBatch(db)
        .update(cl(db, 'awal'), { disetujuiPenyewa: true, disetujuiPenyewaPada: serverTimestamp() })
        .update(doc(db, 'bookings/bkg-1'), { status: 'berlangsung', berlangsungPada: serverTimestamp() })
        .update(doc(db, 'items/itm-1'), {
          sedangDipinjam: 'bkg-1',
          dipinjamSampai: HARI[1],
          dipinjamJenis: 'sewa',
          transaksiTerakhir: 'bkg-1',
        })
        .commit(),
    );
  });

  it('6. sewa berlangsung tidak bisa dibatalkan', () =>
    h.assertFails(
      updateDoc(doc(greg(), 'bookings/bkg-1'), {
        status: 'dibatalkan',
        dibatalkanOleh: 'greg',
        dibatalkanPada: serverTimestamp(),
        alasanBatal: 'Tidak jadi pakai',
      }),
    ));

  it('7. ulasan sebelum selesai ditolak', () =>
    h.assertFails(
      setDoc(doc(greg(), 'reviews/bkg-1_greg'), {
        bookingId: 'bkg-1',
        dariUserId: 'greg',
        keUserId: 'rizky',
        itemId: 'itm-1',
        peran: 'penyewaMenilaiPemilik',
        bintang: 5,
        teks: '',
        tag: [],
        tanggal: serverTimestamp(),
      }),
    ));

  it('8. checklist akhir disetujui kedua pihak → selesai, barang kembali', async () => {
    await h.assertSucceeds(setDoc(cl(rizky(), 'akhir'), checklistBaru('akhir')));
    await h.assertSucceeds(
      updateDoc(cl(rizky(), 'akhir'), {
        daftarKondisi: kondisi(),
        catatan: null,
        disetujuiPemilik: false,
        disetujuiPenyewa: false,
        disetujuiPemilikPada: null,
        disetujuiPenyewaPada: null,
      }),
    );
    await h.assertSucceeds(
      updateDoc(cl(greg(), 'akhir'), { disetujuiPenyewa: true, disetujuiPenyewaPada: serverTimestamp() }),
    );
    const db = rizky();
    await h.assertSucceeds(
      writeBatch(db)
        .update(cl(db, 'akhir'), { disetujuiPemilik: true, disetujuiPemilikPada: serverTimestamp() })
        .update(doc(db, 'bookings/bkg-1'), { status: 'selesai', selesaiPada: serverTimestamp() })
        .update(doc(db, 'items/itm-1'), {
          sedangDipinjam: null,
          dipinjamSampai: null,
          dipinjamJenis: null,
          jumlahDisewa: increment(1),
          transaksiTerakhir: 'bkg-1',
        })
        .commit(),
    );
  });

  it('9. ulasan dua arah + rating naik; ulasan kedua kali ditolak', async () => {
    const kirim = (dari, ke, peran, tag) => {
      const db = h.sebagai(dari);
      const rid = `bkg-1_${dari}`;
      return writeBatch(db)
        .set(doc(db, `reviews/${rid}`), {
          bookingId: 'bkg-1',
          dariUserId: dari,
          keUserId: ke,
          itemId: 'itm-1',
          peran,
          bintang: 5,
          teks: 'Lancar dari awal sampai akhir.',
          tag,
          tanggal: serverTimestamp(),
        })
        .update(doc(db, `users/${ke}`), {
          totalBintang: increment(5),
          jumlahUlasan: increment(1),
          ulasanTerakhir: rid,
        })
        .commit();
    };
    await h.assertSucceeds(kirim('greg', 'rizky', 'penyewaMenilaiPemilik', ['Sesuai foto']));
    await h.assertSucceeds(kirim('rizky', 'greg', 'pemilikMenilaiPenyewa', ['Tepat waktu']));
    await h.assertFails(kirim('greg', 'rizky', 'penyewaMenilaiPemilik', ['Sesuai foto']));
  });
});
