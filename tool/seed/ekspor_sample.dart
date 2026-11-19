// Mengekspor data contoh (lib/data/fake/sample_data.dart) ke JSON untuk seed.mjs.
// sample_data tidak bergantung pada Flutter, jadi cukup `dart run`:
//
//   dart run tool/seed/ekspor_sample.dart 2026-11-20 > data.json
//
// Argumen = "hari ini" (yyyy-MM-dd, WIB). Semua tanggal relatif terhadapnya,
// sama seperti repository palsu.
import 'dart:convert';
import 'dart:io';

import 'package:hobby_swab/data/fake/sample_data.dart';

void main(List<String> args) {
  final hariIni = args.isEmpty ? DateTime.now() : DateTime.parse(args.first);
  final today = DateTime(hariIni.year, hariIni.month, hariIni.day);
  // Jam sekarang dipakai untuk pesan "beberapa menit lalu".
  final sekarang = DateTime.now();
  final now = DateTime(
    today.year,
    today.month,
    today.day,
    sekarang.hour,
    sekarang.minute,
    sekarang.second,
  );

  final bookings = sampleBookingsFor(today);
  final (threads, messages) = sampleChatsFor(now);
  final data = {
    'hariIni': _tgl(today),
    'akun': [
      for (final a in sampleAccounts)
        {'user': a.user.toJson(), 'password': a.password},
    ],
    'barang': [for (final i in sampleItemsFor(today)) i.toJson()],
    'sewa': [for (final b in bookings) b.toJson()],
    'checklist': [for (final c in sampleChecklistsFor(bookings)) c.toJson()],
    'ulasan': [for (final r in sampleReviewsFor(bookings)) r.toJson()],
    'notifikasi': [for (final n in sampleNotificationsFor(today)) n.toJson()],
    'thread': [for (final t in threads) t.toJson()],
    'pesan': [for (final m in messages) m.toJson()],
  };
  stdout.write(jsonEncode(data));
}

String _tgl(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}'
    '-${d.day.toString().padLeft(2, '0')}';
