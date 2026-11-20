import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/tanggal_wib.dart';
import '../domain/booking.dart';

/// Pemetaan `bookings/{id}` ↔ [Booking] (docs/firebase/model-firestore.md).
/// Tanpa akses jaringan, supaya bisa diuji tanpa emulator.

T _enum<T extends Enum>(List<T> values, Object? nama, T bawaan) =>
    values.where((v) => v.name == nama).firstOrNull ?? bawaan;

int _int(Object? v) => v is num ? v.toInt() : 0;

DateTime? _waktu(Object? v) => v is Timestamp ? v.toDate() : null;

/// Dokumen `bookings/{id}` → [Booking]. Waktu server yang belum terisi
/// (tulisan lokal yang belum dikonfirmasi) memakai [sekarang].
Booking bookingDariFirestore(
  String id,
  Map<String, dynamic> d, {
  DateTime? sekarang,
}) => Booking(
  id: id,
  itemId: d['itemId'] as String? ?? '',
  penyewaId: d['penyewaId'] as String? ?? '',
  tanggalMulai: parseTanggal(d['mulai'] as String),
  tanggalKembali: parseTanggal(d['kembali'] as String),
  totalHarga: _int(d['totalHarga']),
  status: _enum(StatusBooking.values, d['status'], StatusBooking.menunggu),
  pesan: d['pesan'] as String?,
  dibuatPada: _waktu(d['dibuatPada']) ?? sekarang ?? DateTime.now(),
  alasanTolak: d['alasanTolak'] as String?,
  statusBayar: _enum(StatusBayar.values, d['statusBayar'], StatusBayar.belum),
  metodeBayar: MetodeBayar.values
      .where((m) => m.name == d['metodeBayar'])
      .firstOrNull,
  dibayarPada: _waktu(d['dibayarPada']),
  dendaTerlambat: _int(d['dendaTerlambat']),
  dibatalkanOleh: d['dibatalkanOleh'] as String?,
  alasanBatal: d['alasanBatal'] as String?,
  jenis: _enum(JenisTransaksi.values, d['jenis'], JenisTransaksi.sewa),
  itemTawaranId: d['itemTawaranId'] as String?,
  perluTanggapanPengaju: d['perluTanggapanPengaju'] == true,
  dendaTawaran: _int(d['dendaTawaran']),
);

/// Dokumen pengajuan sewa baru tanpa `dibuatPada` (diisi waktu server).
/// Semua field yang dibaca rules (`pemilikId`, `pihak`, `mulaiTs`,
/// `kembaliTs`, `lama`, `hari`, snapshot harga) dihitung di sini.
Map<String, dynamic> sewaBaru({
  required String itemId,
  required String penyewaId,
  required String pemilikId,
  required int hargaPerHari,
  required DateTime mulai,
  required DateTime kembali,
  String? pesan,
}) {
  final hari = daftarHari(mulai, kembali);
  final teks = pesan?.trim();
  return {
    'itemId': itemId,
    'penyewaId': penyewaId,
    'pemilikId': pemilikId,
    'pihak': [penyewaId, pemilikId],
    'jenis': JenisTransaksi.sewa.name,
    'mulai': hari.first,
    'kembali': hari.last,
    'mulaiTs': tengahMalamWib(mulai),
    'kembaliTs': tengahMalamWib(kembali),
    'lama': hari.length,
    'hari': hari,
    'hargaPerHariSnapshot': hargaPerHari,
    'totalHarga': hargaPerHari * hari.length,
    'status': StatusBooking.menunggu.name,
    'pesan': teks == null || teks.isEmpty ? null : teks,
    'alasanTolak': null,
    'statusBayar': StatusBayar.belum.name,
    'metodeBayar': null,
    'dibayarPada': null,
    'dendaPerHariSnapshot': 0,
    'dendaTerlambat': 0,
    'dibatalkanOleh': null,
    'alasanBatal': null,
    'itemTawaranId': null,
    'perluTanggapanPengaju': false,
    'dendaTawaranPerHariSnapshot': 0,
    'dendaTawaran': 0,
    'disetujuiPada': null,
    'ditolakPada': null,
    'dibatalkanPada': null,
    'berlangsungPada': null,
    'selesaiPada': null,
  };
}

/// Tawaran barter baru (`barterBaru()` di rules): bentuk sama dengan
/// [sewaBaru], tanpa harga, dengan [itemTawaranId] milik pengaju.
Map<String, dynamic> barterBaru({
  required String itemId,
  required String itemTawaranId,
  required String penyewaId,
  required String pemilikId,
  required DateTime mulai,
  required DateTime kembali,
  String? pesan,
}) => {
  ...sewaBaru(
    itemId: itemId,
    penyewaId: penyewaId,
    pemilikId: pemilikId,
    hargaPerHari: 0,
    mulai: mulai,
    kembali: kembali,
    pesan: pesan,
  ),
  'jenis': JenisTransaksi.barter.name,
  'itemTawaranId': itemTawaranId,
};

/// Pengajuan menunggu yang tanggal mulainya sudah lewat (WIB) dan boleh
/// ditutup sebagai `ditolak` dengan alasan "Kedaluwarsa".
bool sudahKedaluwarsa(Map<String, dynamic> d, DateTime hariIni) =>
    d['status'] == StatusBooking.menunggu.name &&
    (d['mulai'] as String).compareTo(formatTanggal(hariIni)) < 0;

/// Daftar `hari` sebuah dokumen sewa.
List<String> hariSewa(Map<String, dynamic> d) => [
  for (final h in d['hari'] as List? ?? const []) h as String,
];

/// Dua sewa berbagi minimal satu hari.
bool bertumpukHari(Iterable<String> a, Iterable<String> b) {
  final s = a.toSet();
  return b.any(s.contains);
}

/// Salah satu [hari] sudah terkunci sewa lain di dokumen [jadwal]
/// (`hari.{tanggal} != bookingId`), atau ditutup pemilik bila
/// [denganBlokir].
bool bentrokJadwal(
  Iterable<String> hari,
  Map<String, dynamic>? jadwal,
  String bookingId, {
  bool denganBlokir = true,
}) {
  final kunci = jadwal?['hari'] as Map? ?? const {};
  final blokir = jadwal?['blokir'] as Map? ?? const {};
  return hari.any(
    (h) =>
        (kunci[h] != null && kunci[h] != bookingId) ||
        (denganBlokir && blokir[h] == true),
  );
}

/// Pengajuan menunggu yang masih bisa ditolak pemilik (bukan counter barter
/// yang menunggu tanggapan pengaju).
bool bisaDitolakPemilik(Map<String, dynamic> d) =>
    d['status'] == StatusBooking.menunggu.name &&
    d['perluTanggapanPengaju'] != true;

/// Batal pada hari H sampai tanggal kembali = mendadak (tercatat di profil
/// yang membatalkan). Sama dengan `batalSetelahDisetujui` di rules: lewat
/// tanggal kembali (barang tidak pernah diambil) tidak tercatat.
bool batalMendadak(Map<String, dynamic> d, DateTime hariIni) {
  final h = formatTanggal(hariIni);
  return h.compareTo(d['mulai'] as String) >= 0 &&
      h.compareTo(d['kembali'] as String) <= 0;
}

/// Awal bulan [hariIni] dan awal bulan berikutnya, 00.00 WIB.
(Timestamp, Timestamp) rentangBulanWib(DateTime hariIni) => (
  tengahMalamWib(DateTime(hariIni.year, hariIni.month)),
  tengahMalamWib(DateTime(hariIni.year, hariIni.month + 1)),
);
