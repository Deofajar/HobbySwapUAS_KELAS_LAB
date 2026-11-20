// Alur B3b terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b3b_setujui_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/core/firebase/tanggal_wib.dart';
import 'package:hobby_swab/core/utils/dates.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';
import 'package:hobby_swab/features/booking/domain/booking_repository.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';
const _rizky = 'usr-003';

final _db = FirebaseFirestore.instance;

FirebaseBookingRepository _repo() => FirebaseBookingRepository(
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

Matcher _pesan(String pesan) =>
    throwsA(isA<BookingException>().having((e) => e.message, 'pesan', pesan));

Future<Map<String, dynamic>> _sewa(String id) async =>
    (await _db.doc('bookings/$id').get()).data()!;

/// Notifikasi untuk [uid] tentang [bookingId] (ditunggu sebentar karena
/// sebagian dikirim tanpa ditunggu).
Future<List<String>> _notifikasi(String uid, String bookingId) async {
  for (var i = 0; i < 20; i++) {
    final s = await _db
        .collection('users/$uid/notifikasi')
        .where('bookingId', isEqualTo: bookingId)
        .get();
    if (s.docs.isNotEmpty) return [for (final d in s.docs) d['tipe']];
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  return const [];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final hariIni = dateOnly(DateTime.now());
  DateTime hari(int n) => addDays(hariIni, n);

  setUpAll(siapkanFirebase);

  testWidgets('Pengajuan Masuk menolak otomatis yang sudah terkunci', (
    _,
  ) async {
    await _masuk('gregorian');
    final p = await _repo().bookingsForOwner(_greg, limit: 50);
    final susulan = p.items.firstWhere((d) => d.booking.id == 'bkg-susulan');
    expect(susulan.booking.status, StatusBooking.ditolak);
    expect(susulan.booking.alasanTolak, BookingException.autoTolak);
    expect((await _sewa('bkg-susulan'))['status'], 'ditolak');
    // Pengajuan bertumpuk yang belum terkunci tetap menunggu.
    expect((await _sewa('bkg-tumpuk-1'))['status'], 'menunggu');
    await _masuk('rizky');
    expect(await _notifikasi(_rizky, 'bkg-susulan'), ['pengajuanDitolak']);
  });

  testWidgets('menyetujui mengunci jadwal dan menolak yang bertumpuk', (
    _,
  ) async {
    await _masuk('rizky');
    await expectLater(
      _repo().approve('bkg-tumpuk-1'),
      _pesan(BookingException.bukanPengajuanMu),
    );

    await _masuk('gregorian');
    final repo = _repo();
    expect(await repo.approve('bkg-tumpuk-1'), 1);

    final b = await _sewa('bkg-tumpuk-1');
    expect(b['status'], 'disetujui');
    final item = (await _db.doc('items/itm-014').get()).data()!;
    expect(b['dendaPerHariSnapshot'], item['dendaPerHari']);
    final jadwal = (await _db.doc('jadwal/itm-014').get()).data()!;
    for (final h in b['hari'] as List) {
      expect(jadwal['hari'][h], 'bkg-tumpuk-1');
    }

    final lain = await _sewa('bkg-tumpuk-2');
    expect(lain['status'], 'ditolak');
    expect(lain['alasanTolak'], BookingException.autoTolak);

    await expectLater(
      repo.approve('bkg-tumpuk-1'),
      _pesan(BookingException.sudahDiproses),
    );
    await expectLater(
      repo.approve('bkg-tumpuk-2'),
      _pesan(BookingException.sudahDiproses),
    );
    expect(
      await repo.blockedDates('itm-014'),
      contains(predicate((r) => (r as dynamic).mulai == hari(20))),
    );

    await _masuk('rizky');
    expect(await _notifikasi(_rizky, 'bkg-tumpuk-1'), ['pengajuanDisetujui']);
  });

  testWidgets('tanggal ditutup pemilik setelah diajukan: bentrok', (_) async {
    await _masuk('rizky');
    final b = await _repo().create(
      itemId: 'itm-015',
      mulai: hari(70),
      kembali: hari(71),
    );
    await _masuk('gregorian');
    await _db.doc('jadwal/itm-015').update({
      FieldPath(['blokir', formatTanggal(hari(71))]): true,
      'diperbarui': FieldValue.serverTimestamp(),
    });
    await expectLater(
      _repo().approve(b.id),
      throwsA(isA<BookingConflictException>()),
    );
    expect((await _sewa(b.id))['status'], 'menunggu');
  });

  testWidgets('menolak wajib beralasan; pengaju bisa membatalkan', (_) async {
    await _masuk('rizky');
    final tolak = await _repo().create(
      itemId: 'itm-015',
      mulai: hari(40),
      kembali: hari(41),
    );
    final batal = await _repo().create(
      itemId: 'itm-015',
      mulai: hari(45),
      kembali: hari(45),
    );

    await _masuk('gregorian');
    final repo = _repo();
    await expectLater(
      repo.reject(tolak.id, '  '),
      _pesan(BookingException.alasanTolakKosong),
    );
    await repo.reject(tolak.id, 'Mau dipakai sendiri minggu itu.');
    final t = await _sewa(tolak.id);
    expect(t['status'], 'ditolak');
    expect(t['alasanTolak'], 'Mau dipakai sendiri minggu itu.');
    await expectLater(
      repo.cancel(batal.id),
      _pesan(BookingException.pengajuanTidakDitemukan),
    );

    await _masuk('rizky');
    expect(await _notifikasi(_rizky, tolak.id), ['pengajuanDitolak']);
    await _repo().cancel(batal.id);
    final c = await _sewa(batal.id);
    expect(c['status'], 'dibatalkan');
    expect(c['dibatalkanOleh'], _rizky);
    await expectLater(
      _repo().cancel(tolak.id),
      _pesan(BookingException.sudahDijawab),
    );

    await _masuk('gregorian');
    expect(await _notifikasi(_greg, batal.id), contains('sewaDibatalkan'));
    await fb.FirebaseAuth.instance.signOut();
  });
}
