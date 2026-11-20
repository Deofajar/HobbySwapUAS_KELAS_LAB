import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/tanggal_wib.dart';
import '../../booking/domain/booking.dart';
import '../../booking/domain/booking_rules.dart';
import '../../item/domain/kategori.dart';
import '../domain/handover_checklist.dart';

/// Pemetaan `bookings/{id}/checklists/{tahap}_{itemId}` ↔ [HandoverChecklist]
/// (docs/firebase/model-firestore.md). Tanpa akses jaringan.

/// Id dokumen checklist. `itemId` di Firestore selalu terisi.
String idChecklist(TahapChecklist tahap, String itemId) =>
    '${tahap.name}_$itemId';

DateTime? _waktu(Object? v) => v is Timestamp ? v.toDate() : null;

/// Dokumen → model. `itemId` Dart `null` untuk barang utama sewa
/// ([itemUtamaId]), sama seperti repository palsu.
HandoverChecklist checklistDariFirestore(
  String bookingId,
  Map<String, dynamic> d,
  String itemUtamaId,
) {
  final itemId = d['itemId'] as String?;
  return HandoverChecklist(
    bookingId: bookingId,
    tahap: TahapChecklist.values.byName(d['tahap'] as String),
    itemId: itemId == null || itemId == itemUtamaId ? null : itemId,
    daftarKondisi: [
      for (final k in d['daftarKondisi'] as List? ?? const [])
        KondisiItem(
          label: (k as Map)['label'] as String? ?? '',
          dicek: k['dicek'] == true,
          foto: k['foto'] as String?,
        ),
    ],
    catatan: d['catatan'] as String?,
    disetujuiPemilik: d['disetujuiPemilik'] == true,
    disetujuiPenyewa: d['disetujuiPenyewa'] == true,
    disetujuiPemilikPada: _waktu(d['disetujuiPemilikPada']),
    disetujuiPenyewaPada: _waktu(d['disetujuiPenyewaPada']),
  );
}

List<Map<String, dynamic>> kondisiKeFirestore(List<KondisiItem> daftar) => [
  for (final k in daftar) {'label': k.label, 'dicek': k.dicek, 'foto': k.foto},
];

/// Checklist baru dari template 5 item kategori barang.
Map<String, dynamic> checklistBaru({
  required TahapChecklist tahap,
  required String itemId,
  required String pemilikBarangId,
  required String peminjamId,
  required Kategori kategori,
}) => {
  'tahap': tahap.name,
  'itemId': itemId,
  'pemilikBarangId': pemilikBarangId,
  'peminjamId': peminjamId,
  'daftarKondisi': kondisiKeFirestore(templateChecklist(kategori)),
  'catatan': null,
  'disetujuiPemilik': false,
  'disetujuiPenyewa': false,
  'disetujuiPemilikPada': null,
  'disetujuiPenyewaPada': null,
};

/// Isi checklist berubah (yang membatalkan persetujuan).
bool isiChecklistBerubah(HandoverChecklist a, HandoverChecklist b) {
  if (a.daftarKondisi.length != b.daftarKondisi.length) return true;
  for (var i = 0; i < a.daftarKondisi.length; i++) {
    if (a.daftarKondisi[i] != b.daftarKondisi[i]) return true;
  }
  return (a.catatan ?? '').trim() != (b.catatan ?? '').trim();
}

/// Sama dengan `tahapTerbuka` di rules: awal saat disetujui, akhir saat
/// berlangsung.
bool tahapTerbuka(Map<String, dynamic> booking, TahapChecklist tahap) =>
    booking['status'] ==
    (tahap == TahapChecklist.awal
            ? StatusBooking.disetujui
            : StatusBooking.berlangsung)
        .name;

/// Syarat sebelum pemilik barang boleh menyetujui (`syaratPemilik` di rules):
/// awal = pembayaran COD lunas (bukan barter); akhir = denda telat dari
/// snapshot sudah dicatat. `null` = boleh.
String? syaratPemilikChecklist(
  Map<String, dynamic> booking,
  TahapChecklist tahap, {
  required bool tawaran,
  required DateTime hariIni,
}) {
  if (tahap == TahapChecklist.awal) {
    return booking['jenis'] == JenisTransaksi.barter.name ||
            booking['statusBayar'] == StatusBayar.lunas.name
        ? null
        : ChecklistException.bayarDulu;
  }
  final perHari =
      (booking[tawaran ? 'dendaTawaranPerHariSnapshot' : 'dendaPerHariSnapshot']
              as num?)
          ?.toInt() ??
      0;
  final denda = hitungDenda(
    tanggalKembali: parseTanggal(booking['kembali'] as String),
    hariKembali: hariIni,
    dendaPerHari: perHari,
  ).total;
  final tercatat =
      (booking[tawaran ? 'dendaTawaran' : 'dendaTerlambat'] as num?)?.toInt() ??
      0;
  return denda > 0 && tercatat < denda ? ChecklistException.dendaDulu : null;
}
