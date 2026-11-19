import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/repository_providers.dart';
import '../../../data/fake/fake_account_store.dart';
import '../../../data/fake/fake_booking_store.dart';
import '../../../data/fake/fake_chat_store.dart';
import '../../../data/fake/fake_favorite_store.dart';
import '../../../data/fake/fake_handover_review_store.dart';
import '../../../data/fake/fake_item_store.dart';
import '../../../data/fake/fake_laporan_store.dart';
import '../../../data/fake/fake_notification_store.dart';
import '../../../data/fake/fake_persistence.dart';
import '../../item/data/fake_item_repository.dart';
import '../domain/alat_demo_repository.dart';

class FakeAlatDemoRepository implements AlatDemoRepository {
  FakeAlatDemoRepository(this._ref);

  final Ref _ref;

  @override
  Future<void> resetDataContoh() async {
    await _ref.read(fakePersistenceProvider).clear();
    _ref
      ..invalidate(fakeAccountStoreProvider)
      ..invalidate(fakeItemStoreProvider)
      ..invalidate(fakeBookingStoreProvider)
      ..invalidate(fakeChecklistStoreProvider)
      ..invalidate(fakeReviewStoreProvider)
      ..invalidate(fakeNotificationStoreProvider)
      ..invalidate(fakeChatStoreProvider)
      ..invalidate(fakeLaporanStoreProvider)
      ..invalidate(fakeFavoriteStoreProvider);
  }

  @override
  void gagalkanMuatBerikutnya() {
    final repo = _ref.read(itemRepositoryProvider);
    if (repo is FakeItemRepository) repo.debugFailNext = true;
  }

  @override
  String? tokenReset(String email) =>
      _ref.read(fakeAccountStoreProvider).tokenResetUntuk(email);
}
