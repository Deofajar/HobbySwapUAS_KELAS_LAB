# Meninjau KTM (admin)

Peninjau = anggota tim yang punya akses ke proyek Firebase. Tidak ada halaman admin di aplikasi; status diubah lewat Firebase Console (atau Emulator UI saat pengembangan). Console melewati Security Rules, jadi hati-hati mengetik nilainya.

## Langkah

1. Buka **Firestore Database** (emulator: http://localhost:4000/firestore).
2. Koleksi `users` → cari dokumen dengan `statusVerifikasi` = `menunggu`. Id dokumen = uid pengguna.
3. Buka `verifikasi/{uid}` untuk melihat `ktmPath` dan `selfiePath`. Sampai keputusan foto di B7, isinya masih penanda `simulasi://`.
4. Cocokkan nama dan NIM: nama ada di `users/{uid}.nama`, NIM di `users/{uid}/privat/akun.nim`.
5. Ubah `users/{uid}`:
   - **Setujui:** `statusVerifikasi` = `terverifikasi`, `alasanTolakKtm` = `null`.
   - **Tolak:** `statusVerifikasi` = `ditolak`, `alasanTolakKtm` = alasan singkat yang sopan, mis. `Foto KTM buram, tulisannya tidak terbaca.`
6. Selesai. Aplikasi pengguna menangkap perubahannya lewat listener, layar status berubah, dan notifikasi "Akunmu sudah terverifikasi" atau "KTM-mu belum bisa disetujui" dibuat oleh aplikasi itu sendiri.

Nilai yang sah untuk `statusVerifikasi`: `belum`, `menunggu`, `terverifikasi`, `ditolak`. Huruf kecil semua.

## Catatan

- Pengguna yang ditolak bisa mengirim ulang KTM dari layar status; statusnya kembali `menunggu` dan alasannya dikosongkan.
- Pengguna baru wajib memverifikasi email kampus sebelum bisa mengirim KTM. Di emulator, tautan verifikasi tidak dikirim lewat email: buka **Emulator UI → Authentication** atau log emulator untuk melihat tautannya.
- `alasanTolakKtm` tersimpan di `users/{uid}` yang bisa dibaca semua pengguna yang masuk. Tulis alasan seperlunya, tanpa data pribadi.
- Halaman admin di aplikasi (untuk akun di `admins/{uid}`) hanya dibuat bila tim memilih foto base64 di B7. Rules untuk admin sudah ada: admin hanya boleh mengubah `statusVerifikasi` dan `alasanTolakKtm`, dan penolakan wajib beralasan.
