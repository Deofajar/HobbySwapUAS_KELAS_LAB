import 'package:freezed_annotation/freezed_annotation.dart';

part 'user.freezed.dart';
part 'user.g.dart';

/// `ditolak`: admin menolak KTM (alasan di [User.alasanTolakKtm]); pengguna
/// boleh mengirim ulang.
enum StatusVerifikasi { belum, menunggu, terverifikasi, ditolak }

/// 6 warna preset avatar inisial (warna ada di `AppPalette`).
enum WarnaAvatar { hijau, pinus, biru, ungu, coklat, bata }

const maksBio = 120;

@freezed
abstract class User with _$User {
  const factory User({
    required String id,
    required String nama,
    required String nim,
    required String email,
    String? fotoProfil,
    String? fakultas,
    String? prodi,

    /// Maksimal [maksBio] karakter.
    String? bio,
    @Default(WarnaAvatar.hijau) WarnaAvatar warnaAvatar,
    @Default(StatusVerifikasi.belum) StatusVerifikasi statusVerifikasi,

    /// Diisi admin saat KTM ditolak (B1).
    String? alasanTolakKtm,
    @Default(0) double rating,
    @Default(0) int jumlahUlasan,

    /// Pembatalan di hari H setelah disetujui (M10).
    @Default(0) int jumlahBatalMendadak,
  }) = _User;

  factory User.fromJson(Map<String, dynamic> json) => _$UserFromJson(json);
}

/// Data yang boleh dilihat pengguna lain (tanpa email & NIM). [User] lengkap
/// hanya untuk akun yang sedang masuk.
@freezed
abstract class PublicUser with _$PublicUser {
  const factory PublicUser({
    required String id,
    required String nama,
    String? prodi,
    String? fakultas,
    @Default(WarnaAvatar.hijau) WarnaAvatar warnaAvatar,
    String? bio,
    @Default(StatusVerifikasi.belum) StatusVerifikasi statusVerifikasi,
    @Default(0) double rating,
    @Default(0) int jumlahUlasan,
    @Default(0) int jumlahBatalMendadak,
  }) = _PublicUser;

  factory PublicUser.fromJson(Map<String, dynamic> json) =>
      _$PublicUserFromJson(json);
}

extension UserPublik on User {
  PublicUser toPublic() => PublicUser(
        id: id,
        nama: nama,
        prodi: prodi,
        fakultas: fakultas,
        warnaAvatar: warnaAvatar,
        bio: bio,
        statusVerifikasi: statusVerifikasi,
        rating: rating,
        jumlahUlasan: jumlahUlasan,
        jumlahBatalMendadak: jumlahBatalMendadak,
      );
}
