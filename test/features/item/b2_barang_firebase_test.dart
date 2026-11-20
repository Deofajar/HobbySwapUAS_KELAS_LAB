import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/jadwal_reader.dart';
import 'package:hobby_swab/features/item/data/firebase_item_mapper.dart';
import 'package:hobby_swab/features/item/data/kata_kunci.dart';
import 'package:hobby_swab/features/item/domain/item.dart';
import 'package:hobby_swab/features/item/domain/kategori.dart';

void main() {
  group('kataKunci', () {
    test('kata huruf kecil + awalan 2–10 huruf, tanpa duplikat', () {
      expect(kataKunci('Sony A6400'), [
        'sony',
        'so',
        'son',
        'a6400',
        'a6',
        'a64',
        'a640',
      ]);
    });

    test('tanda baca dipisah, kata panjang dipotong di 10 huruf', () {
      final k = kataKunci('Tenda Dome (4-orang) Consina-Magnum');
      expect(k, containsAll(['tenda', 'dome', '4', 'orang', 'consina']));
      expect(k, contains('magnum'));
      final panjang = kataKunci('Mikrofonkondensor');
      expect(panjang, contains('mikrofonkondensor'));
      expect(panjang, contains('mikrofonko'));
      expect(panjang, isNot(contains('mikrofonkon')));
    });

    test('tidak lebih dari 60 token (batas rules)', () {
      final judul = List.generate(
        12,
        (i) => String.fromCharCode(97 + i) * 11,
      ).join(' ');
      expect(kataKunci(judul).length, maksKataKunci);
    });

    test('token pencarian: kata pertama, maks. 10 huruf', () {
      expect(tokenPencarian('  Kamera Sony'), 'kamera');
      expect(tokenPencarian('mikrofonkondensor'), 'mikrofonko');
      expect(tokenPencarian('a'), isNull);
      expect(tokenPencarian(''), isNull);
    });

    test('kata berikutnya disaring di klien sebagai awalan', () {
      expect(cocokPencarian('sony a64', ['Sony A6400']), isTrue);
      expect(cocokPencarian('sony canon', ['Sony A6400']), isFalse);
      expect(cocokPencarian('ten fmipa', ['Tenda Dome', 'FMIPA']), isTrue);
      expect(cocokPencarian('', ['apa saja']), isTrue);
    });
  });

  group('pemetaan items', () {
    final dok = {
      'ownerId': 'usr-003',
      'judul': 'Sony A6400',
      'deskripsi': 'Kamera mirrorless lengkap dengan lensa kit.',
      'kategori': 'kamera',
      'hargaPerHari': 45000,
      'dendaPerHari': 22500,
      'lokasiKampus': 'FMIPA',
      'daftarFoto': ['assets/items/kamera.jpg'],
      'aktif': true,
      'bisaBarter': true,
      'minatBarter': ['camping'],
      'jumlahDisewa': 7,
      'sedangDipinjam': null,
      'dihapusPada': null,
    };

    test('dokumen → Item', () {
      final i = itemDariFirestore('itm-001', dok);
      expect(i.id, 'itm-001');
      expect(i.kategori, Kategori.kamera);
      expect(i.minatBarter, [Kategori.camping]);
      expect(i.jumlahDisewa, 7);
      expect(i.aktif, isTrue);
    });

    test('status dihitung dari aktif/dihapusPada/sedangDipinjam', () {
      expect(statusDariFirestore(dok).status, ItemStatus.tersedia);
      expect(
        statusDariFirestore({...dok, 'aktif': false}).status,
        ItemStatus.nonaktif,
      );
      expect(
        statusDariFirestore({...dok, 'dihapusPada': Object()}).status,
        ItemStatus.nonaktif,
      );
      final sewa = statusDariFirestore({
        ...dok,
        'sedangDipinjam': 'bkg-1',
        'dipinjamSampai': '2026-12-03',
        'dipinjamJenis': 'sewa',
      });
      expect(sewa.status, ItemStatus.disewa);
      expect(sewa.sampai, DateTime(2026, 12, 3));
      expect(
        statusDariFirestore({
          ...dok,
          'sedangDipinjam': 'bkg-2',
          'dipinjamJenis': 'barter',
        }).status,
        ItemStatus.dibarter,
      );
    });

    test('barang baru sesuai syarat rules', () {
      final d = itemBaru(
        const ItemInput(
          judul: '  Tenda Dome  ',
          deskripsi: 'Tenda untuk 4 orang, lengkap dengan flysheet.',
          kategori: Kategori.camping,
          hargaPerHari: 30000,
          lokasiKampus: 'FT',
          bisaBarter: true,
          minatBarter: [Kategori.kamera],
        ),
        'usr-001',
      );
      expect(d['judul'], 'Tenda Dome');
      expect(d['kategori'], 'camping');
      expect(d['minatBarter'], ['kamera']);
      expect(d['kataKunci'], contains('tenda'));
      expect(d['jumlahDisewa'], 0);
      expect(d['aktif'], isTrue);
      expect(d['sedangDipinjam'], isNull);
      expect(d.containsKey('dibuatPada'), isFalse);
    });
  });

  group('jadwal', () {
    test('hari berurutan digabung, blokir false diabaikan', () {
      final r = rentangDariHari(
        hariTerkunci({
          'hari': {'2026-12-01': 'b1', '2026-12-02': 'b1'},
          'blokir': {
            '2026-12-03': true,
            '2026-12-10': true,
            '2026-12-11': false,
          },
        }),
      );
      expect(r, [
        RentangTanggal(
          mulai: DateTime(2026, 12, 1),
          selesai: DateTime(2026, 12, 3),
        ),
        RentangTanggal(
          mulai: DateTime(2026, 12, 10),
          selesai: DateTime(2026, 12, 10),
        ),
      ]);
    });

    test('melewati akhir bulan dan duplikat dua jadwal (barter)', () {
      final r = rentangDariHari([
        '2026-11-30',
        '2026-12-01',
        '2026-11-30',
        'x',
      ]);
      expect(r, [
        RentangTanggal(
          mulai: DateTime(2026, 11, 30),
          selesai: DateTime(2026, 12, 1),
        ),
      ]);
    });

    test('blokir dari rentang pemilik', () {
      expect(
        blokirDari([
          RentangTanggal(
            mulai: DateTime(2026, 12, 1),
            selesai: DateTime(2026, 12, 2),
          ),
        ]),
        {'2026-12-01': true, '2026-12-02': true},
      );
    });
  });
}
