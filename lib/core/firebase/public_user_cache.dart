import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/firebase_user_mapper.dart';
import '../../features/auth/domain/user.dart';
import 'firebase_providers.dart';

/// `PublicUser` untuk daftar (pemilik barang, pihak sewa, penulis ulasan).
/// Firestore tidak punya join: id dari satu halaman dikumpulkan lalu diambil
/// dengan `whereIn` (maks. 30 per panggilan) dan disimpan di memori.
class PublicUserCache {
  PublicUserCache(this._db);

  static const _maksWhereIn = 30;

  final FirebaseFirestore _db;
  final _cache = <String, PublicUser>{};

  /// Pengguna untuk [ids] yang ada di Firestore. Id yang tidak ada (atau akun
  /// yang sudah dihapus) tidak muncul di hasil.
  Future<Map<String, PublicUser>> ambil(Iterable<String> ids) async {
    final unik = ids.toSet();
    final belum = unik.where((id) => !_cache.containsKey(id)).toList();
    for (var i = 0; i < belum.length; i += _maksWhereIn) {
      final potong = belum.sublist(
        i,
        i + _maksWhereIn > belum.length ? belum.length : i + _maksWhereIn,
      );
      final snap = await _db
          .collection('users')
          .where(FieldPath.documentId, whereIn: potong)
          .get();
      for (final d in snap.docs) {
        if (d.data()['dihapusPada'] != null) continue;
        _cache[d.id] = publicUserDariFirestore(d.id, d.data());
      }
    }
    return {
      for (final id in unik)
        if (_cache.containsKey(id)) id: _cache[id]!,
    };
  }

  Future<PublicUser?> satu(String id) async => (await ambil([id]))[id];

  /// Dipanggil bila data [id] berubah (mis. rating setelah ulasan).
  void lupakan(String id) => _cache.remove(id);

  void kosongkan() => _cache.clear();
}

/// Satu cache untuk semua repository Firebase.
final publicUserCacheProvider = Provider<PublicUserCache>(
  (ref) => PublicUserCache(ref.watch(firestoreProvider)),
);
