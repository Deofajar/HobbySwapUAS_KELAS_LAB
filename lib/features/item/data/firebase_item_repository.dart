import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/data/page.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paging.dart';
import '../../../core/firebase/public_user_cache.dart';
import '../../auth/domain/user.dart';
import '../domain/item.dart';
import '../domain/item_filter.dart';
import '../domain/item_repository.dart';
import '../domain/kategori.dart';
import 'firebase_item_mapper.dart';
import 'kata_kunci.dart';
import 'query_barang.dart';

/// [ItemRepository] di Cloud Firestore (`items` + `jadwal`). Query mengikuti
/// tabel "Query per method repository" di docs/firebase/model-firestore.md;
/// yang tidak bisa di-query (kata berikutnya, rating pemilik, hanya tersedia,
/// milik sendiri) disaring di klien pada halaman yang dimuat.
class FirebaseItemRepository implements ItemRepository {
  FirebaseItemRepository({
    required this._auth,
    required this._db,
    required this._users,
  });

  /// Batas halaman mentah per panggilan saat banyak barang tersaring di
  /// klien, supaya satu gulir tidak membaca terlalu banyak dokumen.
  static const _maksPutaran = 5;

  /// Status sewa yang membuat barang tidak boleh dihapus.
  static const _statusAktif = ['menunggu', 'disetujui', 'berlangsung'];

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final PublicUserCache _users;
  final _paging = PagingFirestore();

  CollectionReference<Map<String, dynamic>> get _items =>
      _db.collection('items');

  String? get _viewer => _auth.currentUser?.uid;

  String _uid() {
    final uid = _viewer;
    if (uid == null) throw const ItemException(AppTeks.sesiHabis);
    return uid;
  }

  Future<T> _jalan<T>(Future<T> Function() aksi) =>
      lewatFirebase(aksi, ItemException.new);

  Future<List<ItemListing>> _listings(Iterable<DokJson> docs) =>
      listingDariDokumen(_users, docs);

  /// Mengisi satu halaman sampai [limit] item yang lolos [cocok], dengan
  /// paling banyak [_maksPutaran] halaman mentah. Barang terhapus tidak
  /// pernah ikut.
  Future<Page<ItemListing>> _isiHalaman(
    QueryJson query, {
    required String? cursor,
    required int limit,
    required bool Function(ItemListing l) cocok,
  }) async {
    final hasil = <ItemListing>[];
    var c = cursor;
    for (var i = 0; i < _maksPutaran; i++) {
      final mentah = await _paging.ambil(
        query,
        cursor: c,
        limit: limit,
        dokumen: _items.doc,
      );
      final ada = mentah.items.where((d) => !itemDihapus(d.data()));
      hasil.addAll((await _listings(ada)).where(cocok));
      c = mentah.nextCursor;
      if (c == null || hasil.length >= limit) break;
    }
    return Page(items: hasil, nextCursor: c);
  }

  @override
  Future<Page<ItemListing>> fetchItems({
    String query = '',
    Kategori? kategori,
    ItemSort sort = ItemSort.terpopuler,
    int? hargaMaks,
    bool hanyaTersedia = false,
    bool hanyaBarter = false,
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => _jalan(() async {
    final viewer = _viewer;
    final r = rencanaQueryBarang(
      query: query,
      kategori: kategori,
      sort: sort,
      hargaMaks: hargaMaks,
      hanyaBarter: hanyaBarter,
    );
    QueryJson q = _items;
    for (final e in r.sama.entries) {
      q = q.where(e.key, isEqualTo: e.value);
    }
    if (r.berisi case final token?) {
      q = q.where('kataKunci', arrayContains: token);
    }
    if (r.hargaMaks case final maks?) {
      q = q.where('hargaPerHari', isLessThanOrEqualTo: maks);
    }
    q = q.orderBy(r.urut, descending: r.turun);

    final halaman = await _isiHalaman(
      q,
      cursor: cursor,
      limit: limit,
      cocok: (l) =>
          l.status != ItemStatus.nonaktif &&
          l.item.ownerId != viewer &&
          (!hanyaTersedia || l.status == ItemStatus.tersedia) &&
          cocokPencarian(query, [
            l.item.judul,
            l.item.kategori.label,
            l.item.lokasiKampus,
          ]),
    );
    if (sort != ItemSort.ratingTertinggi) return halaman;
    final urut = [...halaman.items]
      ..sort((a, b) {
        final c = b.owner.rating.compareTo(a.owner.rating);
        return c != 0 ? c : b.item.jumlahDisewa.compareTo(a.item.jumlahDisewa);
      });
    return Page(items: urut, nextCursor: halaman.nextCursor);
  });

  @override
  Future<ItemListing?> itemById(String id) => _jalan(() async {
    final snap = await _items.doc(id).get();
    return (await _listings([snap])).firstOrNull;
  });

  @override
  Future<Page<ItemListing>> itemsByOwner(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => _jalan(() {
    final milikSendiri = userId == _viewer;
    return _isiHalaman(
      _items
          .where('ownerId', isEqualTo: userId)
          .orderBy('dibuatPada', descending: true),
      cursor: cursor,
      limit: limit,
      // Barang terhapus tidak tampil; nonaktif hanya untuk pemiliknya.
      cocok: (l) => milikSendiri || l.status != ItemStatus.nonaktif,
    );
  });

  @override
  Future<Item> create(ItemInput input) => _jalan(() async {
    final uid = _uid();
    final profil = await _db.doc('users/$uid').get();
    if (profil.data()?['statusVerifikasi'] != 'terverifikasi') {
      throw const ItemException(AppTeks.verifikasiDulu);
    }
    final ref = _items.doc();
    final data = itemBaru(input, uid);
    await (_db.batch()
          ..set(ref, {...data, 'dibuatPada': FieldValue.serverTimestamp()})
          ..set(_db.doc('jadwal/${ref.id}'), {
            'ownerId': uid,
            'hari': <String, String>{},
            'blokir': blokirDari(const []),
            'oleh': null,
            'diperbarui': FieldValue.serverTimestamp(),
          }))
        .commit();
    return itemDariFirestore(ref.id, data);
  });

  /// Barang milik user yang sedang masuk dan belum dihapus.
  Future<Map<String, dynamic>> _milikSaya(String id) async {
    final d = (await _items.doc(id).get()).data();
    if (d == null || itemDihapus(d)) {
      throw const ItemException(ItemException.tidakAda);
    }
    if (d['ownerId'] != _uid()) {
      throw const ItemException(ItemException.bukanMilik);
    }
    return d;
  }

  @override
  Future<Item> update(String id, ItemInput input) => _jalan(() async {
    final lama = await _milikSaya(id);
    final isi = isiDariInput(input);
    await _items.doc(id).update(isi);
    return itemDariFirestore(id, {...lama, ...isi});
  });

  @override
  Future<void> setAktif(String id, bool aktif) => _jalan(() async {
    await _milikSaya(id);
    await _items.doc(id).update({'aktif': aktif});
  });

  @override
  Future<void> delete(String id) => _jalan(() async {
    await _milikSaya(id);
    final uid = _uid();
    final bookings = _db.collection('bookings');
    // Query sewa wajib menyertakan pihaknya (rules baca sewa).
    final hasil = await Future.wait([
      bookings
          .where('itemId', isEqualTo: id)
          .where('pemilikId', isEqualTo: uid)
          .where('status', whereIn: _statusAktif)
          .limit(1)
          .get(),
      bookings
          .where('itemTawaranId', isEqualTo: id)
          .where('penyewaId', isEqualTo: uid)
          .where('status', whereIn: _statusAktif)
          .limit(1)
          .get(),
    ]);
    if (hasil.any((s) => s.docs.isNotEmpty)) {
      throw const ItemException(ItemException.sewaAktif);
    }
    await _items.doc(id).update({
      'dihapusPada': FieldValue.serverTimestamp(),
      'aktif': false,
    });
  });
}

/// Dokumen `items` → [ItemListing] beserta pemiliknya (lewat
/// [PublicUserCache]). Dokumen yang tidak ada atau pemiliknya tidak ada
/// dilewati; urutan [docs] dipertahankan. Dipakai juga oleh favorit.
Future<List<ItemListing>> listingDariDokumen(
  PublicUserCache users,
  Iterable<DokJson> docs,
) async {
  final ada = [
    for (final d in docs)
      if (d.data() != null) d,
  ];
  final owners = await users.ambil(
    ada.map((d) => d.data()!['ownerId'] as String? ?? ''),
  );
  return [
    for (final d in ada)
      if (owners[d.data()!['ownerId']] case final owner?)
        _listing(d.id, d.data()!, owner),
  ];
}

ItemListing _listing(String id, Map<String, dynamic> d, PublicUser owner) {
  final s = statusDariFirestore(d);
  return ItemListing(
    item: itemDariFirestore(id, d),
    owner: owner,
    status: s.status,
    disewaSampai: s.sampai,
  );
}
