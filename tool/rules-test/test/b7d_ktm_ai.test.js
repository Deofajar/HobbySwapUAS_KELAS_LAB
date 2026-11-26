// B7d: keputusan AI atas KTM ditulis oleh aplikasi pengguna (SIMULASI UAS,
// fungsi keputusanAiKtm di firestore.rules).
const { doc, updateDoc } = require('firebase/firestore');
const h = require('./helpers');
const { profil } = require('./fixtures');

async function seedAkun(uid, status, { denganKtm = true } = {}) {
  await h.seed(async (db) => {
    await db.doc(`users/${uid}`).set(profil('Gregorian', status));
    if (denganKtm) {
      await db.doc(`verifikasi/${uid}`).set({
        ktmPath: `fotoPrivat://${uid}/k1`,
        selfiePath: `fotoPrivat://${uid}/s1`,
        dikirimPada: new Date(),
      });
    }
  });
}
const putuskan = (uid, target, data) => updateDoc(doc(h.sebagai(uid), `users/${target}`), data);

describe('B7d — keputusan AI atas KTM (simulasi)', () => {
  before(h.lingkungan);
  beforeEach(h.kosongkan);

  it('menunggu → terverifikasi oleh pemilik akun diizinkan', async () => {
    await seedAkun('greg', 'menunggu');
    await h.assertSucceeds(putuskan('greg', 'greg', { statusVerifikasi: 'terverifikasi', alasanTolakKtm: null }));
  });
  it('menunggu → ditolak dengan alasan diizinkan', async () => {
    await seedAkun('greg', 'menunggu');
    await h.assertSucceeds(
      putuskan('greg', 'greg', { statusVerifikasi: 'ditolak', alasanTolakKtm: 'NIM di KTM tidak sesuai akun.' }),
    );
  });
  it('ditolak tanpa alasan ditolak', async () => {
    await seedAkun('greg', 'menunggu');
    await h.assertFails(putuskan('greg', 'greg', { statusVerifikasi: 'ditolak', alasanTolakKtm: null }));
  });
  it('terverifikasi dengan alasan ditolak', async () => {
    await seedAkun('greg', 'menunggu');
    await h.assertFails(putuskan('greg', 'greg', { statusVerifikasi: 'terverifikasi', alasanTolakKtm: 'x' }));
  });
  it('dari belum (belum kirim KTM) langsung terverifikasi ditolak', async () => {
    await seedAkun('greg', 'belum');
    await h.assertFails(putuskan('greg', 'greg', { statusVerifikasi: 'terverifikasi' }));
  });
  it('menunggu tanpa dokumen verifikasi ditolak', async () => {
    await seedAkun('greg', 'menunggu', { denganKtm: false });
    await h.assertFails(putuskan('greg', 'greg', { statusVerifikasi: 'terverifikasi', alasanTolakKtm: null }));
  });
  it('dari ditolak langsung terverifikasi ditolak (harus kirim ulang)', async () => {
    await seedAkun('greg', 'ditolak');
    await h.assertFails(putuskan('greg', 'greg', { statusVerifikasi: 'terverifikasi', alasanTolakKtm: null }));
  });
  it('memverifikasi akun orang lain ditolak', async () => {
    await seedAkun('greg', 'menunggu');
    await seedAkun('rizky', 'terverifikasi', { denganKtm: false });
    await h.assertFails(putuskan('rizky', 'greg', { statusVerifikasi: 'terverifikasi', alasanTolakKtm: null }));
  });
  it('ikut mengubah field lain ditolak', async () => {
    await seedAkun('greg', 'menunggu');
    await h.assertFails(
      putuskan('greg', 'greg', { statusVerifikasi: 'terverifikasi', alasanTolakKtm: null, totalBintang: 50 }),
    );
  });
});
