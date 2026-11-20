import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/paged_notifier.dart';
import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/notification_item.dart';

export '../../../core/data/repository_providers.dart'
    show notificationRepositoryProvider;

/// Notifikasi user yang sedang masuk (terbaru dulu, realtime).
final notificationsProvider = pagedProvider<NotificationItem>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    final repo = ref.watch(notificationRepositoryProvider);
    if (userId == null) return halamanKosong;
    return (cursor, limit) => repo.list(userId, cursor: cursor, limit: limit);
  },
  (n) => n.id,
);

/// Jumlah notifikasi belum dibaca (titik/angka di lonceng Beranda).
///
/// Selama lonceng atau Aktivitas tampil, pengingat sewa ikut dipantau
/// (dibuat saat aplikasi dibuka dan setiap sewa berubah).
final unreadCountProvider = StreamProvider.autoDispose<int>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    if (userId == null) return Stream.value(0);
    final repo = ref.watch(notificationRepositoryProvider);
    final pengingat = repo
        .pantauPengingat(userId)
        .listen(
          null,
          onError: (Object e) => debugPrint('Pengingat berhenti: $e'),
        );
    ref.onDispose(pengingat.cancel);
    return repo.unreadCount(userId);
  },
  retry: (_, _) => null,
);
