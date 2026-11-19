import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/paged_notifier.dart';
import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/notification_item.dart';

export '../../../core/data/repository_providers.dart'
    show notificationRepositoryProvider;

/// Notifikasi user yang sedang masuk (terbaru dulu).
final notificationsProvider = pagedProvider<NotificationItem>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    final repo = ref.watch(notificationRepositoryProvider);
    if (userId == null) return halamanKosong;
    return (cursor, limit) =>
        Stream.fromFuture(repo.list(userId, cursor: cursor, limit: limit));
  },
  (n) => n.id,
);

/// Jumlah notifikasi belum dibaca (titik/angka di lonceng Beranda).
final unreadCountProvider = StreamProvider.autoDispose<int>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    if (userId == null) return Stream.value(0);
    return ref.watch(notificationRepositoryProvider).unreadCount(userId);
  },
  retry: (_, _) => null,
);
