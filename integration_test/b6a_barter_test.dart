// Alur B6a terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b6a_barter_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
//
// Gregorian menawarkan Hammock (itm-016) untuk Tenda Sarah (itm-004, terima
// barter) 3 hari lagi (tanggal kosong di seed); Sarah meminta Switch
// (itm-014) sebagai gantinya. Checklist tidak dibatasi tanggal.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/core/firebase/tanggal_wib.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';
import 'package:hobby_swab/features/booking/domain/booking_repository.dart';
import 'package:hobby_swab/features/handover/data/firebase_checklist_repository.dart';
import 'package:hobby_swab/features/handover/domain/handover_checklist.dart';
import 'package:hobby_swab/features/review/data/firebase_review_repository.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';
const _sarah = 'usr-004';
const _utama = 'itm-004';
const _tawaran = 'itm-016';
const _diminta = 'itm-014';

final _db = FirebaseFirestore.instance;

FirebaseBookingRepository _sewa() => FirebaseBookingRepository(
  auth: fb.FirebaseAuth.instance,
  db: _db,
  users: PublicUserCache(_db),
  kejadian: KejadianWriter(_db),
);

FirebaseChecklistRepository _checklist() => FirebaseChecklistRepository(
  auth: fb.FirebaseAuth.instance,
  db: _db,
  kejadian: KejadianWriter(_db),
);

FirebaseReviewRepository _ulasan() => FirebaseReviewRepository(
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

/// Isi lengkap + 2 foto, lalu setujui sebagai [uid].
Future<HandoverChecklist> _beres(
  String bookingId,
  TahapChecklist tahap,
  String uid, {
  String? itemId,
}) async {
  final repo = _checklist();
  final c = await repo.get(bookingId, tahap, itemId: itemId);
  if (!c.disetujuiPemilik && !c.disetujuiPenyewa) {
    await repo.save(
      c.copyWith(
        daftarKondisi: [
          for (final (i, k) in c.daftarKondisi.indexed)
            k.copyWith(
              dicek: true,
              foto: i < 2 ? 'simulasi://checklist/$i' : null,
            ),
        ],
      ),
    );
  }
  return repo.approve(bookingId, tahap, uid, itemId: itemId);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final hariIni = hariIniWib(DateTime.now());
  final mulai = hariIni.add(const Duration(days: 3));
  late String id;

  setUpAll(siapkanFirebase);

  testWidgets('tawarkan barter: validasi + tanggal gabungan', (_) async {
    await _masuk('gregorian');
    // Hammock nonaktif di seed; pemiliknya mengaktifkan dulu.
    await _db.doc('items/$_tawaran').update({'aktif': true});
    final repo = _sewa();
    await expectLater(
      repo.createBarter(
        itemId: 'itm-005',
        itemTawaranId: _tawaran,
        mulai: hariIni,
        kembali: hariIni,
      ),
      _pesan(BookingException.tidakMenerimaBarter),
    );
    await expectLater(
      repo.createBarter(
        itemId: _utama,
        itemTawaranId: 'itm-001',
        mulai: hariIni,
        kembali: hariIni,
      ),
      _pesan(BookingException.pilihBarangSendiri),
    );
    final terblokir = await repo.blockedDatesBarter(_utama, _tawaran);
    final hanyaTawaran = await repo.blockedDates(_tawaran);
    expect(terblokir.length, greaterThanOrEqualTo(hanyaTawaran.length));

    final b = await repo.createBarter(
      itemId: _utama,
      itemTawaranId: _tawaran,
      mulai: mulai,
      kembali: mulai,
      pesan: 'Tukar pinjam Hammock-ku, ya.',
    );
    id = b.id;
    expect(b.jenis, JenisTransaksi.barter);
    expect(b.totalHarga, 0);
    expect(b.itemTawaranId, _tawaran);
  });

  testWidgets('pemilik meminta barang lain; tidak bisa menyetujui saat '
      'menunggu pengaju', (_) async {
    await _masuk('sarah');
    final repo = _sewa();
    await expectLater(
      repo.counterBarter(id, 'itm-001'),
      _pesan(BookingException.pilihBarangPengaju),
    );
    await expectLater(
      repo.counterBarter(id, _tawaran),
      _pesan(BookingException.sudahDitawarkan),
    );
    final b = await repo.counterBarter(id, _diminta);
    expect(b.itemTawaranId, _diminta);
    expect(b.perluTanggapanPengaju, isTrue);
    await expectLater(
      repo.approve(id),
      _pesan(BookingException.menungguPengaju),
    );
    await expectLater(
      repo.counterBarter(id, _tawaran),
      _pesan(BookingException.menungguPengaju),
    );
  });

  testWidgets('pengaju menyetujui counter → jadwal kedua barang terkunci', (
    _,
  ) async {
    await _masuk('gregorian');
    final notif = await _db
        .collection('users/$_greg/notifikasi')
        .where('bookingId', isEqualTo: id)
        .get();
    expect(notif.docs.map((d) => d['tipe']), contains('barterDiminta'));

    final b = await _sewa().setujuiCounter(id);
    expect(b.status, StatusBooking.disetujui);
    expect(b.perluTanggapanPengaju, isFalse);
    await expectLater(
      _sewa().setujuiCounter(id),
      _pesan(BookingException.tidakMenungguJawaban),
    );
    final d = await _dok('bookings/$id');
    for (final itemId in [_utama, _diminta]) {
      final hari = (await _dok('jadwal/$itemId'))['hari'] as Map;
      expect(hari[d['mulai']], id);
      expect(hari[d['kembali']], id);
    }
    expect(d['dendaTawaranPerHariSnapshot'], isA<int>());
  });

  testWidgets('checklist kedua barang → berlangsung → selesai', (_) async {
    await _masuk('gregorian');
    await _beres(id, TahapChecklist.awal, _greg);
    await _beres(id, TahapChecklist.awal, _greg, itemId: _diminta);
    await _masuk('sarah');
    await _beres(id, TahapChecklist.awal, _sarah);
    await _beres(id, TahapChecklist.awal, _sarah, itemId: _diminta);
    expect((await _dok('bookings/$id'))['status'], 'berlangsung');
    expect((await _dok('items/$_utama'))['sedangDipinjam'], id);
    expect((await _dok('items/$_diminta'))['sedangDipinjam'], id);

    await _beres(id, TahapChecklist.akhir, _sarah);
    await _beres(id, TahapChecklist.akhir, _sarah, itemId: _diminta);
    await _masuk('gregorian');
    await _beres(id, TahapChecklist.akhir, _greg);
    await _beres(id, TahapChecklist.akhir, _greg, itemId: _diminta);
    expect((await _dok('bookings/$id'))['status'], 'selesai');
    expect((await _dok('items/$_utama'))['sedangDipinjam'], isNull);
    expect((await _dok('items/$_diminta'))['sedangDipinjam'], isNull);
  });

  testWidgets('rating dua arah', (_) async {
    final sarahAwal = (await _dok('users/$_sarah'))['jumlahUlasan'] as int;
    await _ulasan().submit(
      bookingId: id,
      bintang: 5,
      teks: 'Tukar pinjamnya lancar.',
      tag: const ['Tukar yang adil'],
    );
    await _masuk('sarah');
    final gregAwal = (await _dok('users/$_greg'))['jumlahUlasan'] as int;
    await _ulasan().submit(
      bookingId: id,
      bintang: 4,
      tag: const ['Barangnya terawat'],
    );
    expect((await _dok('users/$_sarah'))['jumlahUlasan'], sarahAwal + 1);
    expect((await _dok('users/$_greg'))['jumlahUlasan'], gregAwal + 1);
    await fb.FirebaseAuth.instance.signOut();
  });
}
