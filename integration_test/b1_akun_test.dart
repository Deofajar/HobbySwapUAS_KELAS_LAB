// Alur B1 terhadap Firebase Emulator Suite, dijalankan di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   flutter test integration_test/b1_akun_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
//
// Admin "menyetujui" lewat REST emulator dengan token `owner` (melewati rules),
// sama seperti mengubah status di Emulator UI / Firebase Console.
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/storage/session_storage.dart';
import 'package:hobby_swab/features/auth/data/firebase_auth_repository.dart';
import 'package:hobby_swab/features/auth/domain/auth_repository.dart';
import 'package:hobby_swab/features/auth/domain/user.dart';
import 'package:hobby_swab/features/verification/data/firebase_verification_repository.dart';
import 'package:hobby_swab/features/verification/domain/verification_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _proyek = 'demo-hobbyswap';
const _foto = VerificationPhoto(source: PhotoSource.camera);

Future<Object?> _rest(String method, String url, [Object? body]) async {
  final client = HttpClient();
  try {
    final req = await client.openUrl(method, Uri.parse(url));
    req.headers
      ..set('Authorization', 'Bearer owner')
      ..contentType = ContentType.json;
    if (body != null) req.write(jsonEncode(body));
    final res = await req.close();
    final teks = await res.transform(utf8.decoder).join();
    return teks.isEmpty ? null : jsonDecode(teks);
  } finally {
    client.close();
  }
}

/// Membuka tautan verifikasi email terakhir untuk [email] (Auth Emulator).
Future<void> _klikTautanVerifikasi(String email) async {
  final data = await _rest(
    'GET',
    'http://$hostEmulator:$portAuthEmulator/emulator/v1/projects/'
        '$_proyek/oobCodes',
  ) as Map<String, dynamic>;
  final kode = (data['oobCodes'] as List)
      .cast<Map<String, dynamic>>()
      .lastWhere(
        (c) => c['email'] == email && c['requestType'] == 'VERIFY_EMAIL',
      );
  final link = (kode['oobLink'] as String).replaceFirst(
    RegExp(r'//(127\.0\.0\.1|localhost)'),
    '//$hostEmulator',
  );
  await _rest('GET', link);
}

Future<void> _adminUbahStatus(String uid, String status, {String? alasan}) =>
    _rest(
      'PATCH',
      'http://$hostEmulator:$portFirestoreEmulator/v1/projects/$_proyek/'
          'databases/(default)/documents/users/$uid'
          '?updateMask.fieldPaths=statusVerifikasi'
          '&updateMask.fieldPaths=alasanTolakKtm',
      {
        'fields': {
          'statusVerifikasi': {'stringValue': status},
          'alasanTolakKtm': alasan == null
              ? {'nullValue': null}
              : {'stringValue': alasan},
        },
      },
    );

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseAuthRepository auth;
  late FirebaseVerificationRepository verifikasi;
  final unik = DateTime.now().millisecondsSinceEpoch % 1000000;
  final email = 'uji$unik@students.usu.ac.id';
  final nim = '9${unik.toString().padLeft(8, '0')}';

  setUpAll(() async {
    await siapkanFirebase();
    SharedPreferences.setMockInitialValues({});
    final storage = await SessionStorage.create();
    auth = FirebaseAuthRepository(
      auth: fb.FirebaseAuth.instance,
      db: FirebaseFirestore.instance,
      storage: storage,
    );
    verifikasi = FirebaseVerificationRepository(
      auth: fb.FirebaseAuth.instance,
      db: FirebaseFirestore.instance,
    );
    await auth.logout();
  });

  testWidgets('daftar → verifikasi email → KTM → admin menyetujui', (_) async {
    final user = await auth.register(
      nama: 'Uji Coba',
      nim: nim,
      email: email,
      password: 'hobbyswap2026',
    );
    expect(user.statusVerifikasi, StatusVerifikasi.belum);
    expect(user.nim, nim);
    expect(auth.emailTerverifikasi, isFalse);

    // KTM ditolak sebelum email diverifikasi.
    await expectLater(
      verifikasi.submit(_foto, _foto),
      throwsA(isA<VerificationException>()),
    );

    await _klikTautanVerifikasi(email);
    expect(await auth.periksaVerifikasiEmail(), isTrue);

    expect(await verifikasi.submit(_foto, _foto), StatusVerifikasi.menunggu);

    final berubah = auth.pantauUser().firstWhere(
      (u) => u?.statusVerifikasi == StatusVerifikasi.terverifikasi,
    );
    await _adminUbahStatus(user.id, 'terverifikasi');
    final aktif = await berubah.timeout(const Duration(seconds: 20));
    expect(aktif!.statusVerifikasi, StatusVerifikasi.terverifikasi);

    // Notifikasi dibuat sendiri oleh klien setelah status berubah.
    final ntf = FirebaseFirestore.instance.doc(
      'users/${user.id}/notifikasi/ntf-verifikasi-${user.id}-terverifikasi',
    );
    var ada = false;
    for (var i = 0; i < 20 && !ada; i++) {
      ada = (await ntf.get()).exists;
      if (!ada) await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(ada, isTrue);
  });

  testWidgets('ditolak admin lalu kirim ulang', (_) async {
    final uid = auth.currentUser!.id;
    final ditolak = auth.pantauUser().firstWhere(
      (u) => u?.statusVerifikasi == StatusVerifikasi.ditolak,
    );
    await _adminUbahStatus(uid, 'ditolak', alasan: 'Foto KTM buram.');
    final u = await ditolak.timeout(const Duration(seconds: 20));
    expect(u!.alasanTolakKtm, 'Foto KTM buram.');
    expect(await verifikasi.submit(_foto, _foto), StatusVerifikasi.menunggu);
  });

  testWidgets('NIM ganda ditolak dan akun Auth dibatalkan', (_) async {
    await auth.logout();
    final email2 = 'uji${unik}b@students.usu.ac.id';
    await expectLater(
      auth.register(
        nama: 'Uji Dua',
        nim: nim,
        email: email2,
        password: 'hobbyswap2026',
      ),
      throwsA(
        isA<AuthException>().having((e) => e.field, 'field', AuthField.nim),
      ),
    );
    await expectLater(
      auth.login(email2, 'hobbyswap2026'),
      throwsA(isA<AuthException>()),
    );
  });

  testWidgets('masuk dengan NIM dan email terpakai diberi pesan ramah', (
    _,
  ) async {
    await expectLater(
      auth.login(nim, 'hobbyswap2026'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'pesan',
          FirebaseAuthRepository.pakaiEmailMessage,
        ),
      ),
    );
    await expectLater(
      auth.register(
        nama: 'Uji Tiga',
        nim: '8${unik.toString().padLeft(8, '0')}',
        email: email,
        password: 'hobbyswap2026',
      ),
      throwsA(
        isA<AuthException>().having((e) => e.field, 'field', AuthField.email),
      ),
    );
    final masuk = await auth.login(email, 'hobbyswap2026');
    expect(masuk.email, email);
    expect(await auth.restoreSession(), isNotNull);
    await auth.logout();
  });
}
