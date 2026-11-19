import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/paged_notifier.dart';
import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../item/domain/item.dart';

export '../../../core/data/repository_providers.dart'
    show favoriteRepositoryProvider;

/// Id barang favorit user yang sedang masuk (hati di kartu & Detail).
final favoritIdsProvider = StreamProvider.autoDispose<Set<String>>((ref) {
  final userId = ref.watch(authControllerProvider.select((u) => u?.id));
  if (userId == null) return Stream.value(const {});
  return ref.watch(favoriteRepositoryProvider).favoritIds(userId);
}, retry: (_, _) => null);

/// Halaman Favoritku.
final favoritkuProvider = pagedProvider<ItemListing>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    final repo = ref.watch(favoriteRepositoryProvider);
    if (userId == null) return halamanKosong;
    // Muat ulang saat daftar favorit berubah.
    ref.watch(favoritIdsProvider);
    return (cursor, limit) => Stream.fromFuture(
          repo.favoritku(userId, cursor: cursor, limit: limit),
        );
  },
  (l) => l.item.id,
);
