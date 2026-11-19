import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../features/activity/domain/notification_item.dart';

/// Membuat notifikasi untuk diri sendiri (tipe pengingat & hasil verifikasi)
/// dengan id tetap; diabaikan bila sudah ada. Sementara dipakai B1 sampai
/// repository notifikasi Firebase dibuat di B5.
Future<void> buatNotifikasiPribadi(
  FirebaseFirestore db, {
  required String uid,
  required String id,
  required TipeNotifikasi tipe,
  required String judul,
  required String isi,
  String? tautan,
}) async {
  final ref = db.doc('users/$uid/notifikasi/$id');
  try {
    await db.runTransaction((tx) async {
      if ((await tx.get(ref)).exists) return;
      tx.set(ref, {
        'tipe': tipe.name,
        'judul': judul,
        'isi': isi,
        'tanggal': FieldValue.serverTimestamp(),
        'sudahDibaca': false,
        'tautan': tautan,
        'bookingId': null,
        'laporanId': null,
        'dihapusPada': null,
      });
    });
  } on FirebaseException catch (e) {
    // Notifikasi bukan bagian penting alur; jangan sampai menggagalkan layar.
    debugPrint('Notifikasi $id tidak dibuat: ${e.code}');
  }
}
