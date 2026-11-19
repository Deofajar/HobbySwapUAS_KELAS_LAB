# Rencana backend Firebase (M12, UAS)

Target: aplikasi tersambung Firebase Auth + Cloud Firestore, tanpa server dan tanpa Cloud Functions, siap didemokan di dua HP.

- **Tenggat:** Kamis, 10 Desember 2026 (3 minggu dari 19 November).
- **Tim:** deofajar, jeconia, gregorian.
- **Dokumen acuan:** [`model-firestore.md`](model-firestore.md), [`aturan-firestore.md`](aturan-firestore.md), [`/firestore.rules`](../../firestore.rules).

## Keputusan yang masih perlu diisi

| # | Keputusan | Pilihan | Saran |
|---|---|---|---|
| 1 | Id proyek Firebase | `<PROJECT_ID>` | Ganti semua `<PROJECT_ID>` di prompt |
| 2 | Foto (KTM, barang, checklist, chat, laporan) | **A.** Firebase Storage. Sejak 3 Februari 2026 wajib paket **Blaze** (perlu kartu/akun penagihan; pemakaian kecil tetap gratis). **B.** Foto dikompres lalu disimpan base64 di Firestore (tetap paket Spark, gratis, cukup untuk demo). **C.** Tetap simulasi | A kalau ada yang bisa memasang penagihan + budget alert. Kalau tidak, B. Putuskan sebelum B7; B0–B6 tidak bergantung pada pilihan ini |
| 3 | Admin peninjau KTM | **Console:** anggota tim membuka Firestore Console dan mengubah `users/{uid}.statusVerifikasi`. **Halaman admin di aplikasi** untuk akun yang punya dokumen `admins/{uid}` | Console (tanpa kode). Halaman admin hanya kalau memilih foto B, karena foto base64 tidak bisa dilihat di Console |
| 4 | Masuk pakai NIM | README menyebut "email kampus/NIM". Tanpa server, NIM → email harus dibaca **sebelum** login, artinya daftar NIM–email terbuka untuk siapa saja | Masuk pakai **email saja** |
| 5 | Wajib verifikasi email sebelum KTM | Ya / tidak | Ya. Itu satu-satunya bukti pemilik email kampus. Akun seed sudah ditandai terverifikasi. Ingatkan pengguna untuk cek folder spam |

## Jadwal dan pembagian

| Milestone | Isi | PJ | Tanggal | Butuh |
|---|---|---|---|---|
| Persiapan | Langkah manual di Console (di bawah) | gregorian | Kam 19 – Jum 20 Nov | |
| **B0** Fondasi | FlutterFire, emulator, helper, rules terkompilasi, tes rules, seed | gregorian | Kam 19 – Sab 21 Nov | Persiapan |
| **B1** Akun & verifikasi | Daftar, masuk, sesi, profil, lupa password, KTM, status ditolak | deofajar | Min 22 – Rab 25 Nov | B0 |
| **B2** Barang & favorit | Barang, jadwal, pencarian, paging, `PublicUser`, favorit | jeconia | Min 22 – Rab 25 Nov | B0 |
| **B3** Sewa | Ajukan, setujui + auto-tolak, tolak, batal, bayar, denda, ringkasan | gregorian | Min 22 – Sab 28 Nov | B0 (pakai barang dari seed) |
| **B4** Checklist & ulasan | Checklist, transisi status, rating | deofajar | Kam 26 Nov – Sel 1 Des | B1, B3 |
| **B5** Pesan & notifikasi | Chat realtime, notifikasi, pengingat | jeconia | Kam 26 Nov – Rab 2 Des | B2 |
| **B6** Barter & laporan | Barter, counter, laporan, bantuan | gregorian | Min 29 Nov – Kam 3 Des | B3, B4 |
| **B7** Foto & rilis | Foto (keputusan 2), AI dimatikan, deploy, APK, uji demo | semua | Kam 3 – Sen 7 Des | B1–B6 |
| Cadangan | Uji demo di dua HP, perbaikan | semua | Sel 8 – Kam 10 Des | |

Seed B0 membuat data di semua status (sewa menunggu, disetujui, berlangsung, selesai, thread chat), jadi B3, B4, dan B5 bisa mulai tanpa menunggu milestone lain selesai.

## Alur kerja tim

- Satu branch per milestone (`be/b1-akun`, `be/b2-barang`, ...), PR ke `main`, satu anggota lain me-review.
- Urutan merge: B0 → B1/B2/B3 → B4/B5/B6 → B7.
- `firestore.rules` sudah dibagi per **BAGIAN**. Setiap milestone hanya mengubah bagiannya sendiri, supaya konflik merge kecil.
- Sebelum merge: `flutter analyze`, `flutter test`, dan `npm test` di `tool/rules-test` harus bersih.
- `repository_providers.dart` memakai daftar fitur yang sudah siap Firebase (dibuat di B0). Setiap milestone menambahkan fiturnya sendiri.
- **Jangan pernah commit** file service account. `firebase_options.dart` dan `google-services.json` boleh di-commit: isinya identitas proyek, bukan rahasia, karena keamanan dijaga rules. (Ini sedikit berbeda dari README §9 "tidak ada API key di repositori"; sebutkan alasannya di README.)

## Persiapan manual (sebelum B0)

Dikerjakan manusia di Firebase Console dan terminal, bukan Claude Code.

1. **Authentication** → Sign-in method → aktifkan **Email/Password**. Di Settings, pastikan **Email enumeration protection** aktif. Di Templates, ubah email verifikasi dan reset password ke bahasa Indonesia.
2. **Firestore Database** → Create database → mode production → lokasi **`asia-southeast2` (Jakarta)**. Lokasi tidak bisa diubah setelah dibuat.
3. **Project settings → Users and permissions** → tambahkan ketiga anggota tim (mereka sekaligus admin peninjau KTM).
4. Setiap anggota: pasang Node.js LTS dan JDK (versi minimal akan diberi tahu `firebase-tools`), lalu:
   ```bash
   npm install -g firebase-tools
   firebase login
   dart pub global activate flutterfire_cli
   ```
5. Satu orang saja: **Project settings → Service accounts → Generate new private key**. Simpan **di luar folder repo**. Hanya dipakai untuk mengisi data contoh ke proyek sungguhan di B7.
6. Bila memilih foto A: upgrade ke **Blaze**, lalu buat **budget alert** kecil di Google Cloud Billing.

## Meninjau KTM lewat Console

1. Firestore → `users` → cari dokumen dengan `statusVerifikasi = menunggu`.
2. Buka `verifikasi/{uid}` untuk melihat path foto. Foto A: buka di Storage Console. Foto B: pakai halaman admin.
3. Ubah `users/{uid}.statusVerifikasi` menjadi `terverifikasi`, atau `ditolak` dan isi `alasanTolakKtm`.
4. Aplikasi pengguna menangkap perubahannya lewat listener dan membuat notifikasi sendiri.

---

## Prompt untuk Claude Code

Setiap prompt = **Pembuka bersama** + **Prompt milestone**. Tempel keduanya sekaligus di sesi baru Claude Code, dari branch milestone tersebut.

### Pembuka bersama

```text
Konteks: repo HobbySwap (Flutter). Frontend UI-first sudah selesai dengan repository palsu. Kita sedang memasang backend Firebase (Auth + Cloud Firestore) yang dipanggil langsung dari Flutter, tanpa server sendiri dan tanpa Cloud Functions. Proyek Firebase: <PROJECT_ID>.

Baca dulu: README.md, DESIGN.md, docs/firebase/model-firestore.md, docs/firebase/aturan-firestore.md, bagian milestone ini di docs/firebase/rencana-backend.md, dan firestore.rules.

Cara kerja:
- Jangan menarasikan proses (misalnya "oke, sekarang saya cek ...") dan jangan merangkum file yang kamu baca. Kerjakan, lalu tulis laporan akhir saja.
- Kerjakan hanya cakupan milestone ini. Temuan di luar cakupan cukup dicatat di laporan.
- Tampilan tidak berubah, kecuali yang disebut di cakupan. Semua akses data lewat kontrak repository di lib/features/*/domain. Implementasi baru bernama Firebase<Nama>Repository di lapisan data, dipilih di lib/core/data/repository_providers.dart.
- Repository palsu dan tesnya tetap jalan (useFakeData=true tetap bawaan). Kalau kontrak harus berubah, ubah seminimal mungkin dan sesuaikan implementasi palsunya.
- Kembangkan dan uji terhadap Firebase Emulator Suite. Jangan menulis ke proyek sungguhan kecuali prompt menyuruh.
- firestore.rules: ubah hanya BAGIAN milestone ini. Setiap aturan yang kamu sentuh wajib punya tes izinkan dan tes tolak di tool/rules-test. Kalau rules di dokumen ternyata salah atau melewati batas panggilan get(), perbaiki dan catat alasannya.
- Ikuti pola transaksi di docs/firebase/aturan-firestore.md. Semua baca di dalam transaksi dilakukan sebelum tulis.
- Pesan error untuk pengguna memakai exception dan teks yang sudah ada (AppTeks), nada santai sesuai DESIGN.md.
- Jangan menambah package tanpa alasan. Jangan commit service account atau kunci apa pun.
- Sebelum selesai jalankan flutter analyze, flutter test, dan npm test di tool/rules-test (dengan emulator). Perbaiki sampai bersih.

Laporan akhir, hanya ini dan ringkas:
1. Hasil: 3–6 poin yang sekarang berfungsi.
2. File: daftar file yang ditambah/diubah.
3. Pemeriksaan: hasil flutter analyze, flutter test, npm test (jumlah lulus/gagal).
4. Package baru + alasannya (kalau ada).
5. Terbuka: yang belum selesai, keputusan yang perlu dari tim, dan beda dari dokumen.
```

### B0 — Fondasi

```text
Milestone B0: fondasi Firebase. PJ: gregorian.

Cakupan:
1. Tambahkan firebase_core, firebase_auth, cloud_firestore. Kalau lib/firebase_options.dart belum ada, jalankan `flutterfire configure --project=<PROJECT_ID> --platforms=android`. Kalau gagal karena belum login, berhenti di langkah ini dan laporkan.
2. firebase.json + .firebaserc: rules dan indeks Firestore, emulator auth (9099), firestore (8080), UI aktif.
3. lib/core/firebase/:
   - bootstrap: Firebase.initializeApp; sambung ke emulator bila --dart-define=USE_EMULATOR=true (host 10.0.2.2 untuk emulator Android, bisa diganti lewat --dart-define=EMULATOR_HOST);
   - provider Riverpod untuk FirebaseAuth dan FirebaseFirestore;
   - tanggal_wib.dart: format/parse yyyy-MM-dd, tengahMalamWib(DateTime) → Timestamp 00.00 WIB, daftarHari(mulai, kembali) → List<String>, hariIniWib();
   - firestore_paging.dart: membuat Page<T> dari Query dengan cursor = id dokumen terakhir dan cache DocumentSnapshot untuk startAfterDocument;
   - firebase_error_mapper.dart: FirebaseException/FirebaseAuthException → exception yang sudah ada (permission-denied, not-found, unavailable, aborted, email-already-in-use, wrong-password/invalid-credential, too-many-requests).
4. repository_providers.dart: selain useFakeData, buat daftar fitur yang sudah siap Firebase (misalnya Set<FiturData>). Saat useFakeData=false, fitur yang ada di daftar memakai implementasi Firebase dan sisanya tetap palsu. B0 belum menambah fitur apa pun ke daftar.
5. firestore.rules di root: jalankan di emulator sampai terkompilasi. Perbaiki sintaks saja, jangan ubah maksud aturannya. Catat setiap perbaikan di laporan.
6. tool/rules-test: proyek Node dengan @firebase/rules-unit-testing dan mocha (atau vitest). Sediakan helper konteks pengguna dengan token email/email_verified, dan helper seed lewat withSecurityRulesDisabled. Tes awal: tglStr dan hariIni lewat pembuatan sewa dengan tanggal valid/tidak valid, pembuatan users dengan email kampus/non-kampus, dan path tak dikenal ditolak. Tambahkan skrip npm test yang menjalankan `firebase emulators:exec --only firestore`.
7. tool/seed: skrip Node dengan firebase-admin. Bawaan menulis ke emulator; ke proyek sungguhan hanya dengan --project <id> dan GOOGLE_APPLICATION_CREDENTIALS. Opsi --reset mengosongkan data dulu. Isi: 5 akun contoh di README (password hobbyswap2026, emailVerified true, status verifikasi sesuai README) lengkap dengan users, privat/akun, dan nim; barang contoh + jadwal (kunci hari untuk sewa disetujui/berlangsung); sewa relatif terhadap hari ini di status menunggu, disetujui, berlangsung, dan selesai-belum-dirating, termasuk 3 pengajuan masuk untuk gregorian; beberapa thread dengan pesan; ulasan dengan totalBintang/jumlahUlasan yang konsisten. Ambil data dari lib/data/fake/sample_data.dart: kalau bisa diimpor tanpa Flutter, ekspor ke JSON lewat skrip dart; kalau tidak, tulis ulang di seed dan catat di laporan.
8. firestore.indexes.json dari tabel "Query per method repository" di model-firestore.md.
9. .gitignore: pola file service account (*-firebase-adminsdk-*.json, service-account*.json).
10. README: bagian "Backend Firebase" (menjalankan emulator, seed, dan menjalankan app dengan --dart-define=USE_FAKE_DATA=false --dart-define=USE_EMULATOR=true), serta catatan kenapa firebase_options.dart boleh di-commit.

Selesai bila: app dengan data palsu tetap sama; emulator + seed berjalan dan data terlihat di Emulator UI; rules terkompilasi; semua tes lulus.
```

### B1 — Akun dan verifikasi

```text
Milestone B1: akun dan verifikasi KTM. PJ: deofajar. Ubah BAGIAN 1 di rules (kecuali notifikasi dan favorit).

Keputusan tim yang berlaku: masuk dengan email saja [ubah bila tim memutuskan lain]; verifikasi email wajib sebelum mengirim KTM [ubah bila tim memutuskan lain]; admin meninjau lewat Firebase Console.

Cakupan:
1. FirebaseAuthRepository:
   - register: createUserWithEmailAndPassword, lalu satu batch users/{uid} + users/{uid}/privat/akun + nim/{nim} sesuai model-firestore.md. Kalau batch gagal karena NIM sudah dipakai, hapus akun Auth yang baru dibuat dan lempar AuthException dengan field 'nim'. Email terpakai → field 'email'. Setelah berhasil, kirim email verifikasi.
   - login dengan email. Kalau UI menerima NIM, tampilkan pesan ramah "Masuk pakai email kampus ya". Satu pesan yang sama untuk akun tidak ada dan password salah.
   - restoreSession/currentUser: gabungkan authStateChanges, users/{uid}, dan privat/akun menjadi User. rating dihitung dari totalBintang/jumlahUlasan.
   - updateProfile, logout.
   - requestPasswordReset → sendPasswordResetEmail, selalu tampil sukses yang sama. resetPassword(token, passwordBaru) → confirmPasswordReset. Kalau alur deep link terlalu besar, pakai halaman reset bawaan Firebase dan catat di laporan.
   - hapusAkun belum dikerjakan (B7); lempar UnimplementedError dengan pesan jelas.
2. Email verifikasi: di alur KTM, kalau email belum terverifikasi, tampilkan alasan yang ramah + tombol "Kirim ulang email" + "Sudah verifikasi" (reload user lalu getIdToken(true)). Ini satu-satunya tambahan UI di luar status ditolak.
3. FirebaseVerificationRepository: submit = satu batch verifikasi/{uid} + users/{uid}.statusVerifikasi='menunggu'. Foto memakai antarmuka penyimpan foto yang masih simulasi (path simulasi://); B7 menggantinya. statusFor = stream dari users/{uid}.
4. Tambahkan StatusVerifikasi.ditolak + alasanTolakKtm di model (freezed + JSON), implementasi palsu, dan layar status akun (alasan + tombol kirim ulang). Tambahkan TipeNotifikasi.verifikasiDitolak.
5. Saat stream melihat status berubah ke terverifikasi/ditolak, buat notifikasi untuk diri sendiri dengan id `ntf-verifikasi-{uid}-{status}` (abaikan kalau sudah ada). Kalau repository notifikasi Firebase belum ada, tulis langsung lewat helper kecil di lib/core/firebase dan catat untuk B5.
6. Alat pengembang saat memakai Firebase: "Simulasikan KTM disetujui" dinonaktifkan dengan keterangan "Disetujui admin lewat Firebase Console".
7. docs/firebase/admin.md: langkah meninjau KTM lewat Console (lihat rencana-backend.md).
8. Tambahkan auth dan verifikasi ke daftar fitur siap Firebase.
9. Tes rules: daftar (email kampus, NIM 9 digit, NIM ganda ditolak, status awal harus belum), privat hanya bisa dibaca pemiliknya, ubah profil tidak bisa menyentuh statusVerifikasi/rating, ajukan KTM hanya dari belum/ditolak dan butuh email_verified, admin bisa mengubah status. Tes Dart untuk pemetaan User.

Selesai bila: daftar → email verifikasi → kirim KTM → admin mengubah status di Emulator UI → aplikasi berubah menjadi terverifikasi + notifikasi muncul, dan semuanya berjalan di emulator.
```

### B2 — Barang dan favorit

```text
Milestone B2: barang, jadwal, dan favorit. PJ: jeconia. Ubah BAGIAN 2 dan blok favorit di BAGIAN 1.

Cakupan:
1. FirebaseItemRepository:
   - fetchItems: query sesuai tabel di model-firestore.md (aktif, kategori, bisaBarter, kataKunci array-contains kata pertama, hargaMaks, urutan terpopuler/termurah) + paging. Disaring di klien pada halaman yang dimuat: kata berikutnya, urutan rating pemilik, hanyaTersedia, dan barang milik sendiri.
   - Helper kataKunci (token huruf kecil + awalan 2–10 huruf tiap kata dari judul) dengan unit test.
   - itemById, itemsByOwner (barang nonaktif hanya untuk pemiliknya).
   - create: satu batch items/{id} + jadwal/{id} (hari kosong, blokir dari rentangTidakTersedia).
   - update (kataKunci dibuat ulang), setAktif.
   - delete = hapus lunak (dihapusPada + aktif=false). Sebelumnya periksa di klien: kalau ada sewa menunggu/disetujui/berlangsung dengan (itemId = barang ini dan pemilikId = saya) atau (itemTawaranId = barang ini dan penyewaId = saya), lempar exception yang sudah ada. Query sewa wajib membawa filter pihak, karena rules baca sewa hanya untuk pihaknya.
   - ItemStatus dihitung dari aktif/dihapusPada/sedangDipinjam/dipinjamJenis.
2. PublicUser untuk daftar: cache memori bersama di lib/core/firebase yang mengambil users dengan whereIn (maks. 30 per panggilan). Dipakai juga oleh B3–B6.
3. JadwalReader di lib/core/firebase: membaca jadwal/{itemId} (atau dua dokumen untuk barter) dan mengubah hari + blokir menjadi List<RentangTanggal>. B3 memakainya untuk blockedDates.
4. FirebaseFavoriteRepository: favoritIds (stream), favoritku (whereIn + paging, barang yang sudah dihapus disaring), setFavorit.
5. firestore.indexes.json: indeks untuk query di atas.
6. Tambahkan item dan favorit ke daftar fitur siap Firebase.
7. Tes rules: buat barang hanya oleh akun terverifikasi dengan jadwal di batch yang sama; validasi panjang/harga; pemilik tidak bisa mengubah jumlahDisewa/sedangDipinjam; hapus keras ditolak; jadwal.blokir hanya pemilik; jadwal.hari tidak bisa diubah pemilik langsung; favorit hanya milik sendiri.

Selesai bila: Beranda, pencarian, filter, detail, Barang Saya (tambah/ubah/nonaktif/hapus), dan favorit berjalan di emulator dengan data seed.
```

### B3 — Sewa

```text
Milestone B3: sewa (tanpa barter). PJ: gregorian. Ubah BAGIAN 3 kecuali fungsi barter dan checklist.

Cakupan:
1. FirebaseBookingRepository, bagian sewa:
   - create: hitung mulai/kembali (yyyy-MM-dd), mulaiTs/kembaliTs (tengahMalamWib), lama, hari, pemilikId, pihak, hargaPerHariSnapshot, totalHarga, dan nilai awal semua field sesuai model-firestore.md. Sebelum menulis, periksa semua hari terhadap jadwal (BookingConflictException) dan pengajuan menunggu milik sendiri yang bertumpuk (exception yang sudah ada).
   - bookingsForRenter (penyewaId == uid), bookingsForOwner (pemilikId == uid), bookingById: BookingDetail dirakit dari booking + item + PublicUser (cache B2), dengan paging.
   - Saat daftar dimuat: pengajuan menunggu yang tanggal mulainya sudah lewat ditutup dengan status ditolak dan alasan 'Kedaluwarsa'.
   - ringkasan: query agregasi count()/sum().
   - blockedDates lewat JadwalReader.
   - approve: ikuti pola "Auto-tolak saat menyetujui" di aturan-firestore.md (query calon dengan filter pihak). Kembalikan jumlah yang ditolak otomatis.
   - Auto-tolak susulan: saat bookingsForOwner dimuat, pengajuan menunggu yang harinya sudah terisi di jadwal.hari ditolak dengan alasan 'Tanggal sudah diambil penyewa lain'.
   - reject, cancel (pengaju, menunggu), batalkanSewa (transaksi: booking + lepas kunci jadwal + jumlahBatalMendadak+1 bila hari H sampai tanggal kembali, dihitung WIB).
   - catatPembayaran, catatDenda (nilai dari hitungDenda yang sudah ada).
2. lib/core/firebase/kejadian_writer.dart: satu tempat untuk membuat notifikasi ke lawan dan pesan sistem di thread terkait (threads/{itemId}_{a}_{b}, dibuat bila belum ada), dijalankan sebagai batch SETELAH transaksi utama. B5 akan merapikannya.
3. Method barter melempar UnimplementedError sampai B6.
4. Tambahkan booking ke daftar fitur siap Firebase.
5. Tes rules (wajib):
   - totalHarga/harga/pemilikId palsu ditolak; tanggal lampau, lebih dari 14 hari, atau hari tidak konsisten ditolak;
   - barang nonaktif/milik sendiri ditolak; akun belum terverifikasi ditolak;
   - approve tanpa mengunci jadwal ditolak; menimpa kunci hari milik sewa lain ditolak;
   - dua approve yang bertumpuk: yang kedua ditolak;
   - batal di hari H tanpa menaikkan jumlahBatalMendadak ditolak; H-1 tanpa kenaikan diizinkan;
   - lunas → belum setelah pemilik menyetujui checklist awal ditolak;
   - catatDenda di luar berlangsung ditolak.
   Tambahkan tes Dart untuk pembuatan field tanggal dan deteksi bertumpuk.

Selesai bila: alur demo README langkah 3–4 (ajukan, pemilik menerima, pengajuan bertumpuk ditolak otomatis) berjalan di emulator dengan dua akun.
```

### B4 — Checklist dan ulasan

```text
Milestone B4: checklist serah terima dan ulasan. PJ: deofajar. Ubah blok checklists di BAGIAN 3 (termasuk mulaiBerlangsung/selesai) dan BAGIAN 4.

Cakupan:
1. FirebaseChecklistRepository:
   - get/watch: dokumen bookings/{id}/checklists/{tahap}_{itemId}. itemId null di Dart = booking.itemId. Bila belum ada, buat dari template 5 item kategori barang di transaksi (get lalu set).
   - save: hanya daftarKondisi dan catatan; persetujuan di-reset ke false. Pihak yang persetujuannya batal mendapat notifikasi "Checklist diubah, cek dan setujui ulang" (lewat kejadian_writer).
   - approve: transaksi yang membaca checklist tahap itu (dua untuk barter) + booking. Setel bendera milik pengguna. Kalau semua checklist tahap itu beres, ubah status sewa (berlangsung/selesai) dan field barang sesuai pola "Status barang dan jumlahDisewa" di aturan-firestore.md. Setelah itu kirim notifikasi giliranChecklist atau pesan sistem serahTerima/pengembalian.
   - Persetujuan otomatis lawan hanya ada di implementasi palsu.
2. FirebaseReviewRepository: submit dengan pola batch rating di aturan-firestore.md + notifikasi ulasanBaru; reviewsFor (ReviewDetail + PublicUser) dan reviewsBy dengan paging.
3. Isi tagUlasan() di firestore.rules dengan daftar tag yang diizinkan dari kode aplikasi (termasuk tag barter).
4. Tambahkan checklist dan review ke daftar fitur siap Firebase.
5. Tes rules: checklist hanya untuk pihak sewa dan tahap yang terbuka; label tidak bisa diubah; ubah isi tanpa reset persetujuan ditolak; checklist terkunci setelah dua pihak setuju; kurang dari 2 foto ditolak; item tidak dicentang tanpa catatan ditolak; pemilik menyetujui awal sebelum lunas ditolak; pemilik menyetujui akhir dengan denda kurang ditolak (pakai waktu emulator, set kembaliTs ke masa lalu); status berlangsung tanpa dua persetujuan ditolak; ulasan ganda ditolak; ulasan tanpa kenaikan rating ditolak; kenaikan rating palsu (+2 ulasan atau bintang beda) ditolak; bintang 1–2 tanpa cerita ditolak.

Selesai bila: alur demo README langkah 5–6 berjalan di emulator dengan dua HP/emulator (penyewa dan pemilik), dan rating di profil pemilik berubah.
```

### B5 — Pesan dan notifikasi

```text
Milestone B5: pesan realtime dan notifikasi. PJ: jeconia. Ubah BAGIAN 5 dan blok notifikasi di BAGIAN 1.

Cakupan:
1. FirebaseChatRepository: threadsFor, thread, openOrCreate (id {itemId}_{uidKecil}_{uidBesar}, tidak pernah ganda), messages (halaman terbaru dulu, nextCursor ke pesan lebih lama, isi halaman lama → baru), send (batch: pesan + thread.terakhir/lastMessageAt + unread lawan naik 1), markRead (unread[saya]=0 + dibacaSampai[saya]), readAt diturunkan dari dibacaSampai lawan, respondCod, setMuted, totalUnread (dari stream thread, tanpa yang dibisukan). Status mengetik opsional lewat thread.mengetik dengan jeda minimal 3 detik; kalau tidak sempat, sembunyikan dan catat. Balasan otomatis hanya ada di implementasi palsu.
2. FirebaseNotificationRepository: list (dihapusPada == null, paging), unreadCount (stream), markRead, markAllRead (batch), delete (isi dihapusPada), restore (kosongkan dihapusPada, berdasarkan id).
3. Pengingat: saat aplikasi dibuka dan saat stream sewa berubah, hitung dengan hitungPengingat yang sudah ada untuk barang yang dipinjam pengguna (penyewa, dan pemilik barang utama pada barter), lalu buat notifikasi dengan id ntf-{tipe}-{bookingId}-{tanggal}. Kalau sudah ada, abaikan.
4. Rapikan kejadian_writer dari B3 supaya memakai repository ini. Notifikasi verifikasi dari B1 pindah ke sini.
5. Tambahkan chat dan notifikasi ke daftar fitur siap Firebase.
6. Tes rules: bukan peserta tidak bisa membaca/mengirim; thread dengan id salah atau tanpa pemilik barang ditolak; senderId palsu ditolak; pesan sistem dengan kejadian tidak dikenal ditolak; teks kosong ditolak; muted/dibacaSampai milik orang lain tidak bisa diubah; COD hanya dijawab penerima, sekali; notifikasi ke orang yang bukan pihak sewa ditolak; notifikasi hanya bisa dibaca/ditandai pemiliknya; tipe pribadi hanya untuk diri sendiri.

Selesai bila: dua akun bisa saling chat secara realtime di emulator, lonceng dan badge pesan berubah tanpa memuat ulang, dan pengajuan/persetujuan dari B3 memunculkan notifikasi + pesan sistem.
```

### B6 — Barter dan laporan

```text
Milestone B6: barter, laporan, dan bantuan. PJ: gregorian. Ubah fungsi barter di BAGIAN 3 dan BAGIAN 6.

Cakupan:
1. Barter di FirebaseBookingRepository: createBarter, blockedDatesBarter (gabungan dua jadwal lewat JadwalReader), counterBarter, setujuiCounter (transaksi seperti approve: kunci dua jadwal + auto-tolak pengajuan bertumpuk yang boleh dibaca pengaju; sisanya tertangani auto-tolak susulan dari B3). Pastikan approve, reject, cancel, batalkanSewa dari B3 dan checklist per barang dari B4 benar untuk barter, termasuk denda tawaran.
2. FirebaseLaporanRepository: laporanku, watch, kirim (terlihatOleh sesuai jenis), terimaUsulan, ajukanBanding, tandaiSelesai; riwayat ditambah lewat arrayUnion; notifikasi ke pihak lain lewat kejadian_writer. Samakan status awal laporan perilaku/lainnya dengan FakeLaporanRepository, lalu sesuaikan TODO di laporanBaru.
3. FirebaseSupportRepository: kirimLaporan ke supportTickets.
4. Tambahkan laporan dan support ke daftar fitur siap Firebase.
5. Tes rules: barter ke barang yang tidak menerima barter ditolak; tawaran barang orang lain ditolak; totalHarga bukan 0 ditolak; pemilik tidak bisa approve/reject/counter saat menunggu tanggapan pengaju; pengaju tidak bisa setujuiCounter tanpa counter; counter ke barang bukan milik pengaju ditolak; approve barter tanpa mengunci jadwal barang tawaran ditolak; laporan oleh bukan pihak sewa ditolak; terlapor tidak bisa melihat laporan perilaku; transisi status laporan yang salah ditolak.

Selesai bila: alur barter lengkap (tawarkan → minta barang lain → setujui → checklist kedua barang → rating dua arah) dan alur laporan kerusakan berjalan di emulator dengan dua akun.
```

### B7 — Foto, AI, dan rilis

```text
Milestone B7: foto, AI, pengerasan, dan rilis. PJ: semua (bagi per nomor).

Keputusan foto: [A Firebase Storage / B base64 di Firestore / C tetap simulasi].

Cakupan:
1. Foto (deofajar). Antarmuka FotoStorage: unggah(file, tujuan) → String, gambar(String) → ImageProvider, dengan implementasi simulasi yang sudah ada.
   - Opsi A: firebase_storage, path {tujuan}/{uid}/{uuid}.jpg dan ktm/{uid}/{ktm|selfie}.jpg, storage.rules sesuai aturan-firestore.md, emulator storage.
   - Opsi B: koleksi fotos/{id} {pemilikId, data base64, dibuatPada} dan fotoPrivat/{uid}/... untuk KTM. Kompres ke maks. 800 px, kualitas 70, maks. ±300 KB. Tambahkan BAGIAN 7 di rules (buat hanya pemilik, ukuran data dibatasi, fotoPrivat hanya pemilik/admin) + tesnya. Buat halaman admin sederhana (hanya untuk akun dengan admins/{uid}) yang menampilkan pengajuan KTM menunggu beserta fotonya, dengan tombol Setujui/Tolak.
   - Semua opsi: image_picker (kamera/galeri) + kompresi. Pasang di form barang, checklist, pesan foto, laporan, dan KTM.
2. AI (jeconia). Saat useFakeData=false, pakai FakeAiRepository (fitur AI mati) kecuali GROQ_API_KEY diberikan dengan sengaja. Tulis peringatan di README bahwa APK dengan key tidak boleh dibagikan.
3. Hapus akun (jeconia, bila sempat): tolak bila masih ada sewa aktif; hapus lunak users + barang; minta login ulang bila Firebase meminta; hapus akun Auth.
4. Pengerasan (gregorian): jalankan ulang semua tes rules; periksa tidak ada transaksi yang melewati 20 panggilan rules (uji barter penuh); tambahkan indeks yang diminta pesan error Firestore; set useFakeData=false sebagai bawaan untuk build rilis.
5. Rilis (gregorian): `firebase deploy --only firestore:rules,firestore:indexes` (+ storage bila A); seed ke proyek sungguhan dengan service account dari luar repo; build APK rilis; perbarui "Cara demo" di README untuk dua HP dan peninjauan KTM lewat Console.

Selesai bila: alur demo README lengkap berjalan di dua HP sungguhan terhadap proyek <PROJECT_ID>.
```

---

## Daftar periksa demo (8–9 Desember)

- [ ] Daftar akun baru dengan email kampus, terima email verifikasi (cek spam)
- [ ] Kirim KTM, admin menyetujui di Console, HP pengguna langsung berubah
- [ ] Ajukan sewa dari HP A, pemilik di HP B menerima, pengajuan bertumpuk ditolak otomatis
- [ ] Chat realtime + usulan COD
- [ ] Catat pembayaran, checklist awal dua pihak, status Berlangsung
- [ ] Checklist akhir, status Selesai, rating dua arah, rating profil berubah
- [ ] Barter dengan counter
- [ ] Batalkan sewa di hari H → tercatat di profil
- [ ] Coba melanggar aturan dari luar aplikasi (misalnya Rules Playground di Console) untuk menunjukkan rules bekerja
- [ ] Siapkan penjelasan "Yang tetap tidak dijamin" dari aturan-firestore.md untuk sesi tanya jawab
