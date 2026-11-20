import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_mapper.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';

void main() {
  group('field tanggal pengajuan baru', () {
    final d = sewaBaru(
      itemId: 'itm-001',
      penyewaId: 'usr-001',
      pemilikId: 'usr-003',
      hargaPerHari: 45000,
      mulai: DateTime(2026, 11, 30, 15, 45),
      kembali: DateTime(2026, 12, 2),
      pesan: '  Untuk dokumentasi acara.  ',
    );

    test('teks yyyy-MM-dd, jam diabaikan, melewati akhir bulan', () {
      expect(d['mulai'], '2026-11-30');
      expect(d['kembali'], '2026-12-02');
      expect(d['hari'], ['2026-11-30', '2026-12-01', '2026-12-02']);
      expect(d['lama'], 3);
    });

    test('Timestamp = 00.00 WIB (17.00 UTC hari sebelumnya)', () {
      final mulai = (d['mulaiTs'] as Timestamp).toDate().toUtc();
      final kembali = (d['kembaliTs'] as Timestamp).toDate().toUtc();
      expect(mulai, DateTime.utc(2026, 11, 29, 17));
      expect(kembali, DateTime.utc(2026, 12, 1, 17));
      // Syarat rules: kembaliTs == mulaiTs + (lama - 1) hari.
      expect(kembali.difference(mulai), const Duration(days: 2));
    });

    test('harga, pihak, dan nilai awal sesuai rules', () {
      expect(d['totalHarga'], 135000);
      expect(d['hargaPerHariSnapshot'], 45000);
      expect(d['pihak'], ['usr-001', 'usr-003']);
      expect(d['status'], 'menunggu');
      expect(d['statusBayar'], 'belum');
      expect(d['perluTanggapanPengaju'], isFalse);
      for (final k in [
        'dendaPerHariSnapshot',
        'dendaTerlambat',
        'dendaTawaranPerHariSnapshot',
        'dendaTawaran',
      ]) {
        expect(d[k], 0, reason: k);
      }
      expect(d['pesan'], 'Untuk dokumentasi acara.');
      expect(d.containsKey('dibuatPada'), isFalse);
    });

    test('pesan kosong disimpan null', () {
      final kosong = sewaBaru(
        itemId: 'i',
        penyewaId: 'a',
        pemilikId: 'b',
        hargaPerHari: 5000,
        mulai: DateTime(2026, 12, 1),
        kembali: DateTime(2026, 12, 1),
        pesan: '   ',
      );
      expect(kosong['pesan'], isNull);
      expect(kosong['lama'], 1);
    });
  });

  group('pemetaan dokumen → Booking', () {
    test('kembali ke tanggal yang sama tanpa geser zona waktu', () {
      final data = sewaBaru(
        itemId: 'itm-001',
        penyewaId: 'usr-001',
        pemilikId: 'usr-003',
        hargaPerHari: 45000,
        mulai: DateTime(2026, 12, 1),
        kembali: DateTime(2026, 12, 3),
      );
      final b = bookingDariFirestore('bkg-1', {
        ...data,
        'dibuatPada': Timestamp.fromDate(DateTime(2026, 11, 20, 9)),
        'metodeBayar': 'transfer',
      });
      expect(b.tanggalMulai, DateTime(2026, 12, 1));
      expect(b.tanggalKembali, DateTime(2026, 12, 3));
      expect(b.status, StatusBooking.menunggu);
      expect(b.jenis, JenisTransaksi.sewa);
      expect(b.metodeBayar, MetodeBayar.transfer);
      expect(b.dibuatPada, DateTime(2026, 11, 20, 9));
    });

    test('pengajuan kedaluwarsa: menunggu dan mulai sebelum hari ini', () {
      final d = {'status': 'menunggu', 'mulai': '2026-11-19'};
      expect(sudahKedaluwarsa(d, DateTime(2026, 11, 20)), isTrue);
      expect(sudahKedaluwarsa(d, DateTime(2026, 11, 19)), isFalse);
      expect(
        sudahKedaluwarsa({...d, 'status': 'disetujui'}, DateTime(2026, 12)),
        isFalse,
      );
    });
  });

  test('id thread: barang + dua uid urut naik', () {
    expect(
      idThread('itm-001', 'usr-003', 'usr-001'),
      'itm-001_usr-001_usr-003',
    );
    expect(
      idThread('itm-001', 'usr-001', 'usr-003'),
      'itm-001_usr-001_usr-003',
    );
  });
}
