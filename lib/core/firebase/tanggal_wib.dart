import 'package:cloud_firestore/cloud_firestore.dart';

/// Tanggal di Firestore: teks `yyyy-MM-dd` (aman dari geser zona waktu) dan
/// [Timestamp] pukul 00.00 WIB (dipakai rules untuk hari H dan denda).
/// Lihat docs/firebase/model-firestore.md.
const _wib = Duration(hours: 7);

final _polaTanggal = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// `yyyy-MM-dd` dari tahun-bulan-hari [t] (jam diabaikan).
String formatTanggal(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-'
    '${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';

/// Kebalikan [formatTanggal]: tanggal tanpa jam, seperti `dateOnly`.
DateTime parseTanggal(String s) {
  final m = _polaTanggal.firstMatch(s);
  if (m == null) throw FormatException('Tanggal harus yyyy-MM-dd', s);
  final hasil = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  if (formatTanggal(hasil) != s) {
    throw FormatException('Tanggal tidak ada di kalender', s);
  }
  return hasil;
}

/// 00.00 WIB pada tanggal [t] (hanya tahun-bulan-hari yang dipakai).
Timestamp tengahMalamWib(DateTime t) =>
    Timestamp.fromDate(DateTime.utc(t.year, t.month, t.day).subtract(_wib));

/// Semua tanggal dari [mulai] sampai [kembali] (inklusif), `yyyy-MM-dd`.
/// Kosong bila [kembali] sebelum [mulai].
List<String> daftarHari(DateTime mulai, DateTime kembali) {
  final awal = DateTime.utc(mulai.year, mulai.month, mulai.day);
  final akhir = DateTime.utc(kembali.year, kembali.month, kembali.day);
  return [
    for (var t = awal; !t.isAfter(akhir); t = t.add(const Duration(days: 1)))
      formatTanggal(t),
  ];
}

/// Tanggal hari ini menurut WIB, tanpa jam. [sekarang] untuk test.
DateTime hariIniWib([DateTime? sekarang]) {
  final w = (sekarang ?? DateTime.now()).toUtc().add(_wib);
  return DateTime(w.year, w.month, w.day);
}
