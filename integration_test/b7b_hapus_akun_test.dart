// Alur B7b terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b7b_hapus_akun_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
//
// Seed: dimas masih punya sewa berlangsung (bkg-telat); thread Gregorian ⇄
// Rizky untuk itm-001.
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/core/storage/session_storage.dart';
import 'package:hobby_swab/features/auth/data/firebase_auth_repository.dart';
import 'package:hobby_swab/features/auth/domain/auth_repository.dart';
import 'package:hobby_swab/features/chat/data/firebase_chat_mapper.dart';
import 'package:hobby_swab/features/chat/data/firebase_chat_repository.dart';
import 'package:hobby_swab/features/chat/domain/chat_repository.dart';
import 'package:hobby_swab/features/item/data/firebase_item_repository.dart';
import 'package:hobby_swab/features/item/domain/item.dart';
import 'package:hobby_swab/features/item/domain/kategori.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _proyek = 'demo-hobbyswap';
const _password = 'hobbyswap2026';
final _db = FirebaseFirestore.instance;

/// Admin mengubah status lewat REST emulator (token `owner`, melewati rules).
Future<void> _setujuiKtm(String uid) async {
  final client = HttpClient();
  try {
    final req = await client.openUrl(
      'PATCH',
      Uri.parse(
        'http://$hostEmulator:$portFirestoreEmulator/v1/projects/$_proyek/'
        'databases/(default)/documents/users/$uid'
        '?updateMask.fieldPaths=statusVerifikasi',
      ),
    );
    req.headers
      ..set('Authorization', 'Bearer owner')
      ..contentType = ContentType.json;
    req.write(
      jsonEncode({
        'fields': {
          'statusVerifikasi': {'stringValue': 'terverifikasi'},
        },
      }),
    );
    await (await req.close()).drain<void>();
  } finally {
    client.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseAuthRepository auth;
  final unik = DateTime.now().millisecondsSinceEpoch % 1000000;
  final email = 'hapus$unik@students.usu.ac.id';
  final nim = '8${unik.toString().padLeft(8, '0')}';

  setUpAll(() async {
    await siapkanFirebase();
    SharedPreferences.setMockInitialValues({});
    auth = FirebaseAuthRepository(
      auth: fb.FirebaseAuth.instance,
      db: _db,
      storage: await SessionStorage.create(),
    );
    await auth.logout();
  });

  testWidgets('masih ada sewa berjalan → hapus akun ditolak', (_) async {
    await auth.login('dimas@students.usu.ac.id', _password);
    await expectLater(
      auth.hapusAkun(),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'pesan',
          FirebaseAuthRepository.masihAdaSewaMessage,
        ),
      ),
    );
    final profil = (await _db.doc('users/usr-005').get()).data()!;
    expect(profil['dihapusPada'], isNull);
    await auth.logout();
  });

  testWidgets('hapus akun: profil & barang dihapus lunak, akun Auth hilang', (
    _,
  ) async {
    final user = await auth.register(
      nama: 'Akun Dihapus',
      nim: nim,
      email: email,
      password: _password,
    );
    await _setujuiKtm(user.id);
    final barang = await FirebaseItemRepository(
      auth: fb.FirebaseAuth.instance,
      db: _db,
      users: PublicUserCache(_db),
    ).create(
      const ItemInput(
        judul: 'Tikar Piknik Lipat',
        deskripsi: 'Tikar lipat anti air untuk piknik di taman kampus.',
        kategori: Kategori.camping,
        hargaPerHari: 5000,
        lokasiKampus: 'FMIPA',
      ),
    );

    await auth.hapusAkun();
    expect(fb.FirebaseAuth.instance.currentUser, isNull);
    expect(auth.currentUser, isNull);

    await auth.login('gregorian@students.usu.ac.id', _password);
    final profil = (await _db.doc('users/${user.id}').get()).data()!;
    expect(profil['dihapusPada'], isA<Timestamp>());
    final item = (await _db.doc('items/${barang.id}').get()).data()!;
    expect(item['dihapusPada'], isA<Timestamp>());
    expect(item['aktif'], isFalse);
    await auth.logout();

    await expectLater(
      auth.login(email, _password),
      throwsA(isA<AuthException>()),
    );
  });

  testWidgets('keluar mengosongkan cache: akun berikutnya tidak melihat '
      'pesan akun sebelumnya', (_) async {
    final threadId = idThread('itm-001', 'usr-001', 'usr-003');
    FirebaseChatRepository chat() => FirebaseChatRepository(
      auth: fb.FirebaseAuth.instance,
      db: _db,
      users: PublicUserCache(_db),
    );

    await auth.login('gregorian@students.usu.ac.id', _password);
    expect((await chat().messages(threadId).first).items, isNotEmpty);
    await auth.logout();

    await auth.login('dimas@students.usu.ac.id', _password);
    // Kejadian pertama langsung error dari server, bukan halaman dari cache.
    await expectLater(
      chat().messages(threadId).first,
      throwsA(isA<ChatException>()),
    );
    // Firestore tetap bisa dipakai setelah cache dikosongkan.
    expect((await _db.doc('items/itm-001').get()).exists, isTrue);
    await auth.logout();
  });
}
