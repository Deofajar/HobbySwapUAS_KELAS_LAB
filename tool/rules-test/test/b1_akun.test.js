// B1: daftar, data privat, ubah profil, ajukan KTM, dan peninjauan admin.
const {
  doc,
  getDoc,
  getDocs,
  collection,
  setDoc,
  updateDoc,
  writeBatch,
  serverTimestamp,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil } = require('./fixtures');

const EMAIL = (uid) => `${uid}@students.usu.ac.id`;

function daftar(db, uid, { nim = '220401087', email = EMAIL(uid), ubahProfil = {} } = {}) {
  return writeBatch(db)
    .set(doc(db, `users/${uid}`), {
      nama: 'Gregorian',
      prodi: null,
      fakultas: null,
      bio: null,
      warnaAvatar: 'hijau',
      fotoProfil: null,
      statusVerifikasi: 'belum',
      alasanTolakKtm: null,
      totalBintang: 0,
      jumlahUlasan: 0,
      ulasanTerakhir: null,
      jumlahBatalMendadak: 0,
      dibuatPada: serverTimestamp(),
      dihapusPada: null,
      ...ubahProfil,
    })
    .set(doc(db, `users/${uid}/privat/akun`), { nim, email })
    .set(doc(db, `nim/${nim}`), { uid })
    .commit();
}

function ajukanKtm(db, uid, { status = 'menunggu', alasan = null } = {}) {
  return writeBatch(db)
    .set(doc(db, `verifikasi/${uid}`), {
      ktmPath: `simulasi://ktm/${uid}/ktm/camera`,
      selfiePath: `simulasi://ktm/${uid}/selfie/camera`,
      dikirimPada: serverTimestamp(),
    })
    .update(doc(db, `users/${uid}`), { statusVerifikasi: status, alasanTolakKtm: alasan })
    .commit();
}

async function seedAkun(uid, status = 'belum', ubah = {}) {
  await h.seed(async (db) => {
    await db.doc(`users/${uid}`).set({ ...profil('Gregorian', status), ...ubah });
    await db.doc(`users/${uid}/privat/akun`).set({ nim: '220401087', email: EMAIL(uid) });
    await db.doc('nim/220401087').set({ uid });
  });
}

describe('B1 — akun dan verifikasi', () => {
  before(h.lingkungan);
  beforeEach(h.kosongkan);

  describe('daftar', () => {
    it('data lengkap diizinkan', () => h.assertSucceeds(daftar(h.sebagai('greg'), 'greg')));
    it('NIM 8 digit ditolak', () =>
      h.assertFails(daftar(h.sebagai('greg'), 'greg', { nim: '22040108' })));
    it('NIM berisi huruf ditolak', () =>
      h.assertFails(daftar(h.sebagai('greg'), 'greg', { nim: '22040108a' })));
    it('NIM yang sudah dipakai akun lain ditolak', async () => {
      await h.seed((db) => db.doc('nim/220401087').set({ uid: 'aulia' }));
      await h.assertFails(daftar(h.sebagai('greg'), 'greg'));
    });
    it('status awal selain belum ditolak', () =>
      h.assertFails(daftar(h.sebagai('greg'), 'greg', { ubahProfil: { statusVerifikasi: 'terverifikasi' } })));
    it('rating awal palsu ditolak', () =>
      h.assertFails(daftar(h.sebagai('greg'), 'greg', { ubahProfil: { totalBintang: 50, jumlahUlasan: 10 } })));
    it('nama 2 huruf ditolak', () =>
      h.assertFails(daftar(h.sebagai('greg'), 'greg', { ubahProfil: { nama: 'Gr' } })));
    it('email privat berbeda dengan email login ditolak', () =>
      h.assertFails(daftar(h.sebagai('greg'), 'greg', { email: 'lain@students.usu.ac.id' })));
    it('profil tanpa dokumen privat dan nim ditolak', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), 'users/greg'), {
        nama: 'Gregorian',
        warnaAvatar: 'hijau',
        statusVerifikasi: 'belum',
        totalBintang: 0,
        jumlahUlasan: 0,
        jumlahBatalMendadak: 0,
        dibuatPada: serverTimestamp(),
      })));
  });

  describe('data privat dan nim', () => {
    beforeEach(() => seedAkun('greg'));

    it('pemilik bisa membaca privat/akun', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('greg'), 'users/greg/privat/akun'))));
    it('pengguna lain tidak bisa membaca privat/akun', () =>
      h.assertFails(getDoc(doc(h.sebagai('rizky'), 'users/greg/privat/akun'))));
    it('admin bisa membaca privat/akun', async () => {
      await h.seed((db) => db.doc('admins/admin1').set({}));
      await h.assertSucceeds(getDoc(doc(h.sebagai('admin1'), 'users/greg/privat/akun')));
    });
    it('privat/akun tidak bisa diubah', () =>
      h.assertFails(updateDoc(doc(h.sebagai('greg'), 'users/greg/privat/akun'), { nim: '220401088' })));
    it('nim/{nim} bisa dicek satu per satu', () =>
      h.assertSucceeds(getDoc(doc(h.sebagai('rizky'), 'nim/220401087'))));
    it('daftar seluruh NIM ditolak', () =>
      h.assertFails(getDocs(collection(h.sebagai('rizky'), 'nim'))));
  });

  describe('ubah profil', () => {
    beforeEach(() => seedAkun('greg'));
    const ubah = (data) => updateDoc(doc(h.sebagai('greg'), 'users/greg'), data);

    it('nama, bio, dan warna avatar diizinkan', () =>
      h.assertSucceeds(ubah({ nama: 'Gregorian S.', bio: 'Suka naik gunung.', warnaAvatar: 'biru' })));
    it('mengubah statusVerifikasi sendiri ditolak', () =>
      h.assertFails(ubah({ statusVerifikasi: 'terverifikasi' })));
    it('mengubah rating sendiri ditolak', () =>
      h.assertFails(ubah({ totalBintang: 50, jumlahUlasan: 10 })));
    it('nama terlalu pendek ditolak', () => h.assertFails(ubah({ nama: 'Gr' })));
    it('bio lebih dari 120 karakter ditolak', () => h.assertFails(ubah({ bio: 'x'.repeat(121) })));
    it('mengubah profil orang lain ditolak', async () => {
      await h.seed((db) => db.doc('users/rizky').set(profil('Rizky')));
      await h.assertFails(updateDoc(doc(h.sebagai('greg'), 'users/rizky'), { nama: 'Bukan Rizky' }));
    });
  });

  describe('ajukan KTM', () => {
    it('dari belum dengan email terverifikasi diizinkan', async () => {
      await seedAkun('greg');
      await h.assertSucceeds(ajukanKtm(h.sebagai('greg'), 'greg'));
    });
    it('email belum diverifikasi ditolak', async () => {
      await seedAkun('greg');
      await h.assertFails(ajukanKtm(h.sebagai('greg', { verified: false }), 'greg'));
    });
    it('dari ditolak diizinkan dan alasan dikosongkan', async () => {
      await seedAkun('greg', 'ditolak', { alasanTolakKtm: 'Foto buram.' });
      await h.assertSucceeds(ajukanKtm(h.sebagai('greg'), 'greg'));
    });
    it('dari menunggu ditolak', async () => {
      await seedAkun('greg', 'menunggu');
      await h.assertFails(ajukanKtm(h.sebagai('greg'), 'greg'));
    });
    it('langsung menjadi terverifikasi ditolak', async () => {
      await seedAkun('greg');
      await h.assertFails(ajukanKtm(h.sebagai('greg'), 'greg', { status: 'terverifikasi' }));
    });
    it('status menunggu tanpa dokumen verifikasi ditolak', async () => {
      await seedAkun('greg');
      await h.assertFails(updateDoc(doc(h.sebagai('greg'), 'users/greg'), { statusVerifikasi: 'menunggu' }));
    });
    it('dokumen verifikasi orang lain ditolak', async () => {
      await seedAkun('aulia');
      await h.assertFails(setDoc(doc(h.sebagai('greg'), 'verifikasi/aulia'), {
        ktmPath: 'x',
        selfiePath: 'y',
        dikirimPada: serverTimestamp(),
      }));
    });
  });

  describe('peninjauan admin', () => {
    beforeEach(async () => {
      await seedAkun('greg', 'menunggu');
      await h.seed((db) => db.doc('admins/admin1').set({}));
    });
    const tinjau = (uid, data) => updateDoc(doc(h.sebagai(uid), 'users/greg'), data);

    it('admin menyetujui', () =>
      h.assertSucceeds(tinjau('admin1', { statusVerifikasi: 'terverifikasi', alasanTolakKtm: null })));
    it('admin menolak dengan alasan', () =>
      h.assertSucceeds(tinjau('admin1', { statusVerifikasi: 'ditolak', alasanTolakKtm: 'Foto KTM buram.' })));
    it('admin menolak tanpa alasan ditolak', () =>
      h.assertFails(tinjau('admin1', { statusVerifikasi: 'ditolak', alasanTolakKtm: null })));
    it('status tak dikenal ditolak', () =>
      h.assertFails(tinjau('admin1', { statusVerifikasi: 'vip' })));
    it('admin mengubah nama ditolak', () =>
      h.assertFails(tinjau('admin1', { nama: 'Diganti Admin' })));
    it('bukan admin menyetujui akun orang lain ditolak', () =>
      h.assertFails(tinjau('rizky', { statusVerifikasi: 'terverifikasi' })));
    it('daftar admin tidak bisa dibuat dari aplikasi', () =>
      h.assertFails(setDoc(doc(h.sebagai('greg'), 'admins/greg'), {})));
  });

  describe('notifikasi hasil verifikasi untuk diri sendiri', () => {
    beforeEach(() => seedAkun('greg', 'terverifikasi'));
    const notif = (tipe) =>
      setDoc(doc(h.sebagai('greg'), `users/greg/notifikasi/ntf-verifikasi-greg-${tipe}`), {
        tipe,
        judul: 'Akunmu sudah terverifikasi',
        isi: 'Sekarang kamu bisa sewa dan menyewakan barang di HobbySwap.',
        tanggal: serverTimestamp(),
        sudahDibaca: false,
        tautan: '/beranda',
        bookingId: null,
        laporanId: null,
        dihapusPada: null,
      });

    it('tipe verifikasi diizinkan', () => h.assertSucceeds(notif('verifikasiDisetujui')));
    it('tipe bukan pribadi ke diri sendiri ditolak', () => h.assertFails(notif('pengajuanBaru')));
  });
});
