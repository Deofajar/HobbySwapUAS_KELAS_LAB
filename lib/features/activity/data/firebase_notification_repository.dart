import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/data/page.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paging.dart';
import '../../booking/data/firebase_booking_mapper.dart';
import '../../booking/domain/booking.dart';
import '../../item/data/firebase_item_mapper.dart';
import '../../item/domain/item.dart';
import '../domain/notification_item.dart';
import '../domain/notification_repository.dart';
import 'firebase_notification_mapper.dart';

/// [NotificationRepository] di `users/{uid}/notifikasi`. Hapus = isi
/// `dihapusPada` (bisa diurungkan); daftar dan jumlah belum dibaca realtime.
///
/// Notifikasi untuk orang lain (kejadian sewa) ditulis lewat [tulisKe] di
/// batch [KejadianWriter]; notifikasi untuk diri sendiri (pengingat, hasil
/// verifikasi) lewat [buatPribadi].
class FirebaseNotificationRepository implements NotificationRepository {
  FirebaseNotificationRepository({
    required this._auth,
    required this._db,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Batas dokumen yang dihitung untuk lonceng (tampilannya "9+").
  static const _maksHitung = 100;
  static const _maksBatch = 450;
  static const _maksWhereIn = 30;

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final DateTime Function() _now;
  final _paging = PagingFirestore();

  /// Pengingat yang sudah dicek di sesi ini (tidak perlu transaksi lagi).
  final _pengingatDicek = <String>{};

  CollectionReference<Map<String, dynamic>> _koleksi(String uid) =>
      _db.collection('users/$uid/notifikasi');

  QueryJson _aktif(String uid) =>
      _koleksi(uid).where('dihapusPada', isNull: true);

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const NotificationException(AppTeks.sesiHabis);
    return uid;
  }

  Future<T> _jalan<T>(Future<T> Function() aksi) =>
      lewatFirebase(aksi, NotificationException.new);

  Stream<T> _alir<T>(Stream<T> s) =>
      lewatFirebaseStream(s, NotificationException.new);

  // ------------------------------------------------------------ Tulis

  /// Menambahkan notifikasi untuk [userId] ke [batch]. Rules hanya
  /// mengizinkannya bila [bookingId]/[laporanId] menghubungkan pemicu dan
  /// [userId].
  static void tulisKe(
    WriteBatch batch,
    FirebaseFirestore db, {
    required String userId,
    required TipeNotifikasi tipe,
    required String judul,
    required String isi,
    String? tautan,
    String? bookingId,
    String? laporanId,
  }) => batch.set(
    db.collection('users/$userId/notifikasi').doc(),
    notifikasiBaru(
      tipe: tipe,
      judul: judul,
      isi: isi,
      tautan: tautan,
      bookingId: bookingId,
      laporanId: laporanId,
    ),
  );

  /// Notifikasi untuk diri sendiri dengan id tetap; diabaikan bila sudah ada
  /// (termasuk yang sudah dihapus). Kegagalannya tidak dilempar karena
  /// notifikasi bukan bagian penting alur; hasilnya `false`.
  static Future<bool> buatPribadi(
    FirebaseFirestore db, {
    required String uid,
    required String id,
    required TipeNotifikasi tipe,
    required String judul,
    required String isi,
    String? tautan,
    String? bookingId,
  }) async {
    final ref = db.doc('users/$uid/notifikasi/$id');
    try {
      await db.runTransaction((tx) async {
        if ((await tx.get(ref)).exists) return;
        tx.set(
          ref,
          notifikasiBaru(
            tipe: tipe,
            judul: judul,
            isi: isi,
            tautan: tautan,
            bookingId: bookingId,
          ),
        );
      });
      return true;
    } on FirebaseException catch (e) {
      debugPrint('Notifikasi $id tidak dibuat: ${e.code}');
      return false;
    }
  }

  // ------------------------------------------------------------ Kontrak

  @override
  Stream<Page<NotificationItem>> list(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => _alir(
    _paging
        .pantau(
          _aktif(userId).orderBy('tanggal', descending: true),
          cursor: cursor,
          limit: limit,
          dokumen: _koleksi(userId).doc,
        )
        .map(
          (p) => p.petakan(
            (d) => notifikasiDariFirestore(
              userId,
              d.id,
              d.data(),
              sekarang: _now(),
            ),
          ),
        ),
  );

  @override
  Stream<int> unreadCount(String userId) => _alir(
    _aktif(userId)
        .where('sudahDibaca', isEqualTo: false)
        .limit(_maksHitung)
        .snapshots()
        .map((s) => s.size),
  );

  @override
  Future<void> markRead(String id) => _jalan(
    () => _koleksi(_uid()).doc(id).update({'sudahDibaca': true}),
  );

  @override
  Future<void> markAllRead(String userId) => _jalan(() async {
    final snap = await _aktif(
      userId,
    ).where('sudahDibaca', isEqualTo: false).get();
    for (var i = 0; i < snap.docs.length; i += _maksBatch) {
      final batch = _db.batch();
      for (final d in snap.docs.skip(i).take(_maksBatch)) {
        batch.update(d.reference, {'sudahDibaca': true});
      }
      await batch.commit();
    }
  });

  @override
  Future<void> delete(String id) => _jalan(
    () => _koleksi(
      _uid(),
    ).doc(id).update({'dihapusPada': FieldValue.serverTimestamp()}),
  );

  @override
  Future<void> restore(NotificationItem item) => _jalan(
    () => _koleksi(_uid()).doc(item.id).update({'dihapusPada': null}),
  );

  // ------------------------------------------------------------ Pengingat

  @override
  Stream<void> pantauPengingat(String userId) {
    const aktif = ['disetujui', 'berlangsung'];
    final bookings = _db.collection('bookings');
    final sebagaiPenyewa = bookings
        .where('penyewaId', isEqualTo: userId)
        .where('status', whereIn: aktif);
    // Pada barter, pemilik barang utama juga meminjam barang tawaran.
    final barterMilikku = bookings
        .where('pemilikId', isEqualTo: userId)
        .where('jenis', isEqualTo: 'barter')
        .where('status', whereIn: aktif);

    var penyewa = <DokQuery>[];
    var barter = <DokQuery>[];
    var antrean = Future<void>.value();
    late final StreamController<void> keluar;
    final langganan = <StreamSubscription<Object?>>[];

    void hitung() {
      final p = penyewa;
      final b = barter;
      antrean = antrean.then((_) async {
        try {
          await _buatPengingat(userId, p, b);
          if (!keluar.isClosed) keluar.add(null);
        } on FirebaseException catch (e) {
          debugPrint('Pengingat tidak dibuat: ${e.code}');
        }
      });
    }

    keluar = StreamController<void>(
      onListen: () {
        langganan
          ..add(
            sebagaiPenyewa.snapshots().listen((s) {
              penyewa = s.docs;
              hitung();
            }, onError: keluar.addError),
          )
          ..add(
            barterMilikku.snapshots().listen((s) {
              barter = s.docs;
              hitung();
            }, onError: keluar.addError),
          );
      },
      onCancel: () async {
        for (final l in langganan) {
          await l.cancel();
        }
        await keluar.close();
      },
    );
    return _alir(keluar.stream);
  }

  Future<void> _buatPengingat(
    String userId,
    List<DokQuery> penyewa,
    List<DokQuery> barter,
  ) async {
    final sewa = <Booking>[
      for (final d in penyewa) bookingDariFirestore(d.id, d.data()),
      for (final d in barter)
        if (d.data()['itemTawaranId'] case final String tawaran)
          bookingDariFirestore(
            d.id,
            d.data(),
          ).copyWith(penyewaId: userId, itemId: tawaran),
    ];
    final hariIni = _now();
    bool belumDicek(NotificationItem n) =>
        !_pengingatDicek.contains('$userId/${n.id}');
    // Judul barang baru dibaca bila memang ada pengingat yang belum dicek.
    final perlu = [
      for (final b in sewa)
        if (hitungPengingat([b], (_) => null, hariIni).any(belumDicek)) b,
    ];
    if (perlu.isEmpty) return;

    final items = await _items({for (final b in perlu) b.itemId});
    for (final b in perlu) {
      for (final n in hitungPengingat([b], (id) => items[id], hariIni)) {
        if (!belumDicek(n)) continue;
        final dibuat = await buatPribadi(
          _db,
          uid: userId,
          id: n.id,
          tipe: n.tipe,
          judul: n.judul,
          isi: n.isi,
          tautan: n.tautan,
          bookingId: b.id,
        );
        if (dibuat) _pengingatDicek.add('$userId/${n.id}');
      }
    }
  }

  Future<Map<String, Item>> _items(Set<String> ids) async {
    final semua = ids.toList();
    final hasil = <String, Item>{};
    for (var i = 0; i < semua.length; i += _maksWhereIn) {
      final snap = await _db
          .collection('items')
          .where(
            FieldPath.documentId,
            whereIn: semua.skip(i).take(_maksWhereIn).toList(),
          )
          .get();
      for (final d in snap.docs) {
        hasil[d.id] = itemDariFirestore(d.id, d.data());
      }
    }
    return hasil;
  }
}
