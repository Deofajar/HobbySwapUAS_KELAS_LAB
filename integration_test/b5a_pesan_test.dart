// Alur B5a terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b5a_pesan_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/features/chat/data/firebase_chat_mapper.dart';
import 'package:hobby_swab/features/chat/data/firebase_chat_repository.dart';
import 'package:hobby_swab/features/chat/domain/chat_message.dart';
import 'package:hobby_swab/features/chat/domain/chat_repository.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';
const _rizky = 'usr-003';
const _waktu = Duration(seconds: 15);

final _db = FirebaseFirestore.instance;

FirebaseChatRepository _repo() => FirebaseChatRepository(
  auth: fb.FirebaseAuth.instance,
  db: _db,
  users: PublicUserCache(_db),
);

Future<void> _masuk(String nama) async {
  await fb.FirebaseAuth.instance.signOut();
  await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
    email: '$nama@students.usu.ac.id',
    password: 'hobbyswap2026',
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final threadId = idThread('itm-001', _greg, _rizky);
  final isi = 'Halo, masih tersedia? ${DateTime.now().millisecondsSinceEpoch}';

  setUpAll(siapkanFirebase);

  testWidgets('kotak masuk realtime, terbaru dulu', (_) async {
    await _masuk('gregorian');
    final p = await _repo().threadsFor(_greg, limit: 50).first;
    expect(p.items, isNotEmpty);
    final waktu = [for (final v in p.items) v.thread.lastMessageAt];
    expect(waktu, [...waktu]..sort((a, b) => b.compareTo(a)));
    for (final v in p.items) {
      expect(v.thread.participantIds, contains(_greg));
      expect(v.lawan.id, isNot(_greg));
    }
  });

  testWidgets('buka thread tidak ganda, kirim pesan muncul realtime', (
    _,
  ) async {
    final repo = _repo();
    final a = await repo.openOrCreate(otherUserId: _rizky, itemId: 'itm-001');
    final b = await repo.openOrCreate(otherUserId: _rizky, itemId: 'itm-001');
    expect(a.id, threadId);
    expect(b.id, threadId);
    await expectLater(
      repo.openOrCreate(otherUserId: _greg, itemId: 'itm-001'),
      throwsA(isA<ChatException>()),
    );

    final muncul = repo
        .messages(threadId)
        .firstWhere((p) => p.items.any((m) => m.isi == isi))
        .timeout(_waktu);
    await repo.send(threadId, TipePesan.teks, isi);
    final halaman = await muncul;
    expect(halaman.items.last.isi, isi);
    expect(halaman.items.last.senderId, _greg);
    expect(halaman.items.last.readAt, isNull);
    await expectLater(
      repo.send(threadId, TipePesan.teks, '   '),
      throwsA(isA<ChatException>()),
    );

    await repo.send(
      threadId,
      TipePesan.lokasiCod,
      '',
      payload: UsulanCod(
        lokasi: 'Depan FMIPA',
        waktu: DateTime(2026, 12, 1, 16),
      ).toPayload(),
    );
  });

  testWidgets('lawan membaca: unread nol, centang baca, COD dijawab', (
    _,
  ) async {
    await _masuk('rizky');
    final repo = _repo();
    expect(await repo.totalUnread(_rizky).first, greaterThan(0));
    final view = await repo.thread(threadId, _rizky).first;
    expect(view!.unread, greaterThanOrEqualTo(2));
    expect(view.lawan.id, _greg);

    final pesan = (await repo.messages(threadId).first).items;
    final codMsg = pesan.lastWhere((m) => m.tipe == TipePesan.lokasiCod);
    await repo.markRead(threadId, _rizky);
    expect((await repo.thread(threadId, _rizky).first)!.unread, 0);

    await repo.respondCod(codMsg.id, setuju: true);
    final dijawab = await repo
        .messages(threadId)
        .map((p) => p.items.firstWhere((m) => m.id == codMsg.id))
        .firstWhere((m) => m.cod!.status == StatusCod.disetujui)
        .timeout(_waktu);
    expect(dijawab.cod!.lokasi, 'Depan FMIPA');
    await expectLater(
      repo.respondCod(codMsg.id, setuju: false),
      throwsA(isA<ChatException>()),
    );

    await repo.setMuted(threadId, _rizky, muted: true);
    await repo.send(threadId, TipePesan.teks, 'Oke, sampai ketemu.');
    await repo.setMuted(threadId, _rizky, muted: false);
  });

  testWidgets('pengirim melihat pesannya sudah dibaca', (_) async {
    await _masuk('gregorian');
    final pesan = (await _repo().messages(threadId).first).items;
    final milikSaya = pesan.lastWhere((m) => m.isi == isi);
    expect(milikSaya.readAt, isNotNull);
    expect(await _repo().totalUnread(_greg).first, greaterThan(0));
  });

  testWidgets('bukan peserta tidak bisa membaca percakapan', (_) async {
    await _masuk('dimas');
    // Cache lokal perangkat (akun sebelumnya) bisa terkirim dulu; server
    // tetap menolak dan stream berakhir dengan error.
    await expectLater(
      _repo().messages(threadId).timeout(_waktu),
      emitsThrough(emitsError(isA<ChatException>())),
    );
    await fb.FirebaseAuth.instance.signOut();
  });
}
