import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/foto/penyimpan_foto.dart';
import 'package:hobby_swab/core/foto/penyimpan_foto_firestore.dart';

void main() {
  group('PenyimpanFotoSimulasi', () {
    test('foto asli disimpan di memori dan bisa ditampilkan', () async {
      final p = PenyimpanFotoSimulasi();
      final ref = await p.unggah(
        FotoDipilih(
          sumber: PhotoSource.gallery,
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
        tujuan: TujuanFoto.barang,
      );
      expect(ref, startsWith('memori://barang/'));
      expect(p.gambar(ref), isA<MemoryImage>());
    });

    test('pilihan simulasi → penanda simulasi, tanpa gambar', () async {
      final p = PenyimpanFotoSimulasi();
      final a = await p.unggah(
        const FotoDipilih(sumber: PhotoSource.camera),
        tujuan: TujuanFoto.ktm,
      );
      final b = await p.unggah(
        const FotoDipilih(sumber: PhotoSource.camera),
        tujuan: TujuanFoto.ktm,
      );
      expect(a, startsWith('simulasi://ktm/camera/'));
      expect(a, isNot(b));
      expect(p.gambar(a), isNull);
      expect(p.gambar('simulasi://checklist/bkg-1/0'), isNull);
    });
  });

  test('KTM dan selfie privat, lainnya umum', () {
    expect(
      [
        for (final t in TujuanFoto.values)
          if (t.privat) t,
      ],
      [TujuanFoto.ktm, TujuanFoto.selfie],
    );
  });

  test('penanda Firestore → path dokumen', () {
    expect(PenyimpanFotoFirestore.pathDari('foto://abc'), 'fotos/abc');
    expect(
      PenyimpanFotoFirestore.pathDari('fotoPrivat://usr-6/k1'),
      'fotoPrivat/usr-6/foto/k1',
    );
    for (final salah in [
      'foto://',
      'foto://a/b',
      'fotoPrivat://usr-6',
      'fotoPrivat:///k1',
      'simulasi://barang/1',
      'memori://barang/1',
    ]) {
      expect(PenyimpanFotoFirestore.pathDari(salah), isNull, reason: salah);
    }
  });
}
