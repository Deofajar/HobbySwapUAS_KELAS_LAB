// Alur B4a terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b4a_checklist_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
//
// Seed: bkg-bayar (rizky menyewa itm-015 milik Gregorian, disetujui) dan
// bkg-telat (dimas menyewa itm-013 milik Gregorian, berlangsung, terlambat).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/features/booking/data/firebase_booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';
import 'package:hobby_swab/features/handover/data/firebase_checklist_repository.dart';
import 'package:hobby_swab/features/handover/domain/handover_checklist.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';
const _rizky = 'usr-003';
const _dimas = 'usr-005';

final _db = FirebaseFirestore.instance;

FirebaseChecklistRepository _repo() => FirebaseChecklistRepository(
  auth: fb.FirebaseAuth.instance,
  db: _db,
  kejadian: KejadianWriter(_db),
);

FirebaseBookingRepository _sewa() => FirebaseBookingRepository(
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
    throwsA(isA<ChecklistException>().having((e) => e.message, 'pesan', pesan));

/// Semua dicentang + 2 foto bukti (penanda simulasi).
HandoverChecklist _lengkap(HandoverChecklist c) => c.copyWith(
  daftarKondisi: [
    for (final (i, k) in c.daftarKondisi.indexed)
      k.copyWith(dicek: true, foto: i < 2 ? 'simulasi://checklist/$i' : null),
  ],
);

Future<Map<String, dynamic>> _dok(String path) async =>
    (await _db.doc(path).get()).data()!;

Future<List<String>> _notifikasi(String uid, String bookingId) async {
  final s = await _db
      .collection('users/$uid/notifikasi')
      .where('bookingId', isEqualTo: bookingId)
      .get();
  return [for (final d in s.docs) d['judul'] as String];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(siapkanFirebase);

  testWidgets('checklist awal dua pihak → berlangsung, barang disewa', (
    _,
  ) async {
    await _masuk('rizky');
    final repo = _repo();
    final awal = await repo.get('bkg-bayar', TahapChecklist.awal);
    expect(awal.daftarKondisi, hasLength(5));
    expect(awal.itemId, isNull);
    expect(
      (await _dok('bookings/bkg-bayar/checklists/awal_itm-015'))['peminjamId'],
      _rizky,
    );

    await expectLater(
      repo.approve('bkg-bayar', TahapChecklist.awal, _rizky),
      _pesan('Tambahkan minimal $minimalFotoBukti foto bukti.'),
    );
    await repo.save(_lengkap(awal));
    await repo.approve('bkg-bayar', TahapChecklist.awal, _rizky);

    await _masuk('gregorian');
    expect(
      await _notifikasi(_greg, 'bkg-bayar'),
      contains('Giliranmu konfirmasi serah terima'),
    );
    await expectLater(
      _repo().approve('bkg-bayar', TahapChecklist.awal, _greg),
      _pesan(ChecklistException.bayarDulu),
    );
    await _sewa().catatPembayaran(
      'bkg-bayar',
      metode: MetodeBayar.tunai,
      diterima: true,
    );
    final beres = await _repo().approve(
      'bkg-bayar',
      TahapChecklist.awal,
      _greg,
    );
    expect(beres.selesai, isTrue);

    final b = await _dok('bookings/bkg-bayar');
    expect(b['status'], 'berlangsung');
    final item = await _dok('items/itm-015');
    expect(item['sedangDipinjam'], 'bkg-bayar');
    expect(item['dipinjamSampai'], b['kembali']);
    expect(item['dipinjamJenis'], 'sewa');

    final pesan = await _db
        .collection('threads/${idThread('itm-015', _greg, _rizky)}/messages')
        .orderBy('sentAt', descending: true)
        .limit(1)
        .get();
    expect(pesan.docs.single['payload']['kejadian'], 'serahTerima');

    await expectLater(
      _repo().save(_lengkap(beres).copyWith(catatan: 'Ubah setelah beres')),
      throwsA(isA<ChecklistException>()),
    );
  });

  testWidgets('mengubah isi membatalkan persetujuan lawan', (_) async {
    await _masuk('rizky');
    final akhir = await _repo().get('bkg-bayar', TahapChecklist.akhir);
    await _repo().save(_lengkap(akhir));
    final disetujui = await _repo().approve(
      'bkg-bayar',
      TahapChecklist.akhir,
      _rizky,
    );
    expect(disetujui.disetujuiPenyewa, isTrue);

    await _masuk('gregorian');
    final ubah = await _repo().save(
      disetujui.copyWith(catatan: 'Ada goresan kecil di body.'),
    );
    expect(ubah.disetujuiPenyewa, isFalse);
    final dok = await _dok('bookings/bkg-bayar/checklists/akhir_itm-015');
    expect(dok['disetujuiPenyewa'], isFalse);
    await _masuk('rizky');
    expect(
      await _notifikasi(_rizky, 'bkg-bayar'),
      contains(ChecklistException.diubah),
    );
  });

  testWidgets('checklist akhir terlambat: denda dulu → selesai', (_) async {
    final jumlahAwal = (await _dok('items/itm-013'))['jumlahDisewa'] as int;

    await _masuk('dimas');
    final akhir = await _repo().get('bkg-telat', TahapChecklist.akhir);
    await _repo().save(_lengkap(akhir));
    await _repo().approve('bkg-telat', TahapChecklist.akhir, _dimas);

    await _masuk('gregorian');
    await expectLater(
      _repo().approve('bkg-telat', TahapChecklist.akhir, _greg),
      _pesan(ChecklistException.dendaDulu),
    );
    await _sewa().catatDenda('bkg-telat', diterima: true);
    await _repo().approve('bkg-telat', TahapChecklist.akhir, _greg);

    expect((await _dok('bookings/bkg-telat'))['status'], 'selesai');
    final item = await _dok('items/itm-013');
    expect(item['sedangDipinjam'], isNull);
    expect(item['jumlahDisewa'], jumlahAwal + 1);

    // Orang di luar sewa tidak bisa membaca checklistnya.
    await _masuk('aulia');
    await expectLater(
      _repo().get('bkg-telat', TahapChecklist.akhir),
      throwsA(isA<ChecklistException>()),
    );
    await fb.FirebaseAuth.instance.signOut();
  });
}
