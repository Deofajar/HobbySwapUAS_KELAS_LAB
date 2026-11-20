import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/notification_item.dart';

/// Dokumen `users/{uid}/notifikasi/{id}` baru. Bentuknya mengikuti
/// `notifValid()` di firestore.rules: semua kunci ada, `tanggal` = waktu
/// server, belum dibaca, belum dihapus.
Map<String, dynamic> notifikasiBaru({
  required TipeNotifikasi tipe,
  required String judul,
  required String isi,
  String? tautan,
  String? bookingId,
  String? laporanId,
}) => {
  'tipe': tipe.name,
  'judul': judul,
  'isi': isi,
  'tanggal': FieldValue.serverTimestamp(),
  'sudahDibaca': false,
  'tautan': tautan,
  'bookingId': bookingId,
  'laporanId': laporanId,
  'dihapusPada': null,
};

/// Dokumen → [NotificationItem]. `tanggal` yang belum dikonfirmasi server
/// (tulisan lokal) memakai [sekarang].
NotificationItem notifikasiDariFirestore(
  String userId,
  String id,
  Map<String, dynamic> d, {
  DateTime? sekarang,
}) {
  final tanggal = d['tanggal'];
  return NotificationItem(
    id: id,
    userId: userId,
    tipe: TipeNotifikasi.values.firstWhere(
      (t) => t.name == d['tipe'],
      orElse: () => TipeNotifikasi.pengajuanBaru,
    ),
    judul: d['judul'] as String? ?? '',
    isi: d['isi'] as String? ?? '',
    tanggal: tanggal is Timestamp
        ? tanggal.toDate()
        : sekarang ?? DateTime.now(),
    sudahDibaca: d['sudahDibaca'] == true,
    tautan: d['tautan'] as String?,
  );
}
