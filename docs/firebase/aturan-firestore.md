# Aturan server di Firebase (tanpa Cloud Functions)

Terjemahan [`../aturan-server.md`](../aturan-server.md) ke **Security Rules** ([`/firestore.rules`](../../firestore.rules)) dan **transaksi/batch dari klien**. Model data: [`model-firestore.md`](model-firestore.md).

## Cara berpikirnya

Tanpa server, setiap aturan bisnis jatuh ke salah satu dari tiga tempat:

| Tempat | Dijamin? | Dipakai untuk |
|---|---|---|
| **Rules** | Ya. Klien yang curang tetap ditolak | Siapa boleh menulis apa, transisi status, angka yang bisa dihitung dari dokumen lain (`totalHarga`, kenaikan rating, denda minimum) |
| **Transaksi/batch klien + rules** | Ya, selama rules memaksa beberapa dokumen berubah bersama (`getAfter`, `existsAfter`) | Kunci tanggal, auto-tolak, rating, status barang |
| **Klien saja** | Tidak. Hanya mencegah salah klik | Hal yang butuh query atau perulangan, karena rules tidak bisa keduanya |

Batasan rules yang membentuk desain ini:
- **Tidak bisa query** dan **tidak ada perulangan.** Rules hanya bisa `get`/`exists`/`getAfter` dokumen dengan path yang diketahui.
- Maksimal **10 panggilan dokumen** per tulisan dan **20 per transaksi/batch**. Lewat batas = `permission-denied`.
- Transaksi di SDK klien **tidak bisa menjalankan query**; query dijalankan dulu di luar, lalu tiap dokumen dibaca ulang dengan `tx.get`.

Akibatnya: **notifikasi, pesan sistem, dan hitungan ringkasan dibuat klien.** Rules membatasi siapa yang boleh membuatnya (hanya pihak dalam sewa/laporan yang sama), tetapi tidak bisa memaksa notifikasi pasti terkirim. Untuk UAS ini cukup dan perlu disebut terang di laporan.

## Pola utama

### 1. Kunci tanggal dan cek bentrok (pengganti transaksi + row lock di server)

Dokumen `jadwal/{itemId}.hari` berisi satu kunci per tanggal yang terkunci: `"2026-12-01": "<bookingId>"`.

Rules menjamin:
- Kunci yang sudah ada **tidak bisa ditimpa** (`diff().changedKeys().size() == 0`). Dua penyewa tidak mungkin memegang hari yang sama, walaupun klien curang.
- Kunci hanya bertambah bila sewa pemiliknya berubah `menunggu → disetujui` **di commit yang sama**, dan kunci yang ditambah **persis** `booking.hari`.
- Kunci hanya dilepas bila sewa berubah `disetujui → dibatalkan`, dan yang dilepas persis `booking.hari`.
- Sewa tidak bisa menjadi `disetujui` kalau ujung rentangnya belum terkunci atas nama sewa itu.

Konkurensi: transaksi Firestore membaca `jadwal` lalu menulisnya. Kalau dua pemilik menyetujui bersamaan, commit kedua gagal karena dokumen sudah berubah, SDK mengulang transaksi, lalu transaksi melihat hari sudah terisi dan berhenti dengan `BookingConflictException`.

### 2. Auto-tolak saat menyetujui

```dart
Future<int> approve(String bookingId) async {
  final ref = _db.doc('bookings/$bookingId');
  final awal = (await ref.get()).data()!;
  final itemIds = [awal['itemId'], if (awal['itemTawaranId'] != null) awal['itemTawaranId']];

  // Query di luar transaksi: calon yang mungkin bertumpuk DAN boleh dibaca saya.
  // Rules baca sewa hanya untuk pihaknya, jadi setiap query wajib membawa
  // filter pemilikId == uid atau penyewaId == uid.
  final uid = _auth.currentUser!.uid;
  final calon = <DocumentReference>{};
  for (final id in itemIds) {
    final queries = [
      // pengajuan ke barang milik saya
      _db.collection('bookings').where('itemId', isEqualTo: id)
          .where('pemilikId', isEqualTo: uid),
      // barter yang menawarkan barang milik saya ke orang lain
      _db.collection('bookings').where('itemTawaranId', isEqualTo: id)
          .where('penyewaId', isEqualTo: uid),
    ];
    for (final q in queries) {
      final snap = await q.where('status', isEqualTo: 'menunggu').get();
      calon.addAll(snap.docs.map((d) => d.reference).where((r) => r.id != bookingId));
    }
  }

  return _db.runTransaction((tx) async {
    // 1. Semua baca dulu.
    final b = await tx.get(ref);
    final jadwal = {for (final id in itemIds) id: await tx.get(_db.doc('jadwal/$id'))};
    final items = {for (final id in itemIds) id: await tx.get(_db.doc('items/$id'))};
    final lain = [for (final r in calon) await tx.get(r)];

    // 2. Periksa: status menunggu, bukan counter, tanggal belum lewat,
    //    semua hari b['hari'] kosong di hari & blokir tiap jadwal.
    //    Kalau ada yang terisi: throw BookingConflictException().

    // 3. Tulis.
    for (final id in itemIds) {
      tx.update(_db.doc('jadwal/$id'), {
        for (final h in b['hari']) FieldPath(['hari', h]): bookingId,
        'oleh': bookingId,
        'diperbarui': FieldValue.serverTimestamp(),
      });
    }
    tx.update(ref, {
      'status': 'disetujui',
      'disetujuiPada': FieldValue.serverTimestamp(),
      'dendaPerHariSnapshot': items[awal['itemId']]!['dendaPerHari'],
      'dendaTawaranPerHariSnapshot': /* barter: dendaPerHari barang tawaran, sewa: 0 */ 0,
    });
    var ditolak = 0;
    for (final l in lain) {
      if (l['status'] == 'menunggu' && bertumpuk(l['hari'], b['hari'])) {
        tx.update(l.reference, {
          'status': 'ditolak',
          'alasanTolak': 'Tanggal sudah diambil penyewa lain',
          'ditolakPada': FieldValue.serverTimestamp(),
        });
        ditolak++;
      }
    }
    return ditolak;
  });
  // 4. SETELAH transaksi berhasil: batch terpisah untuk notifikasi + pesan sistem
  //    (ke penyewa yang disetujui dan ke tiap penyewa yang ditolak otomatis).
}
```

Catatan:
- Pemilik hanya bisa menolak pengajuan **ke barangnya sendiri**. Pada barter, pengajuan lain yang masuk ke barang tawaran (milik pengaju) tidak bisa dibaca pemilik barang utama. Karena itu ada **auto-tolak susulan**: setiap kali pemilik membuka Pengajuan Masuk, pengajuan `menunggu` yang harinya sudah terisi di `jadwal.hari` langsung ditolak dengan alasan yang sama. Pengajuan yang masuk **setelah** query juga tertangani dengan cara ini.
- Pengajuan seperti itu tidak berbahaya selama belum ditolak: menyetujuinya pasti gagal karena harinya sudah terkunci.
- Notifikasi dan pesan sistem sengaja **di luar transaksi**, supaya transaksi tetap di bawah batas 20 panggilan rules. Kalau batch notifikasi gagal, sewa tetap benar.
- Jumlah tulisan per transaksi tidak masalah (maks. 500).

### 3. Rata-rata rating

Simpan `totalBintang` dan `jumlahUlasan`, bukan `rating`. Ulasan dibuat dalam satu batch:

```dart
final rid = '${bookingId}_$uid';
final batch = _db.batch()
  ..set(_db.doc('reviews/$rid'), {...review, 'tanggal': FieldValue.serverTimestamp()})
  ..update(_db.doc('users/$keUserId'), {
    'totalBintang': FieldValue.increment(bintang),
    'jumlahUlasan': FieldValue.increment(1),
    'ulasanTerakhir': rid,
  });
await batch.commit();
```

Rules memastikan keduanya terjadi bersama: ulasan wajib disertai `ulasanTerakhir == rid` di penerima, dan perubahan penerima hanya sah kalau ulasan `rid` belum ada sebelumnya dan ada sesudahnya, dengan kenaikan tepat `+1` dan `+bintang`. Karena id ulasan deterministik, satu orang hanya bisa menilai sekali per sewa. Rata-rata dihitung di Dart. Tidak ada float di rules, jadi tidak ada salah bulat.

### 4. Notifikasi dan pesan sistem

Dibuat klien yang memicu kejadian, ke `users/{lawan}/notifikasi/...` dan `threads/.../messages`. Rules membatasi:
- Notifikasi ke orang lain wajib membawa `bookingId` atau `laporanId`, dan pengirim serta penerima harus pihak dalam sewa/laporan itu. Orang asing tidak bisa mengirim spam.
- Notifikasi ke diri sendiri hanya untuk tipe pengingat dan hasil verifikasi.
- Pesan sistem (`senderId: null`) hanya boleh dikirim peserta thread, dengan `payload.kejadian` dari enum `KejadianSewa`.

Yang tidak dijamin: klien bisa saja tidak mengirim notifikasi. Bisa diterima untuk UAS.

**Push notification** (notifikasi saat aplikasi tertutup) butuh server pengirim FCM, jadi di luar cakupan. Notifikasi muncul saat aplikasi dibuka (listener realtime).

### 5. Pengingat (pengganti tugas terjadwal 07.00 WIB)

Saat aplikasi dibuka dan setiap kali stream sewa berubah, klien menghitung pengingat dengan `hitungPengingat` yang sudah ada, lalu membuatnya di notifikasinya sendiri dengan id `ntf-{tipe}-{bookingId}-{tanggal}`. Kalau dokumennya sudah ada, `create` ditolak dan diabaikan. Pada barter, kedua pihak menghitung untuk barang yang mereka pinjam (memperbaiki celah "pemilik barang utama tidak mendapat pengingat").

### 6. Status barang dan `jumlahDisewa`

Pihak sewa yang menyelesaikan checklist terakhir sekaligus memperbarui barang dalam transaksi yang sama: `sedangDipinjam`, `dipinjamSampai`, dan `dipinjamJenis` saat `berlangsung`; dikosongkan dan `jumlahDisewa + 1` saat `selesai`. Rules hanya mengizinkan perubahan ini bila status sewa benar-benar berpindah di commit yang sama. Ini memperbaiki celah "`jumlahDisewa` tidak pernah bertambah".

### 7. Hitungan ringkasan

`RingkasanSewa` dan statistik pemilik memakai query agregasi Firestore (`count()`, `sum('totalHarga')`). Biayanya kecil (1 baca per 1.000 dokumen yang dihitung) dan tidak bergantung pada halaman yang sudah dimuat.

## Pemetaan aturan per bagian

Simbol: **R** = rules, **T** = transaksi/batch klien yang dipaksa rules, **K** = klien saja (tidak dijamin).

### Status sewa dan barter

| Transisi | Penjaga | Fungsi rules |
|---|---|---|
| `menunggu → disetujui` (`approve`) | R+T: pemilik, bukan counter, tanggal belum lewat, kunci jadwal ditambah di commit yang sama, snapshot denda dari barang | `setujui`, `siapDisetujui` |
| `menunggu → disetujui` (`setujuiCounter`) | R+T: pengaju, `perluTanggapanPengaju = true` | `setujuiCounter` |
| `menunggu → ditolak` | R: pemilik, alasan wajib | `tolak` |
| Auto-tolak | T: pemilik menolak dalam transaksi approve, ditambah auto-tolak susulan saat Pengajuan Masuk dibuka | `tolak` |
| `menunggu → dibatalkan` | R: pengaju | `batalPengaju` |
| `disetujui → dibatalkan` | R+T: pihak, alasan wajib, kunci dilepas, `jumlahBatalMendadak + 1` bila hari H | `batalSetelahDisetujui` |
| `disetujui → berlangsung` | R+T: semua checklist awal disetujui kedua pihak | `mulaiBerlangsung` |
| `berlangsung → selesai` | R+T: semua checklist akhir disetujui kedua pihak | `selesai` |

Celah lama yang tertutup:
- Pengajuan dengan tanggal mulai lewat tidak bisa disetujui (`o.mulai >= hariIni()`), dan salah satu pihak bisa menutupnya sebagai `ditolak` dengan alasan `Kedaluwarsa` (`tolakKedaluwarsa`). Klien menjalankannya otomatis saat daftar dimuat.
- Sewa `disetujui` yang lewat tanggal kembali tanpa diambil bisa dibatalkan **tanpa** tercatat mendadak, jadi tanggalnya terbuka lagi.

### Jadwal dan pengajuan

| Aturan | Penjaga |
|---|---|
| 1. Tanggal tanpa jam, inklusif | R: `mulai`/`kembali` teks dicocokkan dengan `mulaiTs`/`kembaliTs`; `kembaliTs == mulaiTs + (lama-1) hari`; `hari` berisi `lama` elemen |
| 2. Mulai tidak lampau, maks. 14 hari | R: `rentangValid` |
| 3. Bentrok = berbagi minimal satu hari | T: transaksi approve memeriksa semua hari; R: ujung rentang diperiksa saat mengajukan |
| 4. Tanggal terblokir termasuk barang tawaran barter | R+T: satu dokumen `jadwal` per barang, dikunci untuk kedua barang |
| 5. Pengaju terverifikasi, bukan pemilik, barang aktif | R: `akunTerverifikasi`, `sewaBaru`, `barterBaru` |
| 6. Tidak ada dua pengajuan `menunggu` bertumpuk dari orang yang sama | **K.** Butuh query. Dampaknya kecil: persetujuan tetap hanya satu |
| 7. `totalHarga` dihitung server | R: `totalHarga == hargaPerHari × lama`, harga dibaca dari barang |

Hari di tengah rentang tidak diperiksa saat **mengajukan** (rules tidak bisa perulangan); pengajuan seperti itu bisa dibuat lewat klien curang, tetapi tidak akan pernah bisa disetujui.

### Pembatalan

| Aturan | Penjaga |
|---|---|
| Hanya pihak dalam sewa; alasan wajib | R |
| H-1 bebas; hari H tercatat di profil yang membatalkan | R: membandingkan `hariIni()` (WIB, dari `request.time` server) dengan `mulai`; menuntut `jumlahBatalMendadak + 1` di commit yang sama |
| Berlangsung/selesai/ditolak/dibatalkan tidak bisa dibatalkan | R |
| Tanggal terbuka lagi | R+T: kunci jadwal dilepas di commit yang sama |
| Notifikasi + pesan sistem ke pihak lain | K (batch setelahnya) |

### Pembayaran COD

| Aturan | Penjaga |
|---|---|
| 1. Hanya pemilik, pada `disetujui`/`berlangsung` | R: `catatBayar` |
| 2. Barter tanpa pembayaran | R: `o.jenis == 'sewa'` |
| 3. Pemilik tidak bisa menyetujui checklist awal sebelum lunas | R: `syaratPemilik` |
| 4. Peminjam boleh menyetujui lebih dulu | R |
| 5. `lunas` tidak bisa kembali ke `belum` setelah `berlangsung` | R |
| Celah "pemilik sudah setuju lalu membalik lunas" | **Tertutup.** `lunas → belum` hanya boleh bila pemilik belum menyetujui checklist awal |

### Denda keterlambatan

| Aturan | Penjaga |
|---|---|
| 1–2. Denda = hari telat × denda per hari, terhadap hari ini | R: `hariTelat(kembaliTs)` memakai `request.time` server |
| 3. Pemilik barang utama → `dendaTerlambat`; pengaju untuk barang tawaran → `dendaTawaran` | R: `catatDenda` |
| 4. Checklist akhir tidak bisa disetujui pemilik bila denda tercatat kurang | R: `syaratPemilik` |
| 5. Saran 50% | K (form) |
| Celah "`catatDenda` tidak memeriksa status" | **Tertutup:** hanya `berlangsung` |
| Celah "denda per hari dibaca langsung dari barang" | **Tertutup:** `dendaPerHariSnapshot` disalin saat disetujui |

### Barter

| Aturan | Penjaga |
|---|---|
| 1–2. Barang tujuan aktif + `bisaBarter`; barang tawaran aktif milik pengaju | R: `barterBaru` |
| 3. Tanggal kosong di kedua barang saat diajukan dan disetujui | R+T |
| 4. Counter: hanya pemilik, barang baru milik pengaju, aktif, beda, kosong | R: `counterBarter` |
| 5. Selama counter, pemilik tidak bisa approve/reject/counter | R |
| 6. `setujuiCounter` langsung menyepakati | R+T |
| Barang dalam barter aktif tidak bisa dihapus | Hapus lunak saja (R). Pemeriksaan "ada transaksi aktif" sebelum menghapus: **K**. Sewa tetap utuh karena barang tidak benar-benar hilang |

### Checklist serah terima

| Aturan | Penjaga |
|---|---|
| 1. Template 5 item, terpisah per barang untuk barter | R: id `{tahap}_{itemId}`, `daftarKondisi.size() == 5` |
| 2. Awal terbuka saat `disetujui`, akhir saat `berlangsung` | R: `tahapTerbuka` |
| 3. Minimal 2 foto; item tidak dicentang wajib dijelaskan | R: `syaratDasar` (lima indeks ditulis satu per satu) |
| 4. Peran per barang | R: `pemilikBarangId`/`peminjamId` dicocokkan dengan sewa |
| 5. Terkunci setelah kedua pihak setuju | R |
| Mengubah isi membatalkan persetujuan | R: `ubahIsiChecklist` mewajibkan dua persetujuan `false` |
| Label tidak bisa diubah klien | R: `labelSama` |
| 6. Status berubah bila semua checklist tahap itu beres | R+T: `mulaiBerlangsung`/`selesai` membaca checklist dengan `getAfter` |
| 7. Notifikasi "giliranmu" | K |
| `save`/`get` hanya untuk pihak sewa | R (celah lama tertutup) |

Persetujuan otomatis lawan (`autoApproveDelay`) **hanya ada di repository palsu.** Dengan Firebase, demo checklist butuh dua HP atau dua emulator.

### Ulasan dan rating

| Aturan | Penjaga |
|---|---|
| 1. Hanya pihak, hanya `selesai` | R |
| 2. Satu ulasan per orang per sewa | R: id `{bookingId}_{uid}` |
| 3. Bintang 1–5; 1–2 wajib cerita ≥ 10 karakter | R |
| 4. Peran dan penerima dari siapa yang menulis | R |
| 5–6. Rating diperbarui di transaksi yang sama | R+T: pola 3 |
| Tag divalidasi | R: `tagUlasan()`. **Isi daftarnya dari kode di B4** |

### Barang

| Aturan | Penjaga |
|---|---|
| 1. Membuat wajib terverifikasi; ubah/nonaktif/hapus hanya pemilik | R |
| 2. Panjang dan rentang nilai | R: `isiValid` |
| 3. Tidak bisa dihapus bila ada transaksi aktif | **K** + hapus lunak (lihat Barter) |
| 4. Daftar tanpa nonaktif dan milik sendiri | Query `aktif == true`; milik sendiri disaring K |
| 5. Filter dan urutan | Query untuk kategori/harga/barter/terpopuler; rating pemilik dan "hanya tersedia" K |
| 6. `ItemStatus` dihitung | Dari field `sedangDipinjam` (pola 6) |
| Barang diubah saat ada sewa aktif | Tidak berbahaya lagi: harga dan denda sudah disalin ke sewa |

### Akun dan verifikasi

| Aturan | Penjaga |
|---|---|
| 1. Email `@students.usu.ac.id`, NIM 9 digit, keduanya unik | Email unik: Firebase Auth. Domain: **R** (`emailKampus()` di setiap tulisan) + form. NIM: R lewat `nim/{nim}` |
| 2. Password ≥ 8, huruf + angka, di-hash | Hash: Firebase Auth. Aturan isi: form (K). Kalau Console → Authentication → Settings menampilkan **Password policy**, aktifkan juga di sana supaya dijaga Firebase |
| 3. Nama 3–40, bio ≤ 120, NIM/email tidak bisa diubah | R |
| 4–5. Pesan login dan lupa password tidak membocorkan akun | Aktifkan **Email enumeration protection** di Console; samakan pesan di klien |
| 6. Aksi yang butuh terverifikasi | R: `akunTerverifikasi()` |
| Status KTM ditolak + alasan | Model: `statusVerifikasi = 'ditolak'`, `alasanTolakKtm` |
| Peninjau | Admin lewat Firebase Console (lihat `rencana-backend.md`) |

**Pembatasan domain di Firebase Auth sendiri butuh Cloud Functions (blocking function).** Tanpa itu, orang bisa membuat akun Auth dengan email lain lewat API, tetapi akun itu tidak bisa menulis apa pun karena setiap rules tulis memeriksa `emailKampus()`. Untuk UAS ini cukup.

### Pesan

| Aturan | Penjaga |
|---|---|
| 1. Satu thread per pasangan + barang; tidak dengan diri sendiri | R: id `{itemId}_{a}_{b}` dengan `a < b`; pemilik barang wajib salah satu peserta |
| 2. Hanya peserta yang membaca/mengirim | R (celah `messages`/`markRead`/`setMuted` tertutup) |
| 3. Klien tidak bisa mengirim pesan `sistem` sembarangan; teks tidak kosong | R: pesan sistem hanya dengan `kejadian` yang sah, `pemicuId` tercatat |
| 4. `unreadCount` | T: pengirim menaikkan `unread[lawan]`; pembaca menolkan miliknya |
| 5. `totalUnread` tanpa thread dibisukan | K (dihitung dari stream) |
| 6. Usulan COD dijawab penerima, sekali | R: `jawabCod` |
| 7–8. Pesan sistem dan `bookingId` thread | K |
| Status mengetik | Opsional: `mengetik[uid] = serverTimestamp` paling sering tiap 3 detik |

### Laporan

| Aturan | Penjaga |
|---|---|
| 1. Deskripsi 20–500; tidak melaporkan diri sendiri | R |
| 2. Kerusakan wajib item; kerusakan/keterlambatan wajib usulan; ganti rugi wajib nominal | R |
| 3. Perilaku/lainnya hanya terlihat oleh pelapor | R: `terlihatOleh` |
| 4. Terlapor hanya melihat laporan terkait sewa | R |
| 5. Transisi status | R: `tanggapiLaporan`, `selesaikanLaporan` |
| 6. Riwayat + notifikasi | Riwayat R (`+1` per perubahan); notifikasi K |
| Celah "`kirim` tidak memeriksa sewa" | **Tertutup:** pelapor dan terlapor harus pihak sewa itu |
| Banding dan laporan perilaku | Ditinjau tim lewat Console |

### Notifikasi

| Aturan | Penjaga |
|---|---|
| 1. Dibuat dari kejadian, tidak bebas | R membatasi ke pihak sewa/laporan (pola 4) |
| 2. Hanya pemilik yang membaca/menandai/menghapus/memulihkan | R (celah tertutup). Hapus = isi `dihapusPada`; pulihkan = kosongkan lagi |
| 3–4. Pengingat harian, satu per sewa per tipe per hari | K + id deterministik (pola 5) |

### Lainnya

| Aturan | Penjaga |
|---|---|
| Id dibuat server | Id otomatis Firestore (acak, tidak bentrok) |
| "Hari ini" dari server | Rules memakai `request.time`; klien tetap memakai `clockProvider` untuk tampilan |
| Data orang lain tanpa email dan NIM | Model: dipisah ke `privat/akun` |
| Panggilan AI lewat server | **Tidak bisa tanpa server.** Matikan fitur AI di APK yang dibagikan (`FakeAiRepository`) |
| Sesi, JWT, refresh token, 401 | Diurus Firebase Auth; tidak perlu `flutter_secure_storage` |

## Yang tetap tidak dijamin (sebutkan di laporan UAS)

1. Notifikasi dan pesan sistem bisa tidak terkirim kalau klien gagal atau curang.
2. Pengajuan ganda bertumpuk dari orang yang sama, dan pengajuan dengan hari tengah yang terkunci, bisa dibuat (tetapi tidak bisa disetujui).
3. Barang yang masih punya transaksi aktif bisa dihapus lunak oleh klien curang (riwayat tetap utuh).
4. Pembatasan domain email hanya di tingkat data, bukan di Auth.
5. Push notification dan pengingat saat aplikasi tertutup tidak ada.
6. Verifikasi KTM oleh AI berjalan di klien (simulasi UAS, `keputusanAiKtm` di rules): pengguna yang memanggil Firestore langsung bisa mengubah statusnya sendiri dari *menunggu* menjadi *terverifikasi*. Produksi: AI di Cloud Functions dan fungsi rules itu dihapus.

Semuanya bisa ditutup nanti dengan Cloud Functions (paket Blaze) tanpa mengubah model data.

## Storage rules (bila memakai opsi foto A)

```
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    function masuk() { return request.auth != null; }
    function gambar(maksMb) {
      return request.resource.size < maksMb * 1024 * 1024
        && request.resource.contentType.matches('image/.*');
    }
    function admin() {
      return masuk() && firestore.exists(/databases/(default)/documents/admins/$(request.auth.uid));
    }
    // KTM dan selfie: privat
    match /ktm/{uid}/{file} {
      allow read: if masuk() && (request.auth.uid == uid || admin());
      allow write: if masuk() && request.auth.uid == uid && gambar(3);
    }
    // Foto barang, checklist, chat, laporan: dibaca pengguna yang masuk
    match /{tujuan}/{uid}/{file} {
      allow read: if masuk() && tujuan in ['barang', 'checklist', 'chat', 'laporan', 'profil'];
      allow write: if masuk() && request.auth.uid == uid
        && tujuan in ['barang', 'checklist', 'chat', 'laporan', 'profil'] && gambar(2);
    }
  }
}
```
