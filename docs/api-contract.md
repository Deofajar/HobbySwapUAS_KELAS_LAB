# Kontrak API HobbySwap (usulan)

Usulan REST untuk Spring Boot, dipetakan dari semua method kontrak repository (`lib/features/*/domain/*_repository.dart`): 11 kontrak data dengan 68 anggota, plus `AiRepository`. `AlatDemoRepository` hanya alat data contoh dan tidak punya endpoint. Ini usulan untuk dibahas tim backend, belum ada server yang menerapkannya.

Pemilihan implementasi ada di satu file, `lib/core/data/repository_providers.dart`, lewat flag `useFakeData` (default `true`; `--dart-define=USE_FAKE_DATA=false` untuk API setelah M12).

## Konvensi

- **Base URL:** `/api/v1`. JSON UTF-8. Nama field mengikuti model Dart (camelCase), enum memakai nama enum (`menunggu`, `barter`).
- **Identitas:** server mengambil user dari JWT. Parameter `userId` di kontrak Dart tidak dikirim atau tidak dipercaya.
- **Tanggal:** tanggal sewa memakai `yyyy-MM-dd` (tanpa jam, rentang inklusif). Waktu kejadian memakai ISO-8601 dengan offset.
- **Uang:** bilangan bulat Rupiah.
- **Daftar:** tanda `(Paging)` = menerima query `cursor` dan `limit` (bawaan 20), lalu membalas `Page<T>`: `{ "items": [], "nextCursor": "..." }`. `nextCursor` `null` berarti halaman terakhir. Cursor bersifat rahasia bagi klien; server bebas memakai id atau waktu, jangan offset untuk data yang sering berubah.

### Keterangan kolom

| Kolom | Nilai |
|---|---|
| Auth | `Publik`, `Login`, `Terverifikasi` (login + status `terverifikasi`), `Admin` |
| Tanda | `MP` = multipart/upload, `RT` = data realtime (lihat bagian Realtime) |
| Prioritas | `P0` inti, `P1` lengkap untuk demo, `P2` bisa menyusul (lihat `audit-backend.md`) |

### Format error

```json
{ "code": "BOOKING_CONFLICT", "message": "Ada tanggal yang sudah disewa orang lain. Pilih tanggal lain, ya.", "field": null }
```

`message` berbahasa Indonesia dan boleh langsung ditampilkan, seperti pesan exception sekarang. `field` dipakai `AuthException.field` (`nim`, `email`).

| HTTP | `code` | Arti |
|---|---|---|
| 400 | `VALIDATION` | Isian tidak valid |
| 401 | `UNAUTHENTICATED` | Token tidak ada atau kedaluwarsa (`AppTeks.sesiHabis`) |
| 403 | `FORBIDDEN` | Bukan pemilik atau bukan pihak dalam sewa |
| 403 | `NOT_VERIFIED` | Akun belum terverifikasi (`AppTeks.verifikasiDulu`) |
| 404 | `NOT_FOUND` | Data tidak ada atau tidak boleh dilihat |
| 409 | `CONFLICT` | Melanggar status saat ini atau data ganda |
| 409 | `BOOKING_CONFLICT` | Tanggal bentrok (`BookingConflictException`) |
| 413, 415 | `UPLOAD_INVALID` | File terlalu besar atau jenisnya ditolak |
| 429 | `RATE_LIMITED` | Terlalu banyak percobaan |

Kolom "Error" di tabel hanya menulis kode khusus endpoint itu. `401` berlaku untuk semua endpoint non-publik, `400` untuk semua yang punya body.

### DTO yang dipakai berulang

| DTO | Isi | Dari |
|---|---|---|
| `UserDto` | semua field `User` | `User`, hanya untuk diri sendiri |
| `PublicUser` | `id, nama, prodi, fakultas, warnaAvatar, bio, statusVerifikasi, rating, jumlahUlasan, jumlahBatalMendadak` | Untuk menampilkan orang lain. **Tanpa `nim` dan `email`** |
| `ItemListingDto` | `item, owner: PublicUser, status, disewaSampai` | `ItemListing` |
| `ItemInputDto` | `judul, deskripsi, kategori, hargaPerHari, lokasiKampus, daftarFoto[], dendaPerHari, bisaBarter, minatBarter[]` | `ItemInput` |
| `BookingDetailDto` | `booking, item, penyewa, pemilik, itemTawaran?` | `BookingDetail` |
| `ChatThreadViewDto` | `thread, lawan, item, booking?, itemTawaran?, terakhir?` (`viewerId` dari JWT) | `ChatThreadView` |
| `LaporanViewDto` | `laporan, pelapor, terlapor, item?` | `LaporanView` |
| `ReviewDetailDto` | `review, dari: PublicUser` | `ReviewDetail` |

## Auth & akun

`AuthRepository` (9 anggota).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `register` | `POST /auth/register` | Publik | | `{nama, nim, email, password}` | 201 `{accessToken, refreshToken, user: UserDto}` | 409 `CONFLICT` + `field` | P0 |
| `login` | `POST /auth/login` | Publik | | `{identifier, password}` | 200 sama dengan register | 401 `INVALID_CREDENTIALS`, 429 | P0 |
| (baru, untuk JWT) | `POST /auth/refresh` | Publik | | `{refreshToken}` | 200 `{accessToken, refreshToken}` | 401 | P0 |
| `logout` | `POST /auth/logout` | Login | | `{refreshToken}` | 204 | | P0 |
| `restoreSession`, `currentUser` | `GET /me` | Login | | | 200 `UserDto` | 401, klien menghapus sesi | P0 |
| `updateProfile` | `PATCH /me` | Login | | `{nama, bio?, warnaAvatar}` | 200 `UserDto` | | P1 |
| `hapusAkun` | `DELETE /me` | Login | | `{konfirmasi: "HAPUS"}` | 204 | 409 bila masih ada sewa aktif (usulan) | P2 |
| `requestPasswordReset` | `POST /auth/password/forgot` | Publik | | `{email}` | 202, selalu sama walau email tidak terdaftar | 429 | P2 |
| `resetPassword` | `POST /auth/password/reset` | Publik | | `{token, passwordBaru}` | 204 | 400 `RESET_TOKEN_INVALID` | P2 |

- `currentUser` adalah getter lokal: klien menyimpan hasil `GET /me`.
- Reset password memakai token sekali pakai dari tautan di email: `resetPassword(token, passwordBaru)`.
- Login Google **di luar cakupan backend MVP**. Tombolnya tetap ada dan menampilkan "Segera hadir".

## Verifikasi KTM

`VerificationRepository` (3 anggota).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `submit` | `POST /me/verification` | Login | MP | part `ktm`, part `selfie` | 201 `{status}` | 409 sudah menunggu atau terverifikasi, 413/415 | P0 |
| `statusFor` | `GET /me/verification` | Login | | | 200 `{status, alasanTolak?}` | | P0 |
| (baru, pengganti `debugApprove`) | `GET /admin/verifications` | Admin | | query `status` (Paging) | 200 daftar pengajuan + URL foto bertanda tangan | | P0 |
| (baru, pengganti `debugApprove`) | `POST /admin/verifications/{id}/approve` | Admin | | | 200 `{status}` | 409 | P0 |
| (baru) | `POST /admin/verifications/{id}/reject` | Admin | | `{alasan}` | 200 `{status}` | 409 | P0 |

`debugApprove` hanya alat debug dan tidak boleh jadi endpoint publik. Foto KTM dan selfie disimpan privat, bukan lewat `/uploads`.

## Upload

Tidak ada di kontrak Dart. Dibutuhkan karena `daftarFoto`, `KondisiItem.foto`, `fotoBukti`, dan pesan foto sekarang berisi penanda `simulasi://`.

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| (baru) | `POST /uploads` | Login | MP | part `file`, field `tujuan` (`barang`, `checklist`, `laporan`, `chat`) | 201 `{url}` | 413/415, 429 | P0 |

Alurnya: unggah dulu, lalu kirim URL-nya di body endpoint lain. Server hanya menerima URL miliknya sendiri.

## Barang

`ItemRepository` (7 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `fetchItems` | `GET /items` | Login | | query `query, kategori, sort, hargaMaks, hanyaTersedia, hanyaBarter` (Paging) | 200 `ItemListingDto[]` | | P0 |
| `itemById` | `GET /items/{id}` | Login | | | 200 `ItemListingDto` | 404 | P0 |
| `itemsByOwner` | `GET /users/{id}/items` | Login | | (Paging) | 200 `ItemListingDto[]`; nonaktif hanya untuk diri sendiri | | P0 |
| `create` | `POST /items` | Terverifikasi | | `ItemInputDto` | 201 `Item` | 403 `NOT_VERIFIED` | P0 |
| `update` | `PUT /items/{id}` | Login | | `ItemInputDto` | 200 `Item` | 403, 404 | P0 |
| `setAktif` | `PATCH /items/{id}/aktif` | Login | | `{aktif}` | 204 | 403, 404 | P0 |
| `delete` | `DELETE /items/{id}` | Login | | | 204 | 403, 404, 409 `ITEM_HAS_ACTIVE_BOOKING` | P0 |

## Sewa

`BookingRepository`, bagian sewa (12 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `create` | `POST /bookings` | Terverifikasi | | `{itemId, mulai, kembali, pesan?}` | 201 `Booking` | 403 `NOT_VERIFIED`, 404, 409 `BOOKING_CONFLICT`, 409 `OWN_ITEM`, 409 `DUPLICATE_REQUEST`, 409 `ITEM_INACTIVE` | P0 |
| `bookingsForRenter` | `GET /me/bookings` | Login | | (Paging) | 200 `BookingDetailDto[]` | | P0 |
| `bookingsForOwner` | `GET /me/item-bookings` | Login | | (Paging) | 200 `BookingDetailDto[]` | | P0 |
| `bookingById` | `GET /bookings/{id}` | Login | | | 200 `BookingDetailDto` | 403, 404 | P0 |
| `ringkasan` | `GET /me/booking-summary` | Login | | | 200 `RingkasanSewa` (dihitung dari semua sewa, untuk Profil, Barang Saya, dan badge) | | P0 |
| `blockedDates` | `GET /items/{id}/blocked-dates` | Login | | | 200 `RentangTanggal[]` | 404 | P0 |
| `approve` | `POST /bookings/{id}/approve` | Login | | | 200 `{autoDitolak: n}` | 403, 404, 409 `BOOKING_CONFLICT`, 409 `CONFLICT` | P0 |
| `reject` | `POST /bookings/{id}/reject` | Login | | `{alasan}` | 204 | 403, 404, 409 | P0 |
| `cancel` | `POST /bookings/{id}/cancel` | Login | | | 204 | 403, 404, 409 sudah dijawab | P0 |
| `batalkanSewa` | `POST /bookings/{id}/cancel-approved` | Login | | `{alasan}` | 204 | 403, 404, 409 `NOT_CANCELLABLE` | P0 |
| `catatPembayaran` | `PUT /bookings/{id}/payment` | Login | | `{metode, diterima}` | 200 `Booking` | 403, 409 barter atau status salah | P0 |
| `catatDenda` | `PUT /bookings/{id}/late-fee` | Login | | `{diterima, itemId?}` | 200 `Booking` | 403, 409 | P0 |

## Barter

`BookingRepository`, bagian barter (4 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `createBarter` | `POST /barters` | Terverifikasi | | `{itemId, itemTawaranId, mulai, kembali, pesan?}` | 201 `Booking` | 403 `NOT_VERIFIED`, 409 `BOOKING_CONFLICT`, 409 `BARTER_NOT_ACCEPTED`, 409 `OWN_ITEM`, 409 `DUPLICATE_REQUEST` | P1 |
| `blockedDatesBarter` | `GET /barters/blocked-dates` | Login | | query `itemId, itemTawaranId` | 200 `RentangTanggal[]` | 404 | P1 |
| `counterBarter` | `POST /barters/{id}/counter` | Login | | `{itemTawaranBaruId}` | 200 `Booking` | 403, 409 `BOOKING_CONFLICT`, 409 | P1 |
| `setujuiCounter` | `POST /barters/{id}/counter/accept` | Login | | | 200 `Booking` | 403, 409 `BOOKING_CONFLICT`, 409 | P1 |

Menyetujui, menolak, dan membatalkan barter memakai endpoint sewa di atas.

## Checklist serah terima

`ChecklistRepository` (4 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `get`, `watch` | `GET /bookings/{id}/checklists/{tahap}` | Login | RT | query `itemId?` | 200 `HandoverChecklist` (dibuat dari template bila belum ada) | 403, 404 | P0 |
| `save` | `PUT /bookings/{id}/checklists/{tahap}` | Login | | `{itemId?, daftarKondisi[], catatan?}` | 200 `HandoverChecklist` | 403, 409 sudah disetujui atau tahap belum terbuka | P0 |
| `approve` | `POST /bookings/{id}/checklists/{tahap}/approve` | Login | | `{itemId?}` | 200 `HandoverChecklist` | 403, 409 `CHECKLIST_INCOMPLETE`, 409 `PAYMENT_REQUIRED`, 409 `LATE_FEE_REQUIRED` | P0 |

`save` tidak menerima field persetujuan. Kontrak Dart mengirim objek utuh, jadi klien harus mengirim hanya isi kondisi dan catatan.

## Ulasan

`ReviewRepository` (3 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `submit` | `POST /bookings/{id}/reviews` | Login | | `{bintang, teks?, tag[]}` | 201 `Review` | 403, 404, 409 belum selesai atau sudah menilai | P0 |
| `reviewsFor` | `GET /users/{id}/reviews` | Login | | (Paging) | 200 `ReviewDetailDto[]` | 404 | P0 |
| `reviewsBy` | `GET /me/reviews/written` | Login | | (Paging) | 200 `Review[]` | | P0 |

## Notifikasi

`NotificationRepository` (6 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `list` | `GET /me/notifications` | Login | | (Paging) | 200 `NotificationItem[]` | | P1 |
| `unreadCount` | `GET /me/notifications/unread-count` | Login | RT | | 200 `{count}` | | P1 |
| `markRead` | `POST /notifications/{id}/read` | Login | | | 204 | 403, 404 | P1 |
| `markAllRead` | `POST /me/notifications/read-all` | Login | | | 204 | | P1 |
| `delete` | `DELETE /notifications/{id}` | Login | | | 204 (hapus lunak) | 403, 404 | P1 |
| `restore` | `POST /notifications/{id}/restore` | Login | | | 204 | 403, 404 | P1 |

`restore` di Dart mengirim objek utuh. Di server cukup id, supaya klien tidak bisa membuat notifikasi palsu.

## Pesan

`ChatRepository` (10 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `threadsFor` | `GET /me/threads` | Login | RT | (Paging) | 200 `ChatThreadViewDto[]` | | P1 |
| `thread` | `GET /threads/{id}` | Login | RT | | 200 `ChatThreadViewDto` | 403, 404 | P1 |
| `openOrCreate` | `POST /threads` | Login | | `{otherUserId, itemId, bookingId?}` | 200 atau 201 `ChatThread` | 404, 409 `OWN_ITEM` | P1 |
| `messages` | `GET /threads/{id}/messages` | Login | RT | (Paging) | 200 `Page<ChatMessage>`: halaman pertama = pesan terbaru, `nextCursor` menuju pesan lebih lama, isi tiap halaman lama ke baru | 403, 404 | P1 |
| `send` | `POST /threads/{id}/messages` | Login | RT | `{tipe, isi, payload?}`; foto: URL dari `/uploads` di `payload` | 201 `ChatMessage` | 403, 400 teks kosong atau tipe `sistem` | P1 |
| `markRead` | `POST /threads/{id}/read` | Login | | | 204 | 403, 404 | P1 |
| `respondCod` | `POST /messages/{id}/cod-response` | Login | | `{setuju}` | 200 `ChatMessage` | 403, 404, 409 sudah dijawab | P1 |
| `setMuted` | `PUT /threads/{id}/mute` | Login | | `{muted}` | 204 | 403, 404 | P1 |
| `totalUnread` | `GET /me/threads/unread-count` | Login | RT | | 200 `{count}` | | P1 |

`typing` tidak punya endpoint REST: hanya lewat WebSocket. Kontrak Dart juga belum punya method untuk mengirim status mengetik.

## Favorit

`FavoriteRepository` (3 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `favoritIds` | `GET /me/favorites/ids` | Login | | | 200 `string[]` | | P1 |
| `favoritku` | `GET /me/favorites` | Login | | (Paging) | 200 `ItemListingDto[]` | | P1 |
| `setFavorit` (`true`) | `PUT /me/favorites/{itemId}` | Login | | | 204, idempoten | 404 | P1 |
| `setFavorit` (`false`) | `DELETE /me/favorites/{itemId}` | Login | | | 204, idempoten | | P1 |

`favoritIds` bertipe `Stream` di Dart, tapi perubahannya hanya datang dari user itu sendiri. Cukup perbarui state lokal, tidak perlu WebSocket.

## Laporan

`LaporanRepository` (6 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `laporanku` | `GET /me/reports` | Login | RT | (Paging) | 200 `LaporanViewDto[]` | | P1 |
| `watch` | `GET /reports/{id}` | Login | RT | | 200 `LaporanViewDto` | 404 bila tidak boleh melihat | P1 |
| `kirim` | `POST /reports` | Login | | `{bookingId?, terlaporId, jenis, itemBermasalah[], deskripsi, fotoBukti[], usulan?, nominal?}` | 201 `Laporan` | 403 bukan pihak sewa, 404 | P1 |
| `terimaUsulan` | `POST /reports/{id}/accept` | Login | | | 200 `Laporan` | 403, 404, 409 | P1 |
| `ajukanBanding` | `POST /reports/{id}/appeal` | Login | | | 200 `Laporan` | 403, 404, 409 | P1 |
| `tandaiSelesai` | `POST /reports/{id}/resolve` | Login | | | 200 `Laporan` | 403, 404, 409 | P1 |
| (baru) | `GET /admin/reports` | Admin | | query `status` (Paging) | 200 `LaporanViewDto[]` | | P2 |
| (baru) | `POST /admin/reports/{id}/decide` | Admin | | `{keputusan, catatan}` | 200 `Laporan` | 404, 409 | P2 |

Dua endpoint admin dibutuhkan karena banding dan laporan perilaku sekarang "diteruskan ke tim" tanpa ada yang bisa memprosesnya.

## Bantuan

`SupportRepository` (1 method).

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `kirimLaporan` | `POST /support-tickets` | Login | | `{kategori, deskripsi}` | 201 `{id}` | 429 | P2 |

## AI (proxy Groq)

`AiRepository` (3 method + `aktif`). Sekarang `GroqAiRepository` memanggil Groq langsung bila ada `--dart-define=GROQ_API_KEY`, dan `FakeAiRepository` mematikan fitur bila tidak ada. Panggilan harus pindah ke server supaya API key tidak ikut di APK. `aktif` tidak punya endpoint: nilainya dari konfigurasi.

| Method repo | Endpoint | Auth | Tanda | Body | Respons | Error | Prioritas |
|---|---|---|---|---|---|---|---|
| `saranBarter` | `POST /ai/barter-suggestion` | Login | | `{targetItemId}` | 200 `{itemId, alasan}` atau 204 | 429, 503 `AI_UNAVAILABLE` | P2 |
| `periksaPenipuan` | `POST /ai/scam-check` | Login | | `{messageId}` | 200 `{curiga, alasan?}` | 403, 429, 503 | P2 |
| `ringkasUlasan` | `GET /users/{id}/reviews/summary` | Login | | | 200 `{ringkasan}` atau 204 | 429, 503 | P2 |

## Realtime

Kontrak Dart punya 10 `Stream`. Usulan: WebSocket + STOMP di `/ws` dengan JWT saat connect, hanya untuk pesan, checklist, dan notifikasi. Untuk MVP boleh polling dulu, tanpa mengubah UI.

| Stream Dart | Topik WebSocket | Cadangan polling |
|---|---|---|
| `ChatRepository.threadsFor` | `/user/queue/threads` | `GET /me/threads` tiap 10 dtk |
| `ChatRepository.thread` | `/user/queue/threads` | `GET /threads/{id}` tiap 5 dtk |
| `ChatRepository.messages` | `/user/queue/threads/{id}/messages` | `GET /threads/{id}/messages` tiap 3 dtk |
| `ChatRepository.typing` | `/user/queue/threads/{id}/typing`, kirim ke `/app/threads/{id}/typing` | Disembunyikan |
| `ChatRepository.totalUnread` | `/user/queue/unread` | `GET /me/threads/unread-count` tiap 15 dtk |
| `ChecklistRepository.watch` | `/user/queue/bookings/{id}/checklists` | `GET .../checklists/{tahap}` tiap 5 dtk |
| `LaporanRepository.laporanku` | `/user/queue/reports` | Muat ulang saat layar dibuka |
| `LaporanRepository.watch` | `/user/queue/reports` | Muat ulang saat layar dibuka |
| `NotificationRepository.unreadCount` | `/user/queue/notifications` | `GET .../unread-count` tiap 30 dtk |
| `FavoriteRepository.favoritIds` | Tidak perlu | State lokal |
