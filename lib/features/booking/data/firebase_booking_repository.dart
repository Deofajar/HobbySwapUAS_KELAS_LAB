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
import '../../../core/firebase/transaksi_aman.dart';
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

/// [BookingRepository] di Cloud Firestore: sewa (B3a–B3c) dan barter (B6a).
/// Lihat docs/firebase/rencana-backend.md.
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

  Future<T> _transaksi<T>(Future<T> Function(Transaction tx) aksi) =>
      transaksiAman(_db, aksi);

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
    final rapi = await _rapikan(
      halaman.items,
      pemilik: pihak == 'pemilikId' ? userId : null,
    );
    final details = await _details(rapi.docs);
    // Jarang terjadi; ditunggu supaya tetap tertulis atas nama pemilik.
    await Future.wait([
      for (final d in details)
        if (rapi.autoTolak.contains(d.booking.id)) _kabarTolakOtomatis(d),
    ]);
    return Page(items: details, nextCursor: halaman.nextCursor);
  });

  /// Menutup pengajuan yang tidak mungkin lagi disetujui, saat daftar dimuat:
  /// - tanggal mulai sudah lewat → ditolak "Kedaluwarsa" (kedua pihak);
  /// - [pemilik] saja: hari pengajuan sudah terkunci sewa lain di
  ///   `jadwal.hari` → ditolak otomatis (auto-tolak susulan, mis. pengajuan
  ///   yang masuk setelah approve, atau yang tak terbaca saat approve barter).
  /// Mengembalikan data yang sudah diperbarui dan id yang ditolak otomatis.
  Future<({List<(String, Map<String, dynamic>)> docs, Set<String> autoTolak})>
  _rapikan(List<DokQuery> docs, {String? pemilik}) async {
    final asli = [for (final d in docs) (d.id, d.data())];
    final hariIni = _hariIni;
    final alasan = <String, String>{
      for (final d in docs)
        if (sudahKedaluwarsa(d.data(), hariIni))
          d.id: BookingException.kedaluwarsa,
    };
    if (pemilik != null) {
      final calon = [
        for (final d in docs)
          if (!alasan.containsKey(d.id) &&
              d.data()['pemilikId'] == pemilik &&
              bisaDitolakPemilik(d.data()))
            d,
      ];
      final jadwal = await _jadwal({
        for (final d in calon) ..._idBarang(d.data()),
      });
      for (final d in calon) {
        final hari = hariSewa(d.data());
        final bentrok = _idBarang(d.data()).any(
          (id) => bentrokJadwal(hari, jadwal[id], d.id, denganBlokir: false),
        );
        if (bentrok) alasan[d.id] = BookingException.autoTolak;
      }
    }
    if (alasan.isEmpty) return (docs: asli, autoTolak: const <String>{});

    final batch = _db.batch();
    for (final d in docs) {
      if (alasan[d.id] case final a?) {
        batch.update(d.reference, {
          'status': StatusBooking.ditolak.name,
          'alasanTolak': a,
          'ditolakPada': FieldValue.serverTimestamp(),
        });
      }
    }
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      // Tetap tampilkan daftar; dicoba lagi saat daftar dimuat ulang.
      debugPrint('Gagal menutup pengajuan lama: ${e.code}');
      return (docs: asli, autoTolak: const <String>{});
    }
    return (
      docs: [
        for (final (id, d) in asli)
          (
            id,
            alasan.containsKey(id)
                ? {
                    ...d,
                    'status': StatusBooking.ditolak.name,
                    'alasanTolak': alasan[id],
                  }
                : d,
          ),
      ],
      autoTolak: {
        for (final e in alasan.entries)
          if (e.value == BookingException.autoTolak) e.key,
      },
    );
  }

  List<String> _idBarang(Map<String, dynamic> d) => [
    d['itemId'] as String,
    if (d['itemTawaranId'] case final String t) t,
  ];

  Future<Map<String, Map<String, dynamic>?>> _jadwal(Set<String> ids) async {
    final snaps = await Future.wait([
      for (final id in ids) _db.doc('jadwal/$id').get(),
    ]);
    return {for (final s in snaps) s.id: s.data()};
  }

  /// Notifikasi + pesan sistem untuk pengajuan yang ditolak otomatis oleh
  /// pemilik yang sedang masuk.
  Future<void> _kabarTolakOtomatis(BookingDetail d) => _kejadian.catat(
    pemicuId: d.pemilik.id,
    lawanId: d.booking.penyewaId,
    itemId: d.booking.itemId,
    bookingId: d.booking.id,
    kejadian: KejadianSewa.ditolak,
    tipe: TipeNotifikasi.pengajuanDitolak,
    judul: 'Pengajuanmu ditolak',
    isi: '${d.item.judul}: tanggalnya sudah diambil orang lain.',
    tautan: '/sewaan?tab=riwayat',
  );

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
    return [for (final (id, d) in docs) ?_detail(id, d, items, users)];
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

  // ---------------------------------------------------------------- B3b

  /// Pengajuan menunggu untuk barang milik [uid] yang boleh dijawab pemilik.
  void _periksaPengajuanMasuk(Map<String, dynamic>? d, String uid) {
    if (d == null) {
      throw const BookingException(BookingException.pengajuanTidakAda);
    }
    if (d['pemilikId'] != uid) {
      throw const BookingException(BookingException.bukanPengajuanMu);
    }
    if (d['status'] != StatusBooking.menunggu.name) {
      throw const BookingException(BookingException.sudahDiproses);
    }
    if (d['perluTanggapanPengaju'] == true) {
      throw const BookingException(BookingException.menungguPengaju);
    }
  }

  /// Pola "Auto-tolak saat menyetujui" (docs/firebase/aturan-firestore.md):
  /// query calon di luar transaksi, lalu di dalam transaksi semua baca
  /// dulu (sewa, jadwal, barang, calon), periksa, baru tulis: kunci jadwal,
  /// status + snapshot denda, dan tolak calon yang bertumpuk.
  @override
  Future<int> approve(String bookingId) =>
      _jalan(() => _setujui(bookingId, olehPengaju: false));

  /// Tawaran barter milik [uid] yang barangnya diminta pemilik (counter).
  void _periksaCounterUntukku(Map<String, dynamic>? d, String uid) {
    if (d == null || d['penyewaId'] != uid) {
      throw const BookingException(BookingException.tawaranTidakAda);
    }
    if (d['jenis'] != JenisTransaksi.barter.name) {
      throw const BookingException(BookingException.bukanBarter);
    }
    if (d['status'] != StatusBooking.menunggu.name ||
        d['perluTanggapanPengaju'] != true) {
      throw const BookingException(BookingException.tidakMenungguJawaban);
    }
  }

  /// Inti [approve] dan [setujuiCounter]. [olehPengaju]: pengaju barter
  /// menyetujui barang yang diminta pemilik. Calon auto-tolak yang dicari
  /// sama: pengajuan ke barang milik saya, dan tawaran barter saya sendiri
  /// yang memakai barang ini (pengaju memiliki barang tawaran).
  Future<int> _setujui(String bookingId, {required bool olehPengaju}) async {
    final uid = _uid();
    final ref = _bookings.doc(bookingId);
    final awal = (await ref.get()).data();
    void periksa(Map<String, dynamic>? d) => olehPengaju
        ? _periksaCounterUntukku(d, uid)
        : _periksaPengajuanMasuk(d, uid);
    periksa(awal);
    final itemIds = _idBarang(awal!);

    // Calon yang mungkin bertumpuk DAN boleh dibaca saya (rules baca sewa).
    final calonSnap = await Future.wait([
      for (final id in itemIds) ...[
        // Pengajuan lain ke barang milik saya.
        _bookings
            .where('itemId', isEqualTo: id)
            .where('pemilikId', isEqualTo: uid)
            .where('status', isEqualTo: StatusBooking.menunggu.name)
            .get(),
        // Tawaran barter saya sendiri yang memakai barang ini.
        _bookings
            .where('itemTawaranId', isEqualTo: id)
            .where('penyewaId', isEqualTo: uid)
            .where('status', isEqualTo: StatusBooking.menunggu.name)
            .get(),
      ],
    ]);
    final calon = {
      for (final s in calonSnap)
        for (final d in s.docs)
          if (d.id != bookingId) d.id: d.reference,
    };

    final hasil = await _transaksi((tx) async {
      // 1. Semua baca dulu.
      final b = (await tx.get(ref)).data();
      final jadwal = {
        for (final id in itemIds)
          id: (await tx.get(_db.doc('jadwal/$id'))).data(),
      };
      final items = {
        for (final id in itemIds)
          id: (await tx.get(_db.doc('items/$id'))).data(),
      };
      final lain = [for (final r in calon.values) await tx.get(r)];

      // 2. Periksa ulang dengan data terbaru.
      periksa(b);
      if ((b!['mulai'] as String).compareTo(formatTanggal(_hariIni)) < 0) {
        throw const BookingException(BookingException.mulaiLewat);
      }
      final utama = items[b['itemId']];
      if (utama == null || itemDihapus(utama)) {
        throw const BookingException(BookingException.barangTidakAda);
      }
      final hari = hariSewa(b);
      for (final id in itemIds) {
        if (bentrokJadwal(hari, jadwal[id], bookingId)) {
          throw BookingConflictException(
            'Tanggalnya bentrok dengan jadwal ${items[id]?['judul'] ?? 'barang ini'}.',
          );
        }
      }

      // 3. Tulis.
      for (final id in itemIds) {
        tx.update(_db.doc('jadwal/$id'), {
          for (final h in hari) FieldPath(['hari', h]): bookingId,
          'oleh': bookingId,
          'diperbarui': FieldValue.serverTimestamp(),
        });
      }
      final tawaran = b['itemTawaranId'] as String?;
      tx.update(ref, {
        'status': StatusBooking.disetujui.name,
        if (olehPengaju) 'perluTanggapanPengaju': false,
        'disetujuiPada': FieldValue.serverTimestamp(),
        'dendaPerHariSnapshot': (utama['dendaPerHari'] as num?)?.toInt() ?? 0,
        'dendaTawaranPerHariSnapshot': tawaran == null
            ? 0
            : (items[tawaran]?['dendaPerHari'] as num?)?.toInt() ?? 0,
      });
      final ditolak = <(String, Map<String, dynamic>)>[];
      final dibatalkan = <(String, Map<String, dynamic>)>[];
      for (final l in lain) {
        final d = l.data();
        if (d == null || !bertumpukHari(hariSewa(d), hari)) continue;
        if (d['pemilikId'] == uid && bisaDitolakPemilik(d)) {
          tx.update(l.reference, {
            'status': StatusBooking.ditolak.name,
            'alasanTolak': BookingException.autoTolak,
            'ditolakPada': FieldValue.serverTimestamp(),
          });
          ditolak.add((l.id, d));
        } else if (d['penyewaId'] == uid &&
            d['status'] == StatusBooking.menunggu.name) {
          // Barang saya sudah terpakai: tawaran barter saya sendiri ditarik.
          tx.update(l.reference, {
            'status': StatusBooking.dibatalkan.name,
            'dibatalkanOleh': uid,
            'dibatalkanPada': FieldValue.serverTimestamp(),
            'alasanBatal': BookingException.autoTolak,
          });
          dibatalkan.add((l.id, d));
        }
      }
      return (b: b, utama: utama, ditolak: ditolak, dibatalkan: dibatalkan);
    });

    // 4. Setelah transaksi: notifikasi + pesan sistem (gagal pun sewa benar).
    final judul = hasil.utama['judul'] as String? ?? 'Barangmu';
    final barter = hasil.b['jenis'] == JenisTransaksi.barter.name;
    await _kejadian.catat(
      pemicuId: uid,
      lawanId: hasil.b[olehPengaju ? 'pemilikId' : 'penyewaId'] as String,
      itemId: hasil.b['itemId'] as String,
      bookingId: bookingId,
      kejadian: barter ? KejadianSewa.barterDisetujui : KejadianSewa.disetujui,
      tipe: TipeNotifikasi.pengajuanDisetujui,
      judul: barter ? 'Barter disepakati' : 'Pengajuanmu disetujui',
      isi: barter
          ? '$judul ditukar pinjam. Isi checklist kedua barang saat bertemu, ya.'
          : '$judul. Isi checklist saat ambil barang, ya.',
      tautan: olehPengaju ? '/pengajuan' : '/sewaan',
    );
    for (final (id, d) in hasil.ditolak) {
      await _kejadian.catat(
        pemicuId: uid,
        lawanId: d['penyewaId'] as String,
        itemId: d['itemId'] as String,
        bookingId: id,
        kejadian: KejadianSewa.ditolak,
        tipe: TipeNotifikasi.pengajuanDitolak,
        judul: 'Pengajuanmu ditolak',
        isi: '$judul: tanggalnya sudah diambil orang lain.',
        tautan: '/sewaan?tab=riwayat',
      );
    }
    for (final (id, d) in hasil.dibatalkan) {
      await _kejadian.catat(
        pemicuId: uid,
        lawanId: d['pemilikId'] as String,
        itemId: d['itemId'] as String,
        bookingId: id,
        kejadian: KejadianSewa.dibatalkan,
        tipe: TipeNotifikasi.sewaDibatalkan,
        judul: 'Tawaran barter dibatalkan',
        isi: 'Barang yang ditawarkan sudah dipinjam orang lain di tanggal itu.',
        tautan: '/pengajuan',
      );
    }
    return hasil.ditolak.length + hasil.dibatalkan.length;
  }

  @override
  Future<void> reject(String bookingId, String alasan) => _jalan(() async {
    final uid = _uid();
    final teks = alasan.trim();
    if (teks.length < 3) {
      throw const BookingException(BookingException.alasanTolakKosong);
    }
    final ref = _bookings.doc(bookingId);
    final d = (await ref.get()).data();
    _periksaPengajuanMasuk(d, uid);
    await ref.update({
      'status': StatusBooking.ditolak.name,
      'alasanTolak': teks,
      'ditolakPada': FieldValue.serverTimestamp(),
    });
    final item = (await _db.doc('items/${d!['itemId']}').get()).data();
    await _kejadian.catat(
      pemicuId: uid,
      lawanId: d['penyewaId'] as String,
      itemId: d['itemId'] as String,
      bookingId: bookingId,
      kejadian: KejadianSewa.ditolak,
      tipe: TipeNotifikasi.pengajuanDitolak,
      judul: 'Pengajuanmu ditolak',
      isi: '${item?['judul'] ?? 'Barang'}: $teks',
      tautan: '/sewaan?tab=riwayat',
    );
  });

  @override
  Future<void> cancel(String bookingId) => _jalan(() async {
    final uid = _uid();
    final ref = _bookings.doc(bookingId);
    final d = (await ref.get()).data();
    if (d == null || d['penyewaId'] != uid) {
      throw const BookingException(BookingException.pengajuanTidakDitemukan);
    }
    if (d['status'] != StatusBooking.menunggu.name) {
      throw const BookingException(BookingException.sudahDijawab);
    }
    await ref.update({
      'status': StatusBooking.dibatalkan.name,
      'dibatalkanOleh': uid,
      'dibatalkanPada': FieldValue.serverTimestamp(),
    });
    final (item, profil) = await (
      _db.doc('items/${d['itemId']}').get(),
      _db.doc('users/$uid').get(),
    ).wait;
    final nama = profil.data()?['nama'] ?? 'Penyewa';
    await _kejadian.catat(
      pemicuId: uid,
      lawanId: d['pemilikId'] as String,
      itemId: d['itemId'] as String,
      bookingId: bookingId,
      kejadian: KejadianSewa.dibatalkan,
      tipe: TipeNotifikasi.sewaDibatalkan,
      judul: 'Pengajuan dibatalkan',
      isi:
          '$nama membatalkan pengajuan ${item.data()?['judul'] ?? 'barangmu'}.',
      tautan: '/pengajuan',
    );
  });

  // ---------------------------------------------------------------- B3c

  /// Sewa yang melibatkan [uid] (penyewa atau pemilik).
  Map<String, dynamic> _sewaSaya(Map<String, dynamic>? d, String uid) {
    if (d == null) throw const BookingException(AppTeks.sewaTidakDitemukan);
    if (d['penyewaId'] != uid && d['pemilikId'] != uid) {
      throw const BookingException(BookingException.bukanPihak);
    }
    return d;
  }

  /// Transaksi: status → dibatalkan, kunci jadwal semua barangnya dilepas,
  /// dan `jumlahBatalMendadak + 1` bila hari H sampai tanggal kembali.
  @override
  Future<void> batalkanSewa(String bookingId, String alasan) =>
      _jalan(() async {
        final uid = _uid();
        final teks = alasan.trim();
        if (teks.length < 3) {
          throw const BookingException(BookingException.alasanBatalKosong);
        }
        final ref = _bookings.doc(bookingId);
        final d = await _transaksi((tx) async {
          final d = _sewaSaya((await tx.get(ref)).data(), uid);
          if (d['status'] != StatusBooking.disetujui.name) {
            throw BookingException(
              d['status'] == StatusBooking.berlangsung.name
                  ? BookingException.sudahBerlangsung
                  : BookingException.tidakBisaBatal,
            );
          }
          final hari = hariSewa(d);
          final itemIds = _idBarang(d);
          final jadwal = {
            for (final id in itemIds)
              id: (await tx.get(_db.doc('jadwal/$id'))).data(),
          };
          tx.update(ref, {
            'status': StatusBooking.dibatalkan.name,
            'dibatalkanOleh': uid,
            'dibatalkanPada': FieldValue.serverTimestamp(),
            'alasanBatal': teks,
          });
          for (final id in itemIds) {
            final kunci = jadwal[id]?['hari'] as Map? ?? const {};
            tx.update(_db.doc('jadwal/$id'), {
              for (final h in hari)
                if (kunci[h] == bookingId)
                  FieldPath(['hari', h]): FieldValue.delete(),
              'oleh': bookingId,
              'diperbarui': FieldValue.serverTimestamp(),
            });
          }
          if (batalMendadak(d, _hariIni)) {
            tx.update(_db.doc('users/$uid'), {
              'jumlahBatalMendadak': FieldValue.increment(1),
            });
          }
          return d;
        });

        final olehPemilik = d['pemilikId'] == uid;
        final (item, profil) = await (
          _db.doc('items/${d['itemId']}').get(),
          _db.doc('users/$uid').get(),
        ).wait;
        _users.lupakan(uid);
        final nama = profil.data()?['nama'] ?? 'Pihak lain';
        await _kejadian.catat(
          pemicuId: uid,
          lawanId: (olehPemilik ? d['penyewaId'] : d['pemilikId']) as String,
          itemId: d['itemId'] as String,
          bookingId: bookingId,
          kejadian: KejadianSewa.dibatalkan,
          tipe: TipeNotifikasi.sewaDibatalkan,
          judul: 'Sewa dibatalkan',
          isi:
              '$nama membatalkan sewa '
              '${item.data()?['judul'] ?? 'barang'}: $teks',
          tautan: olehPemilik ? '/sewaan?tab=riwayat' : '/pengajuan',
        );
      });

  /// Mengambil ulang sewa setelah diubah (waktu server sudah terisi).
  Future<Booking> _baca(DocumentReference<Map<String, dynamic>> ref) async {
    final s = await ref.get();
    return bookingDariFirestore(s.id, s.data()!, sekarang: _now());
  }

  @override
  Future<Booking> catatPembayaran(
    String bookingId, {
    required MetodeBayar metode,
    required bool diterima,
  }) => _jalan(() async {
    final uid = _uid();
    final ref = _bookings.doc(bookingId);
    final d = _sewaSaya((await ref.get()).data(), uid);
    if (d['pemilikId'] != uid) {
      throw const BookingException(BookingException.hanyaPemilikBayar);
    }
    if (d['jenis'] == JenisTransaksi.barter.name) {
      throw const BookingException(BookingException.barterTanpaBayar);
    }
    final status = d['status'];
    if (status != StatusBooking.disetujui.name &&
        status != StatusBooking.berlangsung.name) {
      throw const BookingException(BookingException.tidakMenungguBayar);
    }
    // Lunas → belum hanya sebelum pemilik menyetujui checklist awal.
    if (!diterima && d['statusBayar'] == StatusBayar.lunas.name) {
      final cl = await _db
          .doc('bookings/$bookingId/checklists/awal_${d['itemId']}')
          .get();
      if (status == StatusBooking.berlangsung.name ||
          cl.data()?['disetujuiPemilik'] == true) {
        throw const BookingException(BookingException.bayarTerkunci);
      }
    }
    await ref.update({
      'statusBayar': (diterima ? StatusBayar.lunas : StatusBayar.belum).name,
      'metodeBayar': metode.name,
      'dibayarPada': diterima ? FieldValue.serverTimestamp() : null,
    });
    return _baca(ref);
  });

  /// Denda dihitung dari snapshot denda saat disetujui dan hari ini (WIB).
  /// Barter: [itemId] = barang tawaran → dicatat pengaju sebagai
  /// `dendaTawaran`.
  @override
  Future<Booking> catatDenda(
    String bookingId, {
    required bool diterima,
    String? itemId,
  }) => _jalan(() async {
    final uid = _uid();
    final ref = _bookings.doc(bookingId);
    final d = _sewaSaya((await ref.get()).data(), uid);
    final tawaran = itemId != null && itemId == d['itemTawaranId'];
    final pemilikBarang = tawaran ? d['penyewaId'] : d['pemilikId'];
    if (pemilikBarang != uid) {
      throw const BookingException(BookingException.hanyaPemilikDenda);
    }
    if (d['status'] != StatusBooking.berlangsung.name) {
      throw const BookingException(BookingException.dendaBukanSaatnya);
    }
    final perHari =
        (d[tawaran ? 'dendaTawaranPerHariSnapshot' : 'dendaPerHariSnapshot']
                as num?)
            ?.toInt() ??
        0;
    final denda = hitungDenda(
      tanggalKembali: parseTanggal(d['kembali'] as String),
      hariKembali: _hariIni,
      dendaPerHari: perHari,
    );
    await ref.update({
      tawaran ? 'dendaTawaran' : 'dendaTerlambat': diterima ? denda.total : 0,
    });
    return _baca(ref);
  });

  /// Query agregasi `count()` / `sum('totalHarga')`, jadi angkanya dari semua
  /// sewa, bukan halaman yang sudah dimuat. Setiap query membawa
  /// `penyewaId == uid` atau `pemilikId == uid` (rules baca sewa).
  @override
  Future<RingkasanSewa> ringkasan() => _jalan(() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return const RingkasanSewa();
    final selesai = StatusBooking.selesai.name;
    QueryJson sebagai(String pihak) => _bookings.where(pihak, isEqualTo: uid);
    Future<int> hitung(QueryJson q) async => (await q.count().get()).count ?? 0;

    final (awal, akhir) = rentangBulanWib(_hariIni);
    final hasil = await Future.wait([
      for (final (pihak, jenis) in [
        ('penyewaId', 'sewa'),
        ('pemilikId', 'sewa'),
        ('penyewaId', 'barter'),
        ('pemilikId', 'barter'),
      ])
        hitung(
          sebagai(pihak)
              .where('status', isEqualTo: selesai)
              .where('jenis', isEqualTo: jenis),
        ),
      hitung(
        sebagai('pemilikId')
            .where('status', isEqualTo: StatusBooking.menunggu.name),
      ),
      sebagai('pemilikId')
          .where(
            'status',
            whereIn: [
              StatusBooking.disetujui.name,
              StatusBooking.berlangsung.name,
              selesai,
            ],
          )
          .where('mulaiTs', isGreaterThanOrEqualTo: awal)
          .where('mulaiTs', isLessThan: akhir)
          .aggregate(sum('totalHarga'))
          .get()
          .then((s) => s.getSum('totalHarga')?.toInt() ?? 0),
    ]);
    final [
      menyewa,
      menyewakan,
      barterPengaju,
      barterPemilik,
      menunggu,
      pendapatan,
    ] = hasil;
    return RingkasanSewa(
      jumlahMenyewa: menyewa,
      jumlahMenyewakan: menyewakan,
      jumlahBarter: barterPengaju + barterPemilik,
      pengajuanMenunggu: menunggu,
      pendapatanBulanIni: pendapatan,
      jumlahDisewakan: menyewakan + barterPemilik,
    );
  });

  // ---------------------------------------------------------------- B6a

  /// Barang aktif yang belum dihapus.
  bool _aktif(Map<String, dynamic>? item) =>
      item != null && !itemDihapus(item) && item['aktif'] == true;

  /// Tanggal barter harus kosong di jadwal kedua barang.
  Future<void> _periksaJadwalBarter(
    DateTime mulai,
    DateTime kembali,
    Map<String, Map<String, dynamic>> items,
  ) async {
    for (final MapEntry(key: id, value: item) in items.entries) {
      if (rentangMelewatiBlokir(mulai, kembali, await bacaJadwal(_db, [id]))) {
        throw BookingConflictException(
          'Tanggalnya bentrok dengan jadwal ${item['judul']}. '
          'Pilih tanggal lain.',
        );
      }
    }
  }

  @override
  Future<Booking> createBarter({
    required String itemId,
    required String itemTawaranId,
    required DateTime mulai,
    required DateTime kembali,
    String? pesan,
  }) => _jalan(() async {
    final uid = _uid();
    final start = DateTime(mulai.year, mulai.month, mulai.day);
    final end = DateTime(kembali.year, kembali.month, kembali.day);

    final (profil, itemSnap, tawaranSnap) = await (
      _db.doc('users/$uid').get(),
      _db.doc('items/$itemId').get(),
      _db.doc('items/$itemTawaranId').get(),
    ).wait;
    final pengaju = profil.data();
    if (pengaju == null) throw const BookingException(AppTeks.sesiHabis);
    if (pengaju['statusVerifikasi'] != 'terverifikasi') {
      throw const BookingException(AppTeks.verifikasiDulu);
    }
    final item = itemSnap.data();
    if (!_aktif(item) || item!['bisaBarter'] != true) {
      throw const BookingException(BookingException.tidakMenerimaBarter);
    }
    if (item['ownerId'] == uid) {
      throw const BookingException(BookingException.barangSendiri);
    }
    final tawaran = tawaranSnap.data();
    if (!_aktif(tawaran) ||
        tawaran!['ownerId'] != uid ||
        itemTawaranId == itemId) {
      throw const BookingException(BookingException.pilihBarangSendiri);
    }

    final masalah = periksaRentang(
      mulai: start,
      kembali: end,
      hariIni: _hariIni,
    );
    if (masalah != null) throw BookingException(masalah.pesan);
    await _periksaJadwalBarter(start, end, {
      itemId: item,
      itemTawaranId: tawaran,
    });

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
    final data = barterBaru(
      itemId: itemId,
      itemTawaranId: itemTawaranId,
      penyewaId: uid,
      pemilikId: pemilikId,
      mulai: start,
      kembali: end,
      pesan: pesan,
    );
    await ref.set({...data, 'dibuatPada': FieldValue.serverTimestamp()});

    final nama = publicUserDariFirestore(uid, pengaju).nama;
    await _kejadian.catat(
      pemicuId: uid,
      lawanId: pemilikId,
      itemId: itemId,
      bookingId: ref.id,
      kejadian: KejadianSewa.barterDikirim,
      tipe: TipeNotifikasi.pengajuanBaru,
      judul: 'Tawaran barter untuk ${item['judul']}',
      isi:
          '$nama menawarkan ${tawaran['judul']} untuk ${data['lama']} hari. '
          'Cek dan jawab, ya.',
      tautan: '/pengajuan',
    );
    return bookingDariFirestore(ref.id, data, sekarang: _now());
  });

  @override
  Future<Booking> counterBarter(String bookingId, String itemTawaranBaruId) =>
      _jalan(() async {
        final uid = _uid();
        final ref = _bookings.doc(bookingId);
        final d = (await ref.get()).data();
        _periksaPengajuanMasuk(d, uid);
        if (d!['jenis'] != JenisTransaksi.barter.name) {
          throw const BookingException(BookingException.bukanBarter);
        }
        if (itemTawaranBaruId == d['itemTawaranId']) {
          throw const BookingException(BookingException.sudahDitawarkan);
        }
        final (baruSnap, itemSnap) = await (
          _db.doc('items/$itemTawaranBaruId').get(),
          _db.doc('items/${d['itemId']}').get(),
        ).wait;
        final baru = baruSnap.data();
        if (!_aktif(baru) ||
            baru!['ownerId'] != d['penyewaId'] ||
            itemTawaranBaruId == d['itemId']) {
          throw const BookingException(BookingException.pilihBarangPengaju);
        }
        final hari = hariSewa(d);
        final jadwal = (await _db.doc('jadwal/$itemTawaranBaruId').get())
            .data();
        if (bentrokJadwal(hari, jadwal, bookingId)) {
          throw BookingConflictException(
            '${baru['judul']} sudah terpakai di tanggal itu.',
          );
        }

        await ref.update({
          'itemTawaranId': itemTawaranBaruId,
          'perluTanggapanPengaju': true,
        });
        final judul = itemSnap.data()?['judul'] ?? 'barangnya';
        await _kejadian.catat(
          pemicuId: uid,
          lawanId: d['penyewaId'] as String,
          itemId: d['itemId'] as String,
          bookingId: bookingId,
          kejadian: KejadianSewa.barterDiminta,
          tipe: TipeNotifikasi.barterDiminta,
          judul: 'Pemilik meminta barang lain',
          isi:
              'Untuk barter $judul, pemilik ingin meminjam ${baru['judul']}. '
              'Setuju atau batalkan dari Sewaan Saya.',
          tautan: '/sewaan?tab=menunggu',
        );
        return _baca(ref);
      });

  @override
  Future<Booking> setujuiCounter(String bookingId) => _jalan(() async {
    await _setujui(bookingId, olehPengaju: true);
    return _baca(_bookings.doc(bookingId));
  });

  @override
  Future<List<RentangTanggal>> blockedDatesBarter(
    String itemId,
    String itemTawaranId,
  ) => _jalan(() => bacaJadwal(_db, [itemId, itemTawaranId]));
}
