// B2b: favorit (BAGIAN 1, users/{uid}/favorit).
const {
  doc,
  getDoc,
  getDocs,
  collection,
  setDoc,
  updateDoc,
  deleteDoc,
  serverTimestamp,
} = require('firebase/firestore');
const h = require('./helpers');
const { profil, barang } = require('./fixtures');

describe('B2b — favorit', () => {
  before(h.lingkungan);
  beforeEach(async () => {
    await h.kosongkan();
    await h.seed(async (db) => {
      await db.doc('users/greg').set(profil('Gregorian'));
      await db.doc('users/rizky').set(profil('Rizky Pratama'));
      await db.doc('items/itm-1').set(barang('rizky'));
      await db.doc('users/greg/favorit/itm-lama').set({ ditandaiPada: new Date() });
    });
  });

  const fav = (db, uid, id = 'itm-1') => doc(db, `users/${uid}/favorit/${id}`);

  it('menandai favorit sendiri dengan waktu server diizinkan', () =>
    h.assertSucceeds(setDoc(fav(h.sebagai('greg'), 'greg'), { ditandaiPada: serverTimestamp() })));
  it('ditandaiPada dari jam klien ditolak', () =>
    h.assertFails(setDoc(fav(h.sebagai('greg'), 'greg'), { ditandaiPada: new Date() })));
  it('field tambahan ditolak', () =>
    h.assertFails(
      setDoc(fav(h.sebagai('greg'), 'greg'), { ditandaiPada: serverTimestamp(), catatan: 'x' }),
    ));
  it('menulis favorit orang lain ditolak', () =>
    h.assertFails(setDoc(fav(h.sebagai('rizky'), 'greg'), { ditandaiPada: serverTimestamp() })));
  it('membaca favorit sendiri diizinkan', async () => {
    await h.assertSucceeds(getDocs(collection(h.sebagai('greg'), 'users/greg/favorit')));
    await h.assertSucceeds(getDoc(fav(h.sebagai('greg'), 'greg', 'itm-lama')));
  });
  it('membaca favorit orang lain ditolak', async () => {
    await h.assertFails(getDocs(collection(h.sebagai('rizky'), 'users/greg/favorit')));
    await h.assertFails(getDoc(fav(h.sebagai('rizky'), 'greg', 'itm-lama')));
  });
  it('tamu ditolak', () => h.assertFails(getDocs(collection(h.tamu(), 'users/greg/favorit'))));
  it('melepas favorit sendiri diizinkan', () =>
    h.assertSucceeds(deleteDoc(fav(h.sebagai('greg'), 'greg', 'itm-lama'))));
  it('melepas favorit orang lain ditolak', () =>
    h.assertFails(deleteDoc(fav(h.sebagai('rizky'), 'greg', 'itm-lama'))));
  it('mengubah ditandaiPada ditolak', () =>
    h.assertFails(updateDoc(fav(h.sebagai('greg'), 'greg', 'itm-lama'), { ditandaiPada: serverTimestamp() })));
});
