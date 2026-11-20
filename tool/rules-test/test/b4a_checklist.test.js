// B4a: checklist serah terima + transisi status sewa dan barang.
const {
  doc,
  setDoc,
  updateDoc,
  writeBatch,
  serverTimestamp,
  increment,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang, jadwal, sewa } = require('./fixtures');

const LABEL = ['Body mulus', 'Lensa bersih', 'Baterai', 'Kartu memori', 'Tas'];
const kondisi = ({ dicek = true, foto = 2 } = {}) =>
  LABEL.map((label, i) => ({ label, dicek, foto: i < foto ? `simulasi://foto/${i}` : null }));

/** Checklist [tahap] untuk itm-1: rizky pemilik, greg peminjam. */
const checklist = (tahap, ubah = {}) => ({
  tahap,
  itemId: 'itm-1',
  pemilikBarangId: 'rizky',
  peminjamId: 'greg',
  daftarKondisi: kondisi({ dicek: false, foto: 0 }),
  catatan: null,
  disetujuiPemilik: false,
  disetujuiPenyewa: false,
  disetujuiPemilikPada: null,
  disetujuiPenyewaPada: null,
  ...ubah,
});

/** Sewa greg atas itm-1 dengan status [status]. */
async function seedSewa(status, { mulai = 0, lama = 2, ubah = {} } = {}) {
  await h.seed((db) =>
    db.doc('bookings/bkg-1').set(
      sewa({
        mulai,
        lama,
        ubah: { dibuatPada: new Date(), status, dendaPerHariSnapshot: 22500, ...ubah },
      }),
    ),
  );
}
const seedChecklist = (tahap, ubah) =>
  h.seed((db) => db.doc(`bookings/bkg-1/checklists/${tahap}_itm-1`).set(checklist(tahap, ubah)));
const cl = (uid, tahap = 'awal') => doc(h.sebagai(uid), `bookings/bkg-1/checklists/${tahap}_itm-1`);

describe('B4a — checklist serah terima', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/rizky').set(profil('Rizky Pratama'));
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('users/dimas').set(profil('Dimas'));
      await db.doc('items/itm-1').set({ ...barang('rizky'), dihapusPada: null });
      await db.doc('jadwal/itm-1').set(jadwal('rizky'));
    });
  });

  describe('membuat', () => {
    it('pihak sewa membuat checklist awal saat disetujui', async () => {
      await seedSewa('disetujui');
      await h.assertSucceeds(setDoc(cl('greg'), checklist('awal')));
    });
    it('orang lain tidak bisa membuat', async () => {
      await seedSewa('disetujui');
      await h.assertFails(setDoc(cl('dimas'), checklist('awal')));
    });
    it('checklist awal sebelum disetujui ditolak', async () => {
      await seedSewa('menunggu', { mulai: 1 });
      await h.assertFails(setDoc(cl('greg'), checklist('awal')));
    });
    it('checklist akhir sebelum berlangsung ditolak', async () => {
      await seedSewa('disetujui');
      await h.assertFails(setDoc(cl('greg', 'akhir'), checklist('akhir')));
    });
    it('peran tertukar ditolak', async () => {
      await seedSewa('disetujui');
      await h.assertFails(
        setDoc(cl('greg'), checklist('awal', { pemilikBarangId: 'greg', peminjamId: 'rizky' })),
      );
    });
    it('kurang dari 5 kondisi ditolak', async () => {
      await seedSewa('disetujui');
      await h.assertFails(setDoc(cl('greg'), checklist('awal', { daftarKondisi: kondisi().slice(0, 4) })));
    });
    it('langsung disetujui saat dibuat ditolak', async () => {
      await seedSewa('disetujui');
      await h.assertFails(setDoc(cl('greg'), checklist('awal', { disetujuiPemilik: true })));
    });
  });

  describe('mengubah isi', () => {
    const isi = (uid, ubah = {}) =>
      updateDoc(cl(uid), {
        daftarKondisi: kondisi(),
        catatan: null,
        disetujuiPemilik: false,
        disetujuiPenyewa: false,
        disetujuiPemilikPada: null,
        disetujuiPenyewaPada: null,
        ...ubah,
      });

    beforeEach(async () => {
      await seedSewa('disetujui');
      await seedChecklist('awal');
    });

    it('peminjam mengisi centang dan foto diizinkan', () => h.assertSucceeds(isi('greg')));
    it('orang lain tidak bisa mengisi', () => h.assertFails(isi('dimas')));
    it('label tidak bisa diubah', () => {
      const lain = kondisi();
      lain[0] = { ...lain[0], label: 'Label palsu' };
      return h.assertFails(isi('greg', { daftarKondisi: lain }));
    });
    it('mengubah isi tanpa mereset persetujuan ditolak', async () => {
      await seedChecklist('awal', { daftarKondisi: kondisi(), disetujuiPemilik: true, disetujuiPemilikPada: new Date() });
      await h.assertFails(
        updateDoc(cl('greg'), { daftarKondisi: kondisi({ foto: 3 }) }),
      );
    });
    it('mengubah isi sambil mereset persetujuan diizinkan', async () => {
      await seedChecklist('awal', { daftarKondisi: kondisi(), disetujuiPemilik: true, disetujuiPemilikPada: new Date() });
      await h.assertSucceeds(isi('greg', { daftarKondisi: kondisi({ foto: 3 }) }));
    });
    it('terkunci setelah kedua pihak setuju', async () => {
      await seedChecklist('awal', {
        daftarKondisi: kondisi(),
        disetujuiPemilik: true,
        disetujuiPenyewa: true,
        disetujuiPemilikPada: new Date(),
        disetujuiPenyewaPada: new Date(),
      });
      await h.assertFails(isi('greg'));
    });
  });

  describe('menyetujui', () => {
    const setuju = (uid, peran) =>
      updateDoc(
        cl(uid, 'awal'),
        peran === 'pemilik'
          ? { disetujuiPemilik: true, disetujuiPemilikPada: serverTimestamp() }
          : { disetujuiPenyewa: true, disetujuiPenyewaPada: serverTimestamp() },
      );

    it('peminjam menyetujui checklist lengkap diizinkan', async () => {
      await seedSewa('disetujui');
      await seedChecklist('awal', { daftarKondisi: kondisi() });
      await h.assertSucceeds(setuju('greg', 'peminjam'));
    });
    it('kurang dari 2 foto ditolak', async () => {
      await seedSewa('disetujui');
      await seedChecklist('awal', { daftarKondisi: kondisi({ foto: 1 }) });
      await h.assertFails(setuju('greg', 'peminjam'));
    });
    it('ada yang tidak dicentang tanpa catatan ditolak', async () => {
      await seedSewa('disetujui');
      await seedChecklist('awal', { daftarKondisi: kondisi({ dicek: false }) });
      await h.assertFails(setuju('greg', 'peminjam'));
    });
    it('tidak dicentang tapi ada catatan diizinkan', async () => {
      await seedSewa('disetujui');
      await seedChecklist('awal', { daftarKondisi: kondisi({ dicek: false }), catatan: 'Tas tidak ikut.' });
      await h.assertSucceeds(setuju('greg', 'peminjam'));
    });
    it('pemilik menyetujui awal sebelum lunas ditolak', async () => {
      await seedSewa('disetujui');
      await seedChecklist('awal', { daftarKondisi: kondisi() });
      await h.assertFails(setuju('rizky', 'pemilik'));
    });
    it('pemilik menyetujui awal setelah lunas diizinkan', async () => {
      await seedSewa('disetujui', { ubah: { statusBayar: 'lunas', metodeBayar: 'tunai', dibayarPada: new Date() } });
      await seedChecklist('awal', { daftarKondisi: kondisi() });
      await h.assertSucceeds(setuju('rizky', 'pemilik'));
    });
    it('peminjam tidak bisa menyetujui atas nama pemilik', async () => {
      await seedSewa('disetujui', { ubah: { statusBayar: 'lunas', metodeBayar: 'tunai', dibayarPada: new Date() } });
      await seedChecklist('awal', { daftarKondisi: kondisi() });
      await h.assertFails(setuju('greg', 'pemilik'));
    });
  });

  describe('denda di checklist akhir', () => {
    const setujuAkhir = () =>
      updateDoc(cl('rizky', 'akhir'), { disetujuiPemilik: true, disetujuiPemilikPada: serverTimestamp() });

    it('kembali 2 hari lalu dengan denda kurang ditolak', async () => {
      await seedSewa('berlangsung', { mulai: -3, lama: 2, ubah: { dendaTerlambat: 22500 } });
      await seedChecklist('akhir', { daftarKondisi: kondisi() });
      await h.assertFails(setujuAkhir());
    });
    it('denda lengkap (2 × Rp22.500) diizinkan', async () => {
      await seedSewa('berlangsung', { mulai: -3, lama: 2, ubah: { dendaTerlambat: 45000 } });
      await seedChecklist('akhir', { daftarKondisi: kondisi() });
      await h.assertSucceeds(setujuAkhir());
    });
    it('dikembalikan tepat waktu tanpa denda diizinkan', async () => {
      await seedSewa('berlangsung', { mulai: -1, lama: 2 });
      await seedChecklist('akhir', { daftarKondisi: kondisi() });
      await h.assertSucceeds(setujuAkhir());
    });
  });

  describe('transisi status sewa dan barang', () => {
    const beres = (ubah) => ({
      daftarKondisi: kondisi(),
      disetujuiPemilik: true,
      disetujuiPemilikPada: new Date(),
      disetujuiPenyewa: false,
      ...ubah,
    });
    /** Persetujuan terakhir peminjam + status sewa + status barang dalam satu batch. */
    function terakhir(tahap, { status, barangData, denganBarang = true, denganStatus = true }) {
      const db = h.sebagai('greg');
      const b = writeBatch(db).update(doc(db, `bookings/bkg-1/checklists/${tahap}_itm-1`), {
        disetujuiPenyewa: true,
        disetujuiPenyewaPada: serverTimestamp(),
      });
      if (denganStatus) {
        b.update(doc(db, 'bookings/bkg-1'), {
          status,
          [status === 'berlangsung' ? 'berlangsungPada' : 'selesaiPada']: serverTimestamp(),
        });
      }
      if (denganBarang) b.update(doc(db, 'items/itm-1'), barangData);
      return b.commit();
    }
    const lunas = { statusBayar: 'lunas', metodeBayar: 'tunai', dibayarPada: new Date() };
    const dipinjam = () => ({
      sedangDipinjam: 'bkg-1',
      dipinjamSampai: h.daftarHari(1, 1)[0],
      dipinjamJenis: 'sewa',
      transaksiTerakhir: 'bkg-1',
    });

    it('awal beres → berlangsung + barang dipinjam diizinkan', async () => {
      await seedSewa('disetujui', { ubah: lunas });
      await seedChecklist('awal', beres());
      await h.assertSucceeds(terakhir('awal', { status: 'berlangsung', barangData: dipinjam() }));
    });
    it('berlangsung tanpa dua persetujuan ditolak', async () => {
      await seedSewa('disetujui', { ubah: lunas });
      await seedChecklist('awal', beres({ disetujuiPemilik: false, disetujuiPemilikPada: null }));
      await h.assertFails(terakhir('awal', { status: 'berlangsung', barangData: dipinjam() }));
    });
    it('dipinjamSampai tidak sama dengan tanggal kembali ditolak', async () => {
      await seedSewa('disetujui', { ubah: lunas });
      await seedChecklist('awal', beres());
      await h.assertFails(
        terakhir('awal', { status: 'berlangsung', barangData: { ...dipinjam(), dipinjamSampai: '2099-01-01' } }),
      );
    });
    it('mengubah status barang tanpa perubahan status sewa ditolak', async () => {
      await seedSewa('disetujui', { ubah: lunas });
      await seedChecklist('awal', beres());
      await h.assertFails(terakhir('awal', { barangData: dipinjam(), denganStatus: false }));
    });
    it('akhir beres → selesai + jumlahDisewa + 1 diizinkan', async () => {
      await seedSewa('berlangsung', { mulai: -1, lama: 2 });
      await h.seed((db) => db.doc('items/itm-1').update({ ...dipinjam(), jumlahDisewa: 3 }));
      await seedChecklist('akhir', beres());
      await h.assertSucceeds(
        terakhir('akhir', {
          status: 'selesai',
          barangData: {
            sedangDipinjam: null,
            dipinjamSampai: null,
            dipinjamJenis: null,
            jumlahDisewa: increment(1),
            transaksiTerakhir: 'bkg-1',
          },
        }),
      );
    });
    it('selesai dengan jumlahDisewa + 2 ditolak', async () => {
      await seedSewa('berlangsung', { mulai: -1, lama: 2 });
      await h.seed((db) => db.doc('items/itm-1').update({ ...dipinjam(), jumlahDisewa: 3 }));
      await seedChecklist('akhir', beres());
      await h.assertFails(
        terakhir('akhir', {
          status: 'selesai',
          barangData: {
            sedangDipinjam: null,
            dipinjamSampai: null,
            dipinjamJenis: null,
            jumlahDisewa: increment(2),
            transaksiTerakhir: 'bkg-1',
          },
        }),
      );
    });
  });
});
