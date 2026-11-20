// Alur B4b terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b4b_ulasan_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
//
// Seed: bkg-belum-diulas (Gregorian menyewa itm-004 milik Sarah, selesai).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/features/auth/data/firebase_user_mapper.dart';
import 'package:hobby_swab/features/review/data/firebase_review_repository.dart';
import 'package:hobby_swab/features/review/domain/review.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';
const _sarah = 'usr-004';
const _sewa = 'bkg-belum-diulas';

final _db = FirebaseFirestore.instance;

FirebaseReviewRepository _repo() => FirebaseReviewRepository(
  auth: fb.FirebaseAuth.instance,
  db: _db,
  users: PublicUserCache(_db),
  kejadian: KejadianWriter(_db),
);

Future<void> _masuk(String nama) async {
  await fb.FirebaseAuth.instance.signOut();
  await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
    email: '$nama@students.usu.ac.id',
    password: 'hobbyswap2026',
  );
}

Future<Map<String, dynamic>> _profil(String uid) async =>
    (await _db.doc('users/$uid').get()).data()!;

Matcher _pesan(String pesan) =>
    throwsA(isA<ReviewException>().having((e) => e.message, 'pesan', pesan));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(siapkanFirebase);

  testWidgets('penyewa menilai pemilik: rating naik, sekali per sewa', (
    _,
  ) async {
    await _masuk('gregorian');
    final repo = _repo();
    final awal = await _profil(_sarah);

    await expectLater(
      repo.submit(bookingId: _sewa, bintang: 2, teks: 'Kurang.'),
      _pesan(periksaCerita(2, 'Kurang.')!),
    );
    await expectLater(
      repo.submit(bookingId: 'bkg-hari-h', bintang: 5),
      _pesan(ReviewException.belumSelesai),
    );

    final r = await repo.submit(
      bookingId: _sewa,
      bintang: 4,
      teks: 'Tendanya bersih, cuma pasaknya kurang satu.',
      tag: ['Bersih & rapi', 'Mudah diambil'],
    );
    expect(r.id, '${_sewa}_$_greg');
    expect(r.keUserId, _sarah);
    expect(r.peran, PeranUlasan.penyewaMenilaiPemilik);

    final akhir = await _profil(_sarah);
    expect(akhir['jumlahUlasan'], (awal['jumlahUlasan'] as int) + 1);
    expect(akhir['totalBintang'], (awal['totalBintang'] as int) + 4);
    expect(akhir['ulasanTerakhir'], r.id);
    expect(
      ratingDari(akhir['totalBintang'], akhir['jumlahUlasan']),
      ratingBaru(
        ratingDari(awal['totalBintang'], awal['jumlahUlasan']),
        awal['jumlahUlasan'] as int,
        4,
      ).rating,
    );

    await expectLater(
      repo.submit(bookingId: _sewa, bintang: 5),
      _pesan(ReviewException.sudahMenilai),
    );

    final ditulis = await repo.reviewsBy(_greg, limit: 50);
    expect(ditulis.items.map((r) => r.bookingId), contains(_sewa));
  });

  testWidgets('pemilik menerima notifikasi, ulasan tampil di profil', (
    _,
  ) async {
    await _masuk('sarah');
    final repo = _repo();
    final ntf = await _db
        .collection('users/$_sarah/notifikasi')
        .where('bookingId', isEqualTo: _sewa)
        .get();
    expect(ntf.docs.map((d) => d['tipe']), contains('ulasanBaru'));

    final diterima = await repo.reviewsFor(_sarah, limit: 50);
    final terbaru = diterima.items.first;
    expect(terbaru.review.bookingId, _sewa);
    expect(terbaru.dari.id, _greg);
    final tanggal = [for (final d in diterima.items) d.review.tanggal];
    expect(tanggal, [...tanggal]..sort((a, b) => b.compareTo(a)));

    final balasan = await repo.submit(
      bookingId: _sewa,
      bintang: 5,
      tag: ['Tepat waktu', 'Barang dijaga baik'],
    );
    expect(balasan.keUserId, _greg);
    expect(balasan.peran, PeranUlasan.pemilikMenilaiPenyewa);
    await fb.FirebaseAuth.instance.signOut();
  });
}
