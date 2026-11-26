# HobbySwap

Aplikasi mobile untuk menyewa dan menyewakan barang hobi antar mahasiswa dalam satu kampus, aman lewat verifikasi KTM. Dibangun dengan **Flutter**, dengan backend **Java Spring Boot** (REST API) menyusul.

> Aturan tampilan lengkap ada di [`DESIGN.md`](DESIGN.md). README ini adalah konsep produk dan arsitektur; keduanya wajib dibaca sebelum membuat layar atau fitur baru.

## 1. Visi Produk

- **Untuk siapa:** mahasiswa (17-25) dalam satu lingkungan kampus, pengguna Android sehari-hari.
- **Masalah:** banyak barang hobi (kamera, alat camping, alat olahraga) mahal dan jarang dipakai; mahasiswa butuh cara pinjam jangka pendek yang aman tanpa membeli.
- **Solusi:** marketplace penyewaan antar mahasiswa dengan identitas terverifikasi KTM, jadwal yang tidak bentrok, dan checklist serah terima untuk mencegah sengketa.
- **Pengalaman yang dituju:** modern dan profesional, terasa aman dan terpercaya, tetap enak dipakai satu tangan.
- **Bukan:** aplikasi latihan pemula, dan bukan jual-beli. Standarnya produk yang layak dipakai kampus sungguhan.

## 2. Peran Pengguna

Satu akun, dua kemampuan. Setiap mahasiswa terverifikasi otomatis bisa **menyewa** dan **menyewakan** tanpa berganti mode.

- Saat melihat barang orang lain, ia berperan sebagai **penyewa**.
- Saat mengelola barang miliknya sendiri, ia berperan sebagai **pemilik**.
- Kedua peran hidup berdampingan di satu antarmuka. "Barang Saya" dan "Sewaan Saya" hanyalah dua bagian berbeda, bukan dua aplikasi.

KTM diperiksa **AI** (Groq, model visi) begitu dikirim: cocok dengan nama & NIM akun → langsung terverifikasi, tidak cocok → ditolak beserta alasannya dan bisa kirim ulang. Bila AI mati (tanpa `GROQ_API_KEY`) atau gagal, pengajuan menunggu **admin**: akun di `admins/{uid}` meninjau lewat Profil → *Tinjau KTM (admin)* atau Firebase Console. Sengketa laporan perilaku ditinjau admin lewat Console.

## 3. Status MVP: UI-First

> **Fokus proyek: UI/UX frontend dulu; integrasi backend menyusul.** MVP UI-first selesai (v0.9.0); Pesan (M9) serta aturan transaksi & placeholder (M10) sudah menyusul. Barter (M11) juga sudah menyusul; integrasi Spring Boot jadi milestone terakhir (M12).

Rilis pertama fokus membangun **seluruh tampilan dengan data contoh (mock/dummy)**, belum tersambung backend. Tujuannya: alur dan tampilan bisa dilihat, diklik, dan dipresentasikan lebih dulu; integrasi API menyusul tanpa mengubah tampilan.

Konsekuensi teknis (penting untuk Claude Code):
- Semua data berasal dari **repository palsu** (`FakeRepository`) yang mengembalikan data contoh dengan sedikit jeda buatan (agar skeleton loading terlihat).
- Kontrak repository (`interface`/abstract class) dibuat sejak awal, sehingga nanti tinggal mengganti implementasi palsu dengan yang memanggil API, tanpa menyentuh UI.
- Aksi yang butuh server (login, ajukan sewa, setujui) cukup mengubah state lokal dan menampilkan hasil yang meyakinkan.
- Tidak perlu memanggil Spring Boot, kamera asli, atau upload nyata di tahap ini; cukup layar dan alurnya.

## 4. Fitur (MVP)

| Modul | Isi | Catatan |
|---|---|---|
| Splash & Onboarding | 3 layar ringkas nilai jual, bisa dilewati | Tampil sekali |
| Autentikasi | Daftar, masuk (email kampus/NIM), lupa password | Data contoh |
| Verifikasi KTM | Form data diri, "upload" KTM, "selfie" pegang KTM, status akun | Simulasi: langsung ke status Menunggu Peninjauan |
| Status Akun | Belum Terverifikasi / Menunggu Peninjauan / Terverifikasi | Membatasi aksi tertentu |
| Beranda | Pencarian, filter kategori, "Populer di Kampus", kartu barang | Layar penyewa |
| Detail Barang | Foto, deskripsi, rating pemilik, kalender ketersediaan | Kalender menandai tanggal terpakai |
| Ajukan Sewa | Pilih tanggal mulai & kembali, ringkasan biaya, konfirmasi | Validasi bentrok jadwal di UI |
| Sewaan Saya | Daftar pengajuan & sewa aktif sebagai penyewa, status per tahap | Menunggu / Disetujui / Berlangsung / Selesai |
| Barang Saya | Tambah/ubah/hapus barang, daftar pengajuan masuk, setujui/tolak | Sisi pemilik |
| Checklist Serah Terima | Checklist kondisi awal & akhir, "foto" bukti, persetujuan dua pihak | Simulasi tanda tangan/persetujuan |
| Rating & Ulasan | Beri 1-5 bintang + ulasan pasca-sewa | Muncul di profil |
| Profil | Avatar, badge "Terverifikasi", reputasi, riwayat, edit profil | Personalisasi |
| Pengaturan | Tema (gelap/terang/ikuti sistem), notifikasi, akun, tentang, keluar | Konfirmasi sebelum keluar |
| Aktivitas | Notifikasi & riwayat (pengajuan, persetujuan, pengingat kembali) | Dikelompokkan per hari |
| Pesan | Chat penyewa–pemilik per barang, usulan titik COD, pesan sistem dari kejadian sewa | M9; balasan lawan disimulasikan |

### Setelah MVP (integrasi & lanjutan)
- Integrasi REST API Spring Boot, autentikasi JWT, RBAC.
- Upload KTM & foto barang sungguhan (kamera/galeri, kompresi).
- Validasi bentrok jadwal otoritatif di backend.
- Pelaporan & sengketa ke admin, push notification.
- Dashboard admin terpisah (di luar app ini).

### Aturan transaksi

Keputusan M10 yang berlaku di aplikasi (dan di draf Syarat Layanan):

- **Pembayaran COD ke pemilik.** Tidak ada pembayaran di aplikasi. Penyewa membayar tunai atau transfer langsung ke pemilik saat serah terima. Pemilik mencatatnya di checklist ambil barang (metode + "Pembayaran sudah diterima"); tanpa itu pemilik tidak bisa menyetujui serah terima. Status tampil sebagai badge "Belum bayar" / "Lunas".
- **Denda keterlambatan.** Pemilik menetapkan denda per hari saat menambah barang (saran 50% harga sewa, atau tanpa denda). Denda = hari terlambat × denda per hari, dihitung dari tanggal kembali. Sewaan Saya menampilkan denda sementara; di checklist pengembalian pemilik mengonfirmasi "Denda diterima" sebelum menyetujui, lalu nilainya disimpan di sewa.
- **Pembatalan setelah disetujui.** Penyewa (Sewaan Saya) atau pemilik (Barang Saya) boleh membatalkan dengan alasan wajib. Sampai H-1 sebelum tanggal ambil: bebas. Hari H: tetap boleh, tetapi tercatat sebagai pembatalan mendadak di profil yang membatalkan dan terlihat oleh pengguna lain. Sewa yang sudah berlangsung tidak bisa dibatalkan. Pihak lain mendapat notifikasi dan pesan sistem, dan tanggalnya terbuka lagi.
- **Laporan kerusakan & sengketa.** Kalau ada item checklist pengembalian yang tidak dicentang, pihak mana pun bisa membuat laporan kerusakan dengan foto sebelum/sesudah dan usulan penyelesaian (perbaikan ditanggung penyewa, ganti rugi + nominal, atau diskusi). Pihak terlapor menerima usulan atau mengajukan banding; banding diteruskan ke tim HobbySwap. Laporan perilaku pengguna (dari chat/profil) langsung ditinjau tim.
- **Barter (M11): tukar pinjam sementara.** Dua mahasiswa saling meminjamkan barang untuk tanggal yang sama, lalu keduanya mengembalikan. Tanpa uang: totalHarga 0 dan tidak ada pembayaran COD. Pemilik menandai barang "Terima tawaran barter" dan kategori yang dicari. Pengaju memilih barang aktif miliknya dan tanggal yang kosong di kedua barang. Pemilik bisa menerima, menolak, atau meminta barang lain (pengaju lalu menyetujui atau membatalkan). Barter yang disetujui mengunci tanggal di kedua barang. Checklist diisi per barang oleh kedua pihak: berlangsung setelah checklist awal kedua barang beres, selesai setelah checklist akhir keduanya. Denda telat berlaku untuk masing-masing barang, pembatalan dan laporan kerusakan mengikuti aturan yang sama, dan keduanya saling memberi rating.
- **Perubahan setelah persetujuan.** Checklist terkunci setelah kedua pihak setuju. Bila baru satu pihak setuju lalu isinya berubah, persetujuan pihak itu batal dan dia mendapat notifikasi. Status Lunas tidak bisa kembali ke Belum setelah serah terima awal beres. Barang dalam sewa atau barter aktif tidak bisa dihapus.
- **Data demo tersimpan.** Semua repository palsu menyimpan datanya di perangkat (shared_preferences + JSON), jadi tidak kembali ke awal saat app dibuka ulang. Profil → Alat pengembang → Reset data contoh mengembalikannya.

## 5. Navigasi

Bottom navigation 4 tab, ditambah FAB untuk menyewakan barang:

```text
Beranda      Sewaan Saya      Barang Saya      Profil
                                  (+)  FAB "Sewakan Barang"
```

```text
Splash
 └─ Onboarding (sekali)
     └─ Auth ── Masuk / Daftar / Lupa Password
         └─ Verifikasi KTM (jika belum) ── Status Akun
             └─ Shell (bottom nav)
                 ├─ Beranda ── Detail Barang ── Ajukan Sewa ── Konfirmasi
                 │   └─ Pesan (kotak masuk) ── Ruang obrolan
                 ├─ Sewaan Saya ── Detail Sewa ── Checklist ── Rating
                 ├─ Barang Saya ── Tambah/Ubah Barang
                 │                └─ Pengajuan Masuk ── Setujui/Tolak
                 └─ Profil ── Edit Profil / Pengaturan / Aktivitas
```

Pilihan, filter, dan konfirmasi memakai bottom sheet. Kedalaman navigasi maksimal 3 level dari tab. Aksi utama tiap layar ada di bawah (tombol lebar penuh atau FAB).

## 6. Entitas Data (model)

Dibuat sebagai model Dart (freezed) sejak awal, dipakai oleh data contoh maupun API nanti.

- **User** — id, nama, nim, email, fotoProfil, **fakultas** (nullable; M4), **prodi**, **bio** (nullable, maks. 120), **warnaAvatar** (salah satu dari 6 preset; avatar inisial) (M7), statusVerifikasi (`belum`/`menunggu`/`terverifikasi`), rating rata-rata, jumlahUlasan. **jumlahBatalMendadak** (M10; pembatalan di hari H).
- **Item** (barang) — id, ownerId, judul, deskripsi, kategori, hargaPerHari, daftarFoto, lokasiKampus, rentangTidakTersedia, **jumlahDisewa** (berapa kali pernah disewa; untuk urutan "Populer", M3), **aktif** (bool, diatur pemilik; `false` = tidak tampil di Beranda & tidak bisa disewa; menggantikan field `tersedia` M3 di M5). Status tampil **tidak disimpan**, tetapi diturunkan menjadi `ItemStatus`: `nonaktif` (aktif = false) → `disewa` (ada sewa `berlangsung` yang mencakup hari ini) → `tersedia`. **dendaPerHari** (M10; 0 = tanpa denda). **bisaBarter**, **minatBarter** (daftar kategori yang dicari; M11).
- **Category** — id, nama, ikon.
- **Booking** (sewa) — id, itemId, penyewaId, tanggalMulai, tanggalKembali, totalHarga, status (`menunggu`/`disetujui`/`ditolak`/`berlangsung`/`selesai`/`dibatalkan`), **pesan** (nullable; pesan penyewa untuk pemilik), **dibuatPada** (M4), **alasanTolak** (nullable; diisi pemilik saat menolak, atau sistem saat pengajuan bertumpuk otomatis ditolak karena pengajuan lain disetujui; M5). Tanggal disimpan tanpa jam; rentang inklusif (9–11 Okt = 3 hari); hanya status `disetujui`/`berlangsung` yang mengunci tanggal. **M10:** statusBayar (`belum`/`lunas`), metodeBayar (`tunai`/`transfer`), dibayarPada, dendaTerlambat (Rp, dicatat saat pengembalian), dibatalkanOleh, alasanBatal. **M11:** jenis (`sewa`/`barter`), itemTawaranId (barang milik pengaju), perluTanggapanPengaju (pemilik meminta barang lain), dendaTawaran.
- **HandoverChecklist** — bookingId, tahap, **itemId** (M11; null = barang utama, id barang tawaran untuk barter) (`awal`/`akhir`), daftarKondisi (tiap item: label, dicek, foto opsional), daftarFoto (diturunkan dari foto di tiap item), disetujuiPemilik, disetujuiPenyewa, **catatan**, **disetujuiPemilikPada**, **disetujuiPenyewaPada** (M6). Minimal 2 foto bukti; item yang tidak dicentang wajib dijelaskan di catatan. Kedua pihak setuju di tahap awal → sewa `berlangsung`; di tahap akhir → `selesai`. Template 5 item per kategori.
- **Review** — id, bookingId, dariUserId, keUserId, itemId, bintang (1-5), teks, tanggal, **peran** (`penyewaMenilaiPemilik`/`pemilikMenilaiPenyewa`), **tag** (list) (M6). Satu ulasan per pihak per sewa selesai; bintang 1–2 wajib cerita minimal 10 karakter. Ulasan memperbarui rating rata-rata & jumlahUlasan user yang dinilai.
- **NotificationItem** — id, **userId**, tipe (`pengajuanBaru`/`pengajuanDisetujui`/`pengajuanDitolak`/`pengingatAmbil`/`pengingatKembali`/`terlambat`/`giliranChecklist`/`ulasanBaru`/`verifikasiDisetujui`), judul, isi, tanggal, sudahDibaca, **tautan** (rute tujuan) (M7). Dibuat otomatis dari kejadian (pengajuan, persetujuan/penolakan, checklist, ulasan, verifikasi); pengingat H-1 ambil, H-1/hari H kembali, dan terlambat dihitung dari tanggal sewa.
- **ChatThread** (M9) — id, participantIds (tepat 2 user), itemId, bookingId (nullable; sewa terbaru pasangan ini untuk barang tsb.), lastMessageAt, unreadCount (per user), muted (per user). Satu thread per pasangan user + barang; `openOrCreate` tidak membuat ganda.
- **ChatMessage** (M9) — id, threadId, senderId (null = pesan sistem), tipe (`teks`/`foto`/`lokasiCod`/`sistem`), isi, payload (Map: lokasi & waktu COD serta status usulan `menunggu`/`disetujui`/`usulLain`; jenis kejadian untuk pesan sistem), sentAt, readAt (null = belum dibaca lawan). Pesan sistem otomatis masuk saat pengajuan dikirim, disetujui, ditolak, serah terima selesai, dan pengembalian selesai.
- **Laporan** (M10) — id, bookingId (nullable; laporan pengguna tanpa sewa), pelaporId, terlaporId, jenis (`kerusakan`/`keterlambatan`/`perilaku`/`lainnya`), itemChecklistBermasalah, deskripsi (20–500 karakter), fotoBukti, usulan (`perbaikanPenyewa`/`gantiRugi`/`diskusi`), nominal, status (`menungguTanggapan`/`diterima`/`dibanding`/`selesai`), riwayat (daftar kejadian untuk timeline).
- **Favorit** (M10) — daftar id barang per user, tersimpan di perangkat.

## 7. Teknologi & Struktur

| Kebutuhan | Pilihan |
|---|---|
| Framework | Flutter (stable terbaru), Dart 3, Material 3 |
| State management | Riverpod |
| Routing | go_router |
| Model | freezed + json_serializable |
| Data (MVP) | Repository palsu dengan data contoh; dipilih di `lib/core/data/repository_providers.dart` lewat `useFakeData` (default `true`) |
| Backend (nanti) | Java Spring Boot REST API, MySQL/PostgreSQL, JWT |
| Penyimpanan lokal | shared_preferences (tema, onboarding), flutter_secure_storage (token, nanti) |
| Lint | flutter_lints atau very_good_analysis |
| Pengujian | flutter_test, mocktail |

```text
lib/
├── main.dart
├── app.dart                      # MaterialApp.router + tema
├── core/
│   ├── theme/                    # token dari DESIGN.md → ThemeData + ThemeExtension
│   ├── router/                   # go_router
│   ├── widgets/                  # AppButton, AppCard, AppTextField, AppChip,
│   │                             # AppBottomSheet, AppSkeleton, AppEmptyState, AppBottomNav
│   ├── utils/                    # formatter tanggal/harga, validator
│   └── constants/
├── features/
│   ├── onboarding/
│   ├── auth/                     # data / domain / presentation
│   ├── verification/             # verifikasi KTM & status akun
│   ├── home/                     # beranda + pencarian + filter
│   ├── item/                     # detail barang, tambah/ubah barang (Barang Saya)
│   ├── booking/                  # ajukan sewa, Sewaan Saya, pengajuan masuk
│   ├── handover/                 # checklist serah terima
│   ├── review/                   # rating & ulasan
│   ├── activity/                 # notifikasi & riwayat
│   └── profile/                  # profil + pengaturan
├── data/
│   └── fake/                     # FakeRepository + data contoh (sample_data.dart)
└── l10n/
```

Aturan: satu fitur = folder dengan lapisan `data`/`domain`/`presentation`; widget lintas fitur di `core/widgets`; warna/ukuran/font hanya lewat `core/theme`.

## 8. Roadmap

| | Milestone | Isi | Hasil |
|---|---|---|---|
| ✅ | M0 Fondasi | Project, lint, tema (token DESIGN.md), router, komponen dasar, model freezed, FakeRepository + data contoh | Kerangka siap, data contoh mengalir |
| ✅ | M1 Onboarding & Auth | Splash, onboarding, daftar, masuk, lupa password | Pengguna bisa masuk (simulasi) |
| ✅ | M2 Verifikasi KTM | Form, "upload" KTM & selfie, status akun, pembatasan aksi | Alur verifikasi utuh |
| ✅ | M3 Shell & Beranda | Bottom nav, beranda bento, pencarian, filter, skeleton | Navigasi utama & jelajah jalan |
| ✅ | M4 Detail & Ajukan Sewa | Detail barang, kalender ketersediaan, ajukan sewa, validasi bentrok di UI | Penyewa bisa mengajukan |
| ✅ | M5 Barang Saya & Pengajuan | Tambah/ubah/hapus barang, pengajuan masuk, setujui/tolak | Sisi pemilik jalan |
| ✅ | M6 Sewaan, Checklist, Rating | Sewaan Saya, checklist serah terima, rating & ulasan | Siklus sewa lengkap |
| ✅ | M7 Profil, Pengaturan, Aktivitas | Profil, edit, tema, notifikasi, aktivitas | Personalisasi lengkap |
| ✅ | M8 Polesan | Animasi, haptic, aksesibilitas, empty/error state, uji | Siap demo/presentasi |
| ✅ | M9 Pesan | Kotak masuk, ruang obrolan, usulan COD, pesan sistem sewa, titik masuk dari Beranda/Detail/Sewaan/Pengajuan/Checklist | Penyewa & pemilik bisa berkoordinasi |
| ✅ | M10 Aturan transaksi & placeholder | COD, denda, pembatalan, laporan & sengketa, lupa password, tombol masuk dengan Google ("Segera hadir", di luar MVP backend), Syarat & Privasi, hapus akun, favorit, data demo tersimpan | Tidak ada jalan buntu di UI |
| ✅ | M11 Barter | Tukar pinjam sementara: tawarkan barter 3 langkah, counter "minta barang lain", checklist per barang, rating dua arah | Alternatif selain sewa |
| ⬜ | M12 Integrasi backend (terakhir) | Ganti FakeRepository dengan API Spring Boot, JWT, upload nyata, chat real-time | Tersambung backend |

## 9. Standar Kualitas

- Setiap layar punya state: loading (skeleton), kosong, error, sukses.
- Data contoh dibuat realistis (nama barang, foto placeholder, harga wajar) agar demo meyakinkan.
- Kontrak repository memisahkan UI dari sumber data sejak awal.
- Tap target minimal 48 dp; kontras teks minimal 4.5:1; dark & light diuji tiap layar.
- Tidak ada rahasia (service account, token, API key pihak ketiga seperti Groq) di repositori. Identitas proyek Firebase (`firebase_options.dart`) bukan rahasia; lihat [Backend Firebase](#backend-firebase).
- `flutter analyze` bersih sebelum commit; logika penting diberi unit test.

## 10. Menjalankan Project

```bash
flutter doctor
flutter pub get
flutter run
```

Bawaannya semua data dari `data/fake/`, jadi tidak perlu menjalankan backend. Untuk Firebase lihat [Backend Firebase](#backend-firebase).

### Akun contoh

Semua akun memakai password `hobbyswap2026`. Jadwal sewa contoh dibuat relatif terhadap hari ini.

| Nama | Email | NIM | Status | Catatan |
|---|---|---|---|---|
| Gregorian | gregorian@students.usu.ac.id | 220401087 | Terverifikasi | Pemilik 4 barang; ada 3 pengajuan masuk, 1 barang disewa, 1 nonaktif |
| Aulia Putri | aulia@students.usu.ac.id | 220402011 | Belum | Uji alur verifikasi KTM |
| Rizky Nugraha | rizky@students.usu.ac.id | 210401034 | Terverifikasi | Pemilik barang contoh |
| Sarah Manurung | sarah@students.usu.ac.id | 210903052 | Terverifikasi | Pemilik barang contoh |
| Dimas Ramadhan | dimas@students.usu.ac.id | 220503019 | Terverifikasi | Pemilik barang contoh |

### Build rilis

```bash
flutter build apk --release   # hasil: build/app/outputs/flutter-apk/app-release.apk
# Kalau Windows memblokir gen_snapshot x64 (Smart App Control), cukup build untuk HP:
flutter build apk --release --target-platform android-arm,android-arm64
```

APK rilis memakai Firebase sungguhan (`USE_FAKE_DATA=false` bawaan rilis). Untuk APK rilis berisi data contoh: tambahkan `--dart-define=USE_FAKE_DATA=true`. Jangan menambahkan `GROQ_API_KEY` ke APK yang akan dibagikan.

Ikon & splash native dibuat dari `assets/icon/`, `assets/brand/`, dan `assets/splash/`; setelah mengubahnya jalankan `dart run flutter_launcher_icons` dan `dart run flutter_native_splash:create`.

### Cara demo (5 menit)

Jalankan versi debug (`flutter run`) supaya menu **Alat pengembang** di tab Profil tersedia; menu itu disembunyikan di APK rilis. Kalau data sudah terpakai, buka Profil → Alat pengembang → **Reset data contoh**.

1. **Daftar (± 45 detik).** Lewati onboarding → **Daftar**. Isi nama, NIM 9 digit, email `…@students.usu.ac.id`, dan password (huruf + angka) → *Lanjut ke verifikasi KTM*.
2. **Verifikasi (± 45 detik).** Ketuk slot KTM dan selfie (foto contoh) → *Kirim untuk ditinjau* → layar status "sedang ditinjau". Ketuk *Jelajah barang dulu* → tab **Profil** → Alat pengembang → *Simulasikan KTM disetujui*.
3. **Sewa (± 1 menit).** Tab **Beranda** → pilih **Sony A6400** → pilih tanggal mulai & kembali yang tidak dicoret di kalender → *Ajukan Sewa* → tulis pesan singkat → *Kirim pengajuan*.
4. **Pemilik menyetujui (± 1 menit).** Profil → *Keluar* → masuk sebagai pemilik `rizky@students.usu.ac.id` / `hobbyswap2026` → lonceng Beranda menampilkan pengajuan baru → tab **Barang** → kartu *Pengajuan baru menunggu* → *Terima*. Keluar lagi.
5. **Checklist (± 1 menit).** Masuk dengan akun baru tadi → notifikasi "Pengajuanmu disetujui" → tab **Sewaan** → *Checklist serah terima*: centang kelima kondisi, tambahkan minimal 2 foto bukti → *Setujui serah terima*. Pemilik menyetujui otomatis (simulasi ± 2 detik) dan sewa menjadi **Berlangsung**. Buka lagi checklist-nya untuk pengembalian → *Setujui pengembalian* → sewa **Selesai**.
6. **Rating (± 30 detik).** Segmen **Riwayat** → *Beri rating* → pilih bintang, tag, dan cerita singkat → *Kirim ulasan*. Ulasan tampil di profil pemilik.

Jalur singkat tanpa daftar: masuk sebagai `gregorian@students.usu.ac.id` (sudah terverifikasi, punya sewa aktif, pengajuan masuk, dan sewa selesai yang belum dirating). Ikon pesan di Beranda membuka 4 obrolan contoh; kirim pesan dan lawan membalas otomatis dalam 1,5–3 detik.

### Demo dua HP (Firebase sungguhan)

APK rilis (`build/app/outputs/flutter-apk/app-release.apk`) langsung memakai proyek `hobbyswap-44cc9`; data contoh dan alat pengembang tidak ada. Pasang APK yang sama di **HP A** (penyewa) dan **HP B** (pemilik), keduanya terhubung internet.

Persiapan sekali (oleh pemilik proyek):
1. Rules & indeks sudah terpasang (`firebase deploy --only firestore:rules,firestore:indexes --project prod`). Firebase Console → Firestore → **Indexes**: tunggu semua berstatus *Enabled*.
2. (Opsional) Isi data contoh: set `GOOGLE_APPLICATION_CREDENTIALS` ke file service account **di luar repo**, lalu `node tool/seed/seed.mjs --project hobbyswap-44cc9`. Tanpa langkah ini, akun dan barang dibuat sendiri saat demo. Kalau muncul `ENOTFOUND …googleapis.com` (DNS jaringan lokal), jalankan perintah deploy/seed dengan `NODE_OPTIONS="--require ./tool/dns_publik.cjs"`.
3. Jadikan akunmu admin: Console → Firestore → koleksi `admins` → dokumen dengan id = UID akunmu ([docs/firebase/admin.md](docs/firebase/admin.md)).

Alur demo:
1. **Daftar (HP A & HP B).** Daftar dengan email `…@students.usu.ac.id` masing-masing → buka tautan verifikasi di email (cek folder spam) → *Saya sudah verifikasi*.
2. **KTM.** Di kedua HP kirim foto KTM + selfie dari kamera. Di HP admin: Profil → **Tinjau KTM (admin)** → lihat foto → *Setujui*. (Bisa juga lewat Console: `users/{uid}.statusVerifikasi` = `terverifikasi`.) Layar status di HP pengguna berubah sendiri dan notifikasi muncul.
3. **Pasang barang (HP B).** Tab **Barang** → *Tambah barang* → foto dari kamera, isi data, aktifkan *Terima barter* bila perlu → simpan. Barang muncul di Beranda HP A setelah ditarik untuk memuat ulang.
4. **Ajukan sewa (HP A)** → lonceng HP B langsung bertambah → HP B: *Pengajuan masuk* → **Terima**. Pengajuan lain yang bertumpuk tertolak otomatis.
5. **Chat.** Dari detail sewa buka chat; pesan, foto, dan usulan titik COD muncul realtime di kedua HP, lengkap dengan centang dibaca.
6. **Serah terima.** HP B catat pembayaran → kedua HP isi checklist awal (centang + minimal 2 foto) dan setujui → status **Berlangsung**.
7. **Pengembalian & rating.** Checklist akhir di kedua HP → **Selesai** → rating dua arah; rating di profil berubah.
8. **Lainnya:** barter dengan "minta barang lain" (counter), batal di hari H (tercatat di profil), laporan kerusakan dari checklist akhir → terlapor menerima atau banding, laporan bantuan (masuk ke `supportTickets` di Console).
9. **Rules bekerja:** Console → Firestore → **Rules** → *Rules Playground*: coba `update` pada `jadwal/{itemId}` sebagai pengguna biasa → ditolak.

Yang tetap tidak dijamin (untuk tanya jawab, rinciannya di [docs/firebase/aturan-firestore.md](docs/firebase/aturan-firestore.md)):
1. Notifikasi dan pesan sistem bisa tidak terkirim kalau aplikasi klien gagal atau curang (tanpa Cloud Functions).
2. Pengajuan ganda bertumpuk dari orang yang sama, dan pengajuan dengan hari tengah yang terkunci, bisa dibuat (tetapi tidak bisa disetujui).
3. Barang yang masih punya transaksi aktif bisa dihapus lunak oleh klien curang (riwayat tetap utuh).
4. Pembatasan domain email kampus hanya di tingkat data, bukan di Firebase Auth.
5. Tidak ada push notification; pengingat H-1 baru dibuat saat aplikasi penyewa dibuka.
6. **Verifikasi KTM oleh AI berjalan di aplikasi pengguna (simulasi UAS).** Rules mengizinkan pengguna sendiri menulis hasil AI (status *menunggu* → *terverifikasi*/*ditolak*, fungsi `keputusanAiKtm`), jadi pengguna yang memanggil Firestore langsung bisa memverifikasi dirinya sendiri. Untuk produksi: pindahkan pemanggilan AI ke Cloud Functions dan hapus `keputusanAiKtm`. API key Groq juga ikut di APK.
7. Foto disimpan sebagai base64 di Firestore (tanpa Firebase Storage): dikecilkan ke ±800 px dan bisa dibaca semua pengguna yang masuk bila tahu id-nya, kecuali foto KTM/selfie yang privat.

Semuanya bisa ditutup nanti dengan Cloud Functions/Storage (paket Blaze) tanpa mengubah model data.

### Backend Firebase

Backend memakai Firebase Auth + Cloud Firestore langsung dari aplikasi, tanpa server sendiri. Rencana, model data, dan aturan ada di [`docs/firebase/`](docs/firebase/rencana-backend.md); rules di [`firestore.rules`](firestore.rules), indeks di [`firestore.indexes.json`](firestore.indexes.json).

Bawaan `USE_FAKE_DATA`: build debug/profile memakai data contoh (`true`), build **rilis** memakai Firebase (`false`). Keduanya bisa dipaksa dengan `--dart-define=USE_FAKE_DATA=...`. Semua fitur sudah terdaftar di `fiturSiapFirebase` (`lib/core/data/repository_providers.dart`), jadi saat `USE_FAKE_DATA=false` tidak ada fitur yang memakai data contoh. Alat pengembang di Profil (debug saja) dalam mode Firebase hanya berisi "Reset onboarding".

> **AI (Groq):** fitur AI mati kecuali `--dart-define=GROQ_API_KEY=...` sengaja diberikan saat build. Key ikut tertanam di APK dan bisa dibongkar siapa pun yang memegang APK-nya, jadi **APK yang dibuat dengan key tidak boleh dibagikan**. APK untuk dibagikan dibuat tanpa key.

Hapus akun (Firebase): ditolak bila masih ada sewa/pengajuan menunggu, disetujui, atau berlangsung. Bila boleh, profil dan semua barang milik sendiri dihapus lunak (`dihapusPada`), lalu akun Auth dihapus. Firebase mewajibkan login yang baru (±5 menit), jadi pengguna yang sesinya lama diminta keluar dan masuk lagi dulu. NIM tetap tercatat di `nim/{nim}`. Saat keluar atau menghapus akun, cache Firestore di perangkat dikosongkan supaya akun berikutnya di HP yang sama tidak melihat data akun sebelumnya.

Kebutuhan: Node.js LTS, JDK 21 atau lebih baru, dan `firebase-tools` (`npm install -g firebase-tools`, atau pakai yang terpasang di `tool/rules-test` lewat `npx`).

```bash
# Sekali saja: pasang alat Node.
npm --prefix tool/rules-test install
npm --prefix tool/seed install

# 1. Nyalakan emulator (Auth 9099, Firestore 8080, UI http://localhost:4000).
firebase emulators:start --only auth,firestore

# 2. Di terminal lain: isi data contoh (5 akun README, barang, sewa, ulasan, obrolan).
npm --prefix tool/seed run seed:reset

# 3. Jalankan aplikasi terhadap emulator.
#    Emulator Android: host bawaan 10.0.2.2.
#    HP sungguhan: isi IP laptop (satu Wi-Fi) dan izinkan port 9099 & 8080 di firewall.
flutter run --dart-define=USE_FAKE_DATA=false --dart-define=USE_EMULATOR=true
flutter run --dart-define=USE_FAKE_DATA=false --dart-define=USE_EMULATOR=true --dart-define=EMULATOR_HOST=192.168.1.5

# Tes Security Rules (memakai emulator yang sedang jalan, atau menyalakannya sendiri).
npm --prefix tool/rules-test test

# Tes repository Firebase di emulator Android (emulator Firebase harus jalan).
flutter test integration_test -d emulator-5554 --dart-define=USE_EMULATOR=true
```

- Proyek sungguhan: **`hobbyswap-44cc9`** (`lib/firebase_options.dart`, alias `prod` di `.firebaserc`). Dengan `--dart-define=USE_EMULATOR=true`, aplikasi dan tes memakai proyek emulator `demo-hobbyswap` (lihat `lib/core/firebase/bootstrap.dart`), jadi pengembangan dan tes tidak pernah menulis ke proyek sungguhan. Plugin Gradle `google-services` sengaja tidak dipakai: Firebase diinisialisasi dari Dart, dan bila `flutterfire configure` dijalankan ulang, hapus lagi baris plugin yang ditambahkannya di `android/`.
- Deploy rules dan indeks ke proyek sungguhan: `.\tool\rules-test\node_modules\.bin\firebase.cmd deploy --only firestore:rules,firestore:indexes --project prod`. Menjalankan aplikasi terhadap proyek sungguhan: `flutter run --dart-define=USE_FAKE_DATA=false` (tanpa `USE_EMULATOR`).
- Sudah tersambung Firebase: **akun dan verifikasi KTM (B1)**. Masuk memakai email kampus (bukan NIM). Akun baru wajib memverifikasi email sebelum mengirim KTM; di emulator tautannya ada di Emulator UI → Authentication. Lupa password memakai halaman reset bawaan Firebase. KTM ditinjau admin lewat Console: lihat [`docs/firebase/admin.md`](docs/firebase/admin.md).
- **Barang (B2a)** juga sudah di Firestore: Beranda, pencarian, filter, detail, dan Barang Saya. Pencarian mencari awalan kata di judul (kata pertama di server, kata berikutnya, lokasi, dan kategori disaring di klien). Sejak B3a, barang baru juga bisa diajukan sewanya.
- **Favorit (B2b)** tersimpan di `users/{uid}/favorit`, jadi tetap ada setelah aplikasi dibuka ulang atau pindah HP. `test/core/firebase/indeks_firestore_test.dart` memastikan setiap query barang punya indeks di `firestore.indexes.json` (emulator tidak memeriksa indeks).
- **Sewa (B3a–B3c)**: ajukan sewa, Sewaan Saya, Pengajuan Masuk, detail sewa, dan kalender tanggal terkunci sudah di Firestore. Pengajuan yang tanggal mulainya lewat tanpa jawaban ditutup otomatis sebagai "Kedaluwarsa". Menyetujui (mengunci tanggal dan menolak otomatis pengajuan lain yang bertumpuk), menolak dengan alasan, dan membatalkan pengajuan juga sudah (B3b); pengajuan yang tanggalnya sudah terkunci ditolak otomatis saat Pengajuan Masuk dibuka. Pembatalan setelah disetujui (melepas tanggal; hari H tercatat di profil), catat pembayaran COD, catat denda dari snapshot saat disetujui, dan angka ringkasan Profil/Barang Saya dari query agregasi juga sudah (B3c). Barter (B6a) belum: saat `USE_FAKE_DATA=false` tombolnya menampilkan error sampai sesinya selesai. Notifikasi di Aktivitas dan laporan masih memakai data contoh.
- **Checklist serah terima (B4a)**: checklist dibuat dari template kategori saat dibuka, bisa diisi kedua pihak, dan mengubah isi membatalkan persetujuan yang sudah ada. Persetujuan terakhir sekaligus mengubah status sewa (Berlangsung/Selesai) dan status barang (disewa, `jumlahDisewa` + 1) dalam satu transaksi. Pemilik baru bisa menyetujui setelah pembayaran (awal) atau denda (akhir) dicatat. Persetujuan otomatis pihak lawan hanya ada di data contoh.
- **Ulasan (B4b)**: satu ulasan per pihak per sewa selesai (id `{bookingId}_{uid}`), dan rating penerima naik dalam batch yang sama (`totalBintang`, `jumlahUlasan`; rata-rata dihitung di aplikasi). Rules menolak kenaikan rating palsu, tag yang tidak dikenal, dan bintang 1–2 tanpa cerita.
- **Pesan (B5a)**: kotak masuk, ruang obrolan, dan badge belum dibaca realtime lewat `snapshots()`. Satu thread per barang per pasangan (`{itemId}_{uidKecil}_{uidBesar}`). Centang baca diturunkan dari `thread.dibacaSampai`, usulan COD bisa dijawab penerima sekali, dan pesan sistem kejadian sewa ditulis ke thread yang sama. Status "sedang mengetik" dan balasan otomatis hanya ada di data contoh.
- **Notifikasi (B5b)**: lonceng Beranda dan halaman Aktivitas realtime dari `users/{uid}/notifikasi`. Hapus mengisi `dihapusPada` (bisa diurungkan); rules hanya mengizinkan mengubah `sudahDibaca`/`dihapusPada`. Pengingat H-1 ambil, H-1/hari H kembali, dan terlambat dibuat oleh aplikasi penyewa sendiri saat lonceng tampil dan setiap sewa aktifnya berubah (id `ntf-{tipe}-{bookingId}-{tanggal}`, tidak dobel); pada barter, pemilik barang utama juga diingatkan untuk barang tawaran. Tanpa Cloud Functions, pengingat baru muncul setelah aplikasi dibuka.
- **Barter (B6a)**: tawaran barter (`totalHarga` 0, barang tawaran milik pengaju, tanggal kosong di jadwal kedua barang), counter oleh pemilik (minta barang lain milik pengaju → menunggu tanggapan pengaju; pemilik tidak bisa menyetujui/menolak selama itu), dan setujui counter oleh pengaju. Persetujuan (oleh pemilik maupun pengaju) memakai transaksi yang sama: kunci jadwal kedua barang, snapshot denda kedua barang, auto-tolak pengajuan bertumpuk yang boleh dibaca penyetuju; sisanya ditutup auto-tolak susulan. Checklist, denda (`dendaTawaran`), batal, dan ulasan berlaku per barang.
- **Laporan & bantuan (B6b)**: laporan di `laporan/{id}`; `terlihatOleh` = pelapor + terlapor untuk kerusakan/keterlambatan, hanya pelapor untuk perilaku/lainnya (ditinjau admin lewat Console). Semua laporan mulai `menungguTanggapan`; terlapor menerima usulan atau banding, pelapor menandai selesai setelah diterima. Riwayat ditambah lewat `arrayUnion` (rules: tepat satu entri per perubahan); notifikasi `laporanBaru`/`laporanDitanggapi` lewat `KejadianWriter.catatLaporan`. Laporan bantuan masuk ke `supportTickets` (hanya admin yang bisa membaca).
- **Foto (B7a, opsi B: base64 di Firestore, tanpa Firebase Storage)**: `image_picker` mengambil foto dari kamera/galeri dan langsung mengecilkannya (maks. 800 px, JPEG 70). `PenyimpanFoto` menyimpan foto barang/checklist/pesan/laporan di `fotos/{id}` (penanda `foto://{id}`) dan KTM/selfie di `fotoPrivat/{uid}/foto/{id}` (hanya pemilik + admin). Rules membatasi base64 ≤ 450.000 karakter dan foto tidak bisa diubah/dihapus. Foto tampil di form & detail barang, checklist, chat, dan perbandingan foto laporan; data contoh menyimpan foto pilihan di memori. Halaman **Tinjau KTM** (Profil, khusus akun di `admins/{uid}`) menampilkan foto KTM + selfie dengan tombol Setujui/Tolak; cara membuat admin ada di [docs/firebase/admin.md](docs/firebase/admin.md).
- **Kenapa `firebase_options.dart` dan `google-services.json` boleh di-commit**, padahal §9 melarang API key di repositori: isinya identitas proyek Firebase yang memang ikut terbawa di setiap APK, bukan rahasia. Keamanan data dijaga `firestore.rules`, bukan oleh kerahasiaan kunci itu. Yang **tidak pernah** boleh di-commit adalah file service account (sudah diabaikan `.gitignore`).
- Seed ke proyek sungguhan (B7): `GOOGLE_APPLICATION_CREDENTIALS=<path di luar repo> node tool/seed/seed.mjs --project <PROJECT_ID>`. `--reset` di proyek sungguhan wajib ditambah `--yakin`.

## 11. Instruksi untuk Claude Code

- Baca `README.md` dan `DESIGN.md` sebelum mengerjakan apa pun.
- Kerjakan **per milestone berurutan**; jangan melompat ke milestone berikutnya kecuali diminta.
- Tahap ini **UI-first**: sumber data adalah `FakeRepository`, bukan API. Selalu lewat kontrak repository, jangan hardcode data di widget.
- Pakai ulang komponen di `core/widgets`; jangan buat duplikat.
- Setiap layar baru: dukung dark & light, pakai safe area, sediakan state loading/empty/error.
- Jangan menambah package tanpa alasan; sebutkan alasannya saat menambah.
- Setelah mengubah kode, jalankan `flutter analyze` (dan test bila ada), lalu laporkan hasilnya.
- Jika instruksi pengguna bertentangan dengan dokumen ini, ikuti pengguna dan sebutkan konfliknya secara singkat.
