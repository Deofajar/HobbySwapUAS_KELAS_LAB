// Alur B3a terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b3a_sewa_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/core/utils/dates.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';
import 'package:hobby_swab/features/booking/domain/booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking_rules.dart';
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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final hariIni = dateOnly(DateTime.now());
  // Jauh dari tanggal seed supaya tidak bentrok.
  final mulai = addDays(hariIni, 60);
  final kembali = addDays(hariIni, 61);
  late String bookingId;

  setUpAll(siapkanFirebase);

  testWidgets('penyewa mengajukan sewa; ganda dan bentrok dicegah', (_) async {
    await _masuk('gregorian');
    final repo = _repo();

    final b = await repo.create(
      itemId: 'itm-001',
      mulai: mulai,
      kembali: kembali,
      pesan: 'Untuk dokumentasi acara himpunan.',
    );
    bookingId = b.id;
    expect(b.status, StatusBooking.menunggu);
    expect(b.tanggalMulai, mulai);
    expect(b.tanggalKembali, kembali);
    final item = await _db.doc('items/itm-001').get();
    expect(b.totalHarga, (item.data()!['hargaPerHari'] as int) * 2);

    await expectLater(
      repo.create(itemId: 'itm-001', mulai: kembali, kembali: kembali),
      _pesan(BookingException.pengajuanGanda),
    );

    // Tanggal yang terkunci/ditutup pemilik di seed.
    final terblokir = (await repo.blockedDates('itm-001'))
        .where((r) => !r.selesai.isBefore(hariIni))
        .toList();
    expect(terblokir, isNotEmpty);
    final h = terblokir.first.selesai;
    await expectLater(
      repo.create(itemId: 'itm-001', mulai: h, kembali: h),
      throwsA(isA<BookingConflictException>()),
    );

    await expectLater(
      repo.create(itemId: 'itm-013', mulai: mulai, kembali: mulai),
      _pesan(BookingException.barangSendiri),
    );
    await expectLater(
      repo.create(
        itemId: 'itm-002',
        mulai: addDays(hariIni, -1),
        kembali: hariIni,
      ),
      _pesan(MasalahRentang.lampau.pesan),
    );
  });

  testWidgets('Sewaan Saya: terbaru dulu, kedaluwarsa ditutup', (_) async {
    final repo = _repo();
    final p = await repo.bookingsForRenter(_greg, limit: 50);
    expect(p.items.first.booking.id, bookingId);
    expect(p.items.first.pemilik.id, _rizky);
    expect(p.items.first.item.id, 'itm-001');
    final dibuat = [for (final d in p.items) d.booking.dibuatPada];
    expect(dibuat, [...dibuat]..sort((a, b) => b.compareTo(a)));

    final lewat = p.items.firstWhere((d) => d.booking.id == 'bkg-kedaluwarsa');
    expect(lewat.booking.status, StatusBooking.ditolak);
    expect(lewat.booking.alasanTolak, BookingException.kedaluwarsa);
    final dok = await _db.doc('bookings/bkg-kedaluwarsa').get();
    expect(dok.data()!['status'], 'ditolak');

    final detail = await repo.bookingById(bookingId);
    expect(detail!.penyewa.id, _greg);
    expect(await repo.bookingById('tidak-ada'), isNull);
  });

  testWidgets('pemilik melihat pengajuan, notifikasi, dan pesan sistem', (
    _,
  ) async {
    await _masuk('rizky');
    final repo = _repo();
    final p = await repo.bookingsForOwner(_rizky, limit: 50);
    expect(p.items.map((d) => d.booking.id), contains(bookingId));

    final ntf = await _db
        .collection('users/$_rizky/notifikasi')
        .where('bookingId', isEqualTo: bookingId)
        .get();
    expect(ntf.docs.single.data()['tipe'], 'pengajuanBaru');

    final thread = await _db
        .doc('threads/${idThread('itm-001', _greg, _rizky)}')
        .get();
    expect(thread.data()!['bookingId'], bookingId);
    expect(thread.data()!['unread'][_rizky], greaterThanOrEqualTo(1));
    final pesan = await thread.reference
        .collection('messages')
        .orderBy('sentAt', descending: true)
        .limit(1)
        .get();
    expect(pesan.docs.single.data()['payload'], {
      'kejadian': 'dikirim',
      'bookingId': bookingId,
    });
  });

  testWidgets('bukan pihak sewa dan akun belum terverifikasi ditolak', (
    _,
  ) async {
    await _masuk('dimas');
    await expectLater(
      _repo().bookingById(bookingId),
      throwsA(isA<BookingException>()),
    );
    await _masuk('aulia');
    await expectLater(
      _repo().create(itemId: 'itm-001', mulai: mulai, kembali: kembali),
      throwsA(isA<BookingException>()),
    );
    await fb.FirebaseAuth.instance.signOut();
  });
}
