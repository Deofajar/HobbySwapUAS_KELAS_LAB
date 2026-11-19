import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/fake/fake_account_store.dart';
import '../../data/fake/fake_booking_store.dart';
import '../../data/fake/fake_chat_store.dart';
import '../../data/fake/fake_favorite_store.dart';
import '../../data/fake/fake_handover_review_store.dart';
import '../../data/fake/fake_item_store.dart';
import '../../data/fake/fake_laporan_store.dart';
import '../../data/fake/fake_notification_store.dart';
import '../../features/activity/data/fake_notification_repository.dart';
import '../../features/activity/domain/notification_repository.dart';
import '../../features/ai/data/fake_ai_repository.dart';
import '../../features/ai/data/groq_ai_repository.dart';
import '../../features/ai/domain/ai_repository.dart';
import '../../features/auth/data/fake_auth_repository.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/booking/data/fake_booking_repository.dart';
import '../../features/booking/domain/booking_repository.dart';
import '../../features/chat/data/chat_providers.dart';
import '../../features/chat/data/fake_chat_repository.dart';
import '../../features/chat/domain/chat_repository.dart';
import '../../features/favorit/data/fake_favorite_repository.dart';
import '../../features/favorit/domain/favorite_repository.dart';
import '../../features/handover/data/checklist_providers.dart';
import '../../features/handover/data/fake_checklist_repository.dart';
import '../../features/handover/domain/checklist_repository.dart';
import '../../features/item/data/fake_item_repository.dart';
import '../../features/item/domain/item_repository.dart';
import '../../features/laporan/data/fake_laporan_repository.dart';
import '../../features/laporan/domain/laporan_repository.dart';
import '../../features/profile/data/fake_alat_demo_repository.dart';
import '../../features/profile/domain/alat_demo_repository.dart';
import '../../features/review/data/fake_review_repository.dart';
import '../../features/review/domain/review_repository.dart';
import '../../features/support/data/fake_support_repository.dart';
import '../../features/support/domain/support_repository.dart';
import '../../features/verification/data/fake_verification_repository.dart';
import '../../features/verification/domain/verification_repository.dart';
import '../ai/groq_client.dart';
import '../storage/session_storage.dart';
import '../utils/clock.dart';

/// Satu-satunya tempat memilih implementasi repository. `true` = data contoh;
/// `false` = API Spring Boot (implementasinya menyusul di M12).
const useFakeData = bool.fromEnvironment('USE_FAKE_DATA', defaultValue: true);

T _pilih<T>(T Function() fake) {
  if (useFakeData) return fake();
  throw UnimplementedError('Implementasi API untuk $T belum ada (M12).');
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => _pilih<AuthRepository>(
    () => FakeAuthRepository(
      storage: ref.watch(sessionStorageProvider),
      store: ref.watch(fakeAccountStoreProvider),
    ),
  ),
);

final verificationRepositoryProvider = Provider<VerificationRepository>(
  (ref) => _pilih<VerificationRepository>(
    () => FakeVerificationRepository(
      storage: ref.watch(sessionStorageProvider),
      store: ref.watch(fakeAccountStoreProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
    ),
  ),
);

final itemRepositoryProvider = Provider<ItemRepository>(
  (ref) => _pilih<ItemRepository>(
    () => FakeItemRepository(
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      now: ref.watch(clockProvider),
    ),
  ),
);

final bookingRepositoryProvider = Provider<BookingRepository>(
  (ref) => _pilih<BookingRepository>(
    () => FakeBookingRepository(
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      now: ref.watch(clockProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
      chat: ref.watch(fakeChatStoreProvider),
    ),
  ),
);

final checklistRepositoryProvider = Provider<ChecklistRepository>(
  (ref) => _pilih<ChecklistRepository>(
    () => FakeChecklistRepository(
      store: ref.watch(fakeChecklistStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      now: ref.watch(clockProvider),
      autoApproveDelay: ref.watch(checklistAutoApproveDelayProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
      chat: ref.watch(fakeChatStoreProvider),
    ),
  ),
);

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => _pilih<ReviewRepository>(
    () => FakeReviewRepository(
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      reviews: ref.watch(fakeReviewStoreProvider),
      now: ref.watch(clockProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
    ),
  ),
);

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => _pilih<NotificationRepository>(
    () => FakeNotificationRepository(
      store: ref.watch(fakeNotificationStoreProvider),
    ),
  ),
);

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => _pilih<ChatRepository>(() {
    final repo = FakeChatRepository(
      store: ref.watch(fakeChatStoreProvider),
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      autoBalas: ref.watch(chatAutoBalasProvider),
    );
    ref.onDispose(repo.dispose);
    return repo;
  }),
);

final favoriteRepositoryProvider = Provider<FavoriteRepository>(
  (ref) => _pilih<FavoriteRepository>(
    () => FakeFavoriteRepository(
      store: ref.watch(fakeFavoriteStoreProvider),
      storage: ref.watch(sessionStorageProvider),
      items: ref.watch(itemRepositoryProvider),
    ),
  ),
);

final laporanRepositoryProvider = Provider<LaporanRepository>(
  (ref) => _pilih<LaporanRepository>(
    () => FakeLaporanRepository(
      store: ref.watch(fakeLaporanStoreProvider),
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      now: ref.watch(clockProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
    ),
  ),
);

final supportRepositoryProvider = Provider<SupportRepository>(
  (ref) => _pilih<SupportRepository>(() => FakeSupportRepository()),
);

/// Dengan API key memakai Groq; tanpa key fitur AI mati.
final aiRepositoryProvider = Provider<AiRepository>(
  (ref) => _pilih<AiRepository>(() {
    final groq = ref.watch(groqClientProvider);
    return groq.aktif ? GroqAiRepository(groq) : const FakeAiRepository();
  }),
);

/// `null` saat memakai API: alat data contoh tidak berlaku.
final alatDemoRepositoryProvider = Provider<AlatDemoRepository?>(
  (ref) => useFakeData ? FakeAlatDemoRepository(ref) : null,
);
