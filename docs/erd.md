# ERD HobbySwap (usulan)

Diturunkan dari model Dart di `lib/features/*/domain/`. Daftar di dalam model (`daftarFoto`, `riwayat`, `unreadCount`, dan lainnya) dipecah jadi tabel sendiri. Tabel bertanda "tambahan" belum punya model di aplikasi, tapi dibutuhkan server.

Tipe ditulis umum supaya cocok untuk MySQL maupun PostgreSQL (README belum memilih salah satunya).

```mermaid
erDiagram
    users ||--o{ items : memiliki
    users ||--o{ bookings : mengajukan
    users ||--o{ verification_submissions : mengirim
    users ||--o{ notifications : menerima
    users ||--o{ favorites : menandai
    users ||--o{ reviews : menulis
    users ||--o{ reviews : dinilai
    users ||--o{ laporan : melapor
    users ||--o{ laporan : dilaporkan
    users ||--o{ chat_thread_participants : ikut
    users ||--o{ chat_messages : mengirim
    users ||--o{ support_tickets : membuat
    users ||--o{ refresh_tokens : punya
    users ||--o{ password_reset_tokens : punya

    items ||--o{ item_photos : punya
    items ||--o{ item_minat_barter : mencari
    items ||--o{ item_unavailable_ranges : diblokir
    items ||--o{ bookings : disewa
    items |o--o{ bookings : ditawarkan
    items ||--o{ favorites : difavoritkan
    items ||--o{ chat_threads : dibahas
    items ||--o{ handover_checklists : dicek
    items ||--o{ reviews : terkait

    bookings ||--o{ handover_checklists : punya
    bookings ||--o{ reviews : dinilai
    bookings |o--o{ chat_threads : terkait
    bookings |o--o{ laporan : terkait

    handover_checklists ||--|{ kondisi_items : berisi

    chat_threads ||--|{ chat_thread_participants : diikuti
    chat_threads ||--o{ chat_messages : berisi

    laporan ||--o{ laporan_item_bermasalah : menyebut
    laporan ||--o{ laporan_foto_bukti : melampirkan
    laporan ||--|{ laporan_riwayat : mencatat

    reviews ||--o{ review_tags : berlabel

    users {
        varchar id PK
        varchar nama
        char nim UK "9 digit"
        varchar email UK "students.usu.ac.id"
        varchar password_hash "tambahan"
        varchar role "tambahan user atau admin"
        varchar foto_profil "nullable"
        varchar fakultas "nullable"
        varchar prodi "nullable"
        varchar bio "nullable maks 120"
        varchar warna_avatar "enum WarnaAvatar"
        varchar status_verifikasi "enum StatusVerifikasi"
        decimal rating "turunan dari reviews"
        int jumlah_ulasan "turunan dari reviews"
        int jumlah_batal_mendadak
        timestamp dihapus_pada "tambahan nullable"
    }

    verification_submissions {
        varchar id PK
        varchar user_id FK
        varchar ktm_path "privat"
        varchar selfie_path "privat"
        varchar status "enum StatusPengajuanKtm"
        varchar alasan_tolak "nullable"
        varchar ditinjau_oleh FK "nullable"
        timestamp dikirim_pada
        timestamp ditinjau_pada "nullable"
    }

    items {
        varchar id PK
        varchar owner_id FK
        varchar judul "3 sampai 60"
        text deskripsi "20 sampai 500"
        varchar kategori "enum Kategori"
        int harga_per_hari "5000 sampai 1000000"
        varchar lokasi_kampus
        int jumlah_disewa
        boolean aktif
        int denda_per_hari "0 berarti tanpa denda"
        boolean bisa_barter
        timestamp dihapus_pada "tambahan nullable"
    }

    item_photos {
        varchar item_id PK,FK
        int urutan PK
        varchar url
    }

    item_minat_barter {
        varchar item_id PK,FK
        varchar kategori PK "enum Kategori"
    }

    item_unavailable_ranges {
        varchar id PK
        varchar item_id FK
        date mulai
        date selesai
    }

    bookings {
        varchar id PK
        varchar item_id FK
        varchar penyewa_id FK
        date tanggal_mulai
        date tanggal_kembali
        int total_harga "0 untuk barter"
        varchar status "enum StatusBooking"
        text pesan "nullable"
        timestamp dibuat_pada
        varchar alasan_tolak "nullable"
        varchar status_bayar "enum StatusBayar"
        varchar metode_bayar "enum MetodeBayar nullable"
        timestamp dibayar_pada "nullable"
        int denda_terlambat
        varchar dibatalkan_oleh FK "nullable"
        varchar alasan_batal "nullable"
        varchar jenis "enum JenisTransaksi"
        varchar item_tawaran_id FK "nullable"
        boolean perlu_tanggapan_pengaju
        int denda_tawaran
        int denda_per_hari_snapshot "tambahan"
        int denda_tawaran_per_hari_snapshot "tambahan"
    }

    handover_checklists {
        varchar id PK
        varchar booking_id FK
        varchar tahap "enum TahapChecklist"
        varchar item_id FK "selalu terisi di server"
        boolean disetujui_pemilik
        boolean disetujui_penyewa
        text catatan "nullable"
        timestamp disetujui_pemilik_pada "nullable"
        timestamp disetujui_penyewa_pada "nullable"
    }

    kondisi_items {
        varchar checklist_id PK,FK
        int urutan PK
        varchar label
        boolean dicek
        varchar foto "nullable"
    }

    reviews {
        varchar id PK
        varchar booking_id FK
        varchar dari_user_id FK
        varchar ke_user_id FK
        varchar item_id FK
        varchar peran "enum PeranUlasan"
        int bintang "1 sampai 5"
        text teks
        timestamp tanggal
    }

    review_tags {
        varchar review_id PK,FK
        varchar tag PK
    }

    notifications {
        varchar id PK
        varchar user_id FK
        varchar tipe "enum TipeNotifikasi"
        varchar judul
        text isi
        timestamp tanggal
        boolean sudah_dibaca
        varchar tautan "nullable"
        varchar kunci_unik UK "tambahan nullable anti dobel pengingat"
        timestamp dihapus_pada "tambahan nullable"
    }

    favorites {
        varchar user_id PK,FK
        varchar item_id PK,FK
        timestamp ditandai_pada "tambahan"
    }

    chat_threads {
        varchar id PK
        varchar item_id FK
        varchar booking_id FK "nullable"
        timestamp last_message_at
    }

    chat_thread_participants {
        varchar thread_id PK,FK
        varchar user_id PK,FK
        int unread_count
        boolean muted
    }

    chat_messages {
        varchar id PK
        varchar thread_id FK
        varchar sender_id FK "nullable berarti sistem"
        varchar tipe "enum TipePesan"
        text isi
        json payload
        timestamp sent_at
        timestamp read_at "nullable"
    }

    laporan {
        varchar id PK
        varchar booking_id FK "nullable"
        varchar pelapor_id FK
        varchar terlapor_id FK
        varchar jenis "enum JenisLaporan"
        text deskripsi "20 sampai 500"
        varchar usulan "enum UsulanPenyelesaian nullable"
        int nominal "nullable"
        varchar status "enum StatusLaporan"
        timestamp dibuat_pada
    }

    laporan_item_bermasalah {
        varchar laporan_id PK,FK
        varchar label PK
    }

    laporan_foto_bukti {
        varchar laporan_id PK,FK
        int urutan PK
        varchar url
    }

    laporan_riwayat {
        varchar id PK
        varchar laporan_id FK
        timestamp waktu
        varchar judul
        text isi "nullable"
        varchar oleh_user_id FK "nullable"
    }

    support_tickets {
        varchar id PK
        varchar user_id FK
        varchar kategori "enum KategoriLaporan"
        text deskripsi
        timestamp dibuat_pada
    }

    refresh_tokens {
        varchar id PK
        varchar user_id FK
        varchar token_hash UK
        timestamp kedaluwarsa_pada
        timestamp dicabut_pada "nullable"
    }

    password_reset_tokens {
        varchar id PK
        varchar user_id FK
        varchar token_hash UK
        timestamp kedaluwarsa_pada
        timestamp dipakai_pada "nullable"
    }
```

## Enum

Simpan sebagai teks (nama enum), bukan angka urutan, supaya menambah nilai tidak merusak data lama.

| Enum | Nilai | Sumber |
|---|---|---|
| `StatusVerifikasi` | `belum`, `menunggu`, `terverifikasi` | `auth/domain/user.dart` |
| `WarnaAvatar` | `hijau`, `pinus`, `biru`, `ungu`, `coklat`, `bata` | `auth/domain/user.dart` |
| `Kategori` | `kamera`, `camping`, `olahraga`, `musik`, `game`, `lainnya` | `item/domain/kategori.dart` |
| `StatusBooking` | `menunggu`, `disetujui`, `ditolak`, `berlangsung`, `selesai`, `dibatalkan` | `booking/domain/booking.dart` |
| `JenisTransaksi` | `sewa`, `barter` | `booking/domain/booking.dart` |
| `StatusBayar` | `belum`, `lunas` | `booking/domain/booking.dart` |
| `MetodeBayar` | `tunai`, `transfer` | `booking/domain/booking.dart` |
| `TahapChecklist` | `awal`, `akhir` | `handover/domain/handover_checklist.dart` |
| `PeranUlasan` | `penyewaMenilaiPemilik`, `pemilikMenilaiPenyewa` | `review/domain/review.dart` |
| `TipeNotifikasi` | `pengajuanBaru`, `pengajuanDisetujui`, `pengajuanDitolak`, `pengingatAmbil`, `pengingatKembali`, `terlambat`, `giliranChecklist`, `ulasanBaru`, `verifikasiDisetujui`, `sewaDibatalkan`, `barterDiminta`, `laporanBaru`, `laporanDitanggapi` | `activity/domain/notification_item.dart` |
| `TipePesan` | `teks`, `foto`, `lokasiCod`, `sistem` | `chat/domain/chat_message.dart` |
| `KejadianSewa` (di `payload.kejadian`) | `dikirim`, `disetujui`, `ditolak`, `serahTerima`, `pengembalian`, `dibatalkan`, `barterDikirim`, `barterDiminta`, `barterDisetujui` | `chat/domain/chat_message.dart` |
| `StatusCod` (di `payload.status`) | `menunggu`, `disetujui`, `usulLain` | `chat/domain/chat_message.dart` |
| `JenisLaporan` | `kerusakan`, `keterlambatan`, `perilaku`, `lainnya` | `laporan/domain/laporan.dart` |
| `UsulanPenyelesaian` | `perbaikanPenyewa`, `gantiRugi`, `diskusi` | `laporan/domain/laporan.dart` |
| `StatusLaporan` | `menungguTanggapan`, `diterima`, `dibanding`, `selesai` | `laporan/domain/laporan.dart` |
| `KategoriLaporan` | `akun`, `sewa`, `barang`, `aplikasiError`, `lainnya` | `support/domain/support_repository.dart` |
| `StatusPengajuanKtm` (tambahan) | `menunggu`, `disetujui`, `ditolak` | Belum ada di aplikasi |

`ItemStatus` (`tersedia`, `disewa`, `dibarter`, `nonaktif`) sengaja tidak disimpan: dihitung dari `items.aktif` dan sewa yang sedang berlangsung, lalu dikirim di `ItemListingDto`.

## Batasan yang tidak terlihat di diagram

| Tabel | Batasan |
|---|---|
| `bookings` | `tanggal_kembali >= tanggal_mulai`, lama maksimal 14 hari |
| `bookings` | `jenis = barter` berarti `item_tawaran_id` terisi dan `total_harga = 0` |
| `handover_checklists` | Unik `(booking_id, tahap, item_id)` |
| `reviews` | Unik `(booking_id, dari_user_id)`; `bintang` 1 sampai 5 |
| `chat_threads` | Satu thread per pasangan user + barang; dijaga service karena peserta ada di tabel lain |
| `chat_thread_participants` | Tepat dua peserta per thread |
| `laporan` | `nominal` terisi dan positif bila `usulan = gantiRugi` |
| `favorites` | Primary key `(user_id, item_id)` |

## Beda dengan model Dart

| Hal | Di aplikasi | Usulan di server |
|---|---|---|
| Barang utama di checklist | `itemId = null` | `item_id` selalu terisi; API memetakan `null` ke barang utama supaya klien tidak berubah |
| Foto dan label | `List<String>` di dalam model | Tabel anak |
| `unreadCount`, `muted` | `Map` per user di `ChatThread` | Kolom di `chat_thread_participants`; API menyusun ulang jadi `Map` |
| `participantIds` | `List<String>` | Baris di `chat_thread_participants` |
| Kategori | Enum `Kategori` | Tetap enum; entitas `Category` di README §6 tidak punya model |
| Favorit | Disimpan di perangkat | Tabel `favorites` |
| Data pengguna lain | `PublicUser` tanpa `nim` dan `email` | Disusun dari `users`; bukan tabel sendiri. `User` lengkap hanya untuk akun yang sedang masuk |
| Ringkasan sewa | `RingkasanSewa` | Dihitung saat diminta, tidak disimpan |
| Halaman daftar | `Page<T>` | Bukan tabel. Tambahkan indeks untuk kolom urutan: `bookings.dibuat_pada`, `notifications.tanggal`, `chat_messages.sent_at`, `chat_threads.last_message_at`, `laporan.dibuat_pada`, `reviews.tanggal` |
| Reset password | Token sekali pakai di memori | `password_reset_tokens`; simpan hash-nya saja |
| Login Google | Tidak ada | Di luar cakupan MVP, jadi tidak ada kolom id Google |
| Denda per hari | Dibaca langsung dari barang saat dihitung | Disalin ke `bookings` saat disetujui |
