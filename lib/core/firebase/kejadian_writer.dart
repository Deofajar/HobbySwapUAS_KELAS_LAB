import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/activity/data/firebase_notification_repository.dart';
import '../../features/activity/domain/notification_item.dart';
import '../../features/chat/data/firebase_chat_mapper.dart';
import '../../features/chat/domain/chat_message.dart';
import 'firebase_providers.dart';

export '../../features/chat/data/firebase_chat_mapper.dart' show idThread;

/// Notifikasi ke lawan dan/atau pesan sistem di thread mereka untuk satu
/// kejadian sewa. Dijalankan SETELAH operasi utama berhasil (docs/firebase/
/// aturan-firestore.md pola 4); kegagalannya tidak menggagalkan operasi itu.
/// Bentuk thread dan pesan sama dengan FirebaseChatRepository
/// (firebase_chat_mapper.dart).
class KejadianWriter {
  KejadianWriter(this._db);

  final FirebaseFirestore _db;

  /// [kejadian] `null` = tanpa pesan sistem; [tipe] `null` = tanpa
  /// notifikasi.
  Future<void> catat({
    required String pemicuId,
    required String lawanId,
    required String itemId,
    required String bookingId,
    KejadianSewa? kejadian,
    TipeNotifikasi? tipe,
    String judul = '',
    String isi = '',
    String? tautan,
  }) async {
    try {
      final batch = _db.batch();
      if (kejadian != null) {
        final thread = _db.doc(
          'threads/${idThread(itemId, pemicuId, lawanId)}',
        );
        // Rules pesan membaca thread sebelum batch, jadi thread dibuat dulu.
        if (!(await thread.get()).exists) {
          await thread.set(
            threadBaru(
              itemId: itemId,
              a: pemicuId,
              b: lawanId,
              bookingId: bookingId,
            ),
          );
        }
        batch
          ..set(
            thread.collection('messages').doc(),
            pesanBaru(
              senderId: null,
              pemicuId: pemicuId,
              tipe: TipePesan.sistem,
              isi: kejadian.teks,
              payload: {'kejadian': kejadian.name, 'bookingId': bookingId},
            ),
          )
          ..update(
            thread,
            threadSetelahPesan(
              lawanId: lawanId,
              senderId: null,
              tipe: TipePesan.sistem,
              isi: kejadian.teks,
              bookingId: bookingId,
            ),
          );
      }
      if (tipe != null) {
        FirebaseNotificationRepository.tulisKe(
          batch,
          _db,
          userId: lawanId,
          tipe: tipe,
          judul: judul,
          isi: isi,
          tautan: tautan,
          bookingId: bookingId,
        );
      }
      await batch.commit();
    } on FirebaseException catch (e) {
      debugPrint(
        'Kejadian ${kejadian?.name ?? tipe?.name} $bookingId tidak tercatat: '
        '${e.code}',
      );
    }
  }
}

extension KejadianLaporan on KejadianWriter {
  /// Notifikasi laporan (laporanBaru/laporanDitanggapi) ke [lawanId]. Rules
  /// mengizinkannya hanya antara pelapor dan terlapor [laporanId]. Tanpa
  /// pesan sistem.
  Future<void> catatLaporan({
    required String lawanId,
    required String laporanId,
    required TipeNotifikasi tipe,
    required String judul,
    required String isi,
  }) async {
    try {
      final batch = _db.batch();
      FirebaseNotificationRepository.tulisKe(
        batch,
        _db,
        userId: lawanId,
        tipe: tipe,
        judul: judul,
        isi: isi,
        tautan: '/laporan/$laporanId',
        laporanId: laporanId,
      );
      await batch.commit();
    } on FirebaseException catch (e) {
      debugPrint('Notifikasi laporan $laporanId tidak tercatat: ${e.code}');
    }
  }
}

final kejadianWriterProvider = Provider<KejadianWriter>(
  (ref) => KejadianWriter(ref.watch(firestoreProvider)),
);
