import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/data/page.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paging.dart';
import '../../../core/firebase/jadwal_reader.dart';
import '../../../core/firebase/kejadian_writer.dart';
import '../../../core/firebase/public_user_cache.dart';
import '../../../core/firebase/tanggal_wib.dart';
import '../../activity/domain/notification_item.dart';
import '../../auth/data/firebase_user_mapper.dart';
import '../../auth/domain/user.dart';
import '../../chat/domain/chat_message.dart';
import '../../item/data/firebase_item_mapper.dart';
import '../../item/domain/item.dart';
import '../domain/booking.dart';
import '../domain/booking_repository.dart';
import '../domain/booking_rules.dart';
import '../domain/owner_stats.dart';
import 'firebase_booking_mapper.dart';

/// [BookingRepository] di Cloud Firestore. B3a: mengajukan sewa, daftar
/// sewa, detail, dan tanggal terkunci. Transisi status menyusul di B3b/B3c,
/// barter di B6a (lihat docs/firebase/rencana-backend.md).
class FirebaseBookingRepository implements BookingRepository {
  FirebaseBookingRepository({
    required this._auth,
    required this._db,
    required this._users,
    required this._kejadian,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const _maksWhereIn = 30;

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final PublicUserCache _users;
  final KejadianWriter _kejadian;
  final DateTime Function() _now;
  final _paging = PagingFirestore();

  CollectionReference<Map<String, dynamic>> get _bookings =>
      _db.collection('bookings');

  DateTime get _hariIni => hariIniWib(_now());

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const BookingException(AppTeks.sesiHabis);
    return uid;
  }

  Future<T> _jalan<T>(Future<T> Function() aksi) =>
      lewatFirebase(aksi, BookingException.new);

  Never _belum(String method, String sesi) => throw UnimplementedError(
    'FirebaseBookingRepository.$method dibuat di sesi $sesi '
    '(docs/firebase/rencana-backend.md).',
  );

  // ---------------------------------------------------------------- B3a

  @override
  Future<Booking> create({
    required String itemId,
    required DateTime mulai,
    required DateTime kembali,
    String? pesan,
  }) => _jalan(() async {
    final uid = _uid();
    final start = DateTime(mulai.year, mulai.month, mulai.day);
    final end = DateTime(kembali.year, kembali.month, kembali.day);

    final (profil, itemSnap) = await (
      _db.doc('users/$uid').get(),
      _db.doc('items/$itemId').get(),
    ).wait;
    final penyewa = profil.data();
    if (penyewa == null) throw const BookingException(AppTeks.sesiHabis);
    if (penyewa['statusVerifikasi'] != 'terverifikasi') {
      throw const BookingException(AppTeks.verifikasiDulu);
    }
    final item = itemSnap.data();
    if (item == null || itemDihapus(item)) {
      throw const BookingException(BookingException.barangTidakAda);
    }
    if (item['ownerId'] == uid) {
      throw const BookingException(BookingException.barangSendiri);
    }
    if (item['aktif'] != true) {
      throw const BookingException(BookingException.barangNonaktif);
    }

    final masalah = periksaRentang(
      mulai: start,
      kembali: end,
      hariIni: _hariIni,
    );
    if (masalah != null) throw BookingException(masalah.pesan);
    if (rentangMelewatiBlokir(start, end, await bacaJadwal(_db, [itemId]))) {
      throw const BookingConflictException();
    }

    // Hanya dicegah di klien (rules tidak bisa query): pengajuan menunggu
    // milik sendiri yang bertumpuk untuk barang yang sama.
    final menunggu = await _bookings
        .where('penyewaId', isEqualTo: uid)
        .where('itemId', isEqualTo: itemId)
        .where('status', isEqualTo: StatusBooking.menunggu.name)
        .get();
    final ganda = menunggu.docs.any((d) {
      final b = bookingDariFirestore(d.id, d.data());
      return rentangBertumpuk(start, end, b.tanggalMulai, b.tanggalKembali);
    });
    if (ganda) throw const BookingException(BookingException.pengajuanGanda);

    final pemilikId = item['ownerId'] as String;
    final ref = _bookings.doc();
    final data = sewaBaru(
      itemId: itemId,
      penyewaId: uid,
      pemilikId: pemilikId,
      hargaPerHari: (item['hargaPerHari'] as num).toInt(),
      mulai: start,
      kembali: end,
      pesan: pesan,
    );
    await ref.set({...data, 'dibuatPada': FieldValue.serverTimestamp()});

    final nama = publicUserDariFirestore(uid, penyewa).nama;
    await _kejadian.catat(
      pemicuId: uid,
      lawanId: pemilikId,
      itemId: itemId,
      bookingId: ref.id,
      kejadian: KejadianSewa.dikirim,
      tipe: TipeNotifikasi.pengajuanBaru,
      judul: 'Pengajuan baru untuk ${item['judul']}',
      isi:
          '$nama ingin menyewa ${data['lama']} hari. '
          'Cek dan jawab, ya.',
      tautan: '/pengajuan',
    );
    return bookingDariFirestore(ref.id, data, sekarang: _now());
  });

  @override
  Future<Page<BookingDetail>> bookingsForRenter(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => _daftar('penyewaId', userId, cursor, limit);

  @override
  Future<Page<BookingDetail>> bookingsForOwner(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => _daftar('pemilikId', userId, cursor, limit);

  /// Query sewa wajib membawa `penyewaId == uid` atau `pemilikId == uid`
  /// (rules baca sewa hanya untuk pihaknya).
  Future<Page<BookingDetail>> _daftar(
    String pihak,
    String userId,
    String? cursor,
    int limit,
  ) => _jalan(() async {
    final halaman = await _paging.ambil(
      _bookings
          .where(pihak, isEqualTo: userId)
          .orderBy('dibuatPada', descending: true),
      cursor: cursor,
      limit: limit,
      dokumen: _bookings.doc,
    );
    final docs = await _tutupKedaluwarsa(halaman.items);
    return Page(items: await _details(docs), nextCursor: halaman.nextCursor);
  });

  /// Pengajuan menunggu yang tanggal mulainya sudah lewat ditutup sebagai
  /// ditolak ("Kedaluwarsa"). Mengembalikan data yang sudah diperbarui.
  Future<List<(String, Map<String, dynamic>)>> _tutupKedaluwarsa(
    List<DokQuery> docs,
  ) async {
    final hariIni = _hariIni;
    final lewat = docs.where((d) => sudahKedaluwarsa(d.data(), hariIni));
    if (lewat.isNotEmpty) {
      final batch = _db.batch();
      for (final d in lewat) {
        batch.update(d.reference, {
          'status': StatusBooking.ditolak.name,
          'alasanTolak': BookingException.kedaluwarsa,
          'ditolakPada': FieldValue.serverTimestamp(),
        });
      }
      try {
        await batch.commit();
      } on FirebaseException catch (e) {
        // Tetap tampilkan daftar; dicoba lagi saat daftar dimuat ulang.
        debugPrint('Gagal menutup pengajuan kedaluwarsa: ${e.code}');
        return [for (final d in docs) (d.id, d.data())];
      }
    }
    return [
      for (final d in docs)
        (
          d.id,
          sudahKedaluwarsa(d.data(), hariIni)
              ? {
                  ...d.data(),
                  'status': StatusBooking.ditolak.name,
                  'alasanTolak': BookingException.kedaluwarsa,
                }
              : d.data(),
        ),
    ];
  }

  /// Sewa → [BookingDetail]: barang (termasuk yang sudah dihapus, untuk
  /// riwayat) lewat `whereIn`, kedua pihak lewat [PublicUserCache].
  Future<List<BookingDetail>> _details(
    List<(String, Map<String, dynamic>)> docs,
  ) async {
    if (docs.isEmpty) return const [];
    final itemIds = {
      for (final (_, d) in docs) ...[
        d['itemId'] as String,
        if (d['itemTawaranId'] case final String t) t,
      ],
    }.toList();
    final userIds = {
      for (final (_, d) in docs) ...[
        d['penyewaId'] as String,
        d['pemilikId'] as String,
      ],
    };
    final (items, users) = await (
      _ambilItems(itemIds),
      _users.ambil(userIds),
    ).wait;
    return [
      for (final (id, d) in docs) ?_detail(id, d, items, users),
    ];
  }

  BookingDetail? _detail(
    String id,
    Map<String, dynamic> d,
    Map<String, Item> items,
    Map<String, PublicUser> users,
  ) {
    final booking = bookingDariFirestore(id, d, sekarang: _now());
    final item = items[booking.itemId];
    final penyewa = users[booking.penyewaId];
    final pemilik = users[d['pemilikId']];
    final tawaran = booking.itemTawaranId == null
        ? null
        : items[booking.itemTawaranId];
    if (item == null || penyewa == null || pemilik == null) return null;
    if (booking.barter && tawaran == null) return null;
    return BookingDetail(
      booking: booking,
      item: item,
      penyewa: penyewa,
      pemilik: pemilik,
      itemTawaran: tawaran,
    );
  }

  Future<Map<String, Item>> _ambilItems(List<String> ids) async {
    final hasil = <String, Item>{};
    for (var i = 0; i < ids.length; i += _maksWhereIn) {
      final potong = ids.sublist(
        i,
        i + _maksWhereIn > ids.length ? ids.length : i + _maksWhereIn,
      );
      final snap = await _db
          .collection('items')
          .where(FieldPath.documentId, whereIn: potong)
          .get();
      for (final d in snap.docs) {
        hasil[d.id] = itemDariFirestore(d.id, d.data());
      }
    }
    return hasil;
  }

  @override
  Future<BookingDetail?> bookingById(String bookingId) => _jalan(() async {
    final snap = await _bookings.doc(bookingId).get();
    final d = snap.data();
    if (d == null) return null;
    return (await _details([(snap.id, d)])).firstOrNull;
  });

  @override
  Future<List<RentangTanggal>> blockedDates(String itemId) =>
      _jalan(() => bacaJadwal(_db, [itemId]));

  // ------------------------------------------------- B3b, B3c, B6a

  @override
  Future<int> approve(String bookingId) => _belum('approve', 'B3b');

  @override
  Future<void> reject(String bookingId, String alasan) =>
      _belum('reject', 'B3b');

  @override
  Future<void> cancel(String bookingId) => _belum('cancel', 'B3b');

  @override
  Future<void> batalkanSewa(String bookingId, String alasan) =>
      _belum('batalkanSewa', 'B3c');

  @override
  Future<Booking> catatPembayaran(
    String bookingId, {
    required MetodeBayar metode,
    required bool diterima,
  }) => _belum('catatPembayaran', 'B3c');

  @override
  Future<Booking> catatDenda(
    String bookingId, {
    required bool diterima,
    String? itemId,
  }) => _belum('catatDenda', 'B3c');

  @override
  Future<RingkasanSewa> ringkasan() => _belum('ringkasan', 'B3c');

  @override
  Future<Booking> createBarter({
    required String itemId,
    required String itemTawaranId,
    required DateTime mulai,
    required DateTime kembali,
    String? pesan,
  }) => _belum('createBarter', 'B6a');

  @override
  Future<Booking> counterBarter(String bookingId, String itemTawaranBaruId) =>
      _belum('counterBarter', 'B6a');

  @override
  Future<Booking> setujuiCounter(String bookingId) =>
      _belum('setujuiCounter', 'B6a');

  @override
  Future<List<RentangTanggal>> blockedDatesBarter(
    String itemId,
    String itemTawaranId,
  ) => _belum('blockedDatesBarter', 'B6a');
}
