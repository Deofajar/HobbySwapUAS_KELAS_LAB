import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/paged_notifier.dart';
import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/item.dart';

export '../../../core/data/repository_providers.dart'
    show itemRepositoryProvider;

final itemByIdProvider = FutureProvider.autoDispose.family<ItemListing?, String>(
  (ref, id) => ref.watch(itemRepositoryProvider).itemById(id),
  retry: (_, _) => null,
);

/// Barang milik user yang sedang masuk (Barang Saya).
final myItemsProvider = pagedProvider<ItemListing>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    final repo = ref.watch(itemRepositoryProvider);
    if (userId == null) return halamanKosong;
    return (cursor, limit) => Stream.fromFuture(
          repo.itemsByOwner(userId, cursor: cursor, limit: limit),
        );
  },
  (l) => l.item.id,
);
