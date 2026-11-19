# Rencana backend Firebase (M12, UAS)

Target: semua fitur tersambung Firebase Auth + Cloud Firestore, tanpa server dan tanpa Cloud Functions, siap didemokan di dua HP.

- **Dikerjakan dan di-commit oleh:** satu orang.
- **Status:** B0 (fondasi) dan B1 (akun & verifikasi) selesai. Sisa: B2–B7.
- **Dokumen acuan:** [`model-firestore.md`](model-firestore.md), [`aturan-firestore.md`](aturan-firestore.md), [`/firestore.rules`](../../firestore.rules).

## Keputusan yang masih perlu diisi

| # | Keputusan | Pilihan | Saran |
|---|---|---|---|
| 1 | Id proyek Firebase | `<PROJECT_ID>` | Ganti semua `<PROJECT_ID>` di prompt |
| 2 | Foto (barang, checklist, chat, laporan, KTM) | **A.** Firebase Storage, wajib paket **Blaze** sejak 3 Februari 2026 (perlu akun penagihan; pemakaian kecil tetap gratis). **B.** Dikompres lalu disimpan base64 di Firestore (paket Spark, gratis). **C.** Tetap simulasi | A kalau bisa memasang penagihan + budget alert, kalau tidak B. Baru dibutuhkan di B7 |

## Urutan sesi

Satu baris = satu sesi Claude Code, dikerjakan berurutan. Sesi dibuat kecil (±20–40 menit) supaya mudah diulang kalau gagal.

| # | Sesi | Isi |
|---|---|---|
| 1 | **B2a** | Barang, jadwal, `PublicUser`, pencarian, paging |
| 2 | **B2b** | Favorit, indeks, tes rules barang |
| 3 | **B3a** | Ajukan sewa, daftar sewa, detail, tanggal terblokir, `kejadian_writer` |
| 4 | **B3b** | Setujui + auto-tolak, tolak, batal pengaju |
| 5 | **B3c** | Batal setelah disetujui, bayar, denda, ringkasan |
| 6 | **B4a** | Checklist serah terima + transisi status |
| 7 | **B4b** | Ulasan dan rating |
| 8 | **B5a** | Pesan realtime |
| 9 | **B5b** | Notifikasi + pengingat |
| 10 | **B6a** | Barter |
| 11 | **B6b** | Laporan + bantuan |
| 12 | **B7a** | Foto |
| 13 | **B7b** | AI dimatikan, hapus akun, pengerasan rules |
| 14 | **B7c** | Deploy, seed proyek sungguhan, APK, uji di dua HP |

## Alur kerja

1. Buka sesi Claude Code baru dari `main` yang bersih (`git status` kosong).
2. Tempel **Pembuka** + prompt sesi.
3. Baca laporannya. Coba sendiri alur di aplikasi dengan emulator (ada di bagian "Selesai bila").
4. Commit sendiri memakai pesan commit yang diusulkan Claude Code, lalu push.
5. Kalau sesi berantakan: `git restore . && git clean -fd`, lalu ulangi sesi dengan prompt yang sama.

Claude Code **tidak** melakukan commit atau push.

Data contoh ditambah sedikit demi sedikit: setiap sesi menambah ke `tool/seed` data yang ia butuhkan untuk diuji, jadi seed tidak perlu lengkap di awal.

## Meninjau KTM lewat Console

1. Firestore → `users` → dokumen dengan `statusVerifikasi = menunggu`.
2. Lihat `verifikasi/{uid}` untuk path foto.
3. Ubah `users/{uid}.statusVerifikasi` menjadi `terverifikasi`, atau `ditolak` dan isi `alasanTolakKtm`.

Langkah lengkap: [`admin.md`](admin.md).

---

## Prompt untuk Claude Code

Setiap sesi = **Pembuka** + **prompt sesi**, ditempel sekaligus.

### Pembuka

```text
Konteks: repo HobbySwap (Flutter). Frontend UI-first sudah selesai dengan repository palsu. Backend memakai Firebase (Auth + Cloud Firestore) yang dipanggil langsung dari Flutter, tanpa server dan tanpa Cloud Functions. Proyek Firebase: <PROJECT_ID>. B0 (fondasi) dan B1 (akun & verifikasi) sudah selesai.

Baca dulu: docs/firebase/model-firestore.md, docs/firebase/aturan-firestore.md, dan BAGIAN firestore.rules yang disebut di sesi ini. Baca README.md dan DESIGN.md hanya bagian yang relevan. Baca kode yang perlu saja, jangan menjelajahi seluruh repo.

Cara kerja:
- Jangan menarasikan proses (misalnya "oke, sekarang saya cek ...") dan jangan merangkum file yang dibaca. Kerjakan, lalu tulis laporan akhir saja.
- Kerjakan hanya cakupan sesi ini. Temuan di luar cakupan cukup dicatat di laporan.
- Pakai yang sudah dibuat B0/B1 (lib/core/firebase, saklar fitur di repository_providers.dart, tool/rules-test, tool/seed). Kalau ada yang dibutuhkan tapi tidak ada, laporkan dan berhenti; jangan membangun ulang fondasi.
- Tampilan tidak berubah, kecuali yang disebut di cakupan. Semua data lewat kontrak repository. Implementasi baru bernama Firebase<Nama>Repository, didaftarkan di saklar fitur. Repository palsu dan tesnya tetap jalan.
- Kalau kontrak harus berubah, ubah seminimal mungkin dan sesuaikan implementasi palsunya.
- Uji terhadap Firebase Emulator Suite saja. Jangan menulis ke proyek sungguhan.
- firestore.rules: ubah hanya BAGIAN sesi ini. Tulis tes izinkan/tolak di tool/rules-test hanya untuk kasus yang disebut di sesi ini. Kalau rules di dokumen salah atau melewati batas panggilan get(), perbaiki dan catat alasannya.
- Tambahkan ke tool/seed data yang dibutuhkan untuk mencoba fitur sesi ini (relatif terhadap hari ini).
- Kalau satu masalah tidak beres setelah 3 percobaan, berhenti dan laporkan apa yang sudah dicoba.
- Jangan commit atau push. Jangan menambah package tanpa alasan. Jangan menyentuh file service account.
- Jalankan flutter analyze, flutter test, dan npm test di tool/rules-test sekali di akhir; perbaiki sampai bersih.

Laporan akhir, hanya ini dan ringkas:
1. Hasil: 3–6 poin yang sekarang berfungsi.
2. File: daftar file ditambah/diubah.
3. Pemeriksaan: hasil flutter analyze, flutter test, npm test (jumlah lulus/gagal).
4. Package baru + alasannya (kalau ada).
5. Terbuka: yang belum selesai, keputusan yang perlu, beda dari dokumen.
6. Usulan pesan commit (satu baris, gaya Conventional Commits).
```

### B2a — Barang dan jadwal

```text
Sesi B2a: barang dan jadwal. BAGIAN 2 di rules (blok items dan jadwal).

Cakupan:
1. FirebaseItemRepository:
   - fetchItems: query sesuai tabel "Query per method repository" (aktif, kategori, bisaBarter, kataKunci array-contains kata pertama, hargaMaks, urutan terpopuler/termurah) + paging Page<T>. Disaring di klien pada halaman yang dimuat: kata berikutnya, urutan rating pemilik, hanyaTersedia, barang milik sendiri.
   - Helper kataKunci (token huruf kecil + awalan 2–10 huruf tiap kata dari judul) + unit test.
   - itemById; itemsByOwner (barang nonaktif hanya untuk pemiliknya).
   - create: satu batch items/{id} + jadwal/{id} (hari kosong, blokir dari rentangTidakTersedia).
   - update (kataKunci dibuat ulang); setAktif.
   - delete = hapus lunak (dihapusPada + aktif=false). Sebelumnya cek di klien: kalau ada sewa menunggu/disetujui/berlangsung dengan (itemId = barang ini dan pemilikId = saya) atau (itemTawaranId = barang ini dan penyewaId = saya), lempar exception yang sudah ada.
   - ItemStatus dihitung dari aktif/dihapusPada/sedangDipinjam/dipinjamJenis.
2. lib/core/firebase/public_user_cache.dart: ambil users dengan whereIn (maks. 30 per panggilan), cache di memori. Dipakai sesi berikutnya.
3. lib/core/firebase/jadwal_reader.dart: baca jadwal/{itemId} (atau dua dokumen untuk barter) → List<RentangTanggal> dari hari + blokir.
4. Daftarkan item di saklar fitur.
5. Tes rules: buat barang hanya oleh akun terverifikasi dan bersama jadwal; validasi panjang/harga; pemilik tidak bisa mengubah jumlahDisewa/sedangDipinjam; hapus keras ditolak; jadwal.blokir hanya pemilik; jadwal.hari tidak bisa diubah pemilik langsung.

Selesai bila: Beranda, pencarian, filter, detail barang, dan Barang Saya (tambah/ubah/nonaktif/hapus) berjalan di emulator.
```

### B2b — Favorit dan indeks

```text
Sesi B2b: favorit dan indeks. Blok favorit di BAGIAN 1.

Cakupan:
1. FirebaseFavoriteRepository: favoritIds (stream users/{uid}/favorit), favoritku (whereIn ke items + paging; barang yang dihapus/nonaktif disaring), setFavorit (set/delete, idempoten).
2. firestore.indexes.json: semua indeks untuk query B2a dan B2b. Pastikan tidak ada query yang meminta indeks yang belum terdaftar (jalankan alur di emulator dan periksa log).
3. Daftarkan favorit di saklar fitur.
4. Tes rules: favorit hanya bisa dibaca/ditulis pemiliknya; ditandaiPada harus waktu server.

Selesai bila: tombol favorit di detail dan daftar Favoritku berjalan, dan status favorit tetap ada setelah aplikasi dibuka ulang.
```

### B3a — Ajukan dan daftar sewa

```text
Sesi B3a: ajukan sewa dan daftar sewa. BAGIAN 3: fungsi rentangValid, ujungBebas, dasarBaru, sewaBaru, dan aturan read.

Cakupan:
1. FirebaseBookingRepository (bagian sewa saja; method lain melempar UnimplementedError dengan pesan jelas):
   - create: hitung mulai/kembali (yyyy-MM-dd), mulaiTs/kembaliTs (tengahMalamWib), lama, hari, pemilikId, pihak, hargaPerHariSnapshot, totalHarga, dan nilai awal semua field sesuai model-firestore.md. Sebelum menulis, cek semua hari terhadap jadwal (BookingConflictException) dan pengajuan menunggu milik sendiri yang bertumpuk.
   - bookingsForRenter (penyewaId == uid) dan bookingsForOwner (pemilikId == uid) + paging; bookingById. BookingDetail dirakit dari booking + item + PublicUser (public_user_cache).
   - Saat daftar dimuat: pengajuan menunggu yang tanggal mulainya sudah lewat ditutup sebagai ditolak dengan alasan 'Kedaluwarsa'.
   - blockedDates lewat jadwal_reader.
2. lib/core/firebase/kejadian_writer.dart: membuat notifikasi ke lawan (users/{lawan}/notifikasi) dan pesan sistem di thread {itemId}_{uidKecil}_{uidBesar} (dibuat bila belum ada), dalam satu batch yang dijalankan setelah operasi utama. Pakai untuk kejadian "dikirim".
3. Daftarkan booking di saklar fitur.
4. Tes rules: totalHarga/harga/pemilikId palsu ditolak; tanggal lampau, lebih dari 14 hari, atau hari tidak konsisten ditolak; barang nonaktif/milik sendiri ditolak; akun belum terverifikasi ditolak; ujung rentang yang terkunci ditolak; orang lain tidak bisa membaca sewa.
   Unit test Dart untuk pembuatan field tanggal.

Selesai bila: penyewa bisa mengajukan sewa dari Detail Barang, pengajuan muncul di Sewaan Saya penyewa dan Pengajuan Masuk pemilik, dan kalender mencoret tanggal terkunci.
```

### B3b — Setujui, auto-tolak, tolak

```text
Sesi B3b: menyetujui dan menolak sewa. BAGIAN 3: terkunciDi, siapDisetujui, setujui, tolak, tolakKedaluwarsa, batalPengaju; BAGIAN 2: kunciLewatBooking di jadwal.

Cakupan:
1. approve: ikuti pola "Auto-tolak saat menyetujui" di aturan-firestore.md (query calon dengan filter pihak, transaksi, semua baca sebelum tulis, kunci jadwal, snapshot denda, tolak calon yang bertumpuk). Kembalikan jumlah yang ditolak otomatis. Notifikasi + pesan sistem lewat kejadian_writer setelah transaksi.
2. Auto-tolak susulan: saat bookingsForOwner dimuat, pengajuan menunggu yang harinya sudah terisi di jadwal.hari ditolak dengan alasan 'Tanggal sudah diambil penyewa lain'.
3. reject (alasan wajib) dan cancel (pengaju, status menunggu), masing-masing dengan notifikasi + pesan sistem.
4. Tes rules: approve tanpa mengunci jadwal ditolak; kunci yang ditambah tidak sama dengan booking.hari ditolak; menimpa kunci milik sewa lain ditolak; dua approve bertumpuk → yang kedua ditolak; approve pengajuan kedaluwarsa ditolak; reject tanpa alasan ditolak; orang selain pemilik tidak bisa approve/reject.
   Unit test Dart untuk deteksi bertumpuk.

Selesai bila: dengan dua akun di emulator, pemilik menerima satu pengajuan, pengajuan lain yang bertumpuk otomatis ditolak, dan penyewa melihat statusnya berubah + notifikasi.
```

### B3c — Batal, bayar, denda, ringkasan

```text
Sesi B3c: pembatalan setelah disetujui, pembayaran, denda, dan ringkasan. BAGIAN 3: lepasDi, batalSetelahDisetujui, catatBayar, catatDenda.

Cakupan:
1. batalkanSewa: transaksi booking → dibatalkan + lepas kunci jadwal + jumlahBatalMendadak+1 bila hari ini (WIB) antara mulai dan kembali. Lewat tanggal kembali tanpa diambil = tanpa catatan. Notifikasi + pesan sistem 'dibatalkan'.
2. catatPembayaran (pemilik, status disetujui/berlangsung; lunas → belum hanya sebelum pemilik menyetujui checklist awal).
3. catatDenda (nilai dari hitungDenda yang sudah ada; hanya saat berlangsung).
4. ringkasan dan statistik pemilik: query agregasi count()/sum('totalHarga').
5. Tes rules: batal hari H tanpa menaikkan jumlahBatalMendadak ditolak; H-1 tanpa kenaikan diizinkan; batal tanpa melepas kunci ditolak; batal status berlangsung ditolak; catatBayar oleh bukan pemilik atau untuk barter ditolak; lunas → belum setelah checklist awal disetujui pemilik ditolak; catatDenda di luar berlangsung ditolak.

Selesai bila: pembatalan di Sewaan Saya dan Barang Saya membuka lagi tanggalnya, badge Belum bayar/Lunas berfungsi, dan angka di Profil/Barang Saya sesuai data.
```

### B4a — Checklist serah terima

```text
Sesi B4a: checklist serah terima. BAGIAN 3: blok checklists, checklistBeres, mulaiBerlangsung, selesai; BAGIAN 2: ubahStatusPinjam di items.

Cakupan:
1. FirebaseChecklistRepository:
   - get/watch: bookings/{id}/checklists/{tahap}_{itemId}; itemId null di Dart = booking.itemId. Bila belum ada, buat dari template 5 item kategori barang di transaksi (get lalu set).
   - save: hanya daftarKondisi dan catatan; semua persetujuan di-reset. Pihak yang persetujuannya batal mendapat notifikasi "Checklist diubah, cek dan setujui ulang".
   - approve: transaksi yang membaca checklist tahap itu (dua untuk barter) + booking; setel bendera milik pengguna; kalau semua checklist tahap itu beres, ubah status sewa (berlangsung/selesai) dan field barang (sedangDipinjam, dipinjamSampai, dipinjamJenis, jumlahDisewa, transaksiTerakhir). Setelah itu notifikasi giliranChecklist atau pesan sistem serahTerima/pengembalian.
   - Persetujuan otomatis lawan hanya ada di implementasi palsu.
2. Daftarkan checklist di saklar fitur.
3. Tes rules: hanya pihak sewa dan tahap yang terbuka; label tidak bisa diubah; ubah isi tanpa reset persetujuan ditolak; terkunci setelah dua pihak setuju; kurang dari 2 foto ditolak; item tidak dicentang tanpa catatan ditolak; pemilik menyetujui awal sebelum lunas ditolak; pemilik menyetujui akhir dengan denda kurang ditolak (kembaliTs di masa lalu); status berlangsung tanpa dua persetujuan ditolak; ubahStatusPinjam tanpa perubahan status sewa ditolak.

Selesai bila: dengan dua akun, checklist awal disetujui keduanya → sewa Berlangsung dan barang tampil "disewa"; checklist akhir → Selesai dan jumlahDisewa bertambah.
```

### B4b — Ulasan dan rating

```text
Sesi B4b: ulasan dan rating. BAGIAN 4 + tambahRating di BAGIAN 1.

Cakupan:
1. FirebaseReviewRepository: submit dengan pola batch rating di aturan-firestore.md + notifikasi ulasanBaru; reviewsFor (ReviewDetail + PublicUser) dan reviewsBy, dengan paging.
2. rating di User/PublicUser dihitung dari totalBintang/jumlahUlasan (2 desimal) di semua pemetaan.
3. Isi tagUlasan() di firestore.rules dengan tag yang diizinkan dari kode aplikasi (termasuk tag barter).
4. Daftarkan review di saklar fitur.
5. Tes rules: ulasan sebelum selesai ditolak; ulasan ganda ditolak; ulasan tanpa kenaikan rating ditolak; kenaikan palsu (jumlah +2 atau bintang beda) ditolak; bintang 1–2 tanpa cerita ≥ 10 karakter ditolak; tag tidak dikenal ditolak; peran/penerima palsu ditolak.

Selesai bila: setelah sewa selesai, kedua pihak bisa memberi rating, ulasan tampil di profil, dan angka rating berubah.
```

### B5a — Pesan realtime

```text
Sesi B5a: pesan realtime. BAGIAN 5.

Cakupan:
1. FirebaseChatRepository: threadsFor, thread, openOrCreate (id {itemId}_{uidKecil}_{uidBesar}, tidak pernah ganda), messages (halaman terbaru dulu, nextCursor ke pesan lebih lama, isi halaman lama → baru), send (batch: pesan + terakhir/lastMessageAt + unread lawan +1), markRead (unread[saya]=0 + dibacaSampai[saya]), readAt diturunkan dari dibacaSampai lawan, respondCod, setMuted, totalUnread (tanpa thread dibisukan).
2. Status mengetik lewat thread.mengetik (jeda minimal 3 detik, dianggap mengetik bila < 5 detik). Kalau rumit, sembunyikan dan catat di laporan.
3. Balasan otomatis hanya di implementasi palsu.
4. Pindahkan pembuatan pesan sistem di kejadian_writer agar memakai repository ini.
5. Daftarkan chat di saklar fitur.
6. Tes rules: bukan peserta tidak bisa membaca/mengirim; id thread salah atau tanpa pemilik barang ditolak; senderId palsu ditolak; pesan sistem dengan kejadian tidak dikenal ditolak; teks kosong ditolak; muted/dibacaSampai milik orang lain tidak bisa diubah; COD hanya dijawab penerima, sekali.

Selesai bila: dua akun di dua emulator/HP bisa chat realtime, centang baca dan badge pesan berubah tanpa memuat ulang, dan usulan COD bisa disetujui.
```

### B5b — Notifikasi dan pengingat

```text
Sesi B5b: notifikasi dan pengingat. Blok notifikasi di BAGIAN 1.

Cakupan:
1. FirebaseNotificationRepository: list (dihapusPada == null, paging), unreadCount (stream), markRead, markAllRead (batch), delete (isi dihapusPada), restore (kosongkan dihapusPada, berdasarkan id).
2. Pengingat: saat aplikasi dibuka dan saat stream sewa berubah, hitung dengan hitungPengingat yang sudah ada untuk barang yang dipinjam pengguna (penyewa, dan pemilik barang utama pada barter), lalu buat notifikasi dengan id ntf-{tipe}-{bookingId}-{tanggal}. Kalau sudah ada, abaikan.
3. Pindahkan notifikasi di kejadian_writer dan notifikasi verifikasi B1 agar memakai repository ini.
4. Daftarkan notifikasi di saklar fitur.
5. Tes rules: notifikasi ke orang yang bukan pihak sewa/laporan ditolak; hanya pemilik yang bisa membaca/menandai; tipe pribadi hanya untuk diri sendiri; field selain sudahDibaca/dihapusPada tidak bisa diubah.

Selesai bila: lonceng Beranda menampilkan notifikasi pengajuan/persetujuan/checklist secara realtime, Aktivitas bisa tandai dibaca, hapus, dan urungkan, dan pengingat H-1 muncul untuk sewa seed besok.
```

### B6a — Barter

```text
Sesi B6a: barter. BAGIAN 3: barterBaru, setujuiCounter, counterBarter.

Cakupan:
1. Di FirebaseBookingRepository: createBarter, blockedDatesBarter (gabungan dua jadwal), counterBarter, setujuiCounter (transaksi seperti approve: kunci dua jadwal + auto-tolak calon yang boleh dibaca pengaju; sisanya tertangani auto-tolak susulan).
2. Pastikan approve, reject, cancel, batalkanSewa, catatDenda (dendaTawaran), dan checklist per barang dari sesi sebelumnya benar untuk barter. Sesuaikan bila perlu.
3. Notifikasi + pesan sistem barterDikirim, barterDiminta, barterDisetujui.
4. Tes rules: barang yang tidak menerima barter ditolak; tawaran barang orang lain ditolak; totalHarga bukan 0 ditolak; pemilik tidak bisa approve/reject/counter saat menunggu tanggapan pengaju; setujuiCounter tanpa counter ditolak; counter ke barang bukan milik pengaju ditolak; approve barter tanpa mengunci jadwal barang tawaran ditolak; transaksi barter penuh tidak melewati batas 20 panggilan rules.

Selesai bila: tawarkan barter → minta barang lain → setujui → checklist kedua barang → rating dua arah berjalan di emulator dengan dua akun.
```

### B6b — Laporan dan bantuan

```text
Sesi B6b: laporan dan bantuan. BAGIAN 6.

Cakupan:
1. FirebaseLaporanRepository: laporanku, watch, kirim (terlihatOleh sesuai jenis), terimaUsulan, ajukanBanding, tandaiSelesai; riwayat lewat arrayUnion; notifikasi laporanBaru/laporanDitanggapi lewat kejadian_writer.
2. Samakan status awal laporan perilaku/lainnya dengan FakeLaporanRepository, lalu ganti TODO di laporanBaru.
3. FirebaseSupportRepository: kirimLaporan ke supportTickets.
4. Daftarkan laporan dan support di saklar fitur.
5. Tes rules: laporan oleh bukan pihak sewa ditolak; melapor diri sendiri ditolak; deskripsi < 20 karakter ditolak; ganti rugi tanpa nominal ditolak; terlapor tidak bisa melihat laporan perilaku; transisi status yang salah ditolak; riwayat tidak bertambah satu ditolak.

Selesai bila: laporan kerusakan dari checklist pengembalian bisa dikirim, terlapor bisa menerima atau banding, pelapor bisa menandai selesai, dan laporan bantuan tersimpan.
```

### B7a — Foto

```text
Sesi B7a: foto. Keputusan foto: [A Firebase Storage / B base64 di Firestore / C tetap simulasi].

Cakupan:
1. Antarmuka FotoStorage: unggah(file, tujuan) → String, gambar(String) → ImageProvider. Implementasi simulasi yang sudah ada tetap dipakai repository palsu.
   - Opsi A: firebase_storage; path {tujuan}/{uid}/{uuid}.jpg dan ktm/{uid}/{ktm|selfie}.jpg; storage.rules sesuai aturan-firestore.md; emulator storage di firebase.json.
   - Opsi B: koleksi fotos/{id} {pemilikId, data base64, dibuatPada} dan fotoPrivat/{uid}/{id} untuk KTM. Kompres ke maks. 800 px, kualitas 70, maks. ±300 KB. Tambahkan BAGIAN 7 di rules (buat hanya pemilik, ukuran data dibatasi, fotoPrivat hanya pemilik/admin) + tesnya. Buat halaman admin sederhana (hanya untuk akun dengan admins/{uid}) berisi pengajuan KTM menunggu + fotonya + tombol Setujui/Tolak.
   - Opsi C: lewati sesi ini.
2. image_picker (kamera/galeri) + kompresi. Pasang di form barang, checklist, pesan foto, laporan, dan KTM, memakai komponen unggah yang sudah ada (DESIGN.md: area putus-putus → pratinjau + ganti/hapus).

Selesai bila: foto dari galeri/kamera muncul di detail barang, checklist, chat, dan peninjauan KTM.
```

### B7b — AI, hapus akun, pengerasan

```text
Sesi B7b: AI, hapus akun, dan pengerasan.

Cakupan:
1. AI: saat useFakeData=false, pakai FakeAiRepository (fitur AI mati) kecuali GROQ_API_KEY diberikan dengan sengaja. Tambahkan peringatan di README bahwa APK dengan key tidak boleh dibagikan.
2. hapusAkun: tolak bila masih ada sewa menunggu/disetujui/berlangsung; hapus lunak users + semua barang milik sendiri; minta login ulang bila Firebase meminta (requires-recent-login); hapus akun Auth.
3. Pengerasan:
   - jalankan semua tes rules; tambahkan tes yang belum ada untuk alur utama (ajukan → setujui → checklist → selesai → ulasan) sebagai satu tes berurutan;
   - pastikan semua fitur terdaftar di saklar dan tidak ada method Firebase yang masih UnimplementedError;
   - pastikan semua indeks yang dipakai ada di firestore.indexes.json;
   - build rilis memakai useFakeData=false sebagai bawaan; build debug tetap bisa memilih.
4. Alat pengembang dalam mode Firebase: sembunyikan aksi yang hanya untuk data palsu, termasuk Reset data contoh.

Selesai bila: semua tes lulus dan tidak ada fitur yang masih memakai repository palsu saat useFakeData=false.
```

### B7c — Rilis

```text
Sesi B7c: deploy dan rilis. Sesi ini BOLEH menulis ke proyek sungguhan <PROJECT_ID>, hanya lewat perintah di bawah.

Cakupan:
1. firebase deploy --only firestore:rules,firestore:indexes (+ storage bila opsi A). Tunggu sampai semua indeks selesai dibangun.
2. Seed ke proyek sungguhan: node tool/seed --project <PROJECT_ID>, memakai GOOGLE_APPLICATION_CREDENTIALS yang sudah saya set ke file di luar repo. Jangan menyalin atau membaca isi file itu.
3. flutter build apk --release (lihat README untuk target arm bila Windows memblokir).
4. Perbarui README: bagian "Cara demo" untuk dua HP dengan Firebase sungguhan, cara meninjau KTM lewat Console, dan catatan "Yang tetap tidak dijamin" dari aturan-firestore.md.

Selesai bila: APK rilis ada, dan alur demo README berjalan di dua HP terhadap proyek sungguhan (saya yang mencoba; tulis daftar langkahnya di laporan).
```

---

## Daftar periksa demo

- [ ] Daftar akun baru dengan email kampus, terima email verifikasi (cek spam)
- [ ] Kirim KTM, setujui di Console, HP pengguna langsung berubah
- [ ] Ajukan sewa dari HP A, pemilik di HP B menerima, pengajuan bertumpuk ditolak otomatis
- [ ] Chat realtime + usulan COD
- [ ] Catat pembayaran, checklist awal dua pihak, status Berlangsung
- [ ] Checklist akhir, status Selesai, rating dua arah, rating profil berubah
- [ ] Barter dengan counter
- [ ] Batalkan sewa di hari H → tercatat di profil
- [ ] Laporan kerusakan → banding
- [ ] Tunjukkan rules bekerja (misalnya Rules Playground di Console: menimpa kunci jadwal ditolak)
- [ ] Siapkan penjelasan "Yang tetap tidak dijamin" dari aturan-firestore.md untuk tanya jawab
