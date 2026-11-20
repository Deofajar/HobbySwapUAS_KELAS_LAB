import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/activity/domain/notification_item.dart';
import '../../features/chat/domain/chat_message.dart';
import 'firebase_providers.dart';

/// Id thread penyewa–pemilik untuk satu barang (docs/firebase/model-firestore.md).
String idThread(String itemId, String a, String b) {
  final p = [a, b]..sort();
  return '${itemId}_${p[0]}_${p[1]}';
}

/// Notifikasi ke lawan dan/atau pesan sistem di thread mereka untuk satu
/// kejadian sewa. Dijalankan SETELAH operasi utama berhasil (docs/firebase/
/// aturan-firestore.md pola 4); kegagalannya tidak menggagalkan operasi itu.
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
          final p = [pemicuId, lawanId]..sort();
          await thread.set({
            'participantIds': p,
            'itemId': itemId,
            'bookingId': bookingId,
            'lastMessageAt': FieldValue.serverTimestamp(),
            'terakhir': null,
            'unread': {for (final u in p) u: 0},
            'muted': {for (final u in p) u: false},
            'dibacaSampai': <String, Object>{},
            'mengetik': <String, Object>{},
          });
        }
        batch
          ..set(thread.collection('messages').doc(), {
            'senderId': null,
            'pemicuId': pemicuId,
            'tipe': TipePesan.sistem.name,
            'isi': kejadian.teks,
            'payload': {'kejadian': kejadian.name, 'bookingId': bookingId},
            'sentAt': FieldValue.serverTimestamp(),
          })
          ..update(thread, {
            'bookingId': bookingId,
            'lastMessageAt': FieldValue.serverTimestamp(),
            'terakhir': {
              'isi': kejadian.teks,
              'tipe': TipePesan.sistem.name,
              'senderId': null,
            },
            FieldPath(['unread', lawanId]): FieldValue.increment(1),
          });
      }
      if (tipe != null) {
        batch.set(_db.collection('users/$lawanId/notifikasi').doc(), {
          'tipe': tipe.name,
          'judul': judul,
          'isi': isi,
          'tanggal': FieldValue.serverTimestamp(),
          'sudahDibaca': false,
          'tautan': tautan,
          'bookingId': bookingId,
          'laporanId': null,
          'dihapusPada': null,
        });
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

final kejadianWriterProvider = Provider<KejadianWriter>(
  (ref) => KejadianWriter(ref.watch(firestoreProvider)),
);
