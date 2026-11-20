import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/laporan/data/firebase_laporan_mapper.dart';
import 'package:hobby_swab/features/laporan/domain/laporan.dart';

void main() {
  final waktu = DateTime(2026, 11, 21, 10);

  test('kerusakan: terlihat kedua pihak, satu riwayat, menunggu tanggapan', () {
    final d = laporanBaru(
      pelaporId: 'usr-004',
      terlaporId: 'usr-001',
      jenis: JenisLaporan.kerusakan,
      deskripsi: 'Dua pasak hilang saat dikembalikan.',
      waktu: waktu,
      bookingId: 'bkg-024',
      itemBermasalah: const ['Frame, pasak, atau tali lengkap'],
      usulan: UsulanPenyelesaian.gantiRugi,
      nominal: 20000,
    );
    expect(d['terlihatOleh'], ['usr-004', 'usr-001']);
    expect(d['status'], 'menungguTanggapan');
    expect(d['riwayat'], hasLength(1));
    expect(d['usulan'], 'gantiRugi');
    expect(d['nominal'], 20000);
    expect(d.containsKey('dibuatPada'), isFalse);
  });

  test('perilaku: hanya pelapor, diteruskan ke tim, tanpa usulan', () {
    final d = laporanBaru(
      pelaporId: 'usr-001',
      terlaporId: 'usr-005',
      jenis: JenisLaporan.perilaku,
      deskripsi: 'Mengirim pesan kasar berkali-kali.',
      waktu: waktu,
      usulan: UsulanPenyelesaian.gantiRugi,
      nominal: 5000,
    );
    expect(d['terlihatOleh'], ['usr-001']);
    expect(d['status'], 'menungguTanggapan');
    expect(
      [for (final r in d['riwayat'] as List) r['judul']],
      ['Laporan dikirim', 'Diteruskan ke tim HobbySwap untuk ditinjau'],
    );
    expect(d['usulan'], isNull);
    expect(d['nominal'], isNull);
  });

  test('dokumen → Laporan, riwayat berurutan', () {
    final l = laporanDariFirestore('lpr-1', {
      'bookingId': 'bkg-1',
      'pelaporId': 'usr-004',
      'terlaporId': 'usr-001',
      'jenis': 'kerusakan',
      'itemChecklistBermasalah': ['Lensa'],
      'deskripsi': 'Ada goresan baru di lensa.',
      'fotoBukti': ['simulasi://x'],
      'usulan': 'diskusi',
      'nominal': null,
      'status': 'diterima',
      'riwayat': [
        {
          'waktu': Timestamp.fromDate(waktu),
          'judul': 'Laporan dikirim',
          'olehUserId': 'usr-004',
        },
        {
          'waktu': Timestamp.fromDate(waktu.add(const Duration(hours: 1))),
          'judul': 'Usulan diterima',
          'olehUserId': 'usr-001',
        },
      ],
      'dibuatPada': Timestamp.fromDate(waktu),
    });
    expect(l.status, StatusLaporan.diterima);
    expect(l.usulan, UsulanPenyelesaian.diskusi);
    expect(l.riwayat.map((r) => r.judul), [
      'Laporan dikirim',
      'Usulan diterima',
    ]);
    expect(l.dibuatPada, waktu);
  });
}
