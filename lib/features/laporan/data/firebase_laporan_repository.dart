import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/data/page.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paging.dart';
import '../../../core/firebase/kejadian_writer.dart';
import '../../../core/firebase/public_user_cache.dart';
import '../../../core/utils/formatters.dart';
import '../../activity/domain/notification_item.dart';
import '../../item/data/firebase_item_mapper.dart';
import '../../item/domain/item.dart';
import '../domain/laporan.dart';
import '../domain/laporan_repository.dart';
import 'firebase_laporan_mapper.dart';

/// [LaporanRepository] di `laporan/{id}`. Yang boleh membaca ditentukan
/// `terlihatOleh` (laporan perilaku/lainnya hanya pelapor). Riwayat ditambah
/// lewat `arrayUnion` bersama perubahan status; notifikasi lewat
/// [KejadianWriter.catatLaporan].
class FirebaseLaporanRepository implements LaporanRepository {
  FirebaseLaporanRepository({
    required this._auth,
    required this._db,
    required this._users,
    required this._kejadian,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final PublicUserCache _users;
  final KejadianWriter _kejadian;
  final DateTime Function() _now;
  final _paging = PagingFirestore();

  CollectionReference<Map<String, dynamic>> get _laporan =>
      _db.collection('laporan');

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const LaporanException(AppTeks.sesiHabis);
    return uid;
  }

  Future<T> _jalan<T>(Future<T> Function() aksi) =>
      lewatFirebase(aksi, LaporanException.new);

  Stream<T> _alir<T>(Stream<T> s) =>
      lewatFirebaseStream(s, LaporanException.new);

  // ------------------------------------------------------------ Tampilan

  /// Barang sewa yang dilaporkan; `null` bila tidak terkait sewa atau sewa
  /// tidak bisa dibaca.
  Future<Map<String, Item>> _barang(Iterable<String> bookingIds) async {
    final hasil = <String, Item>{};
    for (final id in bookingIds.toSet()) {
      try {
        final b = (await _db.doc('bookings/$id').get()).data();
        final itemId = b?['itemId'] as String?;
        if (itemId == null) continue;
        final i = (await _db.doc('items/$itemId').get()).data();
        if (i != null) hasil[id] = itemDariFirestore(itemId, i);
      } on FirebaseException {
        continue;
      }
    }
    return hasil;
  }

  Future<List<LaporanView>> _views(
    List<(String, Map<String, dynamic>)> docs,
    String viewerId,
  ) async {
    if (docs.isEmpty) return const [];
    final laporan = [
      for (final (id, d) in docs) laporanDariFirestore(id, d, sekarang: _now()),
    ];
    final (users, barang) = await (
      _users.ambil({
        for (final l in laporan) ...[l.pelaporId, l.terlaporId],
      }),
      _barang([for (final l in laporan) ?l.bookingId]),
    ).wait;
    return [
      for (final l in laporan)
        if ((users[l.pelaporId], users[l.terlaporId]) case (
          final pelapor?,
          final terlapor?,
        ))
          LaporanView(
            laporan: l,
            viewerId: viewerId,
            pelapor: pelapor,
            terlapor: terlapor,
            item: l.bookingId == null ? null : barang[l.bookingId],
          ),
    ];
  }

  @override
  Stream<Page<LaporanView>> laporanku(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) => _alir(
    _paging
        .pantau(
          _laporan
              .where('terlihatOleh', arrayContains: userId)
              .orderBy('dibuatPada', descending: true),
          cursor: cursor,
          limit: limit,
          dokumen: _laporan.doc,
        )
        .asyncMap(
          (p) => p.petakanSemua(
            (docs) => _views([for (final d in docs) (d.id, d.data())], userId),
          ),
        ),
  );

  /// Laporan yang tidak ada atau tidak boleh dibaca [userId] → `null`
  /// (rules menolak keduanya dengan permission-denied).
  @override
  Stream<LaporanView?> watch(String id, String userId) async* {
    try {
      await for (final s in _laporan.doc(id).snapshots()) {
        final d = s.data();
        yield d == null
            ? null
            : (await _views([(s.id, d)], userId)).firstOrNull;
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') {
        throw petakanErrorFirebase(e, LaporanException.new);
      }
      yield null;
    }
  }

  // ------------------------------------------------------------ Kirim

  @override
  Future<Laporan> kirim({
    String? bookingId,
    required String terlaporId,
    required JenisLaporan jenis,
    List<String> itemBermasalah = const [],
    required String deskripsi,
    List<String> fotoBukti = const [],
    UsulanPenyelesaian? usulan,
    int? nominal,
  }) => _jalan(() async {
    final uid = _uid();
    final teks = deskripsi.trim();
    if (terlaporId == uid) {
      throw const LaporanException(LaporanException.diriSendiri);
    }
    if (teks.length < laporanMin || teks.length > laporanMaks) {
      throw const LaporanException(LaporanException.panjangDeskripsi);
    }
    if (jenis.terkaitSewa && bookingId == null) {
      throw const LaporanException(LaporanException.butuhSewa);
    }
    if (jenis == JenisLaporan.kerusakan && itemBermasalah.isEmpty) {
      throw const LaporanException(LaporanException.pilihItem);
    }
    if (jenis.terkaitSewa && usulan == null) {
      throw const LaporanException(LaporanException.pilihUsulan);
    }
    if (jenis.terkaitSewa &&
        usulan == UsulanPenyelesaian.gantiRugi &&
        (nominal ?? 0) <= 0) {
      throw const LaporanException(LaporanException.isiNominal);
    }
    final (terlapor, pelapor) = await (
      _users.satu(terlaporId),
      _users.satu(uid),
    ).wait;
    if (terlapor == null) {
      throw const LaporanException(LaporanException.penggunaTidakAda);
    }

    final ref = _laporan.doc();
    final data = laporanBaru(
      pelaporId: uid,
      terlaporId: terlaporId,
      jenis: jenis,
      deskripsi: teks,
      waktu: _now(),
      bookingId: bookingId,
      itemBermasalah: itemBermasalah,
      fotoBukti: fotoBukti,
      usulan: usulan,
      nominal: nominal,
    );
    await ref.set({...data, 'dibuatPada': FieldValue.serverTimestamp()});
    final laporan = laporanDariFirestore(ref.id, data, sekarang: _now());

    if (jenis.terkaitSewa) {
      await _kejadian.catatLaporan(
        lawanId: terlaporId,
        laporanId: ref.id,
        tipe: TipeNotifikasi.laporanBaru,
        judul: 'Ada laporan ${jenis.label.toLowerCase()} untukmu',
        isi:
            '${pelapor?.nama ?? 'Pemilik'} mengusulkan: '
            '${_usulanTeks(laporan)}. Tanggapi, ya.',
      );
    }
    return laporan;
  });

  static String _usulanTeks(Laporan l) => switch (l.usulan) {
    UsulanPenyelesaian.gantiRugi =>
      'ganti rugi ${formatRupiah(l.nominal ?? 0)}',
    final u? => u.label.toLowerCase(),
    null => 'ditinjau tim HobbySwap',
  };

  // ------------------------------------------------------------ Tanggapan

  Future<Laporan> _baca(String id) async {
    final s = await _laporan.doc(id).get();
    final d = s.data();
    if (d == null) {
      throw const LaporanException(LaporanException.tidakDitemukan);
    }
    return laporanDariFirestore(s.id, d, sekarang: _now());
  }

  /// Status baru + satu entri riwayat, lalu kabari pihak lawan.
  Future<Laporan> _catat(
    Laporan l,
    String uid,
    StatusLaporan status,
    String judul, {
    String? isi,
  }) async {
    final entri = RiwayatLaporan(
      waktu: _now(),
      judul: judul,
      isi: isi,
      olehUserId: uid,
    );
    await _laporan.doc(l.id).update({
      'status': status.name,
      'riwayat': FieldValue.arrayUnion([riwayatKeFirestore(entri)]),
    });
    await _kejadian.catatLaporan(
      lawanId: uid == l.pelaporId ? l.terlaporId : l.pelaporId,
      laporanId: l.id,
      tipe: TipeNotifikasi.laporanDitanggapi,
      judul: judul,
      isi: 'Laporan ${l.jenis.label.toLowerCase()}: ${status.label}.',
    );
    return l.copyWith(status: status, riwayat: [...l.riwayat, entri]);
  }

  Future<(Laporan, String)> _milikTerlapor(String id) async {
    final uid = _uid();
    final l = await _baca(id);
    if (l.terlaporId != uid) {
      throw const LaporanException(LaporanException.hanyaTerlapor);
    }
    if (l.status != StatusLaporan.menungguTanggapan || l.usulan == null) {
      throw const LaporanException(LaporanException.sudahDitanggapi);
    }
    return (l, uid);
  }

  @override
  Future<Laporan> terimaUsulan(String id) => _jalan(() async {
    final (l, uid) = await _milikTerlapor(id);
    return _catat(l, uid, StatusLaporan.diterima, 'Usulan diterima');
  });

  @override
  Future<Laporan> ajukanBanding(String id) => _jalan(() async {
    final (l, uid) = await _milikTerlapor(id);
    return _catat(
      l,
      uid,
      StatusLaporan.dibanding,
      'Banding diajukan',
      isi: 'Diteruskan ke tim HobbySwap untuk ditinjau.',
    );
  });

  @override
  Future<Laporan> tandaiSelesai(String id) => _jalan(() async {
    final uid = _uid();
    final l = await _baca(id);
    if (l.pelaporId != uid || l.status != StatusLaporan.diterima) {
      throw const LaporanException(LaporanException.belumBisaSelesai);
    }
    return _catat(l, uid, StatusLaporan.selesai, 'Laporan selesai');
  });
}
