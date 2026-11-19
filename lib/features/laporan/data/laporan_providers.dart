import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/paged_notifier.dart';
import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/laporan_repository.dart';

export '../../../core/data/repository_providers.dart'
    show laporanRepositoryProvider;

final laporankuProvider = pagedProvider<LaporanView>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    final repo = ref.watch(laporanRepositoryProvider);
    if (userId == null) return halamanKosong;
    return (cursor, limit) =>
        repo.laporanku(userId, cursor: cursor, limit: limit);
  },
  (v) => v.laporan.id,
);

final laporanProvider =
    StreamProvider.autoDispose.family<LaporanView?, String>((ref, id) {
  final userId = ref.watch(authControllerProvider.select((u) => u?.id));
  if (userId == null) return Stream.value(null);
  return ref.watch(laporanRepositoryProvider).watch(id, userId);
}, retry: (_, _) => null);
