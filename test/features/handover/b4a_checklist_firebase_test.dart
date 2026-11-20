import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/handover/data/firebase_checklist_mapper.dart';
import 'package:hobby_swab/features/handover/domain/handover_checklist.dart';
import 'package:hobby_swab/features/item/domain/kategori.dart';

void main() {
  final baru = checklistBaru(
    tahap: TahapChecklist.awal,
    itemId: 'itm-001',
    pemilikBarangId: 'usr-003',
    peminjamId: 'usr-001',
    kategori: Kategori.kamera,
  );

  test('checklist baru: 5 item template, belum disetujui', () {
    expect(baru['daftarKondisi'], hasLength(5));
    expect((baru['daftarKondisi'] as List).first, {
      'label': 'Body mulus, tanpa goresan baru',
      'dicek': false,
      'foto': null,
    });
    expect(baru['disetujuiPemilik'], isFalse);
    expect(idChecklist(TahapChecklist.akhir, 'itm-001'), 'akhir_itm-001');
  });

  test('itemId barang utama jadi null di Dart, barang tawaran tetap', () {
    expect(checklistDariFirestore('b', baru, 'itm-001').itemId, isNull);
    expect(checklistDariFirestore('b', baru, 'itm-lain').itemId, 'itm-001');
  });

  test('isi berubah bila centang, foto, atau catatan berubah', () {
    final c = checklistDariFirestore('b', baru, 'itm-001');
    expect(isiChecklistBerubah(c, c.copyWith(catatan: '   ')), isFalse);
    expect(isiChecklistBerubah(c, c.copyWith(catatan: 'Tas sobek')), isTrue);
    final dicek = [
      c.daftarKondisi.first.copyWith(dicek: true),
      ...c.daftarKondisi.skip(1),
    ];
    expect(isiChecklistBerubah(c, c.copyWith(daftarKondisi: dicek)), isTrue);
  });

  test('tahap terbuka sama dengan rules', () {
    expect(tahapTerbuka({'status': 'disetujui'}, TahapChecklist.awal), isTrue);
    expect(
      tahapTerbuka({'status': 'berlangsung'}, TahapChecklist.awal),
      isFalse,
    );
    expect(
      tahapTerbuka({'status': 'berlangsung'}, TahapChecklist.akhir),
      isTrue,
    );
  });

  group('syarat pemilik', () {
    final sewa = {
      'jenis': 'sewa',
      'statusBayar': 'belum',
      'kembali': '2026-11-18',
      'dendaPerHariSnapshot': 22500,
      'dendaTerlambat': 0,
      'dendaTawaranPerHariSnapshot': 10000,
      'dendaTawaran': 0,
    };
    final hariIni = DateTime(2026, 11, 20);

    test('awal: wajib lunas, kecuali barter', () {
      String? syarat(Map<String, dynamic> b) => syaratPemilikChecklist(
        b,
        TahapChecklist.awal,
        tawaran: false,
        hariIni: hariIni,
      );
      expect(syarat(sewa), ChecklistException.bayarDulu);
      expect(syarat({...sewa, 'statusBayar': 'lunas'}), isNull);
      expect(syarat({...sewa, 'jenis': 'barter'}), isNull);
    });

    test('akhir: denda telat 2 hari dari snapshot harus tercatat', () {
      String? syarat(Map<String, dynamic> b, {bool tawaran = false}) =>
          syaratPemilikChecklist(
            b,
            TahapChecklist.akhir,
            tawaran: tawaran,
            hariIni: hariIni,
          );
      expect(syarat(sewa), ChecklistException.dendaDulu);
      expect(syarat({...sewa, 'dendaTerlambat': 45000}), isNull);
      expect(syarat(sewa, tawaran: true), ChecklistException.dendaDulu);
      expect(syarat({...sewa, 'dendaTawaran': 20000}, tawaran: true), isNull);
      expect(syarat({...sewa, 'kembali': '2026-11-20'}), isNull);
    });
  });
}
