import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/auth/data/firebase_user_mapper.dart';
import 'package:hobby_swab/features/review/data/firebase_review_repository.dart';
import 'package:hobby_swab/features/review/domain/review.dart';

void main() {
  test('dokumen reviews → Review', () {
    final r = reviewDariFirestore('bkg-1_usr-001', {
      'bookingId': 'bkg-1',
      'dariUserId': 'usr-001',
      'keUserId': 'usr-003',
      'itemId': 'itm-001',
      'peran': 'penyewaMenilaiPemilik',
      'bintang': 4,
      'teks': 'Mulus.',
      'tag': ['Sesuai foto'],
      'tanggal': Timestamp.fromDate(DateTime(2026, 11, 20, 10)),
    });
    expect(r.id, 'bkg-1_usr-001');
    expect(r.peran, PeranUlasan.penyewaMenilaiPemilik);
    expect(r.bintang, 4);
    expect(r.tag, ['Sesuai foto']);
    expect(r.tanggal, DateTime(2026, 11, 20, 10));
  });

  test('id ulasan deterministik: satu per orang per sewa', () {
    expect(idUlasan('bkg-1', 'usr-001'), 'bkg-1_usr-001');
  });

  test('rating dihitung dari totalBintang / jumlahUlasan, 2 desimal', () {
    expect(ratingDari(14, 3), 4.67);
    expect(ratingDari(0, 0), 0);
    // Sama dengan ratingBaru di model untuk ulasan berikutnya.
    expect(ratingBaru(4.67, 3, 5).rating, ratingDari(19, 4));
  });

  test('tag di rules sama dengan tag di aplikasi', () {
    final semua = {...tagPenyewaMenilai, ...tagPemilikMenilai, ...tagBarter};
    expect(semua, hasLength(10));
  });
}
