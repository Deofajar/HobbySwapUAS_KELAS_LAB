# Audit kesiapan integrasi backend

Audit commit `31a815f` (branch `main`) sebagai persiapan M12.

> **Pembaruan:** empat bug, sepuluh pelanggaran arsitektur, dan kontrak Dart di dokumen ini sudah ditangani. Temuan di bawah dibiarkan sebagai catatan audit; tabel "Status setelah perbaikan" menunjukkan keadaan terbaru.

## Status setelah perbaikan

| Hal | Status |
|---|---|
| Bug 1–4 | Diperbaiki, dengan tes permanen di `test/features/audit/bug_audit_test.dart` |
| Pelanggaran arsitektur | 0. `AlatDemoRepository` menggantikan impor kelas palsu, `AiRepository` membungkus 3 fitur AI, 6 DTO punya `fromJson`/`toJson`, dan implementasi dipilih di `lib/core/data/repository_providers.dart` (`useFakeData`) |
| Paging | Semua method daftar menerima `cursor` dan `limit`, mengembalikan `Page<T>`, dan layarnya memuat halaman berikutnya saat digulir |
| `PublicUser` | Dipakai untuk semua tampilan orang lain |
| Reset password | `requestPasswordReset(email)` dan `resetPassword(token, passwordBaru)` |
| Login Google | Keluar dari cakupan MVP; tombol menampilkan "Segera hadir" |
| Rahasia di kode | Tidak ditemukan; API key Groq tetap lewat `--dart-define` |
| Masih terbuka | Upload foto sungguhan, JWT di `flutter_secure_storage`, status KTM ditolak, peninjau admin, `Api*Repository`, realtime |
| Daftar yang belum lengkap setelah paging | Filter sisi klien (segmen Sewaan, cari Pesan, pengajuan per barang di Barang Saya) hanya melihat item yang sudah dimuat. Di M12 sebaiknya jadi filter server |

**Dasar audit:** pembacaan kode, rute, dan seluruh tes otomatis. Empat bug di bawah dicoba lewat tes sementara di luar repo. Layar tidak dicoba manual satu per satu di HP.

Dokumen terkait: [`api-contract.md`](api-contract.md), [`erd.md`](erd.md), [`aturan-server.md`](aturan-server.md).

## Ringkasan

| Hal | Hasil |
|---|---|
| Milestone M0–M11 | 11 selesai untuk demo, **M11 ada bug**; banyak fitur masih simulasi sesuai tahap UI-first |
| Pelanggaran arsitektur | 10 (1 file impor kelas palsu, 3 AI melewati repository, 6 DTO tanpa JSON) |
| Kontrak repository | Saat audit: 11 kontrak, 69 anggota. Setelah revisi: 11 kontrak data, 68 anggota, plus `AiRepository`; semuanya dipetakan |
| Endpoint usulan | 75 (P0: 36, P1: 30, P2: 9) setelah revisi |
| Tabel usulan | 23 |

## 1. Status frontend

| Milestone | Status | Catatan |
|---|---|---|
| M0 Fondasi | Selesai | |
| M1 Onboarding & Auth | Selesai, sebagian simulasi | Lupa password memakai tautan simulasi (`auth/presentation/lupa_password_pages.dart:259`) |
| M2 Verifikasi KTM | Selesai, simulasi | Dua slot foto tanpa kamera (`verifikasi_page.dart:74`). README menyebut "form data diri", tapi form hanya berisi dua slot foto |
| M3 Shell & Beranda | Selesai | Terpopuler memakai `jumlahDisewa` yang tidak pernah bertambah |
| M4 Detail & Ajukan Sewa | Selesai | Foto barang masih pengganti (`item_detail_page.dart:41`) |
| M5 Barang Saya & Pengajuan | Selesai, sebagian simulasi | Foto memakai `simulasi://foto-barang` (`item_form_page.dart:33`); `rentangTidakTersedia` tidak punya form |
| M6 Sewaan, Checklist, Rating | Selesai, sebagian simulasi | Foto simulasi (`checklist_page.dart:525`); lawan menyetujui otomatis |
| M7 Profil, Pengaturan, Aktivitas | Selesai | Avatar hanya inisial; `fotoProfil` tidak punya form. `fakultas` dan `prodi` hanya ada di data contoh |
| M8 Polesan | Selesai | |
| M9 Pesan | Selesai, simulasi | Lawan membalas otomatis; pesan foto hanya berisi teks "Foto" (`ruang_obrolan_page.dart:170`) |
| M10 Aturan & placeholder | Selesai, sebagian simulasi | Google, reset password, dan hapus akun simulasi; laporan bantuan tidak terkirim (`support_providers.dart:6`); belum ada peran admin |
| M11 Barter | **Ada bug** | Alur tawaran jalan, tapi barang yang ditandai dari form tidak jadi bisa dibarter (bug 1) |

### Bug yang ditemukan

Semua sudah direproduksi dengan tes sementara. Kode tidak diubah, sesuai permintaan audit.

| # | Bug | Lokasi | Dampak |
|---|---|---|---|
| 1 | `create` dan `update` membuang `bisaBarter` dan `minatBarter` | `item/data/fake_item_repository.dart:126`, `:144` | Sakelar "Terima tawaran barter" tidak berpengaruh. Hanya barang contoh yang bisa dibarter. Tes M11 tidak mencakup ini |
| 2 | `delete` tidak memeriksa barang tawaran barter | `fake_item_repository.dart:165` | Barang yang sedang ditawarkan bisa dihapus, lalu sewanya hilang dari daftar |
| 3 | Isi checklist bisa diubah setelah satu pihak setuju | `handover/data/fake_checklist_repository.dart:129` | Persetujuan tetap berlaku untuk isi yang berbeda |
| 4 | Pembayaran `lunas` bisa dibalik setelah `berlangsung` | `booking/data/fake_booking_repository.dart:353` | Riwayat pembayaran tidak bisa dipercaya |

### Placeholder dan simulasi

| Hal | Lokasi | Yang dibutuhkan di M12 |
|---|---|---|
| Semua foto (barang, checklist, chat, laporan, KTM) | Penanda `simulasi://`; `image_picker` belum ada di `pubspec.yaml` | Kamera/galeri, kompresi, upload |
| Login Google | `login_page.dart:47`, `fake_auth_repository.dart:117` | Google Sign-In + `idToken` |
| Reset password | `lupa_password_pages.dart:259` | Email sungguhan + token, deep link |
| Hapus akun | `fake_auth_repository.dart:133` | Aturan sewa aktif dan anonimisasi |
| Laporan bantuan | `support_providers.dart:6` | Endpoint |
| Balasan chat, status mengetik | `fake_chat_repository.dart:175` | Hapus; realtime |
| Persetujuan checklist lawan | `fake_checklist_repository.dart:168` | Hapus |
| Persetujuan KTM | `debugApprove`, `profil_page.dart:299` | Peninjau admin |
| Pengingat | Dihitung di perangkat (`fake_notification_store.dart:88`) | Tugas terjadwal + push |
| Isi FAQ, Syarat, Privasi, titik kampus | `bantuan_page.dart:20`, `dokumen_hukum.dart`, `app_constants.dart` | Boleh tetap statis untuk MVP |
| `AppPlaceholderPage` | `lib/core/widgets/app_placeholder_page.dart` | Tidak dipakai di mana pun; bisa dihapus |

### Branch `fitur/ai-dan-animasi`

Sudah tergabung ke `main` lewat `88b8b5f`; tidak ada commit yang tertinggal. Branch-nya tidak ikut pindah ke repo baru, hanya riwayatnya.

- `45d7059`: animasi geser halaman dan tab, `AnimatedBranchContainer`, perubahan token transisi, plus tes.
- `27705cd`: fitur AI lewat Groq (saran barter, deteksi penipuan chat, ringkasan ulasan), `GroqClient`, dependensi `http`, plus tes.

Keduanya belum tercatat di roadmap README.

## 2. Kesiapan arsitektur

### Yang sudah baik

- Ada 11 kontrak `abstract interface class`, dan implementasi palsu hanya dibuat di file `*_providers.dart` lapisan `data`. Mengganti implementasi cukup di satu tempat per fitur.
- Tidak ada layar yang mengimpor `sample_data.dart`.
- 12 model entitas sudah punya `fromJson`/`toJson`: `User`, `Item`, `RentangTanggal`, `Booking`, `HandoverChecklist`, `KondisiItem`, `Review`, `NotificationItem`, `ChatThread`, `ChatMessage`, `Laporan`, `RiwayatLaporan`.

### Pelanggaran (10)

| # | Jenis | File | Detail |
|---|---|---|---|
| 1 | Presentation mengimpor kelas palsu | `profile/presentation/profil_page.dart:21`–`:29`, `:37` | 9 store palsu dan `FakeItemRepository`, untuk Alat pengembang (`:84`–`:94`, `:315`). Hanya berjalan di debug, tapi tetap ikut dikompilasi. Saat store dihapus di M12, file ini ikut rusak |
| 2 | AI melewati repository | `booking/presentation/tawar_barter_page.dart:28` → `booking/data/barter_ai.dart` | Memanggil `GroqClient` langsung, tanpa kontrak |
| 3 | AI melewati repository | `chat/presentation/ruang_obrolan_page.dart:24` → `chat/data/chat_ai.dart` | Sama |
| 4 | AI melewati repository | `review/presentation/ulasan_section.dart:16` → `review/data/review_ai.dart` | Sama |
| 5 | DTO tanpa JSON | `item/domain/item.dart:91` | `ItemListing` |
| 6 | DTO tanpa JSON | `item/domain/item.dart:65` | `ItemInput` |
| 7 | DTO tanpa JSON | `booking/domain/booking.dart:108` | `BookingDetail` |
| 8 | DTO tanpa JSON | `chat/domain/chat_repository.dart:17` | `ChatThreadView` |
| 9 | DTO tanpa JSON | `laporan/domain/laporan_repository.dart:19` | `LaporanView` |
| 10 | DTO tanpa JSON | `review/domain/review.dart:36` | `ReviewDetail` |

Tidak dihitung sebagai pelanggaran karena tidak dikirim sebagai JSON: `ItemFilter` (jadi query), `VerificationPhoto` (multipart), `UsulanCod` (sudah punya `fromPayload`/`toPayload`), `OwnerStats` (dihitung di klien), `DokumenHukum` (statis).

### Kontrak yang harus berubah sebelum M12

Bukan pelanggaran aturan proyek, tapi tidak bisa dibawa ke server apa adanya.

| Masalah | Lokasi | Perubahan |
|---|---|---|
| Reset password tanpa token | `auth_repository.dart:47` | Terima `token`, bukan `email` |
| Login Google hanya dengan email | `auth_repository.dart:53` | Terima `idToken` |
| `User` mewajibkan `nim` dan `email` | `user.dart:18` | Buat model publik atau jadikan nullable. Tampilan hanya memakai keduanya untuk diri sendiri |
| Daftar tanpa paging | `fetchItems`, `bookingsFor*`, `messages`, dan lainnya | Tambah `page` dan `size` |
| Foto berupa `String` tanpa upload | `ItemInput.daftarFoto`, `KondisiItem.foto`, `fotoBukti`, `send` | Tambah alur upload |
| Foto KTM tidak membawa file | `VerificationPhoto.path` | Pakai file dari kamera/galeri |
| `checklist.save` mengirim objek utuh | `checklist_repository.dart:19` | Kirim isi dan catatan saja |
| `notification.restore` mengirim objek utuh | `notification_repository.dart:18` | Kirim id |
| Belum ada cara mengirim status mengetik | `chat_repository.dart` | Tambah method |
| Belum ada status KTM ditolak | `StatusVerifikasi`, `user.dart:6` | Tambah `ditolak` + alasan |
| Sesi menyimpan user id di shared_preferences | `session_storage.dart` | JWT di `flutter_secure_storage`, tambah refresh token dan penanganan 401 |
| Tanggal memakai `DateTime` | Semua model | Parser khusus `yyyy-MM-dd`, supaya tanggal sewa tidak bergeser karena zona waktu |
| Exception dipetakan dari pesan | Semua repository | Petakan `code` dari server ke exception yang sudah ada |

README §6 juga sudah tidak sinkron: entitas `Category` tidak punya model, dan daftar `TipeNotifikasi` kurang 4 nilai.

## 3. Prioritas endpoint untuk MVP backend

Detail tiap endpoint ada di `api-contract.md`.

### P0: inti (36 endpoint)

Satu siklus sewa utuh, dari daftar sampai ulasan. Tanpa ini aplikasi belum bisa dipakai.

| Kelompok | Jumlah |
|---|---|
| Auth: daftar, masuk, refresh, keluar, `GET /me` | 5 |
| Verifikasi KTM + peninjau admin | 5 |
| Upload foto | 1 |
| Barang | 7 |
| Sewa, termasuk pembayaran, denda, pembatalan, dan ringkasan | 12 |
| Checklist | 3 |
| Ulasan | 3 |

Peninjau admin masuk P0 karena tanpa itu akun baru tidak pernah terverifikasi, sehingga tidak bisa menyewa maupun menyewakan.

### P1: lengkap untuk demo (30 endpoint)

Fitur yang sudah terlihat di aplikasi. Boleh memakai polling dulu.

| Kelompok | Jumlah |
|---|---|
| Barter | 4 |
| Pesan | 9 |
| Notifikasi | 6 |
| Laporan (tanpa admin) | 6 |
| Favorit | 4 |
| Ubah profil | 1 |

### P2: bisa menyusul (9 endpoint)

| Kelompok | Jumlah | Catatan |
|---|---|---|
| Lupa password | 2 | Butuh layanan email |
| Hapus akun | 1 | Butuh keputusan aturan data |
| Admin laporan | 2 | |
| Laporan bantuan | 1 | |
| Proxy AI | 3 | Sampai pindah ke server, fitur AI sebaiknya dimatikan di APK yang dibagikan |

### Bukan endpoint, tapi tetap dibutuhkan

| Hal | Prioritas |
|---|---|
| Transaksi + penguncian baris untuk `approve`, `setujuiCounter`, dan pengajuan | P0 |
| Tugas terjadwal pengingat | P1 |
| WebSocket | P2, ganti polling |
| Push notification | P2 |

### Urutan kerja yang disarankan

1. Perbaiki bug 1–4 dan pelanggaran 1 di aplikasi.
2. Sepakati `api-contract.md` dan `erd.md` dengan tim backend.
3. Ubah kontrak Dart dan tambahkan DTO JSON, masih dengan repository palsu, supaya tes tetap menjaga UI.
4. Bangun P0 di Spring Boot, tulis `Api*Repository`, dan ganti di provider satu fitur per satu.

## 4. Risiko terbesar

1. **Keamanan dan bentrok jadwal hanya dijaga di perangkat.** Banyak pemeriksaan pihak sewa belum ada, dan kontrak mengirim `userId` dari klien. Dua persetujuan bersamaan juga bisa membuat sewa ganda bila server tidak memakai transaksi dan penguncian. Lihat `aturan-server.md`.
2. **Kontrak Dart belum benar-benar siap.** Janji README "tinggal ganti implementasi" belum tepat: ada 6 DTO tanpa JSON, `User` tidak cocok untuk data publik, tidak ada paging, reset password dan login Google tidak aman, dan sesi belum memakai token. Sebagian layar ikut tersentuh.
3. **Foto dan peninjau KTM belum ada sama sekali.** Lima alur memakai foto simulasi tanpa paket kamera/galeri, dan tidak ada peran admin. Padahal checklist mewajibkan 2 foto, dan KTM mengunci semua transaksi. Bila terlambat, siklus sewa tidak bisa didemokan dengan backend sungguhan.

Di luar tiga itu: API key Groq ikut terbawa di APK kalau dibangun dengan `--dart-define`, jadi jangan bagikan APK seperti itu.
