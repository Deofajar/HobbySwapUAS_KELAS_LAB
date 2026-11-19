import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/paged_notifier.dart';
import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/chat_message.dart';
import '../domain/chat_repository.dart';
import 'fake_chat_repository.dart';

export '../../../core/data/repository_providers.dart'
    show chatRepositoryProvider;

/// Sakelar balasan otomatis (Profil → Alat pengembang).
final chatAutoBalasAktifProvider =
    NotifierProvider<ChatAutoBalasAktif, bool>(ChatAutoBalasAktif.new);

class ChatAutoBalasAktif extends Notifier<bool> {
  @override
  bool build() => true;

  void toggle() => state = !state;
}

/// Balasan otomatis lawan bicara (simulasi). `null` = mati (sakelar / test).
final chatAutoBalasProvider = Provider<AutoBalas?>(
  (ref) => ref.watch(chatAutoBalasAktifProvider) ? const AutoBalas() : null,
);

String? _userId(Ref ref) =>
    ref.watch(authControllerProvider.select((u) => u?.id));

/// Kotak masuk user yang sedang masuk.
final chatThreadsProvider = pagedProvider<ChatThreadView>(
  (ref) {
    final userId = _userId(ref);
    final repo = ref.watch(chatRepositoryProvider);
    if (userId == null) return halamanKosong;
    return (cursor, limit) =>
        repo.threadsFor(userId, cursor: cursor, limit: limit);
  },
  (v) => v.id,
);

final chatThreadProvider =
    StreamProvider.autoDispose.family<ChatThreadView?, String>((ref, id) {
  final userId = _userId(ref);
  if (userId == null) return Stream.value(null);
  return ref.watch(chatRepositoryProvider).thread(id, userId);
}, retry: (_, _) => null);

final chatMessagesProvider = pagedFamily<ChatMessage, String>(
  (ref, id) {
    final repo = ref.watch(chatRepositoryProvider);
    return (cursor, limit) => repo.messages(id, cursor: cursor, limit: limit);
  },
  (m) => m.id,
  terbaruDiAkhir: true,
);

/// Lawan bicara sedang mengetik.
final chatTypingProvider =
    StreamProvider.autoDispose.family<bool, String>((ref, id) {
  final userId = _userId(ref);
  if (userId == null) return Stream.value(false);
  return ref.watch(chatRepositoryProvider).typing(id, userId);
}, retry: (_, _) => null);

/// Badge ikon pesan di Beranda.
final chatUnreadProvider = StreamProvider.autoDispose<int>((ref) {
  final userId = _userId(ref);
  if (userId == null) return Stream.value(0);
  return ref.watch(chatRepositoryProvider).totalUnread(userId);
}, retry: (_, _) => null);
