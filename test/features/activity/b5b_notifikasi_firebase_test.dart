import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/activity/data/firebase_notification_mapper.dart';
import 'package:hobby_swab/features/activity/domain/notification_item.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';

void main() {
  test('notifikasi baru: semua kunci rules ada, belum dibaca/dihapus', () {
    final d = notifikasiBaru(
      tipe: TipeNotifikasi.pengajuanBaru,
      judul: 'Pengajuan sewa baru',
      isi: 'Ada yang ingin menyewa barangmu.',
      bookingId: 'bkg-1',
    );
    expect(d.keys.toSet(), {
      'tipe',
      'judul',
      'isi',
      'tanggal',
      'sudahDibaca',
      'tautan',
      'bookingId',
      'laporanId',
      'dihapusPada',
    });
    expect(d['tipe'], 'pengajuanBaru');
    expect(d['tanggal'], isA<FieldValue>());
    expect(d['sudahDibaca'], isFalse);
    expect(d['dihapusPada'], isNull);
    expect(d['laporanId'], isNull);
  });

  test('dokumen → NotificationItem; tanggal tertunda memakai sekarang', () {
    final waktu = DateTime(2026, 11, 20, 9);
    final n = notifikasiDariFirestore('usr-001', 'ntf-1', {
      'tipe': 'pengingatAmbil',
      'judul': 'Besok ambil Tenda',
      'isi': 'Jangan lupa.',
      'tanggal': Timestamp.fromDate(waktu),
      'sudahDibaca': true,
      'tautan': '/sewa/bkg-1/checklist',
    });
    expect(n.userId, 'usr-001');
    expect(n.tipe, TipeNotifikasi.pengingatAmbil);
    expect(n.tanggal, waktu);
    expect(n.sudahDibaca, isTrue);
    expect(n.tautan, '/sewa/bkg-1/checklist');

    final tertunda = notifikasiDariFirestore('usr-001', 'ntf-2', {
      'tipe': 'ulasanBaru',
      'judul': 'a',
      'isi': 'b',
      'tanggal': null,
      'sudahDibaca': false,
    }, sekarang: waktu);
    expect(tertunda.tanggal, waktu);
    expect(tertunda.sudahDibaca, isFalse);
  });

  test('pengingat barter: pemilik barang utama mendapat pengingat barang '
      'tawaran', () {
    final hariIni = DateTime(2026, 11, 20);
    final barter = Booking(
      id: 'bkg-b',
      itemId: 'itm-utama',
      penyewaId: 'usr-001',
      tanggalMulai: DateTime(2026, 11, 18),
      tanggalKembali: DateTime(2026, 11, 21),
      totalHarga: 0,
      status: StatusBooking.berlangsung,
      dibuatPada: DateTime(2026, 11, 10),
      jenis: JenisTransaksi.barter,
      itemTawaranId: 'itm-tawaran',
    );
    final sudutPemilik = barter.copyWith(
      penyewaId: 'usr-003',
      itemId: 'itm-tawaran',
    );
    final hasil = hitungPengingat(
      [sudutPemilik],
      (id) => null,
      hariIni,
    );
    expect(hasil.single.userId, 'usr-003');
    expect(hasil.single.tipe, TipeNotifikasi.pengingatKembali);
    expect(hasil.single.id, startsWith('ntf-pengingatKembali-bkg-b-'));
  });
}
