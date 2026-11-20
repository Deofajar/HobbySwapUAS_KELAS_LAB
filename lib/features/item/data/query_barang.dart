import '../domain/item_filter.dart';
import '../domain/kategori.dart';
import 'kata_kunci.dart';

/// Bentuk query `items` untuk `fetchItems`, dipisah dari Firestore supaya
/// test bisa memastikan setiap kombinasi filter punya indeks di
/// firestore.indexes.json.
class RencanaQueryBarang {
  const RencanaQueryBarang({
    required this.sama,
    required this.urut,
    required this.turun,
    this.berisi,
    this.hargaMaks,
  });

  /// Filter `==`, berurutan.
  final Map<String, Object> sama;

  /// `kataKunci array-contains <token>`.
  final String? berisi;

  /// `hargaPerHari <= <nilai>`.
  final int? hargaMaks;

  final String urut;
  final bool turun;
}

RencanaQueryBarang rencanaQueryBarang({
  String query = '',
  Kategori? kategori,
  ItemSort sort = ItemSort.terpopuler,
  int? hargaMaks,
  bool hanyaBarter = false,
}) {
  final termurah = sort == ItemSort.termurah;
  return RencanaQueryBarang(
    sama: {
      'aktif': true,
      if (kategori != null) 'kategori': kategori.name,
      if (hanyaBarter) 'bisaBarter': true,
    },
    berisi: tokenPencarian(query),
    hargaMaks: hargaMaks,
    // Urutan rating pemilik dikerjakan di klien di atas urutan terpopuler.
    urut: termurah ? 'hargaPerHari' : 'jumlahDisewa',
    turun: !termurah,
  );
}
