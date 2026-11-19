# Model data Firestore HobbySwap

Diturunkan dari [`../erd.md`](../erd.md) untuk backend **Firebase tanpa server sendiri** (Firebase Auth + Cloud Firestore, dipanggil langsung dari Flutter). Aturan akses dan transaksi ada di [`aturan-firestore.md`](aturan-firestore.md); rules-nya di [`/firestore.rules`](../../firestore.rules).

## Prinsip

| Prinsip | Alasan |
|---|---|
| Tidak ada join. Data yang dibaca bersama disimpan bersama, atau diambil dengan `whereIn` lalu di-cache di repository | Firestore hanya membaca per dokumen |
| Data orang lain (`PublicUser`) dan data pribadi (`nim`, `email`) dipisah dokumen | Rules berlaku per dokumen, tidak bisa menyembunyikan satu field |
| Id dokumen dibuat deterministik bila harus unik: thread, ulasan, checklist, NIM | Firestore tidak punya constraint `UNIQUE`; `create` gagal kalau dokumennya sudah ada |
| Tanggal sewa disimpan sebagai teks `yyyy-MM-dd` **dan** `Timestamp` pukul 00.00 WIB | Teks aman dari geser zona waktu (audit); `Timestamp` dipakai rules untuk menghitung hari H dan denda |
| Field yang dibaca rules disalin ke dokumen (denormalisasi), misalnya `pemilikId` dan `pihak` di sewa | Hemat panggilan `get()` di rules (batas 10 per dokumen, 20 per transaksi) |
| Hapus selalu lunak (`dihapusPada`) | Riwayat sewa tidak boleh hilang (celah di `aturan-server.md`) |
| Uang: `int` Rupiah. Waktu kejadian: `Timestamp` dari `FieldValue.serverTimestamp()` | Rules memeriksa `== request.time` |

## Peta ERD → Firestore

| Tabel ERD | Di Firestore |
|---|---|
| `users` | `users/{uid}` (publik) + `users/{uid}/privat/akun` (nim, email) + `nim/{nim}` (penjaga unik) |
| `verification_submissions` | `verifikasi/{uid}` (pengajuan terakhir); status ada di `users/{uid}.statusVerifikasi` |
| `items`, `item_photos`, `item_minat_barter` | `items/{itemId}`; foto & minat jadi array |
| `item_unavailable_ranges` | `jadwal/{itemId}.blokir` (map hari) |
| (baru) kunci tanggal | `jadwal/{itemId}.hari` (map hari → bookingId) |
| `bookings` | `bookings/{bookingId}` |
| `handover_checklists`, `kondisi_items` | `bookings/{bookingId}/checklists/{tahap}_{itemId}`; kondisi jadi array 5 elemen |
| `reviews`, `review_tags` | `reviews/{bookingId}_{dariUserId}`; tag jadi array |
| `notifications` | `users/{uid}/notifikasi/{notifId}` |
| `favorites` | `users/{uid}/favorit/{itemId}` |
| `chat_threads`, `chat_thread_participants` | `threads/{itemId}_{uidKecil}_{uidBesar}`; peserta, unread, muted jadi field |
| `chat_messages` | `threads/{threadId}/messages/{messageId}` |
| `laporan`, `laporan_item_bermasalah`, `laporan_foto_bukti`, `laporan_riwayat` | `laporan/{laporanId}`; sisanya array |
| `support_tickets` | `supportTickets/{id}` |
| `refresh_tokens`, `password_reset_tokens` | **Tidak perlu.** Firebase Auth mengurus token, refresh, dan reset password |
| `users.password_hash` | **Tidak perlu.** Disimpan Firebase Auth |
| `users.role` | `admins/{uid}` (opsional, lihat `rencana-backend.md` B1) |

## Koleksi

Kolom "Penulis" = siapa yang boleh menulis menurut rules. "Sistem" tidak ada; semua tulisan berasal dari klien yang diperiksa rules, atau dari Firebase Console/skrip seed (melewati rules).

### `users/{uid}` — profil publik (`PublicUser`)

| Field | Tipe | Catatan |
|---|---|---|
| `nama` | string | 3–40 |
| `prodi`, `fakultas` | string? | |
| `bio` | string? | maks. 120 |
| `warnaAvatar` | string | enum `WarnaAvatar` |
| `fotoProfil` | string? | URL/penanda foto |
| `statusVerifikasi` | string | `belum`, `menunggu`, `terverifikasi`, **`ditolak`** (baru) |
| `alasanTolakKtm` | string? | diisi admin |
| `totalBintang` | int | jumlah semua bintang yang diterima |
| `jumlahUlasan` | int | |
| `ulasanTerakhir` | string? | id ulasan terakhir; dipakai rules untuk memeriksa kenaikan rating |
| `jumlahBatalMendadak` | int | |
| `dibuatPada` | Timestamp | |
| `dihapusPada` | Timestamp? | hapus akun |

`rating` **tidak disimpan**: `rating = jumlahUlasan == 0 ? 0 : (totalBintang / jumlahUlasan)` dibulatkan 2 desimal di Dart. Rules hanya perlu memeriksa penjumlahan bilangan bulat, jadi tidak ada masalah pembulatan float.

Penulis: pemilik akun (profil, ajukan KTM, batal mendadak), penulis ulasan (`totalBintang`, `jumlahUlasan`, `ulasanTerakhir`), admin (status KTM).

### `users/{uid}/privat/akun`

| Field | Tipe | Catatan |
|---|---|---|
| `nim` | string | 9 digit |
| `email` | string | huruf kecil, sama dengan email di Auth |

Hanya pemilik akun (dan admin) yang bisa membaca. `User` lengkap di Dart = `users/{uid}` + dokumen ini.

### `nim/{nim}`

| Field | Tipe |
|---|---|
| `uid` | string |

Dibuat dalam satu batch dengan `users/{uid}` dan `privat/akun` saat daftar. Kalau NIM sudah dipakai, batch ditolak dan akun Auth yang baru dibuat langsung dihapus.

### `verifikasi/{uid}`

| Field | Tipe | Catatan |
|---|---|---|
| `ktmPath`, `selfiePath` | string | path Storage, id dokumen foto, atau penanda `simulasi://` (tergantung opsi foto) |
| `dikirimPada` | Timestamp | |

### `admins/{uid}` (opsional)

Dokumen kosong, dibuat manual di Console. Hanya dibutuhkan kalau tim membuat halaman admin di aplikasi.

### `items/{itemId}`

| Field | Tipe | Catatan |
|---|---|---|
| `ownerId` | string | |
| `judul` | string | 3–60 |
| `deskripsi` | string | 20–500 |
| `kategori` | string | enum `Kategori` |
| `hargaPerHari` | int | 5.000–1.000.000 |
| `dendaPerHari` | int | 0–1.000.000 |
| `lokasiKampus` | string | |
| `daftarFoto` | string[] | maks. 8 |
| `aktif` | bool | |
| `bisaBarter` | bool | |
| `minatBarter` | string[] | kategori |
| `kataKunci` | string[] | token huruf kecil dari judul + awalan 2–10 huruf tiap kata; untuk pencarian `array-contains` |
| `jumlahDisewa` | int | +1 saat sewa selesai |
| `sedangDipinjam` | string? | bookingId yang sedang `berlangsung` |
| `dipinjamSampai` | string? | `yyyy-MM-dd` |
| `dipinjamJenis` | string? | `sewa`/`barter`, untuk `ItemStatus.disewa`/`dibarter` |
| `transaksiTerakhir` | string? | bookingId; dipakai rules saat pihak sewa mengubah tiga field di atas |
| `dibuatPada` | Timestamp | |
| `dihapusPada` | Timestamp? | hapus lunak |

`ItemStatus` dihitung di klien: `dihapusPada != null || !aktif` → `nonaktif`; `sedangDipinjam != null` → `disewa`/`dibarter`; selain itu `tersedia`.

### `jadwal/{itemId}` — kunci tanggal

| Field | Tipe | Catatan |
|---|---|---|
| `ownerId` | string | salinan, supaya rules tidak perlu `get(item)` |
| `hari` | map<string, string> | `{"2026-12-01": "<bookingId>", ...}` untuk sewa `disetujui`/`berlangsung` |
| `blokir` | map<string, bool> | tanggal yang ditutup pemilik (`rentangTidakTersedia`) |
| `oleh` | string? | bookingId yang terakhir mengubah `hari` |
| `diperbarui` | Timestamp | |

Dibuat bersamaan dengan barang. `blockedDates(itemId)` = satu `get` dokumen ini, lalu ubah kunci `hari` + `blokir` menjadi `RentangTanggal`. Untuk barter, gabungkan dua dokumen jadwal.

Ukuran: satu hari ±40 byte, jadi 1 MiB cukup untuk puluhan ribu hari. Tidak perlu dibersihkan untuk UAS.

### `bookings/{bookingId}`

Field model Dart, ditambah field untuk rules (bertanda ★).

| Field | Tipe | Catatan |
|---|---|---|
| `itemId` | string | |
| `penyewaId` | string | pengaju; pada barter juga pemilik barang tawaran |
| `pemilikId` ★ | string | pemilik `itemId` |
| `pihak` ★ | string[] | `[penyewaId, pemilikId]` |
| `jenis` | string | `sewa`/`barter` |
| `mulai`, `kembali` | string | `yyyy-MM-dd` |
| `mulaiTs`, `kembaliTs` ★ | Timestamp | 00.00 WIB tanggal itu |
| `lama` ★ | int | 1–14 |
| `hari` ★ | string[] | semua tanggal dari `mulai` sampai `kembali` |
| `hargaPerHariSnapshot` ★ | int | 0 untuk barter |
| `totalHarga` | int | `hargaPerHariSnapshot × lama`; 0 untuk barter |
| `status` | string | enum `StatusBooking` |
| `pesan` | string? | |
| `dibuatPada` | Timestamp | |
| `alasanTolak` | string? | |
| `statusBayar` | string | `belum`/`lunas` |
| `metodeBayar` | string? | `tunai`/`transfer` |
| `dibayarPada` | Timestamp? | |
| `dendaPerHariSnapshot` ★ | int | disalin saat disetujui |
| `dendaTerlambat` | int | |
| `dibatalkanOleh`, `alasanBatal` | string? | |
| `itemTawaranId` | string? | barter |
| `perluTanggapanPengaju` | bool | |
| `dendaTawaranPerHariSnapshot` ★ | int | barter, disalin saat disetujui |
| `dendaTawaran` | int | |
| `disetujuiPada`, `ditolakPada`, `dibatalkanPada`, `berlangsungPada`, `selesaiPada` ★ | Timestamp? | jejak waktu |

Saat dibuat, `dendaPerHariSnapshot`, `dendaTawaranPerHariSnapshot`, `dendaTerlambat`, dan `dendaTawaran` diisi `0`.

Membuat `mulaiTs` di Dart:

```dart
/// 00.00 WIB pada tanggal [t] (hanya tahun-bulan-hari yang dipakai).
Timestamp tengahMalamWib(DateTime t) =>
    Timestamp.fromDate(DateTime.utc(t.year, t.month, t.day).subtract(const Duration(hours: 7)));
```

### `bookings/{bookingId}/checklists/{tahap}_{itemId}`

| Field | Tipe | Catatan |
|---|---|---|
| `tahap` | string | `awal`/`akhir` |
| `itemId` | string | **selalu terisi**. Repository memetakan `null` di Dart ke `booking.itemId` |
| `pemilikBarangId` ★ | string | pemilik barang yang dicek (barang tawaran: pengaju) |
| `peminjamId` ★ | string | yang meminjam barang itu |
| `daftarKondisi` | map[] | tepat 5: `{label, dicek, foto?}` |
| `catatan` | string? | |
| `disetujuiPemilik`, `disetujuiPenyewa` | bool | nama tetap seperti model; artinya "pemilik barang ini" dan "peminjam barang ini" |
| `disetujuiPemilikPada`, `disetujuiPenyewaPada` | Timestamp? | |

### `reviews/{bookingId}_{dariUserId}`

Field model `Review` (`bookingId, dariUserId, keUserId, itemId, peran, bintang, teks, tag[], tanggal`). Id deterministik menjamin satu ulasan per orang per sewa.

### `users/{uid}/notifikasi/{notifId}`

Field model `NotificationItem` tanpa `userId` (sudah ada di path), ditambah `bookingId?`, `laporanId?` (untuk rules), dan `dihapusPada?` (hapus lunak, untuk `restore`). Pengingat memakai id `ntf-{tipe}-{bookingId}-{tanggal}` supaya tidak dobel.

Tipe baru: `verifikasiDitolak`.

### `users/{uid}/favorit/{itemId}`

| Field | Tipe |
|---|---|
| `ditandaiPada` | Timestamp |

### `threads/{itemId}_{uidKecil}_{uidBesar}`

| Field | Tipe | Catatan |
|---|---|---|
| `participantIds` | string[] | tepat 2, urut naik |
| `itemId` | string | |
| `bookingId` | string? | sewa terbaru pasangan ini untuk barang ini |
| `lastMessageAt` | Timestamp | |
| `terakhir` | map? | `{isi, tipe, senderId}` untuk kotak masuk |
| `unread` | map<uid, int> | dinaikkan pengirim dengan `FieldValue.increment(1)` |
| `muted` | map<uid, bool> | |
| `dibacaSampai` | map<uid, Timestamp> | pengganti `readAt` per pesan |
| `mengetik` | map<uid, Timestamp> | opsional; dianggap mengetik bila < 5 detik |

`ChatMessage.readAt` diturunkan: pesan saya sudah dibaca bila `sentAt <= dibacaSampai[lawan]`. Ini jauh lebih hemat daripada memperbarui setiap pesan.

### `threads/{threadId}/messages/{messageId}`

| Field | Tipe | Catatan |
|---|---|---|
| `senderId` | string? | `null` = pesan sistem |
| `pemicuId` ★ | string | siapa yang menulis dokumen (untuk pesan sistem) |
| `tipe` | string | `teks`, `foto`, `lokasiCod`, `sistem` |
| `isi` | string | |
| `payload` | map? | sama seperti sekarang |
| `sentAt` | Timestamp | |

### `laporan/{laporanId}`

Field model `Laporan` + `terlihatOleh` ★ (`[pelaporId, terlaporId]` untuk laporan kerusakan/keterlambatan yang terkait sewa; `[pelaporId]` untuk lainnya) + `dibuatPada`. `riwayat` berupa array map, ditambah dengan `FieldValue.arrayUnion`.

### `supportTickets/{id}`

`userId, kategori, deskripsi, dibuatPada`. Hanya bisa dibuat; dibaca lewat Console.

### `config/app` (opsional)

Flag yang dibaca semua pengguna, misalnya `aiAktif: false`. Ditulis lewat Console.

## Query per method repository

Kolom "Indeks" = indeks gabungan yang perlu ada di `firestore.indexes.json`.

| Method | Query | Indeks |
|---|---|---|
| `fetchItems` | `items` where `aktif == true` [+ `kategori ==`] [+ `bisaBarter == true`] [+ `kataKunci array-contains <kata pertama>`] [+ `hargaPerHari <=`] orderBy `jumlahDisewa desc` atau `hargaPerHari asc` | Ya, satu per kombinasi yang dipakai |
| `itemById` | `items/{id}` + `users/{ownerId}` | |
| `itemsByOwner` | `items` where `ownerId ==` orderBy `dibuatPada desc` | Ya |
| `blockedDates` | `jadwal/{itemId}` | |
| `bookingsForRenter` | `bookings` where `penyewaId == uid` orderBy `dibuatPada desc` | Ya |
| `bookingsForOwner` | `bookings` where `pemilikId == uid` orderBy `dibuatPada desc` | Ya |
| Kandidat auto-tolak, cek sebelum hapus barang | `bookings` where `itemId ==` + `pemilikId == uid` + `status`; dan `itemTawaranId ==` + `penyewaId == uid` + `status` | Ya |
| `ringkasan` | agregasi `count()` dan `sum('totalHarga')` per status | Ya |
| `reviewsFor` | `reviews` where `keUserId ==` orderBy `tanggal desc` | Ya |
| `reviewsBy` | `reviews` where `dariUserId ==` orderBy `tanggal desc` | Ya |
| `notification.list` | `users/{uid}/notifikasi` where `dihapusPada == null` orderBy `tanggal desc` | Ya |
| `unreadCount` | sama, + `sudahDibaca == false`, `snapshots()` | Ya |
| `threadsFor` | `threads` where `participantIds array-contains uid` orderBy `lastMessageAt desc` | Ya |
| `messages` | `threads/{id}/messages` orderBy `sentAt desc` limit 20; dibalik di klien | |
| `totalUnread` | dari stream `threadsFor`, jumlahkan `unread[uid]` yang tidak dibisukan | |
| `favoritIds` | `users/{uid}/favorit` `snapshots()` | |
| `favoritku` | id favorit → `items` `whereIn` (maks. 30 per panggilan) | |
| `laporanku` | `laporan` where `terlihatOleh array-contains uid` orderBy `dibuatPada desc` | Ya |

Catatan:
- **Query sewa wajib menyertakan `penyewaId == uid` atau `pemilikId == uid`.** Rules baca sewa hanya mengizinkan pihaknya, dan Firestore menolak query yang hasilnya *mungkin* memuat dokumen terlarang.
- **Pencarian teks.** Firestore tidak punya full-text search. `kataKunci` cukup untuk mencari satu kata atau awalannya; kata berikutnya disaring di klien pada halaman yang sudah dimuat.
- **Urutan "rating pemilik tertinggi"** dan filter **"hanya tersedia"** dikerjakan di klien pada halaman yang sudah dimuat. Barang milik sendiri juga disaring di klien.
- **`PublicUser` di daftar.** Kumpulkan `ownerId`/`penyewaId` dari satu halaman, ambil `users` dengan `whereIn` (maks. 30), simpan di cache memori repository.
- **Paging.** `Page<T>.nextCursor` = id dokumen terakhir. Repository menyimpan `Map<String, DocumentSnapshot>` untuk `startAfterDocument`; kalau tidak ada di cache, ambil dokumennya dulu.
- **Stream** di kontrak Dart memakai `snapshots()`. Cadangan polling di `api-contract.md` tidak dibutuhkan lagi.

## Kuota (paket Spark, gratis)

Firestore gratis 50.000 baca dan 20.000 tulis per hari (direset tengah malam waktu Pasifik). Untuk demo dan pengujian tiga orang ini longgar, asal:
- listener dilepas saat layar ditutup (`autoDispose` di Riverpod),
- daftar memakai `limit`,
- pengembangan sehari-hari memakai **Emulator Suite**, bukan proyek sungguhan.
