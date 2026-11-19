import '../../features/verification/domain/verification_repository.dart';

/// Tempat foto disimpan. Masih simulasi (penanda `simulasi://`); B7 menggantinya
/// dengan Firebase Storage atau base64 sesuai keputusan foto tim.
abstract interface class PenyimpanFoto {
  /// Menyimpan foto KTM/selfie milik [uid]; mengembalikan path yang dicatat
  /// di `verifikasi/{uid}`. [jenis] = `ktm` atau `selfie`.
  Future<String> simpanKtm(
    VerificationPhoto foto, {
    required String uid,
    required String jenis,
  });
}

class PenyimpanFotoSimulasi implements PenyimpanFoto {
  const PenyimpanFotoSimulasi();

  @override
  Future<String> simpanKtm(
    VerificationPhoto foto, {
    required String uid,
    required String jenis,
  }) async => 'simulasi://ktm/$uid/$jenis/${foto.source.name}';
}
