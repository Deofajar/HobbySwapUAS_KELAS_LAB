import 'package:cloud_firestore/cloud_firestore.dart';

import '../../features/item/domain/item.dart';
import 'tanggal_wib.dart';

/// Tanggal yang tidak bisa dipilih untuk barang: `jadwal/{itemId}.hari`
/// (terkunci sewa disetujui/berlangsung) + `blokir` (ditutup pemilik).
/// Untuk barter, berikan dua id; hasilnya gabungan keduanya.
Future<List<RentangTanggal>> bacaJadwal(
  FirebaseFirestore db,
  Iterable<String> itemIds,
) async {
  final snaps = await Future.wait([
    for (final id in itemIds.toSet()) db.doc('jadwal/$id').get(),
  ]);
  return rentangDariHari([for (final s in snaps) ...hariTerkunci(s.data())]);
}

/// Kunci `hari` + `blokir` bernilai `true` dari satu dokumen jadwal.
Iterable<String> hariTerkunci(Map<String, dynamic>? jadwal) sync* {
  if (jadwal == null) return;
  final hari = jadwal['hari'];
  if (hari is Map) yield* hari.keys.cast<String>();
  final blokir = jadwal['blokir'];
  if (blokir is Map) {
    for (final e in blokir.entries) {
      if (e.value == true) yield e.key as String;
    }
  }
}

/// `yyyy-MM-dd` → rentang berurutan; hari berurutan digabung jadi satu
/// rentang. Teks yang bukan tanggal diabaikan.
List<RentangTanggal> rentangDariHari(Iterable<String> hari) {
  final tanggal = <DateTime>{for (final h in hari) ?_coba(h)}.toList()..sort();
  final hasil = <RentangTanggal>[];
  for (final t in tanggal) {
    final akhir = hasil.isEmpty ? null : hasil.last.selesai;
    if (akhir != null && _besok(akhir) == t) {
      hasil[hasil.length - 1] = hasil.last.copyWith(selesai: t);
    } else {
      hasil.add(RentangTanggal(mulai: t, selesai: t));
    }
  }
  return hasil;
}

DateTime? _coba(String s) {
  try {
    return parseTanggal(s);
  } on FormatException {
    return null;
  }
}

DateTime _besok(DateTime t) => DateTime(t.year, t.month, t.day + 1);
