import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/data/page.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paging.dart';
import '../../../core/firebase/public_user_cache.dart';
import '../../item/data/firebase_item_repository.dart';
import '../../item/domain/item.dart';
import '../../item/domain/item_repository.dart';
import '../domain/favorite_repository.dart';

/// [FavoriteRepository] di `users/{uid}/favorit/{itemId}` (isi:
/// `ditandaiPada`). Barangnya diambil dengan `whereIn` per halaman.
class FirebaseFavoriteRepository implements FavoriteRepository {
  FirebaseFavoriteRepository({
    required this._auth,
    required this._db,
    required this._users,
  });

  /// `whereIn` paling banyak 30 nilai; halaman favorit dibatasi ke situ.
  static const _maksWhereIn = 30;

  /// Batas halaman mentah per panggilan bila banyak favorit sudah dihapus.
  static const _maksPutaran = 5;

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final PublicUserCache _users;
  final _paging = PagingFirestore();

  CollectionReference<Map<String, dynamic>> _favorit(String uid) =>
      _db.collection('users/$uid/favorit');

  @override
  Stream<Set<String>> favoritIds(String userId) => lewatFirebaseStream(
    _favorit(userId).snapshots().map((s) => {for (final d in s.docs) d.id}),
    ItemException.new,
  );

  @override
  Future<void> setFavorit(
    String itemId, {
    required bool favorit,
  }) => lewatFirebase(() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const ItemException(AppTeks.sesiHabis);
    final ref = _favorit(uid).doc(itemId);
    if (!favorit) return ref.delete();
    // Rules hanya mengizinkan create; menandai ulang tidak mengubah apa-apa.
    if ((await ref.get()).exists) return;
    await ref.set({'ditandaiPada': FieldValue.serverTimestamp()});
  }, ItemException.new);

  @override
  Future<Page<ItemListing>> favoritku(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => lewatFirebase(() async {
    final ukuran = limit > _maksWhereIn ? _maksWhereIn : limit;
    final query = _favorit(userId).orderBy('ditandaiPada', descending: true);
    final hasil = <ItemListing>[];
    var c = cursor;
    for (var i = 0; i < _maksPutaran; i++) {
      final halaman = await _paging.ambil(
        query,
        cursor: c,
        limit: ukuran,
        dokumen: _favorit(userId).doc,
      );
      hasil.addAll(await _barang([for (final f in halaman.items) f.id]));
      c = halaman.nextCursor;
      if (c == null || hasil.length >= limit) break;
    }
    return Page(items: hasil, nextCursor: c);
  }, ItemException.new);

  /// Barang untuk [ids] dengan urutan yang sama; yang sudah dihapus atau
  /// dinonaktifkan pemiliknya tidak ikut.
  Future<List<ItemListing>> _barang(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final snap = await _db
        .collection('items')
        .where(FieldPath.documentId, whereIn: ids)
        .get();
    final byId = {for (final d in snap.docs) d.id: d};
    final listings = await listingDariDokumen(_users, [
      for (final id in ids) ?byId[id],
    ]);
    return [
      for (final l in listings)
        if (l.status != ItemStatus.nonaktif) l,
    ];
  }
}
