import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/foto/penyimpan_foto.dart';
import '../../ai/domain/ai_repository.dart';
import '../../auth/domain/user.dart';
import '../domain/verification_repository.dart';

/// Pengajuan KTM: `verifikasi/{uid}` + `users/{uid}.statusVerifikasi`.
/// Foto KTM & selfie lewat [PenyimpanFoto] (privat).
///
/// Bila AI aktif (GROQ_API_KEY), KTM langsung diperiksa AI setelah dikirim
/// dan statusnya ditulis oleh aplikasi pengguna sendiri (SIMULASI UAS: lihat
/// `keputusanAiKtm` di firestore.rules). Bila AI mati atau gagal, status tetap
/// `menunggu` dan admin meninjau lewat Tinjau KTM / Console
/// (docs/firebase/admin.md).
class FirebaseVerificationRepository implements VerificationRepository {
  FirebaseVerificationRepository({
    required this._auth,
    required this._db,
    PenyimpanFoto? foto,
    this._ai,
  }) : _foto = foto ?? PenyimpanFotoSimulasi();

  static const emailBelumMessage = 'Verifikasi email kampusmu dulu, ya.';
  static const lewatConsoleMessage = 'Disetujui admin lewat Firebase Console';

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final PenyimpanFoto _foto;

  /// `null` = tanpa AI (pengajuan menunggu admin).
  final AiRepository? _ai;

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
    return await _putuskanDenganAi(uid, ktmPhoto, selfiePhoto) ??
        StatusVerifikasi.menunggu;
  }, VerificationException.new);

  /// Keputusan AI atas KTM yang baru dikirim; `null` = AI mati/gagal, jadi
  /// tetap menunggu admin. Kegagalan AI tidak menggagalkan pengiriman KTM.
  Future<StatusVerifikasi?> _putuskanDenganAi(
    String uid,
    VerificationPhoto ktm,
    VerificationPhoto selfie,
  ) async {
    final (fotoKtm, fotoSelfie) = (ktm.bytes, selfie.bytes);
    final ai = _ai;
    if (ai == null || !ai.aktif || fotoKtm == null || fotoSelfie == null) {
      return null;
    }
    try {
      final (profil, privat) = await (
        _db.doc('users/$uid').get(),
        _db.doc('users/$uid/privat/akun').get(),
      ).wait;
      final hasil = await ai.periksaKtm(
        ktm: fotoKtm,
        selfie: fotoSelfie,
        nama: profil.data()?['nama'] as String? ?? '',
        nim: privat.data()?['nim'] as String? ?? '',
      );
      if (hasil == null) return null;
      final status = hasil.setuju
          ? StatusVerifikasi.terverifikasi
          : StatusVerifikasi.ditolak;
      final alasan = hasil.alasan.length > 300
          ? hasil.alasan.substring(0, 300)
          : hasil.alasan;
      await _db.doc('users/$uid').update({
        'statusVerifikasi': status.name,
        'alasanTolakKtm': hasil.setuju ? null : alasan,
      });
      return status;
    } on AiException catch (e) {
      debugPrint('KTM tidak diperiksa AI: ${e.message}');
    } on FirebaseException catch (e) {
      debugPrint('Keputusan AI tidak tersimpan: ${e.code}');
    }
    return null;
  }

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
