import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_mapper.dart';

void main() {
  group('bertumpuk', () {
    test('berbagi satu hari = bertumpuk', () {
      expect(
        bertumpukHari(['2026-12-01', '2026-12-02'], ['2026-12-02']),
        isTrue,
      );
    });
    test('bersebelahan tidak bertumpuk', () {
      expect(
        bertumpukHari(['2026-12-01', '2026-12-02'], ['2026-12-03']),
        isFalse,
      );
    });
    test('daftar kosong tidak bertumpuk', () {
      expect(bertumpukHari(const [], ['2026-12-03']), isFalse);
    });
  });

  group('bentrok dengan jadwal', () {
    final jadwal = {
      'hari': {'2026-12-01': 'bkg-a', '2026-12-02': 'bkg-a'},
      'blokir': {'2026-12-05': true, '2026-12-06': false},
    };

    test('hari terkunci sewa lain = bentrok', () {
      expect(bentrokJadwal(['2026-12-02'], jadwal, 'bkg-b'), isTrue);
    });
    test('kunci milik sewa itu sendiri tidak bentrok', () {
      expect(bentrokJadwal(['2026-12-01'], jadwal, 'bkg-a'), isFalse);
    });
    test('hari ditutup pemilik bentrok, kecuali untuk auto-tolak susulan', () {
      expect(bentrokJadwal(['2026-12-05'], jadwal, 'bkg-b'), isTrue);
      expect(
        bentrokJadwal(['2026-12-05'], jadwal, 'bkg-b', denganBlokir: false),
        isFalse,
      );
      expect(bentrokJadwal(['2026-12-06'], jadwal, 'bkg-b'), isFalse);
    });
    test('jadwal belum ada tidak bentrok', () {
      expect(bentrokJadwal(['2026-12-01'], null, 'bkg-b'), isFalse);
    });
  });

  test('counter barter yang menunggu pengaju tidak ditolak pemilik', () {
    expect(bisaDitolakPemilik({'status': 'menunggu'}), isTrue);
    expect(
      bisaDitolakPemilik({'status': 'menunggu', 'perluTanggapanPengaju': true}),
      isFalse,
    );
    expect(bisaDitolakPemilik({'status': 'disetujui'}), isFalse);
  });
}
