import '../../../core/firebase/tanggal_wib.dart';
import '../domain/item.dart';
import '../domain/kategori.dart';
import 'kata_kunci.dart';

/// Pemetaan `items/{id}` ↔ model Dart (docs/firebase/model-firestore.md).
/// Murni tanpa Firebase, supaya bisa diuji tanpa emulator.

Kategori _kategori(Object? nama) =>
    Kategori.values.where((k) => k.name == nama).firstOrNull ??
    Kategori.lainnya;

int _int(Object? v) => v is num ? v.toInt() : 0;

List<String> _teks(Object? v) =>
    v is List ? [for (final e in v) e.toString()] : const [];

/// Dokumen `items/{id}` → [Item]. `rentangTidakTersedia` ada di
/// `jadwal/{id}` (lihat jadwal_reader.dart), jadi tidak diisi di sini.
Item itemDariFirestore(String id, Map<String, dynamic> d) => Item(
  id: id,
  ownerId: d['ownerId'] as String? ?? '',
  judul: d['judul'] as String? ?? '',
  deskripsi: d['deskripsi'] as String? ?? '',
  kategori: _kategori(d['kategori']),
  hargaPerHari: _int(d['hargaPerHari']),
  daftarFoto: _teks(d['daftarFoto']),
  lokasiKampus: d['lokasiKampus'] as String? ?? '',
  jumlahDisewa: _int(d['jumlahDisewa']),
  aktif: d['aktif'] == true && d['dihapusPada'] == null,
  dendaPerHari: _int(d['dendaPerHari']),
  bisaBarter: d['bisaBarter'] == true,
  minatBarter: [for (final k in _teks(d['minatBarter'])) _kategori(k)],
);

/// Barang sudah dihapus lunak.
bool itemDihapus(Map<String, dynamic> d) => d['dihapusPada'] != null;

/// `ItemStatus` dihitung dari `aktif`/`dihapusPada`/`sedangDipinjam`/
/// `dipinjamJenis`; `sampai` = `dipinjamSampai`.
({ItemStatus status, DateTime? sampai}) statusDariFirestore(
  Map<String, dynamic> d,
) {
  if (d['aktif'] != true || itemDihapus(d)) {
    return (status: ItemStatus.nonaktif, sampai: null);
  }
  if (d['sedangDipinjam'] == null) {
    return (status: ItemStatus.tersedia, sampai: null);
  }
  final sampai = d['dipinjamSampai'];
  return (
    status: d['dipinjamJenis'] == 'barter'
        ? ItemStatus.dibarter
        : ItemStatus.disewa,
    sampai: sampai is String ? _tanggal(sampai) : null,
  );
}

DateTime? _tanggal(String s) {
  try {
    return parseTanggal(s);
  } on FormatException {
    return null;
  }
}

/// Field yang diisi dari form (create & update), termasuk `kataKunci`.
Map<String, dynamic> isiDariInput(ItemInput input) {
  final judul = input.judul.trim();
  return {
    'judul': judul,
    'deskripsi': input.deskripsi.trim(),
    'kategori': input.kategori.name,
    'hargaPerHari': input.hargaPerHari,
    'dendaPerHari': input.dendaPerHari,
    'lokasiKampus': input.lokasiKampus.trim(),
    'daftarFoto': input.daftarFoto,
    'bisaBarter': input.bisaBarter,
    'minatBarter': [for (final k in input.minatBarter) k.name],
    'kataKunci': kataKunci(judul),
  };
}

/// Dokumen barang baru, tanpa `dibuatPada` (diisi waktu server).
Map<String, dynamic> itemBaru(ItemInput input, String ownerId) => {
  'ownerId': ownerId,
  ...isiDariInput(input),
  'aktif': true,
  'jumlahDisewa': 0,
  'sedangDipinjam': null,
  'dipinjamSampai': null,
  'dipinjamJenis': null,
  'transaksiTerakhir': null,
  'dihapusPada': null,
};

/// `jadwal/{id}.blokir` dari rentang yang ditutup pemilik.
Map<String, bool> blokirDari(Iterable<RentangTanggal> rentang) => {
  for (final r in rentang)
    for (final h in daftarHari(r.mulai, r.selesai)) h: true,
};
