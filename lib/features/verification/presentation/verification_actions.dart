import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/verification_providers.dart';
import '../domain/verification_repository.dart';

/// Aksi verifikasi yang juga menyegarkan sesi, supaya semua layar yang membaca
/// `authControllerProvider` langsung melihat status baru.
final verificationActionsProvider =
    Provider<VerificationActions>(VerificationActions.new);

class VerificationActions {
  VerificationActions(this._ref);

  final Ref _ref;

  /// Mengembalikan status baru: `menunggu`, atau langsung `terverifikasi` /
  /// `ditolak` bila diputuskan AI.
  Future<StatusVerifikasi> submit(
    VerificationPhoto ktm,
    VerificationPhoto selfie,
  ) async {
    final status = await _ref
        .read(verificationRepositoryProvider)
        .submit(ktm, selfie);
    _ref.read(authControllerProvider.notifier).pasangStatusVerifikasi(status);
    return status;
  }

  Future<void> debugApprove() async {
    await _ref.read(verificationRepositoryProvider).debugApprove();
    _ref.read(authControllerProvider.notifier).refresh();
  }

  Future<void> debugTolak(String alasan) async {
    await _ref.read(verificationRepositoryProvider).debugTolak(alasan);
    _ref.read(authControllerProvider.notifier).refresh();
  }
}
