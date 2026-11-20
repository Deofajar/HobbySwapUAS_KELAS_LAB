import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_mapper.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';

void main() {
  final d = barterBaru(
    itemId: 'itm-004',
    itemTawaranId: 'itm-016',
    penyewaId: 'usr-001',
    pemilikId: 'usr-004',
    mulai: DateTime(2026, 11, 23),
    kembali: DateTime(2026, 11, 24),
    pesan: 'Tukar pinjam, ya.',
  );

  test('barter baru: tanpa harga, jenis barter, barang tawaran terisi', () {
    expect(d['jenis'], 'barter');
    expect(d['itemTawaranId'], 'itm-016');
    expect(d['totalHarga'], 0);
    expect(d['hargaPerHariSnapshot'], 0);
    expect(d['perluTanggapanPengaju'], isFalse);
    expect(d['status'], 'menunggu');
    expect(d['pihak'], ['usr-001', 'usr-004']);
    expect(d['hari'], ['2026-11-23', '2026-11-24']);
  });

  test('kunci sama dengan pengajuan sewa (rules kunciBooking)', () {
    final sewa = sewaBaru(
      itemId: 'itm-004',
      penyewaId: 'usr-001',
      pemilikId: 'usr-004',
      hargaPerHari: 25000,
      mulai: DateTime(2026, 11, 23),
      kembali: DateTime(2026, 11, 24),
    );
    expect(d.keys.toSet(), sewa.keys.toSet());
  });

  test('dokumen barter → Booking barter + daftar barangnya', () {
    final b = bookingDariFirestore(
      'bkg-b',
      d,
      sekarang: DateTime(2026, 11, 20),
    );
    expect(b.jenis, JenisTransaksi.barter);
    expect(b.barter, isTrue);
    expect(b.itemIds, ['itm-004', 'itm-016']);
  });
}
