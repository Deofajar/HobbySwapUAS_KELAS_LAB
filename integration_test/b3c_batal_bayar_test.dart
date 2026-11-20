// Alur B3c terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b3c_batal_bayar_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/core/firebase/tanggal_wib.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_mapper.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';
import 'package:hobby_swab/features/booking/domain/booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/owner_stats.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';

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

Future<Map<String, dynamic>> _dok(String path) async =>
    (await _db.doc(path).get()).data()!;

Future<int> _batalMendadakGreg() async =>
    (await _dok('users/$_greg'))['jumlahBatalMendadak'] as int;

/// Kunci jadwal [itemId] milik [bookingId].
Future<List<String>> _kunci(String itemId, String bookingId) async {
  final hari = (await _dok('jadwal/$itemId'))['hari'] as Map;
  return [
    for (final e in hari.entries)
      if (e.value == bookingId) e.key as String,
  ];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(siapkanFirebase);

  testWidgets('batal H-1 bebas, hari H tercatat, berlangsung tidak bisa', (
    _,
  ) async {
    await _masuk('gregorian');
    final repo = _repo();
    final awal = await _batalMendadakGreg();

    await expectLater(
      repo.batalkanSewa('bkg-lusa', ' '),
      _pesan(BookingException.alasanBatalKosong),
    );
    expect(await _kunci('itm-002', 'bkg-lusa'), isNotEmpty);
    await repo.batalkanSewa('bkg-lusa', 'Jadwal kuliah berubah.');
    final lusa = await _dok('bookings/bkg-lusa');
    expect(lusa['status'], 'dibatalkan');
    expect(lusa['dibatalkanOleh'], _greg);
    expect(lusa['alasanBatal'], 'Jadwal kuliah berubah.');
    expect(await _kunci('itm-002', 'bkg-lusa'), isEmpty);
    expect(await _batalMendadakGreg(), awal);

    await repo.batalkanSewa('bkg-hari-h', 'Sakit, tidak bisa berangkat.');
    expect(await _kunci('itm-005', 'bkg-hari-h'), isEmpty);
    expect(await _batalMendadakGreg(), awal + 1);

    await expectLater(
      repo.batalkanSewa('bkg-telat', 'Coba batal.'),
      _pesan(BookingException.sudahBerlangsung),
    );
    await expectLater(
      repo.batalkanSewa('bkg-lusa', 'Sekali lagi.'),
      _pesan(BookingException.tidakBisaBatal),
    );

    // Pemilik barang mendapat kabar.
    await _masuk('sarah');
    final ntf = await _db
        .collection('users/usr-004/notifikasi')
        .where('bookingId', isEqualTo: 'bkg-lusa')
        .get();
    expect(ntf.docs.map((d) => d['tipe']), contains('sewaDibatalkan'));
  });

  testWidgets('catat pembayaran COD oleh pemilik', (_) async {
    await _masuk('rizky');
    await expectLater(
      _repo().catatPembayaran(
        'bkg-bayar',
        metode: MetodeBayar.tunai,
        diterima: true,
      ),
      _pesan(BookingException.hanyaPemilikBayar),
    );

    await _masuk('gregorian');
    final repo = _repo();
    final lunas = await repo.catatPembayaran(
      'bkg-bayar',
      metode: MetodeBayar.transfer,
      diterima: true,
    );
    expect(lunas.statusBayar, StatusBayar.lunas);
    expect(lunas.metodeBayar, MetodeBayar.transfer);
    expect(lunas.dibayarPada, isNotNull);

    final belum = await repo.catatPembayaran(
      'bkg-bayar',
      metode: MetodeBayar.transfer,
      diterima: false,
    );
    expect(belum.statusBayar, StatusBayar.belum);
    expect(belum.dibayarPada, isNull);
  });

  testWidgets('catat denda dari snapshot saat disetujui', (_) async {
    final repo = _repo();
    final d = await _dok('bookings/bkg-telat');
    final telat = hariIniWib().difference(parseTanggal(d['kembali'])).inDays;
    expect(telat, greaterThan(0));

    final b = await repo.catatDenda('bkg-telat', diterima: true);
    expect(b.dendaTerlambat, telat * (d['dendaPerHariSnapshot'] as int));
    final nol = await repo.catatDenda('bkg-telat', diterima: false);
    expect(nol.dendaTerlambat, 0);

    await expectLater(
      repo.catatDenda('bkg-bayar', diterima: true),
      _pesan(BookingException.dendaBukanSaatnya),
    );
  });

  testWidgets('ringkasan dari query agregasi sama dengan hitung manual', (
    _,
  ) async {
    final r = await _repo().ringkasan();

    final (milik, sewa) = await (
      _db.collection('bookings').where('pemilikId', isEqualTo: _greg).get(),
      _db.collection('bookings').where('penyewaId', isEqualTo: _greg).get(),
    ).wait;
    final pemilik = [
      for (final d in milik.docs) bookingDariFirestore(d.id, d.data()),
    ];
    final penyewa = [
      for (final d in sewa.docs) bookingDariFirestore(d.id, d.data()),
    ];
    bool selesai(Booking b) => b.status == StatusBooking.selesai;
    final stats = hitungStatistikPemilik(pemilik, hariIniWib());

    expect(
      r,
      RingkasanSewa(
        jumlahMenyewa: penyewa.where((b) => selesai(b) && !b.barter).length,
        jumlahMenyewakan: pemilik.where((b) => selesai(b) && !b.barter).length,
        jumlahBarter: [
          ...penyewa,
          ...pemilik,
        ].where((b) => selesai(b) && b.barter).length,
        pengajuanMenunggu: pemilik
            .where((b) => b.status == StatusBooking.menunggu)
            .length,
        pendapatanBulanIni: stats.pendapatanBulanIni,
        jumlahDisewakan: stats.jumlahDisewakan,
      ),
    );
    expect(r.pendapatanBulanIni, greaterThan(0));
    await fb.FirebaseAuth.instance.signOut();
  });
}
