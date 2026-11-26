// Alur B7d (KTM diputuskan AI, simulasi UAS) terhadap Firebase Emulator Suite
// + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b7d_ktm_ai_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
//
// AI diganti tiruan (tanpa memanggil Groq): yang diuji adalah alur dan rules.
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/foto/penyimpan_foto_firestore.dart';
import 'package:hobby_swab/features/ai/domain/ai_repository.dart';
import 'package:hobby_swab/features/auth/domain/user.dart';
import 'package:hobby_swab/features/item/domain/item.dart';
import 'package:hobby_swab/features/review/domain/review.dart';
import 'package:hobby_swab/features/verification/data/firebase_verification_repository.dart';
import 'package:hobby_swab/features/verification/domain/verification_repository.dart';
import 'package:integration_test/integration_test.dart';

const _aulia = 'usr-002';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
);

final _db = FirebaseFirestore.instance;

/// AI tiruan: memberi keputusan berurutan dan mencatat data akun yang dikirim.
class _AiTiruan implements AiRepository {
  _AiTiruan(this._keputusan);

  final List<HasilCekKtm?> _keputusan;
  final diperiksa = <({String nama, String nim})>[];

  @override
  bool get aktif => true;

  @override
  Future<HasilCekKtm?> periksaKtm({
    required Uint8List ktm,
    required Uint8List selfie,
    required String nama,
    required String nim,
  }) async {
    diperiksa.add((nama: nama, nim: nim));
    return _keputusan.removeAt(0);
  }

  @override
  Future<String?> periksaPenipuan(String teks) async => null;

  @override
  Future<String?> ringkasUlasan(List<Review> ulasan) async => null;

  @override
  Future<SaranBarter?> saranBarter(Item target, List<Item> milikku) async =>
      null;
}

FirebaseVerificationRepository _repo(AiRepository ai) =>
    FirebaseVerificationRepository(
      auth: fb.FirebaseAuth.instance,
      db: _db,
      foto: PenyimpanFotoFirestore(auth: fb.FirebaseAuth.instance, db: _db),
      ai: ai,
    );

final _foto = VerificationPhoto(source: PhotoSource.camera, bytes: _png);

Future<Map<String, dynamic>> _profil() async =>
    (await _db.doc('users/$_aulia').get()).data()!;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await siapkanFirebase();
    await fb.FirebaseAuth.instance.signOut();
    await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
      email: 'aulia@students.usu.ac.id',
      password: 'hobbyswap2026',
    );
  });

  testWidgets('AI menolak → alasan tersimpan; kirim ulang → AI menyetujui', (
    _,
  ) async {
    final ai = _AiTiruan([
      (setuju: false, alasan: 'NIM di KTM tidak sesuai dengan akun.'),
      (setuju: true, alasan: 'Nama dan NIM cocok.'),
    ]);

    expect(await _repo(ai).submit(_foto, _foto), StatusVerifikasi.ditolak);
    expect(ai.diperiksa.single, (nama: 'Aulia Putri', nim: '220402011'));
    var p = await _profil();
    expect(p['statusVerifikasi'], 'ditolak');
    expect(p['alasanTolakKtm'], 'NIM di KTM tidak sesuai dengan akun.');

    expect(
      await _repo(ai).submit(_foto, _foto),
      StatusVerifikasi.terverifikasi,
    );
    p = await _profil();
    expect(p['statusVerifikasi'], 'terverifikasi');
    expect(p['alasanTolakKtm'], isNull);
  });

  testWidgets('AI tidak bisa memutuskan → tetap menunggu admin', (_) async {
    // Kembalikan Aulia ke "belum" lewat data seed baru untuk uji ini.
    await fb.FirebaseAuth.instance.signOut();
    await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
      email: 'gregorian@students.usu.ac.id',
      password: 'hobbyswap2026',
    );
    // Gregorian admin di seed: menolak Aulia supaya bisa kirim ulang.
    await _db.doc('users/$_aulia').update({
      'statusVerifikasi': 'ditolak',
      'alasanTolakKtm': 'Kirim ulang untuk uji.',
    });
    await fb.FirebaseAuth.instance.signOut();
    await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
      email: 'aulia@students.usu.ac.id',
      password: 'hobbyswap2026',
    );

    final ai = _AiTiruan([null]);
    expect(await _repo(ai).submit(_foto, _foto), StatusVerifikasi.menunggu);
    expect((await _profil())['statusVerifikasi'], 'menunggu');
    await fb.FirebaseAuth.instance.signOut();
  });
}
