// Alur B2b terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b2_favorit_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/features/favorit/data/firebase_favorite_repository.dart';
import 'package:hobby_swab/features/item/domain/item_repository.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseFavoriteRepository repo;

  Future<List<String>> favoritku({int limit = 20}) async => [
    for (final l in (await repo.favoritku(_greg, limit: limit)).items)
      l.item.id,
  ];

  setUpAll(() async {
    await siapkanFirebase();
    await fb.FirebaseAuth.instance.signOut();
    await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
      email: 'gregorian@students.usu.ac.id',
      password: 'hobbyswap2026',
    );
    repo = FirebaseFavoriteRepository(
      auth: fb.FirebaseAuth.instance,
      db: FirebaseFirestore.instance,
      users: PublicUserCache(FirebaseFirestore.instance),
    );
  });

  testWidgets('favorit seed: terbaru dulu, barang terhapus disaring', (
    _,
  ) async {
    expect(
      await repo.favoritIds(_greg).first,
      containsAll(['itm-001', 'itm-004', 'itm-dihapus']),
    );
    expect(await favoritku(), ['itm-004', 'itm-001']);
  });

  testWidgets('tandai dan lepas favorit idempoten, stream ikut berubah', (
    _,
  ) async {
    final masuk = repo
        .favoritIds(_greg)
        .firstWhere((ids) => ids.contains('itm-002'));
    await repo.setFavorit('itm-002', favorit: true);
    await repo.setFavorit('itm-002', favorit: true);
    await masuk.timeout(const Duration(seconds: 10));
    expect((await favoritku()).first, 'itm-002');

    final keluar = repo
        .favoritIds(_greg)
        .firstWhere((ids) => !ids.contains('itm-002'));
    await repo.setFavorit('itm-002', favorit: false);
    await repo.setFavorit('itm-002', favorit: false);
    await keluar.timeout(const Duration(seconds: 10));
    expect(await favoritku(), ['itm-004', 'itm-001']);
  });

  testWidgets('paging Favoritku', (_) async {
    final satu = await repo.favoritku(_greg, limit: 1);
    expect(satu.items.map((l) => l.item.id), ['itm-004']);
    expect(satu.nextCursor, isNotNull);
    final dua = await repo.favoritku(_greg, limit: 1, cursor: satu.nextCursor);
    expect(dua.items.map((l) => l.item.id), ['itm-001']);
  });

  testWidgets('favorit orang lain tidak bisa dibaca', (_) async {
    await expectLater(
      repo.favoritIds('usr-003').first,
      throwsA(isA<ItemException>()),
    );
    await fb.FirebaseAuth.instance.signOut();
  });
}
