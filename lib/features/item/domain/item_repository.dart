import '../../../core/data/page.dart';
import 'item.dart';
import 'item_filter.dart';
import 'kategori.dart';

class ItemException implements Exception {
  const ItemException(this.message);

  static const tidakAda = 'Barang ini sudah tidak ada.';
  static const bukanMilik = 'Kamu hanya bisa mengubah barangmu sendiri.';
  static const sewaAktif = 'Masih ada sewa atau barter aktif untuk barang ini';

  final String message;

  @override
  String toString() => 'ItemException: $message';
}

/// Kontrak data barang. [fetchItems] hanya barang aktif dan bukan milik user
/// yang sedang masuk. Melempar [ItemException] bila gagal/ditolak.
abstract interface class ItemRepository {
  Future<Page<ItemListing>> fetchItems({
    String query = '',
    Kategori? kategori,
    ItemSort sort = ItemSort.terpopuler,
    int? hargaMaks,
    bool hanyaTersedia = false,
    bool hanyaBarter = false,
    String? cursor,
    int limit = ukuranHalamanBawaan,
  });

  Future<ItemListing?> itemById(String id);

  /// Semua barang milik [userId] (termasuk nonaktif), terbaru dulu.
  Future<Page<ItemListing>> itemsByOwner(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  });

  /// Pemilik = user yang sedang masuk.
  Future<Item> create(ItemInput input);

  Future<Item> update(String id, ItemInput input);

  Future<void> setAktif(String id, bool aktif);

  /// Ditolak bila masih ada sewa menunggu/disetujui/berlangsung.
  Future<void> delete(String id);
}
