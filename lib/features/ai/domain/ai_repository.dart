import 'dart:typed_data';

import '../../item/domain/item.dart';
import '../../review/domain/review.dart';

/// Panggilan AI gagal; fitur AI disembunyikan, app tetap jalan.
class AiException implements Exception {
  AiException(this.message);

  final String message;

  @override
  String toString() => 'AiException: $message';
}

typedef SaranBarter = ({String itemId, String alasan});

/// Keputusan AI atas KTM: [setuju] = akun terverifikasi; [alasan] tampil ke
/// pengguna bila ditolak.
typedef HasilCekKtm = ({bool setuju, String alasan});

/// Kata/pola yang sering muncul di modus penipuan jual-beli. Hanya pesan yang
/// cocok yang perlu dinilai AI, jadi obrolan biasa tidak memakai token.
final _polaRawan = RegExp(
  r'transfer|\btf\b|\bdp\b|rekening|\bnorek\b|\brek\b|bayar dulu|'
  r'di ?luar (aplikasi|app|hobbyswap)|\bovo\b|\bdana\b|gopay|shopeepay|'
  r'pulsa|\botp\b|kode verifikasi|https?://|wa\.me|bit\.ly|\b\d{9,}\b',
  caseSensitive: false,
);

bool perluCekPenipuan(String teks) => _polaRawan.hasMatch(teks);

/// Kontrak fitur AI. Melempar [AiException] bila gagal.
abstract interface class AiRepository {
  /// `false` = fitur AI disembunyikan.
  bool get aktif;

  /// Barang di [milikku] yang paling cocok ditukar dengan [target]; `null` =
  /// tidak ada saran.
  Future<SaranBarter?> saranBarter(Item target, List<Item> milikku);

  /// Alasan singkat bila [teks] mencurigakan; `null` = aman.
  Future<String?> periksaPenipuan(String teks);

  /// Ringkasan 1–2 kalimat atas [ulasan]; `null` = tidak ada ringkasan.
  Future<String?> ringkasUlasan(List<Review> ulasan);

  /// Memeriksa foto [ktm] dan [selfie] terhadap [nama] dan [nim] akun.
  /// `null` = AI tidak bisa memutuskan (pengajuan tetap menunggu admin).
  Future<HasilCekKtm?> periksaKtm({
    required Uint8List ktm,
    required Uint8List selfie,
    required String nama,
    required String nim,
  });
}
