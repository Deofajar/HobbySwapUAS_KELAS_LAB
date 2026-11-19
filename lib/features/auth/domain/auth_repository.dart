import 'user.dart';

/// Field form yang menjadi penyebab error, supaya pesan bisa tampil inline.
enum AuthField { nim, email }

class AuthException implements Exception {
  const AuthException(this.message, {this.field});

  final String message;
  final AuthField? field;

  @override
  String toString() => 'AuthException: $message';
}

/// Kontrak autentikasi. Implementasi palsu sekarang, API Spring Boot nanti.
abstract interface class AuthRepository {
  User? get currentUser;

  /// User yang sedang masuk setiap kali datanya berubah di server (mis. admin
  /// menyetujui KTM). Data contoh tidak berubah sendiri, jadi boleh kosong.
  Stream<User?> pantauUser();

  /// Email kampus user yang sedang masuk sudah diverifikasi (syarat kirim KTM).
  bool get emailTerverifikasi;

  /// Mengirim ulang email verifikasi ke email kampus.
  Future<void> kirimUlangVerifikasiEmail();

  /// Memeriksa ulang ke server apakah email sudah diverifikasi.
  Future<bool> periksaVerifikasiEmail();

  /// [identifier] berupa email kampus (atau NIM untuk data contoh).
  /// Melempar [AuthException].
  Future<User> login(String identifier, String password);

  Future<User> register({
    required String nama,
    required String nim,
    required String email,
    required String password,
  });

  /// Memulihkan sesi tersimpan saat app dibuka; `null` jika tidak ada/kedaluwarsa.
  Future<User?> restoreSession();

  Future<void> logout();

  /// Memperbarui profil user yang sedang masuk. NIM & email tidak bisa diubah.
  Future<User> updateProfile({
    required String nama,
    String? bio,
    required WarnaAvatar warnaAvatar,
  });

  /// Kirim tautan reset berisi token ke email kampus. Tidak memberi tahu
  /// apakah email terdaftar, supaya tidak bisa dipakai menebak akun.
  Future<void> requestPasswordReset(String email);

  /// Setel password baru memakai [token] dari tautan reset. Token sekali pakai.
  Future<void> resetPassword(String token, String passwordBaru);

  /// Hapus akun user yang sedang masuk lalu keluar (simulasi).
  Future<void> hapusAkun();
}
