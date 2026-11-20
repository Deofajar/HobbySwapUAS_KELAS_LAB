import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/foto/penyimpan_foto.dart';
import '../../auth/domain/user.dart';
import '../domain/verification_repository.dart';

/// Pengajuan KTM: `verifikasi/{uid}` + `users/{uid}.statusVerifikasi`.
/// Foto KTM & selfie lewat [PenyimpanFoto] (privat). Admin meninjau lewat
/// halaman Admin KTM atau Firebase Console (docs/firebase/admin.md).
class FirebaseVerificationRepository implements VerificationRepository {
  FirebaseVerificationRepository({
    required this._auth,
    required this._db,
    PenyimpanFoto? foto,
  }) : _foto = foto ?? PenyimpanFotoSimulasi();

  static const emailBelumMessage = 'Verifikasi email kampusmu dulu, ya.';
  static const lewatConsoleMessage = 'Disetujui admin lewat Firebase Console';

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final PenyimpanFoto _foto;

  static StatusVerifikasi _status(Map<String, dynamic>? d) =>
      StatusVerifikasi.values
          .where((s) => s.name == d?['statusVerifikasi'])
          .firstOrNull ??
      StatusVerifikasi.belum;

  @override
  Future<StatusVerifikasi> submit(
    VerificationPhoto ktmPhoto,
    VerificationPhoto selfiePhoto,
  ) => lewatFirebase(() async {
    final fbUser = _auth.currentUser;
    if (fbUser == null) throw const VerificationException(AppTeks.sesiHabis);
    if (!fbUser.emailVerified) {
      throw const VerificationException(emailBelumMessage);
    }
    final uid = fbUser.uid;
    final profil = _db.doc('users/$uid');
    final sekarang = _status((await profil.get()).data());
    if (sekarang == StatusVerifikasi.terverifikasi ||
        sekarang == StatusVerifikasi.menunggu) {
      return sekarang;
    }
    Future<String> unggah(VerificationPhoto p, TujuanFoto tujuan) async {
      try {
        return await _foto.unggah(
          FotoDipilih(sumber: p.source, bytes: p.bytes),
          tujuan: tujuan,
        );
      } on FotoException catch (e) {
        throw VerificationException(e.message);
      }
    }

    final ktm = await unggah(ktmPhoto, TujuanFoto.ktm);
    final selfie = await unggah(selfiePhoto, TujuanFoto.selfie);
    final batch = _db.batch()
      ..set(_db.doc('verifikasi/$uid'), {
        'ktmPath': ktm,
        'selfiePath': selfie,
        'dikirimPada': FieldValue.serverTimestamp(),
      })
      ..update(profil, {
        'statusVerifikasi': StatusVerifikasi.menunggu.name,
        'alasanTolakKtm': null,
      });
    await batch.commit();
    return StatusVerifikasi.menunggu;
  }, VerificationException.new);

  @override
  Stream<StatusVerifikasi> statusFor(String userId) => lewatFirebaseStream(
    _db.doc('users/$userId').snapshots().map((s) => _status(s.data())),
    VerificationException.new,
  );

  @override
  Future<StatusVerifikasi> debugApprove() =>
      throw UnsupportedError(lewatConsoleMessage);

  @override
  Future<StatusVerifikasi> debugTolak(String alasan) =>
      throw UnsupportedError(lewatConsoleMessage);
}
