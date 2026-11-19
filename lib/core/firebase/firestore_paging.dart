import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/page.dart';

typedef DokJson = DocumentSnapshot<Map<String, dynamic>>;
typedef DokQuery = QueryDocumentSnapshot<Map<String, dynamic>>;
typedef QueryJson = Query<Map<String, dynamic>>;
typedef RefJson = DocumentReference<Map<String, dynamic>>;

/// Membuat [Page] dari Query Firestore. `nextCursor` = id dokumen terakhir;
/// snapshot dokumen disimpan supaya halaman berikutnya bisa memakai
/// `startAfterDocument` tanpa membaca ulang.
///
/// Satu objek per repository (cache-nya bersama untuk semua query repository
/// itu). Query wajib sudah punya `orderBy`.
class PagingFirestore {
  final _cache = <String, DokJson>{};

  /// [dokumen] mengambil dokumen cursor bila tidak ada di cache (mis. setelah
  /// aplikasi dibuka ulang): biasanya `koleksi.doc`.
  Future<Page<DokQuery>> ambil(
    QueryJson query, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
    RefJson Function(String id)? dokumen,
  }) async {
    final q = await _mulaiDari(query, cursor, dokumen);
    return _halaman(await q.limit(limit + 1).get(), limit);
  }

  /// Seperti [ambil], tapi terus memancarkan perubahan halaman itu.
  Stream<Page<DokQuery>> pantau(
    QueryJson query, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
    RefJson Function(String id)? dokumen,
  }) async* {
    final q = await _mulaiDari(query, cursor, dokumen);
    yield* q.limit(limit + 1).snapshots().map((s) => _halaman(s, limit));
  }

  Future<QueryJson> _mulaiDari(
    QueryJson query,
    String? cursor,
    RefJson Function(String id)? dokumen,
  ) async {
    if (cursor == null) return query;
    var snap = _cache[cursor];
    if (snap == null) {
      if (dokumen == null) {
        throw StateError(
          'Cursor $cursor tidak dikenal dan tidak bisa diambil.',
        );
      }
      snap = await dokumen(cursor).get();
      _cache[cursor] = snap;
    }
    return query.startAfterDocument(snap);
  }

  /// Satu dokumen lebih dari [limit] diambil untuk tahu masih ada halaman lagi.
  Page<DokQuery> _halaman(QuerySnapshot<Map<String, dynamic>> s, int limit) {
    final adaLagi = s.docs.length > limit;
    final docs = adaLagi ? s.docs.sublist(0, limit) : s.docs;
    for (final d in docs) {
      _cache[d.id] = d;
    }
    return Page(items: docs, nextCursor: adaLagi ? docs.last.id : null);
  }
}

extension PetakanHalaman<A> on Page<A> {
  /// Mengubah isi halaman; `nextCursor` tetap (dihitung dari dokumen mentah,
  /// jadi aman walau [ubah] menyaring sebagian item).
  Page<B> petakan<B>(B Function(A item) ubah) =>
      Page(items: [for (final i in items) ubah(i)], nextCursor: nextCursor);

  /// Untuk konversi yang butuh baca lain sekaligus (mis. `PublicUser` lewat
  /// `whereIn`). Boleh mengembalikan lebih sedikit item.
  Future<Page<B>> petakanSemua<B>(
    Future<List<B>> Function(List<A> items) ubah,
  ) async => Page(items: await ubah(items), nextCursor: nextCursor);
}
