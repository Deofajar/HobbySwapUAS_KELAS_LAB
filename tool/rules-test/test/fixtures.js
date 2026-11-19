// Data awal minimal yang dipakai beberapa tes.
const { serverTimestamp } = require('firebase/firestore');

function profil(nama, status = 'terverifikasi') {
  return {
    nama,
    warnaAvatar: 'hijau',
    statusVerifikasi: status,
    totalBintang: 0,
    jumlahUlasan: 0,
    jumlahBatalMendadak: 0,
    dibuatPada: serverTimestamp(),
  };
}

function barang(ownerId, ubah = {}) {
  return {
    ownerId,
    judul: 'Sony A6400',
    deskripsi: 'Kamera mirrorless lengkap dengan lensa kit.',
    kategori: 'kamera',
    hargaPerHari: 45000,
    dendaPerHari: 22500,
    lokasiKampus: 'FMIPA',
    daftarFoto: [],
    aktif: true,
    bisaBarter: false,
    minatBarter: [],
    kataKunci: ['sony', 'a6400'],
    jumlahDisewa: 0,
    dibuatPada: serverTimestamp(),
    ...ubah,
  };
}

function jadwal(ownerId, ubah = {}) {
  return { ownerId, hari: {}, blokir: {}, diperbarui: serverTimestamp(), ...ubah };
}

/** Pemilik (rizky), penyewa (greg), dan satu barang beserta jadwalnya. */
async function seedSewaDasar(db, { penyewaStatus = 'terverifikasi', itemUbah = {} } = {}) {
  await db.doc('users/rizky').set(profil('Rizky Pratama'));
  await db.doc('users/greg').set(profil('Gregorian', penyewaStatus));
  await db.doc('items/itm-1').set(barang('rizky', itemUbah));
  await db.doc('jadwal/itm-1').set(jadwal('rizky'));
}

module.exports = { profil, barang, jadwal, seedSewaDasar };
