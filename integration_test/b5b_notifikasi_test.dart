// Alur B5b terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b5b_notifikasi_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/features/activity/data/firebase_notification_repository.dart';
import 'package:hobby_swab/features/activity/domain/notification_item.dart';
import 'package:hobby_swab/features/activity/domain/notification_repository.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';
const _rizky = 'usr-003';
const _waktu = Duration(seconds: 20);

final _db = FirebaseFirestore.instance;

FirebaseNotificationRepository _repo() =>
    FirebaseNotificationRepository(auth: fb.FirebaseAuth.instance, db: _db);

Future<void> _masuk(String nama) async {
  await fb.FirebaseAuth.instance.signOut();
  await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
    email: '$nama@students.usu.ac.id',
    password: 'hobbyswap2026',
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final penanda = 'Uji B5b ${DateTime.now().millisecondsSinceEpoch}';

  setUpAll(siapkanFirebase);

  testWidgets('pengingat H-1 dibuat untuk sewa besok dan muncul realtime', (
    _,
  ) async {
    await _masuk('gregorian');
    final repo = _repo();
    final muncul = repo
        .list(_greg, limit: 50)
        .firstWhere(
          (p) => p.items.any((n) => n.tipe == TipeNotifikasi.pengingatAmbil),
        )
        .timeout(_waktu);
    final pantau = repo.pantauPengingat(_greg).listen(null);
    final halaman = await muncul;
    final n = halaman.items.firstWhere(
      (n) => n.tipe == TipeNotifikasi.pengingatAmbil,
    );
    expect(n.id, startsWith('ntf-pengingatAmbil-'));
    expect(n.judul, startsWith('Besok ambil '));
    expect(n.sudahDibaca, isFalse);

    // Membuka ulang tidak membuat pengingat ganda.
    await pantau.cancel();
    final lagi = _repo().pantauPengingat(_greg).listen(null);
    await Future<void>.delayed(const Duration(seconds: 3));
    await lagi.cancel();
    final semua = await _db
        .collection('users/$_greg/notifikasi')
        .where('tipe', isEqualTo: 'pengingatAmbil')
        .get();
    expect(semua.docs.map((d) => d.id).toSet().length, semua.docs.length);
    expect(semua.docs.where((d) => d.id == n.id), hasLength(1));
  });

  testWidgets('tandai dibaca, hapus, urungkan', (_) async {
    final repo = _repo();
    final awal = (await repo.list(_greg, limit: 50).first).items;
    final n = awal.firstWhere((n) => !n.sudahDibaca);
    final unreadAwal = await repo.unreadCount(_greg).first;

    final turun = repo
        .unreadCount(_greg)
        .firstWhere((c) => c == unreadAwal - 1)
        .timeout(_waktu);
    await repo.markRead(n.id);
    await turun;

    final hilang = repo
        .list(_greg, limit: 50)
        .firstWhere((p) => p.items.every((x) => x.id != n.id))
        .timeout(_waktu);
    await repo.delete(n.id);
    await hilang;
    final dok = await _db.doc('users/$_greg/notifikasi/${n.id}').get();
    expect(dok.data()!['dihapusPada'], isA<Timestamp>());

    final kembali = repo
        .list(_greg, limit: 50)
        .firstWhere((p) => p.items.any((x) => x.id == n.id))
        .timeout(_waktu);
    await repo.restore(n);
    final p = await kembali;
    expect(p.items.firstWhere((x) => x.id == n.id).sudahDibaca, isTrue);
  });

  testWidgets('kejadian sewa membuat notifikasi untuk lawan', (_) async {
    final sewa = await _db
        .collection('bookings')
        .where('penyewaId', isEqualTo: _greg)
        .where('pemilikId', isEqualTo: _rizky)
        .limit(1)
        .get();
    final b = sewa.docs.single;
    await KejadianWriter(_db).catat(
      pemicuId: _greg,
      lawanId: _rizky,
      itemId: b.data()['itemId'] as String,
      bookingId: b.id,
      tipe: TipeNotifikasi.giliranChecklist,
      judul: 'Giliranmu mengisi checklist',
      isi: penanda,
      tautan: '/sewa/${b.id}/checklist',
    );
    // Gregorian tidak bisa membaca notifikasi Rizky. Tulisan lokal barusan
    // bisa terkirim dulu dari cache; server tetap menolak.
    await expectLater(
      _repo().list(_rizky).timeout(_waktu),
      emitsThrough(emitsError(isA<NotificationException>())),
    );

    await _masuk('rizky');
    final repo = _repo();
    final p = await repo
        .list(_rizky, limit: 50)
        .firstWhere((p) => p.items.any((n) => n.isi == penanda))
        .timeout(_waktu);
    expect(
      p.items.firstWhere((n) => n.isi == penanda).tipe,
      TipeNotifikasi.giliranChecklist,
    );
    expect(await repo.unreadCount(_rizky).first, greaterThan(0));
    await repo.markAllRead(_rizky);
    expect(
      await repo.unreadCount(_rizky).firstWhere((c) => c == 0).timeout(_waktu),
      0,
    );
    await fb.FirebaseAuth.instance.signOut();
  });
}
