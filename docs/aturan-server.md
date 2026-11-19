# Aturan yang wajib pindah ke server

Aturan bisnis yang sekarang berjalan di repository palsu. Setelah M12, klien tidak bisa dipercaya: semua aturan di sini harus dijalankan server, dan pengecekan di aplikasi hanya untuk tampilan.

**Celah** menandai perilaku yang keliru atau belum dijaga, dari pembacaan kode. **Sudah diperbaiki** berarti sudah benar di repository palsu dan punya tes di `test/features/audit/bug_audit_test.dart`; server tetap wajib menjalankan aturan yang sama.

Lokasi file relatif terhadap `lib/features/`.

## Status sewa dan barter

```mermaid
stateDiagram-v2
    [*] --> menunggu: create atau createBarter
    menunggu --> menunggu: counterBarter
    menunggu --> disetujui: approve atau setujuiCounter
    menunggu --> ditolak: reject atau auto-tolak
    menunggu --> dibatalkan: cancel
    disetujui --> dibatalkan: batalkanSewa
    disetujui --> berlangsung: semua checklist awal beres
    berlangsung --> selesai: semua checklist akhir beres
    ditolak --> [*]
    dibatalkan --> [*]
    selesai --> [*]
```

| Dari | Ke | Pemicu | Yang boleh | Sumber |
|---|---|---|---|---|
| `menunggu` | `disetujui` | `approve` | Pemilik barang, dan `perluTanggapanPengaju = false` | `booking/data/fake_booking_repository.dart:193` |
| `menunggu` | `disetujui` | `setujuiCounter` | Pengaju, dan `perluTanggapanPengaju = true` | `fake_booking_repository.dart:518` |
| `menunggu` | `ditolak` | `reject` (alasan wajib) | Pemilik barang, dan `perluTanggapanPengaju = false` | `fake_booking_repository.dart:264` |
| `menunggu` | `ditolak` | Auto-tolak | Sistem | `fake_booking_repository.dart:237` |
| `menunggu` | `dibatalkan` | `cancel` | Pengaju | `fake_booking_repository.dart:285` |
| `disetujui` | `dibatalkan` | `batalkanSewa` (alasan wajib) | Penyewa atau pemilik | `fake_booking_repository.dart:313` |
| `disetujui` | `berlangsung` | Semua checklist awal disetujui kedua pihak | Sistem | `handover/data/fake_checklist_repository.dart:252` |
| `berlangsung` | `selesai` | Semua checklist akhir disetujui kedua pihak | Sistem | `fake_checklist_repository.dart:252` |

Hanya `disetujui` dan `berlangsung` yang mengunci tanggal (`booking/domain/booking.dart:25`).

**Celah:**
- Pengajuan `menunggu` yang tanggal mulainya sudah lewat tetap bisa disetujui; `_setujui` tidak memeriksa tanggal lampau, dan tidak ada proses yang menutupnya.
- Sewa `disetujui` yang tidak pernah diambil tetap `disetujui` selamanya dan terus mengunci tanggal.

## Jadwal dan pengajuan

Sumber: `booking/domain/booking_rules.dart`, `fake_booking_repository.dart:53` dan `:411`.

1. Tanggal disimpan tanpa jam, rentang inklusif. Lama sewa = selisih hari + 1 (9–11 Okt = 3 hari).
2. Tanggal mulai tidak boleh lampau, tanggal kembali tidak boleh sebelum tanggal mulai, dan lama maksimal 14 hari (`periksaRentang`).
3. Dua rentang bentrok bila berbagi minimal satu hari. Bersebelahan (selesai 11, mulai 12) tidak bentrok (`rentangBertumpuk`).
4. Tanggal terblokir = `rentangTidakTersedia` barang + semua sewa `disetujui`/`berlangsung` yang memuat barang itu, **termasuk sebagai barang tawaran barter** (`_blocked`, `:45`).
5. Pengaju harus terverifikasi, bukan pemilik barang, dan barangnya harus aktif.
6. Tidak boleh ada dua pengajuan `menunggu` yang bertumpuk dari orang yang sama untuk barang yang sama (`:91`).
7. `totalHarga = hargaPerHari × lama sewa`, dihitung server. Nilai dari klien tidak diterima.

## Persetujuan dan auto-tolak

Sumber: `_setujui`, `fake_booking_repository.dart:202`.

1. Saat menyetujui, cek ulang bentrok untuk **semua** barang dalam transaksi itu.
2. Dalam satu proses yang sama: ubah status, kunci tanggal, lalu tolak otomatis semua pengajuan `menunggu` lain yang bertumpuk pada barang-barang itu dengan alasan `Tanggal sudah diambil penyewa lain`.
3. Setiap pengajuan yang ditolak otomatis mendapat notifikasi dan pesan sistem.
4. Hasil `approve` mengembalikan jumlah pengajuan yang ditolak otomatis.

**Wajib di server:** semua ini berjalan dalam satu transaksi database dengan penguncian baris barang (urutkan kunci berdasarkan id, karena barter mengunci dua barang). Di aplikasi aman karena hanya satu pengguna per perangkat; di server dua persetujuan bersamaan bisa menghasilkan sewa ganda.

## Pembatalan

Sumber: `aturanBatal`, `booking.dart:98`; `batalkanSewa`, `fake_booking_repository.dart:313`.

| Kondisi | Hasil |
|---|---|
| `disetujui`, minimal H-1 sebelum tanggal mulai | Boleh, bebas |
| `disetujui`, hari H atau lewat | Boleh, `jumlahBatalMendadak` orang yang membatalkan +1 |
| `berlangsung`, `selesai`, `ditolak`, `dibatalkan` | Ditolak |

- Alasan wajib. Simpan `dibatalkanOleh` dan `alasanBatal`.
- Hanya pihak dalam sewa yang boleh membatalkan. Pihak lain mendapat notifikasi dan pesan sistem.
- Tanggalnya otomatis terbuka lagi.
- Hari H dihitung di server memakai zona waktu kampus (WIB), bukan jam ponsel.

## Pembayaran COD

Sumber: `catatPembayaran`, `fake_booking_repository.dart:353`; `syaratPemilik`, `fake_checklist_repository.dart:186`.

1. Hanya pemilik barang yang mencatat pembayaran, pada status `disetujui` atau `berlangsung`.
2. Barter tidak memakai pembayaran: permintaannya ditolak, `totalHarga = 0`.
3. Pemilik tidak boleh menyetujui checklist awal sebelum `statusBayar = lunas`. Barter dikecualikan.
4. Peminjam tetap boleh menyetujui lebih dulu.

5. Status `lunas` tidak bisa kembali ke `belum` setelah checklist awal disetujui kedua pihak (status `berlangsung`). Sebelum itu masih boleh diubah. **Sudah diperbaiki.**

**Celah:** bila pemilik sudah menyetujui lalu membalik `lunas` lewat API, peminjam masih bisa menyelesaikan serah terima. Tampilan menutup jalan ini, tapi server harus membatalkan persetujuan pemilik atau menolak perubahannya.

## Denda keterlambatan

Sumber: `hitungDenda`, `booking_rules.dart:86`; `catatDenda`, `fake_booking_repository.dart:377`; `syaratPemilik`.

1. Denda = hari lewat tanggal kembali × `dendaPerHari`. Tidak terlambat = 0.
2. Dihitung server terhadap hari ini. Nilai dari klien tidak diterima.
3. Hanya pemilik barang itu yang mencatat. Barang tawaran barter dicatat pengaju dan disimpan di `dendaTawaran`; barang utama di `dendaTerlambat`.
4. Pemilik tidak boleh menyetujui checklist akhir bila denda yang tercatat kurang dari denda hari ini. Kalau hari berganti sebelum disetujui, denda perlu dikonfirmasi lagi.
5. Saran 50% harga, dibulatkan ke Rp500 (`saranDenda`), hanya bantuan di form.

**Celah:**
- `catatDenda` tidak memeriksa status sewa.
- `dendaPerHari` dibaca langsung dari barang, jadi mengubah barang saat disewa mengubah denda. Salin ke sewa saat disetujui.

## Barter

Sumber: `fake_booking_repository.dart:411`–`:533`; README "Aturan transaksi".

1. Barang tujuan harus aktif, `bisaBarter = true`, dan bukan milik pengaju.
2. Barang tawaran harus aktif dan milik pengaju.
3. Tanggal harus kosong di **kedua** barang, baik saat diajukan maupun saat disetujui.
4. `counterBarter`: hanya pemilik, hanya barter `menunggu`. Barang baru harus aktif, milik pengaju, berbeda dari yang sekarang, dan kosong di tanggal itu. Hasilnya `perluTanggapanPengaju = true`.
5. Selama `perluTanggapanPengaju = true`, pemilik tidak bisa `approve`, `reject`, atau `counter`.
6. `setujuiCounter` langsung menyepakati barter. Pengaju yang tidak setuju memakai `cancel`.
7. Pengaju dan pemilik sama-sama melihat barter yang sudah disepakati di Sewaan (`:148`).

**Celah:**
- **Sudah diperbaiki:** `create` dan `update` menyimpan `bisaBarter` dan `minatBarter`.
- **Sudah diperbaiki:** barang pemilik maupun barang tawaran dalam barter `menunggu`, `disetujui`, atau `berlangsung` tidak bisa dihapus. Server harus memeriksa `item_id` dan `item_tawaran_id`.

## Checklist serah terima

Sumber: `fake_checklist_repository.dart`; `periksaChecklist`, `handover/domain/handover_checklist.dart:68`.

1. Dibuat dari template 5 item sesuai kategori barang. Barter punya checklist terpisah per barang.
2. Tahap awal terbuka mulai `disetujui`. Tahap akhir terbuka mulai `berlangsung`.
3. Syarat menyetujui: minimal 2 foto, dan item yang tidak dicentang harus dijelaskan di catatan.
4. Yang boleh menyetujui: pemilik atau peminjam barang itu. Untuk barang tawaran, pemilik = pengaju dan peminjam = pemilik barang utama.
5. Checklist yang sudah disetujui kedua pihak tidak bisa diubah.
6. Status berubah hanya bila **semua** checklist tahap itu beres (`_tahapBeres`, `:229`): sewa satu checklist, barter dua.
7. Notifikasi "giliranmu" ke pihak lain setelah satu pihak menyetujui. Pesan sistem saat status berubah.

**Hapus di server:** persetujuan otomatis lawan (`autoApproveDelay`, `:168`) dan `_lengkapiSyaratPemilik` (`:208`) hanya simulasi.

**Celah:**
- **Sudah diperbaiki:** checklist terkunci setelah kedua pihak setuju. Bila baru satu pihak setuju lalu isinya berubah, persetujuannya batal dan pihak itu menerima notifikasi "Checklist diubah, cek dan setujui ulang".
- `save` dan `get` tidak memeriksa pihak sewa maupun tahap; hanya `approve` yang memeriksa. Klien juga bisa mengubah label item. Server hanya menerima `dicek`, `foto`, dan `catatan`.

## Ulasan dan rating

Sumber: `review/data/fake_review_repository.dart`; `ratingBaru`, `review/domain/review.dart:84`.

1. Hanya pihak dalam sewa, dan hanya saat `selesai`.
2. Satu ulasan per orang per sewa.
3. Bintang 1–5. Bintang 1–2 wajib cerita minimal 10 karakter.
4. Peran dan penerima ditentukan server dari siapa yang menulis.
5. Setiap ulasan memperbarui `rating` dan `jumlahUlasan` penerima, dalam transaksi yang sama.
6. Rata-rata dibulatkan 2 desimal. Di server, hitung dengan `AVG` dari tabel, bukan menambah nilai lama, supaya tidak meleset.
7. Notifikasi `ulasanBaru` ke penerima.

**Celah:**
- Tag tidak divalidasi. Server harus memeriksa daftar yang diizinkan per peran, plus tag barter untuk barter.
- Ulasan barter selalu memakai barang utama sebagai `itemId`, termasuk saat menilai pengaju. Perlu diputuskan apakah ulasan itu boleh tampil di barang utama.

## Barang

Sumber: `fake_item_repository.dart`; `item/domain/item_filter.dart`; `lib/core/utils/validators.dart`.

1. Membuat barang wajib terverifikasi. Mengubah, menonaktifkan, dan menghapus hanya untuk pemiliknya.
2. Judul 3–60 karakter, deskripsi 20–500, harga Rp5.000–Rp1.000.000 per hari, denda 0–Rp1.000.000, lokasi wajib.
3. Tidak bisa dihapus bila masih ada sewa `menunggu`, `disetujui`, atau `berlangsung`.
4. `GET /items` tidak memuat barang nonaktif maupun milik sendiri.
5. Filter dan urutan (`applyItemFilter`) dijalankan di server: terpopuler, termurah, rating pemilik tertinggi; tie-break `jumlahDisewa`.
6. `ItemStatus` dihitung: `nonaktif` > `disewa`/`dibarter` (sewa berlangsung yang mencakup hari ini) > `tersedia` (`statusBarang`, `booking.dart:131`).

**Celah:**
- `jumlahDisewa` tidak pernah bertambah di aplikasi, jadi urutan Terpopuler hanya mengikuti data contoh. Server harus menaikkannya saat sewa selesai.
- Barang bisa diubah atau dinonaktifkan saat ada sewa aktif. Perlu keputusan: sewa yang sudah disetujui tetap jalan, dengan harga dan denda yang sudah disalin.
- Menghapus barang yang punya riwayat membuat riwayat sewa hilang (`_detail` membalas `null`, `fake_booking_repository.dart:123`). Gunakan hapus lunak.
- `rentangTidakTersedia` tidak punya form maupun method untuk mengubahnya.

## Akun dan verifikasi

Sumber: `auth/data/fake_auth_repository.dart`, `verification/data/fake_verification_repository.dart`, `validators.dart`.

1. Email harus `@students.usu.ac.id`, NIM 9 digit, keduanya unik. Email disimpan huruf kecil.
2. Password minimal 8 karakter, ada huruf dan angka. Disimpan sebagai hash; sekarang masih teks biasa di data contoh.
3. Nama 3–40 karakter, bio maksimal 120. NIM dan email tidak bisa diubah lewat `updateProfile`.
4. Login gagal memakai satu pesan yang sama untuk akun tidak ada dan password salah.
5. Lupa password tidak boleh memberi tahu apakah email terdaftar.
6. Aksi yang butuh akun terverifikasi: ajukan sewa, ajukan barter, sewakan barang. `requireVerified()` di aplikasi hanya untuk tampilan.

**Celah:**
- Validasi email, NIM, dan password saat daftar hanya ada di form; `register` di repository tidak memeriksanya.
- **Sudah diperbaiki:** reset password memakai token sekali pakai. Server juga perlu masa berlaku dan menyimpan hash token. Login Google di luar cakupan MVP.
- `hapusAkun` hanya menghapus akun (`fake_auth_repository.dart:133`), tanpa memeriksa sewa aktif, dan barang serta riwayatnya jadi yatim. Padahal layar berjanji barang tidak tampil lagi dan catatan transaksi disimpan seperlunya (`profile/presentation/hapus_akun_page.dart:19`).
- Status verifikasi tidak punya hasil "ditolak". Perlu ditambah beserta alasannya.
- Verifikasi hanya mengubah status: foto tidak dikirim ke mana pun, dan belum ada peninjau.

## Pesan

Sumber: `chat/data/fake_chat_repository.dart`, `lib/data/fake/fake_chat_store.dart`.

1. Satu thread per pasangan user + barang, tidak pernah ganda. Tidak bisa membuka thread dengan diri sendiri.
2. Hanya peserta yang bisa membaca dan mengirim.
3. Klien tidak bisa mengirim pesan `sistem`. Pesan teks tidak boleh kosong.
4. `unreadCount` naik untuk lawan, atau untuk semua kecuali pemicu pada pesan sistem. `markRead` menolkan milik pembaca dan mengisi `readAt`.
5. `totalUnread` tidak menghitung thread yang dibisukan.
6. Usulan COD hanya dijawab penerima, sekali saja.
7. Pesan sistem dibuat server saat pengajuan dikirim, disetujui, ditolak, dibatalkan, serah terima, pengembalian, dan kejadian barter (`KejadianSewa`).
8. `bookingId` thread menunjuk sewa terbaru pasangan itu untuk barang tersebut.

**Hapus di server:** balasan otomatis (`AutoBalas`, `balasanOtomatis`) hanya simulasi.

**Celah:** `messages`, `typing`, `markRead`, dan `setMuted` tidak memeriksa kepesertaan.

## Laporan

Sumber: `laporan/data/fake_laporan_repository.dart`.

1. Deskripsi 20–500 karakter. Tidak bisa melaporkan diri sendiri.
2. `kerusakan` wajib menyebut item bermasalah. `kerusakan` dan `keterlambatan` wajib punya usulan. `gantiRugi` wajib punya nominal positif.
3. `perilaku` dan `lainnya` langsung ke tim, usulannya dibuang, dan hanya terlihat oleh pelapor.
4. Terlapor hanya melihat laporan terkait sewa.
5. Transisi: `menungguTanggapan` → `diterima` atau `dibanding` oleh terlapor; `diterima` → `selesai` oleh pelapor.
6. Setiap perubahan menambah `riwayat` dan mengirim notifikasi ke pihak lain.

**Celah:**
- `kirim` tidak memeriksa bahwa `bookingId` ada, bahwa pelapor dan terlapor adalah pihak sewa itu, atau status sewanya. Server wajib memeriksa.
- `dibanding` dan laporan perilaku tidak punya kelanjutan: belum ada peran admin.
- Tidak ada batas laporan per orang atau per sewa.

## Notifikasi dan pengingat

Sumber: `lib/data/fake/fake_notification_store.dart:88`, `hitungPengingat` di `activity/domain/notification_item.dart:48`, dan pemanggilan `kirim` di repository.

1. Notifikasi dibuat server dari kejadian. Tidak ada endpoint untuk membuat notifikasi bebas.
2. Hanya pemilik notifikasi yang bisa membaca, menandai, menghapus, dan memulihkan.
3. Pengingat harian (sekarang dihitung saat provider dibuat di perangkat), jadi tugas terjadwal server pukul 07.00 WIB:
   - H-1 ambil (`disetujui`)
   - H-1 dan hari H kembali (`berlangsung`)
   - Terlambat, setiap hari (`berlangsung`, lewat tanggal kembali)
4. Satu pengingat per sewa per tipe per hari. Pakai kunci unik seperti id `ntf-{tipe}-{booking}-{tanggal}` sekarang.

**Celah:**
- `markRead`, `delete`, dan `restore` tidak memeriksa pemilik.
- Pengingat hanya untuk penyewa. Pada barter, pemilik barang utama juga meminjam tapi tidak mendapat pengingat.

## Lainnya

| Aturan | Sumber | Catatan |
|---|---|---|
| Statistik pemilik: pendapatan = `totalHarga` sewa `disetujui`/`berlangsung`/`selesai` yang mulai bulan ini; disewakan = jumlah `selesai` | `booking/domain/owner_stats.dart` | Boleh tetap di klien selama daftar sewa lengkap. Perlu endpoint sendiri kalau daftar sudah berhalaman |
| Favorit per user; barang yang sudah hilang tidak ditampilkan | `favorit/data/favorit_providers.dart` | |
| Id dibuat server | `bkg-...`, `usr-...` | Sekarang berdasarkan jumlah data, sehingga bisa bentrok. Pakai UUID |
| Waktu "hari ini" dari server | `clockProvider`, `_now` | Semua aturan tanggal memakai WIB |
| Panggilan AI lewat server | `AiRepository`, `lib/core/ai/groq_client.dart` | Bila dibangun dengan `GROQ_API_KEY`, key ikut di APK. Saring dan batasi per user |
| Data orang lain tanpa email dan NIM | `PublicUser` | Semua respons yang memuat orang lain memakai bentuk ini |
| Angka ringkasan dari semua data | `RingkasanSewa` | Layar hanya memuat sebagian daftar, jadi jumlah harus dari server |
