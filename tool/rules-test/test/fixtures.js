// Data awal minimal yang dipakai beberapa tes.
const { serverTimestamp } = require('firebase/firestore');
const h = require('./helpers');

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

/**
 * Pengajuan sewa seperti dibuat FirebaseBookingRepository (sewaBaru di Dart):
 * greg menyewa itm-1 milik rizky mulai hari ini + [mulai] selama [lama] hari.
 */
function sewa({ mulai = 1, lama = 2, harga = 45000, ubah = {} } = {}) {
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
    hargaPerHariSnapshot: harga,
    totalHarga: harga * lama,
    status: 'menunggu',
    pesan: null,
    dibuatPada: serverTimestamp(),
    alasanTolak: null,
    statusBayar: 'belum',
    metodeBayar: null,
    dibayarPada: null,
    dendaPerHariSnapshot: 0,
    dendaTerlambat: 0,
    dibatalkanOleh: null,
    alasanBatal: null,
    itemTawaranId: null,
    perluTanggapanPengaju: false,
    dendaTawaranPerHariSnapshot: 0,
    dendaTawaran: 0,
    disetujuiPada: null,
    ditolakPada: null,
    dibatalkanPada: null,
    berlangsungPada: null,
    selesaiPada: null,
    ...ubah,
  };
}

module.exports = { profil, barang, jadwal, seedSewaDasar, sewa };
