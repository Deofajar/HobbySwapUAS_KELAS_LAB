import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/item/data/query_barang.dart';
import 'package:hobby_swab/features/item/domain/item_filter.dart';
import 'package:hobby_swab/features/item/domain/kategori.dart';

/// Indeks gabungan di firestore.indexes.json. Emulator tidak memeriksa
/// indeks, jadi test ini yang memastikan query B2 tidak gagal di proyek
/// sungguhan.
typedef Kolom = ({String path, String mode});

List<({String koleksi, List<Kolom> kolom})> _indeks() {
  final json = jsonDecode(
    File('firestore.indexes.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return [
    for (final i in json['indexes'] as List)
      (
        koleksi: i['collectionGroup'] as String,
        kolom: [
          for (final f in i['fields'] as List)
            (
              path: f['fieldPath'] as String,
              mode: (f['order'] ?? f['arrayConfig']) as String,
            ),
        ],
      ),
  ];
}

/// Ada indeks dengan [sama] (filter `==`/`in`/`array-contains`, urutan
/// bebas) di depan lalu [urut] persis.
bool _adaIndeks(String koleksi, Map<String, String> sama, List<Kolom> urut) =>
    _indeks().any((i) {
      if (i.koleksi != koleksi) return false;
      if (i.kolom.length != sama.length + urut.length) return false;
      final depan = i.kolom.take(sama.length);
      final cocokSama = depan.every(
        (k) =>
            sama[k.path] == k.mode ||
            (sama[k.path] == 'ASCENDING' && k.mode == 'DESCENDING'),
      );
      final belakang = i.kolom.skip(sama.length).toList();
      return cocokSama &&
          depan.map((k) => k.path).toSet().length == sama.length &&
          [for (var j = 0; j < urut.length; j++) belakang[j] == urut[j]]
              .every((b) => b);
    });

void main() {
  test('setiap kombinasi filter Beranda punya indeks', () {
    final kurang = <String>[];
    final rencana = [
      for (final query in ['', 'sony a64'])
        for (final kategori in [null, Kategori.kamera])
          for (final sort in ItemSort.values)
            for (final hargaMaks in [null, 30000])
              for (final hanyaBarter in [false, true])
                rencanaQueryBarang(
                  query: query,
                  kategori: kategori,
                  sort: sort,
                  hargaMaks: hargaMaks,
                  hanyaBarter: hanyaBarter,
                ),
    ];
    for (final r in rencana) {
      final sama = {
        for (final k in r.sama.keys) k: 'ASCENDING',
        if (r.berisi != null) 'kataKunci': 'CONTAINS',
      };
      final urut = <Kolom>[
        (path: r.urut, mode: r.turun ? 'DESCENDING' : 'ASCENDING'),
        // Filter rentang di field lain ikut diurutkan sesudahnya.
        if (r.hargaMaks != null && r.urut != 'hargaPerHari')
          (path: 'hargaPerHari', mode: 'ASCENDING'),
      ];
      if (!_adaIndeks('items', sama, urut)) {
        kurang.add('${sama.keys} + ${urut.map((k) => k.path)}');
      }
    }
    expect(
      kurang,
      isEmpty,
      reason: 'indeks belum ada di firestore.indexes.json',
    );
  });

  test('pemeriksa indeks menolak kombinasi yang tidak terdaftar', () {
    expect(
      _adaIndeks(
        'items',
        {'aktif': 'ASCENDING'},
        [(path: 'hargaPerHari', mode: 'DESCENDING')],
      ),
      isFalse,
    );
    expect(
      _adaIndeks(
        'items',
        {'aktif': 'ASCENDING', 'lokasiKampus': 'ASCENDING'},
        [(path: 'jumlahDisewa', mode: 'DESCENDING')],
      ),
      isFalse,
    );
  });

  test('Barang Saya dan cek sebelum hapus barang punya indeks', () {
    expect(
      _adaIndeks(
        'items',
        {'ownerId': 'ASCENDING'},
        [(path: 'dibuatPada', mode: 'DESCENDING')],
      ),
      isTrue,
    );
    expect(
      _adaIndeks('bookings', {
        'itemId': 'ASCENDING',
        'pemilikId': 'ASCENDING',
        'status': 'ASCENDING',
      }, const []),
      isTrue,
    );
    expect(
      _adaIndeks('bookings', {
        'itemTawaranId': 'ASCENDING',
        'penyewaId': 'ASCENDING',
        'status': 'ASCENDING',
      }, const []),
      isTrue,
    );
  });

  test('daftar sewa dan ringkasan (B3) punya indeks', () {
    for (final pihak in ['penyewaId', 'pemilikId']) {
      expect(
        _adaIndeks(
          'bookings',
          {pihak: 'ASCENDING'},
          [(path: 'dibuatPada', mode: 'DESCENDING')],
        ),
        isTrue,
        reason: 'daftar $pihak',
      );
      expect(
        _adaIndeks('bookings', {
          pihak: 'ASCENDING',
          'status': 'ASCENDING',
          'jenis': 'ASCENDING',
        }, const []),
        isTrue,
        reason: 'hitungan selesai $pihak',
      );
    }
    // Pendapatan bulan ini: status in [...] + rentang mulaiTs.
    expect(
      _adaIndeks(
        'bookings',
        {'pemilikId': 'ASCENDING', 'status': 'ASCENDING'},
        [(path: 'mulaiTs', mode: 'ASCENDING')],
      ),
      isTrue,
    );
  });

  test('B4–B6: daftar berurut (ulasan, pesan, notifikasi, laporan) punya '
      'indeks', () {
    const turun = 'DESCENDING';
    final daftar = <(String, Map<String, String>, String)>[
      ('reviews', {'keUserId': 'ASCENDING'}, 'tanggal'),
      ('reviews', {'dariUserId': 'ASCENDING'}, 'tanggal'),
      ('threads', {'participantIds': 'CONTAINS'}, 'lastMessageAt'),
      ('notifikasi', {'dihapusPada': 'ASCENDING'}, 'tanggal'),
      ('laporan', {'terlihatOleh': 'CONTAINS'}, 'dibuatPada'),
    ];
    for (final (koleksi, sama, urut) in daftar) {
      expect(
        _adaIndeks(koleksi, sama, [(path: urut, mode: turun)]),
        isTrue,
        reason: '$koleksi $sama orderBy $urut',
      );
    }
  });
}
