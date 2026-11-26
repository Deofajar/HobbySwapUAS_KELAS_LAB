# Meninjau KTM (admin)

Bila aplikasi dibuat dengan `GROQ_API_KEY`, KTM langsung diperiksa AI saat dikirim (cocok → terverifikasi, tidak cocok → ditolak dengan alasan). Admin hanya meninjau pengajuan yang tetap **menunggu**: AI mati, gagal dihubungi, atau tidak bisa memutuskan. Admin juga bisa membatalkan keputusan AI lewat Console.

Ada dua cara meninjau: halaman **Tinjau KTM** di aplikasi (disarankan, foto KTM dan selfie langsung terlihat) atau Firebase Console.

## Menjadikan akun admin (sekali saja)

1. Firebase Console → **Authentication** → salin **User UID** akun peninjau.
2. **Firestore Database** → koleksi `admins` → **Add document** dengan Document ID = UID tadi. Isinya boleh kosong atau satu field, mis. `catatan` = `peninjau KTM`.
3. Masuk ulang di aplikasi. Menu **Tinjau KTM (admin)** muncul di Profil → Akun.

Di emulator, `node tool/seed/seed.mjs --reset` sudah menjadikan Gregorian (`usr-001`) admin.

## Lewat aplikasi

1. Profil → **Tinjau KTM (admin)**. Daftar berisi pengguna dengan status `menunggu`, paling lama dulu, dan diperbarui otomatis.
2. Cocokkan foto KTM dan selfie dengan nama akun.
3. **Setujui**, atau **Tolak** lalu tulis alasan singkat yang sopan (3–300 karakter), mis. `Foto KTM buram, tulisannya tidak terbaca.`

Rules membatasi admin: hanya boleh membaca `verifikasi/*` dan `fotoPrivat/*`, dan hanya mengubah `statusVerifikasi` serta `alasanTolakKtm` (penolakan wajib beralasan).

## Lewat Console

Console melewati Security Rules, jadi hati-hati mengetik nilainya.

1. Buka **Firestore Database** (emulator: http://localhost:4000/firestore).
2. Koleksi `users` → cari dokumen dengan `statusVerifikasi` = `menunggu`. Id dokumen = uid pengguna.
3. Buka `verifikasi/{uid}`. `ktmPath` dan `selfiePath` berisi penanda `fotoPrivat://{uid}/{id}`; fotonya ada di `fotoPrivat/{uid}/foto/{id}` sebagai base64 (field `data`), jadi lebih mudah dilihat lewat halaman admin.
4. Cocokkan nama dan NIM: nama ada di `users/{uid}.nama`, NIM di `users/{uid}/privat/akun.nim`.
5. Ubah `users/{uid}`:
   - **Setujui:** `statusVerifikasi` = `terverifikasi`, `alasanTolakKtm` = `null`.
   - **Tolak:** `statusVerifikasi` = `ditolak`, `alasanTolakKtm` = alasan singkat.

Nilai yang sah untuk `statusVerifikasi`: `belum`, `menunggu`, `terverifikasi`, `ditolak`. Huruf kecil semua.

## Setelahnya

Aplikasi pengguna menangkap perubahan lewat listener: layar status berubah, dan notifikasi "Akunmu sudah terverifikasi" atau "KTM-mu belum bisa disetujui" dibuat oleh aplikasi itu sendiri.

## Catatan

- Pengguna yang ditolak bisa mengirim ulang KTM dari layar status; statusnya kembali `menunggu` dan alasannya dikosongkan.
- Pengguna baru wajib memverifikasi email kampus sebelum bisa mengirim KTM. Di emulator, tautan verifikasi tidak dikirim lewat email: buka **Emulator UI → Authentication** atau log emulator untuk melihat tautannya.
- `alasanTolakKtm` tersimpan di `users/{uid}` yang bisa dibaca semua pengguna yang masuk. Tulis alasan seperlunya, tanpa data pribadi.
