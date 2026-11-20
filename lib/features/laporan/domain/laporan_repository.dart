import 'package:json_annotation/json_annotation.dart';

import '../../../core/data/page.dart';
import '../../auth/domain/user.dart';
import '../../item/domain/item.dart';
import 'laporan.dart';

part 'laporan_repository.g.dart';

class LaporanException implements Exception {
  const LaporanException(this.message);

  static const diriSendiri = 'Kamu tidak bisa melaporkan dirimu sendiri.';
  static const penggunaTidakAda = 'Pengguna ini tidak ditemukan.';
  static const panjangDeskripsi =
      'Ceritakan masalahnya $laporanMin–$laporanMaks karakter, ya.';
  static const pilihItem = 'Pilih item yang bermasalah dulu, ya.';
  static const pilihUsulan = 'Pilih usulan penyelesaiannya dulu, ya.';
  static const isiNominal = 'Isi nominal ganti ruginya, ya.';
  static const butuhSewa = 'Laporan ini harus terkait sewa.';
  static const tidakDitemukan = 'Laporan tidak ditemukan.';
  static const hanyaTerlapor = 'Hanya pihak terlapor yang bisa menanggapi.';
  static const sudahDitanggapi = 'Laporan ini sudah ditanggapi.';
  static const belumBisaSelesai = 'Laporan ini belum bisa diselesaikan.';

  final String message;

  @override
  String toString() => message;
}

/// Batas panjang deskripsi laporan.
const laporanMin = 20;
const laporanMaks = 500;

/// Laporan beserta data tampilannya, dilihat dari [viewerId].
@JsonSerializable()
class LaporanView {
  const LaporanView({
    required this.laporan,
    required this.viewerId,
    required this.pelapor,
    required this.terlapor,
    this.item,
  });

  factory LaporanView.fromJson(Map<String, dynamic> json) =>
      _$LaporanViewFromJson(json);

  final Laporan laporan;
  final String viewerId;
  final PublicUser pelapor;
  final PublicUser terlapor;

  /// Barang yang disewa (laporan terkait sewa).
  final Item? item;

  bool get sayaPelapor => laporan.pelaporId == viewerId;
  bool get sayaTerlapor => laporan.terlaporId == viewerId;

  /// Terlapor bisa menerima usulan atau mengajukan banding.
  bool get bisaDitanggapi =>
      sayaTerlapor &&
      laporan.status == StatusLaporan.menungguTanggapan &&
      laporan.usulan != null;

  Map<String, dynamic> toJson() => _$LaporanViewToJson(this);
}

abstract interface class LaporanRepository {
  /// Laporan yang kubuat, dan laporan terkait sewa tentang aku.
  Stream<Page<LaporanView>> laporanku(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  });

  Stream<LaporanView?> watch(String id, String userId);

  /// Kirim laporan sebagai user yang sedang masuk.
  Future<Laporan> kirim({
    String? bookingId,
    required String terlaporId,
    required JenisLaporan jenis,
    List<String> itemBermasalah = const [],
    required String deskripsi,
    List<String> fotoBukti = const [],
    UsulanPenyelesaian? usulan,
    int? nominal,
  });

  /// Terlapor menerima usulan penyelesaian.
  Future<Laporan> terimaUsulan(String id);

  /// Terlapor tidak setuju: diteruskan ke tim HobbySwap.
  Future<Laporan> ajukanBanding(String id);

  /// Pelapor menandai laporan beres (setelah usulan diterima).
  Future<Laporan> tandaiSelesai(String id);
}
