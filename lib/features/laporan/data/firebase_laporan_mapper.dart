import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/laporan.dart';

T? _enum<T extends Enum>(List<T> values, Object? nama) =>
    values.where((v) => v.name == nama).firstOrNull;

/// Siapa saja yang boleh membaca laporan (`terlihatOleh` di rules): laporan
/// terkait sewa terlihat kedua pihak; perilaku/lainnya hanya pelapor (dan
/// admin lewat Console).
List<String> terlihatOleh(
  JenisLaporan jenis,
  String pelapor,
  String terlapor,
) => jenis.terkaitSewa ? [pelapor, terlapor] : [pelapor];

/// Riwayat awal, sama dengan FakeLaporanRepository: perilaku/lainnya
/// langsung diteruskan ke tim HobbySwap (status tetap menunggu tanggapan).
List<RiwayatLaporan> riwayatAwal(
  JenisLaporan jenis,
  String pelaporId,
  DateTime waktu,
) => [
  RiwayatLaporan(waktu: waktu, judul: 'Laporan dikirim', olehUserId: pelaporId),
  if (!jenis.terkaitSewa)
    RiwayatLaporan(
      waktu: waktu,
      judul: 'Diteruskan ke tim HobbySwap untuk ditinjau',
    ),
];

/// Satu entri riwayat. Waktu memakai jam perangkat karena
/// `serverTimestamp()` tidak boleh di dalam array.
Map<String, dynamic> riwayatKeFirestore(RiwayatLaporan r) => {
  'waktu': Timestamp.fromDate(r.waktu),
  'judul': r.judul,
  'isi': r.isi,
  'olehUserId': r.olehUserId,
};

/// Dokumen `laporan/{id}` baru tanpa `dibuatPada` (diisi waktu server).
Map<String, dynamic> laporanBaru({
  required String pelaporId,
  required String terlaporId,
  required JenisLaporan jenis,
  required String deskripsi,
  required DateTime waktu,
  String? bookingId,
  List<String> itemBermasalah = const [],
  List<String> fotoBukti = const [],
  UsulanPenyelesaian? usulan,
  int? nominal,
}) {
  final usulanSah = jenis.terkaitSewa ? usulan : null;
  return {
    'bookingId': bookingId,
    'pelaporId': pelaporId,
    'terlaporId': terlaporId,
    'jenis': jenis.name,
    'itemChecklistBermasalah': itemBermasalah,
    'deskripsi': deskripsi,
    'fotoBukti': fotoBukti,
    'usulan': usulanSah?.name,
    'nominal': usulanSah == UsulanPenyelesaian.gantiRugi ? nominal : null,
    'status': StatusLaporan.menungguTanggapan.name,
    'riwayat': [
      for (final r in riwayatAwal(jenis, pelaporId, waktu))
        riwayatKeFirestore(r),
    ],
    'terlihatOleh': terlihatOleh(jenis, pelaporId, terlaporId),
  };
}

/// Dokumen → [Laporan]. `dibuatPada` yang belum dikonfirmasi server memakai
/// [sekarang].
Laporan laporanDariFirestore(
  String id,
  Map<String, dynamic> d, {
  DateTime? sekarang,
}) {
  final dibuat = d['dibuatPada'];
  return Laporan(
    id: id,
    bookingId: d['bookingId'] as String?,
    pelaporId: d['pelaporId'] as String? ?? '',
    terlaporId: d['terlaporId'] as String? ?? '',
    jenis: _enum(JenisLaporan.values, d['jenis']) ?? JenisLaporan.lainnya,
    itemChecklistBermasalah: [
      for (final s in d['itemChecklistBermasalah'] as List? ?? const []) '$s',
    ],
    deskripsi: d['deskripsi'] as String? ?? '',
    fotoBukti: [for (final s in d['fotoBukti'] as List? ?? const []) '$s'],
    usulan: _enum(UsulanPenyelesaian.values, d['usulan']),
    nominal: (d['nominal'] as num?)?.toInt(),
    status:
        _enum(StatusLaporan.values, d['status']) ??
        StatusLaporan.menungguTanggapan,
    riwayat: [
      for (final r in d['riwayat'] as List? ?? const [])
        if (r is Map)
          RiwayatLaporan(
            waktu: r['waktu'] is Timestamp
                ? (r['waktu'] as Timestamp).toDate()
                : sekarang ?? DateTime.now(),
            judul: r['judul'] as String? ?? '',
            isi: r['isi'] as String?,
            olehUserId: r['olehUserId'] as String?,
          ),
    ],
    dibuatPada: dibuat is Timestamp
        ? dibuat.toDate()
        : sekarang ?? DateTime.now(),
  );
}
