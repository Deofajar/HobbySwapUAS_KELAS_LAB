import 'package:flutter/foundation.dart';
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
import '../../features/admin/data/fake_admin_repository.dart';
import '../../features/admin/data/firebase_admin_repository.dart';
import '../../features/admin/domain/admin_repository.dart';
import '../../features/activity/data/firebase_notification_repository.dart';
import '../../features/activity/domain/notification_repository.dart';
import '../../features/ai/data/fake_ai_repository.dart';
import '../../features/ai/data/groq_ai_repository.dart';
import '../../features/ai/domain/ai_repository.dart';
import '../../features/auth/data/fake_auth_repository.dart';
import '../../features/auth/data/firebase_auth_repository.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/booking/data/fake_booking_repository.dart';
import '../../features/booking/data/firebase_booking_repository.dart';
import '../../features/booking/domain/booking_repository.dart';
import '../../features/chat/data/chat_providers.dart';
import '../../features/chat/data/fake_chat_repository.dart';
import '../../features/chat/data/firebase_chat_repository.dart';
import '../../features/chat/domain/chat_repository.dart';
import '../../features/favorit/data/fake_favorite_repository.dart';
import '../../features/favorit/data/firebase_favorite_repository.dart';
import '../../features/favorit/domain/favorite_repository.dart';
import '../../features/handover/data/checklist_providers.dart';
import '../../features/handover/data/fake_checklist_repository.dart';
import '../../features/handover/data/firebase_checklist_repository.dart';
import '../../features/handover/domain/checklist_repository.dart';
import '../../features/item/data/fake_item_repository.dart';
import '../../features/item/data/firebase_item_repository.dart';
import '../../features/item/domain/item_repository.dart';
import '../../features/laporan/data/fake_laporan_repository.dart';
import '../../features/laporan/data/firebase_laporan_repository.dart';
import '../../features/laporan/domain/laporan_repository.dart';
import '../../features/profile/data/fake_alat_demo_repository.dart';
import '../../features/profile/domain/alat_demo_repository.dart';
import '../../features/review/data/fake_review_repository.dart';
import '../../features/review/data/firebase_review_repository.dart';
import '../../features/review/domain/review_repository.dart';
import '../../features/support/data/fake_support_repository.dart';
import '../../features/support/data/firebase_support_repository.dart';
import '../../features/support/domain/support_repository.dart';
import '../../features/verification/data/fake_verification_repository.dart';
import '../../features/verification/data/firebase_verification_repository.dart';
import '../../features/verification/domain/verification_repository.dart';
import '../ai/groq_client.dart';
import '../firebase/firebase_providers.dart';
import '../foto/penyimpan_foto.dart';
import '../foto/penyimpan_foto_firestore.dart';
import '../firebase/kejadian_writer.dart';
import '../firebase/public_user_cache.dart';
import '../storage/session_storage.dart';
import '../utils/clock.dart';

/// Satu-satunya tempat memilih implementasi repository. `true` = semua fitur
/// memakai data contoh; `false` (`--dart-define=USE_FAKE_DATA=false`) = fitur
/// di [fiturSiapFirebase] memakai Firebase, sisanya tetap data contoh.
///
/// Bawaan: build debug/profile memakai data contoh, build rilis memakai
/// Firebase. Keduanya bisa dipaksa lewat `--dart-define=USE_FAKE_DATA=...`.
const useFakeData = bool.fromEnvironment(
  'USE_FAKE_DATA',
  defaultValue: !kReleaseMode,
);

/// Kelompok repository yang implementasi Firebase-nya dibuat per milestone
/// (docs/firebase/rencana-backend.md).
enum FiturData {
  auth,
  verifikasi,
  barang,
  favorit,
  sewa,
  checklist,
  ulasan,
  notifikasi,
  pesan,
  laporan,
  bantuan,
  foto,
  ai,
}

/// Fitur yang sudah punya implementasi Firebase. Setiap milestone menambahkan
/// fiturnya sendiri di sini dan mengisi `firebase:` di provider-nya.
const fiturSiapFirebase = <FiturData>{
  FiturData.auth,
  FiturData.verifikasi,
  FiturData.barang,
  FiturData.favorit,
  FiturData.sewa,
  FiturData.checklist,
  FiturData.ulasan,
  FiturData.pesan,
  FiturData.notifikasi,
  FiturData.laporan,
  FiturData.bantuan,
  FiturData.foto,
  FiturData.ai,
};

/// Fitur [f] memakai Firebase saat ini.
bool pakaiFirebase(FiturData f) =>
    !useFakeData && fiturSiapFirebase.contains(f);

T _pilih<T>(
  FiturData fitur, {
  required T Function() fake,
  T Function()? firebase,
}) {
  if (!pakaiFirebase(fitur)) return fake();
  if (firebase == null) {
    throw UnimplementedError(
      '$fitur ada di fiturSiapFirebase tapi belum punya implementasi Firebase.',
    );
  }
  return firebase();
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => _pilih<AuthRepository>(
    FiturData.auth,
    fake: () => FakeAuthRepository(
      storage: ref.watch(sessionStorageProvider),
      store: ref.watch(fakeAccountStoreProvider),
    ),
    firebase: () => FirebaseAuthRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      storage: ref.watch(sessionStorageProvider),
    ),
  ),
);

final verificationRepositoryProvider = Provider<VerificationRepository>(
  (ref) => _pilih<VerificationRepository>(
    FiturData.verifikasi,
    fake: () => FakeVerificationRepository(
      storage: ref.watch(sessionStorageProvider),
      store: ref.watch(fakeAccountStoreProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
    ),
    firebase: () => FirebaseVerificationRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      foto: ref.watch(penyimpanFotoProvider),
      ai: ref.watch(aiRepositoryProvider),
    ),
  ),
);

/// Peninjauan KTM di aplikasi (B7a), bagian dari verifikasi.
final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => _pilih<AdminRepository>(
    FiturData.verifikasi,
    fake: () => FakeAdminRepository(
      accounts: ref.watch(fakeAccountStoreProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
    ),
    firebase: () => FirebaseAdminRepository(db: ref.watch(firestoreProvider)),
  ),
);

/// Foto barang, checklist, pesan, laporan, dan KTM (B7a: base64 di
/// Firestore; data contoh: di memori).
final penyimpanFotoProvider = Provider<PenyimpanFoto>(
  (ref) => _pilih<PenyimpanFoto>(
    FiturData.foto,
    fake: PenyimpanFotoSimulasi.new,
    firebase: () => PenyimpanFotoFirestore(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
    ),
  ),
);

final itemRepositoryProvider = Provider<ItemRepository>(
  (ref) => _pilih<ItemRepository>(
    FiturData.barang,
    fake: () => FakeItemRepository(
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      now: ref.watch(clockProvider),
    ),
    firebase: () => FirebaseItemRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      users: ref.watch(publicUserCacheProvider),
    ),
  ),
);

final bookingRepositoryProvider = Provider<BookingRepository>(
  (ref) => _pilih<BookingRepository>(
    FiturData.sewa,
    fake: () => FakeBookingRepository(
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      now: ref.watch(clockProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
      chat: ref.watch(fakeChatStoreProvider),
    ),
    firebase: () => FirebaseBookingRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      users: ref.watch(publicUserCacheProvider),
      kejadian: ref.watch(kejadianWriterProvider),
      now: ref.watch(clockProvider),
    ),
  ),
);

final checklistRepositoryProvider = Provider<ChecklistRepository>(
  (ref) => _pilih<ChecklistRepository>(
    FiturData.checklist,
    fake: () => FakeChecklistRepository(
      store: ref.watch(fakeChecklistStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      now: ref.watch(clockProvider),
      autoApproveDelay: ref.watch(checklistAutoApproveDelayProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
      chat: ref.watch(fakeChatStoreProvider),
    ),
    firebase: () => FirebaseChecklistRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      kejadian: ref.watch(kejadianWriterProvider),
      now: ref.watch(clockProvider),
    ),
  ),
);

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => _pilih<ReviewRepository>(
    FiturData.ulasan,
    fake: () => FakeReviewRepository(
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      reviews: ref.watch(fakeReviewStoreProvider),
      now: ref.watch(clockProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
    ),
    firebase: () => FirebaseReviewRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      users: ref.watch(publicUserCacheProvider),
      kejadian: ref.watch(kejadianWriterProvider),
    ),
  ),
);

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => _pilih<NotificationRepository>(
    FiturData.notifikasi,
    fake: () => FakeNotificationRepository(
      store: ref.watch(fakeNotificationStoreProvider),
    ),
    firebase: () => FirebaseNotificationRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      now: ref.watch(clockProvider),
    ),
  ),
);

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => _pilih<ChatRepository>(
    FiturData.pesan,
    fake: () {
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
    },
    firebase: () => FirebaseChatRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      users: ref.watch(publicUserCacheProvider),
    ),
  ),
);

final favoriteRepositoryProvider = Provider<FavoriteRepository>(
  (ref) => _pilih<FavoriteRepository>(
    FiturData.favorit,
    fake: () => FakeFavoriteRepository(
      store: ref.watch(fakeFavoriteStoreProvider),
      storage: ref.watch(sessionStorageProvider),
      items: ref.watch(itemRepositoryProvider),
    ),
    firebase: () => FirebaseFavoriteRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      users: ref.watch(publicUserCacheProvider),
    ),
  ),
);

final laporanRepositoryProvider = Provider<LaporanRepository>(
  (ref) => _pilih<LaporanRepository>(
    FiturData.laporan,
    fake: () => FakeLaporanRepository(
      store: ref.watch(fakeLaporanStoreProvider),
      storage: ref.watch(sessionStorageProvider),
      accounts: ref.watch(fakeAccountStoreProvider),
      items: ref.watch(fakeItemStoreProvider),
      bookings: ref.watch(fakeBookingStoreProvider),
      now: ref.watch(clockProvider),
      notifications: ref.watch(fakeNotificationStoreProvider),
    ),
    firebase: () => FirebaseLaporanRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
      users: ref.watch(publicUserCacheProvider),
      kejadian: ref.watch(kejadianWriterProvider),
      now: ref.watch(clockProvider),
    ),
  ),
);

final supportRepositoryProvider = Provider<SupportRepository>(
  (ref) => _pilih<SupportRepository>(
    FiturData.bantuan,
    fake: () => FakeSupportRepository(),
    firebase: () => FirebaseSupportRepository(
      auth: ref.watch(firebaseAuthProvider),
      db: ref.watch(firestoreProvider),
    ),
  ),
);

/// Fitur AI mati ([FakeAiRepository]) kecuali GROQ_API_KEY sengaja diberikan
/// saat build. APK berisi key tidak boleh dibagikan (key bisa dibongkar).
AiRepository _aiSesuaiKey(Ref ref) {
  final groq = ref.watch(groqClientProvider);
  return groq.aktif ? GroqAiRepository(groq) : const FakeAiRepository();
}

final aiRepositoryProvider = Provider<AiRepository>(
  (ref) => _pilih<AiRepository>(
    FiturData.ai,
    fake: () => _aiSesuaiKey(ref),
    firebase: () => _aiSesuaiKey(ref),
  ),
);

/// `null` saat memakai Firebase: alat data contoh tidak berlaku.
final alatDemoRepositoryProvider = Provider<AlatDemoRepository?>(
  (ref) => useFakeData ? FakeAlatDemoRepository(ref) : null,
);
