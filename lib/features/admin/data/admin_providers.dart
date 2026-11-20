import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/admin_repository.dart';

export '../../../core/data/repository_providers.dart'
    show adminRepositoryProvider;

/// User yang sedang masuk adalah admin (menu Admin KTM di Profil).
final apakahAdminProvider = StreamProvider.autoDispose<bool>((ref) {
  final userId = ref.watch(authControllerProvider.select((u) => u?.id));
  if (userId == null) return Stream.value(false);
  return ref.watch(adminRepositoryProvider).apakahAdmin(userId);
}, retry: (_, _) => null);

final pengajuanKtmProvider = StreamProvider.autoDispose<List<PengajuanKtm>>(
  (ref) => ref.watch(adminRepositoryProvider).pengajuanKtm(),
  retry: (_, _) => null,
);
