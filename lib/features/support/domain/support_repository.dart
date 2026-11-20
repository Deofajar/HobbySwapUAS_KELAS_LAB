enum KategoriLaporan {
  akun('Akun'),
  sewa('Sewa'),
  barang('Barang'),
  aplikasiError('Aplikasi error'),
  lainnya('Lainnya');

  const KategoriLaporan(this.label);

  final String label;
}

class SupportException implements Exception {
  const SupportException(this.message);

  static const panjangDeskripsi = 'Ceritakan masalahnya 10–1000 karakter, ya.';

  final String message;

  @override
  String toString() => message;
}

/// Kontrak laporan masalah ke tim HobbySwap.
abstract interface class SupportRepository {
  Future<void> kirimLaporan(KategoriLaporan kategori, String deskripsi);
}
