import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_mapper.dart';

void main() {
  group('batal mendadak (sama dengan rules)', () {
    final d = {'mulai': '2026-12-01', 'kembali': '2026-12-03'};

    test('H-1 bebas', () {
      expect(batalMendadak(d, DateTime(2026, 11, 30)), isFalse);
    });
    test('hari H sampai tanggal kembali tercatat', () {
      expect(batalMendadak(d, DateTime(2026, 12, 1)), isTrue);
      expect(batalMendadak(d, DateTime(2026, 12, 3)), isTrue);
    });
    test('lewat tanggal kembali tanpa diambil tidak tercatat', () {
      expect(batalMendadak(d, DateTime(2026, 12, 4)), isFalse);
    });
  });

  test('rentang bulan berjalan dalam WIB, termasuk pergantian tahun', () {
    final (awal, akhir) = rentangBulanWib(DateTime(2026, 12, 15));
    expect(awal.toDate().toUtc(), DateTime.utc(2026, 11, 30, 17));
    expect(akhir.toDate().toUtc(), DateTime.utc(2026, 12, 31, 17));
  });
}
