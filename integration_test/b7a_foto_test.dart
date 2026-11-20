// Alur B7a terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b7a_foto_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
//
// Seed: Aulia belum verifikasi; Gregorian admin (admins/usr-001).
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/foto/penyimpan_foto.dart';
import 'package:hobby_swab/core/foto/penyimpan_foto_firestore.dart';
import 'package:hobby_swab/features/admin/data/firebase_admin_repository.dart';
import 'package:hobby_swab/features/auth/domain/user.dart';
import 'package:hobby_swab/features/verification/data/firebase_verification_repository.dart';
import 'package:hobby_swab/features/verification/domain/verification_repository.dart';
import 'package:integration_test/integration_test.dart';

const _aulia = 'usr-002';
const _waktu = Duration(seconds: 20);

/// PNG 1×1 yang sah (foto asli kecil).
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
);

final _db = FirebaseFirestore.instance;

PenyimpanFotoFirestore _foto() =>
    PenyimpanFotoFirestore(auth: fb.FirebaseAuth.instance, db: _db);

Future<void> _masuk(String nama) async {
  await fb.FirebaseAuth.instance.signOut();
  await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
    email: '$nama@students.usu.ac.id',
    password: 'hobbyswap2026',
  );
}

/// Memuat [gambar] sampai terdekode (seperti saat tampil di layar).
Future<void> _muat(WidgetTester tester, ImageProvider gambar) async {
  late BuildContext ctx;
  await tester.pumpWidget(
    Builder(
      builder: (c) {
        ctx = c;
        return const SizedBox();
      },
    ),
  );
  var gagal = false;
  await tester.runAsync(
    () => precacheImage(gambar, ctx, onError: (_, _) => gagal = true),
  );
  expect(gagal, isFalse, reason: 'foto tidak bisa dimuat');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late String ktm;

  setUpAll(siapkanFirebase);

  testWidgets('foto barang: unggah, terbaca pengguna lain, terlalu besar '
      'ditolak', (tester) async {
    await _masuk('gregorian');
    final ref = await _foto().unggah(
      FotoDipilih(sumber: PhotoSource.gallery, bytes: _png),
      tujuan: TujuanFoto.barang,
    );
    expect(ref, startsWith('foto://'));
    await expectLater(
      _foto().unggah(
        FotoDipilih(
          sumber: PhotoSource.camera,
          bytes: Uint8List(PenyimpanFotoFirestore.maksBase64),
        ),
        tujuan: TujuanFoto.pesan,
      ),
      throwsA(
        isA<FotoException>().having(
          (e) => e.message,
          'pesan',
          FotoException.terlaluBesar,
        ),
      ),
    );

    await _masuk('dimas');
    await _muat(tester, _foto().gambar(ref)!);
  });

  testWidgets('KTM tersimpan privat; orang lain tidak bisa membacanya', (
    tester,
  ) async {
    await _masuk('aulia');
    final repo = FirebaseVerificationRepository(
      auth: fb.FirebaseAuth.instance,
      db: _db,
      foto: _foto(),
    );
    final status = await repo.submit(
      VerificationPhoto(source: PhotoSource.camera, bytes: _png),
      VerificationPhoto(source: PhotoSource.gallery, bytes: _png),
    );
    expect(status, StatusVerifikasi.menunggu);
    final v = (await _db.doc('verifikasi/$_aulia').get()).data()!;
    ktm = v['ktmPath'] as String;
    expect(ktm, startsWith('fotoPrivat://$_aulia/'));
    expect(v['selfiePath'], startsWith('fotoPrivat://$_aulia/'));
    await _muat(tester, _foto().gambar(ktm)!);

    await _masuk('rizky');
    await expectLater(
      _db.doc(PenyimpanFotoFirestore.pathDari(ktm)!).get(),
      throwsA(isA<FirebaseException>()),
    );
  });

  testWidgets('admin melihat foto KTM lalu menyetujui', (tester) async {
    await _masuk('gregorian');
    final admin = FirebaseAdminRepository(db: _db);
    expect(await admin.apakahAdmin('usr-001').first, isTrue);
    final daftar = await admin
        .pengajuanKtm()
        .firstWhere((d) => d.any((p) => p.user.id == _aulia))
        .timeout(_waktu);
    final p = daftar.firstWhere((p) => p.user.id == _aulia);
    expect(p.ktmFoto, ktm);
    await _muat(tester, _foto().gambar(p.ktmFoto!)!);
    await _muat(tester, _foto().gambar(p.selfieFoto!)!);

    await admin.setujuiKtm(_aulia);
    final user = (await _db.doc('users/$_aulia').get()).data()!;
    expect(user['statusVerifikasi'], 'terverifikasi');
    await admin
        .pengajuanKtm()
        .firstWhere((d) => d.every((p) => p.user.id != _aulia))
        .timeout(_waktu);

    // Bukan admin.
    await _masuk('rizky');
    expect(
      await FirebaseAdminRepository(db: _db).apakahAdmin('usr-003').first,
      isFalse,
    );
    await fb.FirebaseAuth.instance.signOut();
  });
}
