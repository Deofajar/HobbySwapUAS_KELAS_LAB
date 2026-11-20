import 'package:flutter/foundation.dart';

import '../../auth/domain/user.dart';

class AdminException implements Exception {
  const AdminException(this.message);

  static const alasanKosong = 'Tulis alasan penolakannya (3–300 karakter).';
  static const bukanAdmin = 'Halaman ini khusus admin HobbySwap.';

  final String message;

  @override
  String toString() => message;
}

/// Satu pengajuan KTM yang menunggu ditinjau. Foto = penanda
/// [PenyimpanFoto] (privat; hanya pemilik dan admin yang bisa membaca).
@immutable
class PengajuanKtm {
  const PengajuanKtm({
    required this.user,
    this.ktmFoto,
    this.selfieFoto,
    this.dikirimPada,
  });

  final PublicUser user;
  final String? ktmFoto;
  final String? selfieFoto;
  final DateTime? dikirimPada;
}

/// Peninjauan KTM di aplikasi, khusus akun yang tercatat di `admins/{uid}`.
abstract interface class AdminRepository {
  /// `true` bila [userId] admin.
  Stream<bool> apakahAdmin(String userId);

  /// Pengajuan KTM berstatus menunggu, paling lama dulu.
  Stream<List<PengajuanKtm>> pengajuanKtm();

  Future<void> setujuiKtm(String userId);

  /// [alasan] 3–300 karakter, ditampilkan ke pengguna.
  Future<void> tolakKtm(String userId, String alasan);
}
