/// Pencarian barang di Firestore (docs/firebase/model-firestore.md).
/// Firestore tidak punya full-text search, jadi setiap barang menyimpan
/// `kataKunci`: kata huruf kecil dari judul + awalan 2–10 huruf tiap kata.
/// Harus sama dengan `kataKunci()` di tool/seed/seed.mjs.
library;

/// Batas jumlah token, sama dengan rules `kataKunci.size() <= 60`.
const maksKataKunci = 60;

/// Panjang awalan terpanjang yang disimpan.
const maksAwalan = 10;

final _pemisah = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Kata huruf kecil dari [teks], tanpa tanda baca.
List<String> pecahKata(String teks) => [
  for (final k in teks.toLowerCase().split(_pemisah))
    if (k.isNotEmpty) k,
];

/// Token `kataKunci` untuk [judul], tanpa duplikat, maks. [maksKataKunci].
List<String> kataKunci(String judul) {
  final hasil = <String>{};
  for (final kata in pecahKata(judul)) {
    hasil.add(kata);
    final batas = kata.length < maksAwalan ? kata.length : maksAwalan;
    for (var n = 2; n <= batas; n++) {
      hasil.add(kata.substring(0, n));
    }
  }
  return hasil.take(maksKataKunci).toList();
}

/// Token yang dicari di server untuk kata pertama [query], atau `null` bila
/// kata pertama terlalu pendek (disaring di klien saja).
String? tokenPencarian(String query) {
  final kata = pecahKata(query);
  if (kata.isEmpty || kata.first.length < 2) return null;
  final k = kata.first;
  return k.length > maksAwalan ? k.substring(0, maksAwalan) : k;
}

/// Setiap kata [query] adalah awalan salah satu kata di [teks].
bool cocokPencarian(String query, Iterable<String> teks) {
  final dicari = pecahKata(query);
  if (dicari.isEmpty) return true;
  final kata = [for (final t in teks) ...pecahKata(t)];
  return dicari.every((q) => kata.any((k) => k.startsWith(q)));
}
