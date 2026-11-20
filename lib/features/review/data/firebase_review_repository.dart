import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/data/page.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paging.dart';
import '../../../core/firebase/kejadian_writer.dart';
import '../../../core/firebase/public_user_cache.dart';
import '../../activity/domain/notification_item.dart';
import '../../booking/domain/booking.dart';
import '../domain/review.dart';
import '../domain/review_repository.dart';

/// `reviews/{id}` → [Review]. Tanpa akses jaringan.
Review reviewDariFirestore(String id, Map<String, dynamic> d) => Review(
  id: id,
  bookingId: d['bookingId'] as String? ?? '',
  dariUserId: d['dariUserId'] as String? ?? '',
  keUserId: d['keUserId'] as String? ?? '',
  itemId: d['itemId'] as String? ?? '',
  peran:
      PeranUlasan.values.where((p) => p.name == d['peran']).firstOrNull ??
      PeranUlasan.penyewaMenilaiPemilik,
  bintang: (d['bintang'] as num?)?.toInt() ?? 0,
  teks: d['teks'] as String? ?? '',
  tag: [for (final t in d['tag'] as List? ?? const []) t.toString()],
  tanggal: d['tanggal'] is Timestamp
      ? (d['tanggal'] as Timestamp).toDate()
      : DateTime.now(),
);

/// Id ulasan deterministik: satu ulasan per orang per sewa.
String idUlasan(String bookingId, String dariUserId) =>
    '${bookingId}_$dariUserId';

/// [ReviewRepository] di Cloud Firestore. Rating penerima disimpan sebagai
/// `totalBintang` + `jumlahUlasan` dan dinaikkan dalam batch yang sama
/// dengan ulasannya (docs/firebase/aturan-firestore.md pola 3).
class FirebaseReviewRepository implements ReviewRepository {
  FirebaseReviewRepository({
    required this._auth,
    required this._db,
    required this._users,
    required this._kejadian,
  });

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final PublicUserCache _users;
  final KejadianWriter _kejadian;
  final _paging = PagingFirestore();

  CollectionReference<Map<String, dynamic>> get _reviews =>
      _db.collection('reviews');

  Future<T> _jalan<T>(Future<T> Function() aksi) =>
      lewatFirebase(aksi, ReviewException.new);

  @override
  Future<Review> submit({
    required String bookingId,
    required int bintang,
    String teks = '',
    List<String> tag = const [],
  }) => _jalan(() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const ReviewException(AppTeks.sesiHabis);
    final b = (await _db.doc('bookings/$bookingId').get()).data();
    if (b == null) throw const ReviewException(AppTeks.sewaTidakDitemukan);

    final PeranUlasan peran;
    final String keUserId;
    if (uid == b['penyewaId']) {
      peran = PeranUlasan.penyewaMenilaiPemilik;
      keUserId = b['pemilikId'] as String;
    } else if (uid == b['pemilikId']) {
      peran = PeranUlasan.pemilikMenilaiPenyewa;
      keUserId = b['penyewaId'] as String;
    } else {
      throw const ReviewException(ReviewException.bukanPihak);
    }
    if (b['status'] != StatusBooking.selesai.name) {
      throw const ReviewException(ReviewException.belumSelesai);
    }
    if (bintang < 1 || bintang > 5) {
      throw const ReviewException(ReviewException.bintangSalah);
    }
    final masalah = periksaCerita(bintang, teks);
    if (masalah != null) throw ReviewException(masalah);

    final rid = idUlasan(bookingId, uid);
    final ref = _reviews.doc(rid);
    if ((await ref.get()).exists) {
      throw const ReviewException(ReviewException.sudahMenilai);
    }
    final data = {
      'bookingId': bookingId,
      'dariUserId': uid,
      'keUserId': keUserId,
      'itemId': b['itemId'],
      'peran': peran.name,
      'bintang': bintang,
      'teks': teks.trim(),
      'tag': tag.toSet().toList(),
    };
    await (_db.batch()
          ..set(ref, {...data, 'tanggal': FieldValue.serverTimestamp()})
          ..update(_db.doc('users/$keUserId'), {
            'totalBintang': FieldValue.increment(bintang),
            'jumlahUlasan': FieldValue.increment(1),
            'ulasanTerakhir': rid,
          }))
        .commit();
    _users.lupakan(keUserId);

    final (profil, item) = await (
      _db.doc('users/$uid').get(),
      _db.doc('items/${b['itemId']}').get(),
    ).wait;
    await _kejadian.catat(
      pemicuId: uid,
      lawanId: keUserId,
      itemId: b['itemId'] as String,
      bookingId: bookingId,
      tipe: TipeNotifikasi.ulasanBaru,
      judul: 'Ulasan baru untukmu',
      isi:
          '${profil.data()?['nama'] ?? 'Seseorang'} memberi ★$bintang untuk '
          '${item.data()?['judul'] ?? 'barangmu'}.',
      tautan: '/profil/ulasan',
    );
    return reviewDariFirestore(rid, {...data, 'tanggal': Timestamp.now()});
  });

  @override
  Future<Page<ReviewDetail>> reviewsFor(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => _jalan(() async {
    final halaman = await _paging.ambil(
      _reviews
          .where('keUserId', isEqualTo: userId)
          .orderBy('tanggal', descending: true),
      cursor: cursor,
      limit: limit,
      dokumen: _reviews.doc,
    );
    final reviews = [
      for (final d in halaman.items) reviewDariFirestore(d.id, d.data()),
    ];
    final dari = await _users.ambil(reviews.map((r) => r.dariUserId));
    return Page(
      items: [
        for (final r in reviews)
          if (dari[r.dariUserId] case final u?)
            ReviewDetail(review: r, dari: u),
      ],
      nextCursor: halaman.nextCursor,
    );
  });

  @override
  Future<Page<Review>> reviewsBy(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => _jalan(() async {
    final halaman = await _paging.ambil(
      _reviews
          .where('dariUserId', isEqualTo: userId)
          .orderBy('tanggal', descending: true),
      cursor: cursor,
      limit: limit,
      dokumen: _reviews.doc,
    );
    return halaman.petakan((d) => reviewDariFirestore(d.id, d.data()));
  });
}
