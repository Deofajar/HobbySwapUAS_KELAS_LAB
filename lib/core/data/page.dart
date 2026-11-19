/// Jumlah item per halaman bila pemanggil tidak menyebutnya.
const ukuranHalamanBawaan = 20;

/// Satu halaman daftar. [nextCursor] `null` = sudah halaman terakhir.
class Page<T> {
  const Page({required this.items, this.nextCursor});

  factory Page.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> item) fromJson,
  ) => Page(
    items: [
      for (final e in json['items'] as List)
        fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    nextCursor: json['nextCursor'] as String?,
  );

  final List<T> items;
  final String? nextCursor;

  bool get adaLagi => nextCursor != null;

  Map<String, dynamic> toJson(Map<String, dynamic> Function(T item) toJson) => {
    'items': [for (final i in items) toJson(i)],
    'nextCursor': nextCursor,
  };
}

/// Memotong [semua] jadi satu halaman; cursor = posisi item berikutnya.
Page<T> halamanDari<T>(List<T> semua, String? cursor, int limit) {
  final mulai = (int.tryParse(cursor ?? '') ?? 0).clamp(0, semua.length);
  final akhir = (mulai + limit).clamp(0, semua.length);
  return Page(
    items: semua.sublist(mulai, akhir),
    nextCursor: akhir < semua.length ? '$akhir' : null,
  );
}

/// Seperti [halamanDari], tapi mulai dari ujung [semua] (pesan terbaru dulu).
/// Isi tiap halaman tetap berurutan lama → baru.
Page<T> halamanDariAkhir<T>(List<T> semua, String? cursor, int limit) {
  final dilewati = (int.tryParse(cursor ?? '') ?? 0).clamp(0, semua.length);
  final akhir = semua.length - dilewati;
  final mulai = (akhir - limit).clamp(0, semua.length);
  return Page(
    items: semua.sublist(mulai, akhir),
    nextCursor: mulai > 0 ? '${dilewati + limit}' : null,
  );
}

/// Mengambil semua halaman, untuk data yang harus lengkap (mis. id sewa yang
/// sudah dinilai).
Future<List<T>> semuaHalaman<T>(
  Future<Page<T>> Function(String? cursor) ambil,
) async {
  final hasil = <T>[];
  String? cursor;
  do {
    final halaman = await ambil(cursor);
    hasil.addAll(halaman.items);
    cursor = halaman.nextCursor;
  } while (cursor != null);
  return hasil;
}
