import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../activity/data/firebase_notification_repository.dart';
import '../../../core/storage/session_storage.dart';
import '../../../core/utils/validators.dart';
import '../../activity/domain/notification_item.dart';
import '../domain/auth_repository.dart';
import '../domain/user.dart';
import 'firebase_user_mapper.dart';

/// Akun lewat Firebase Auth + `users/{uid}`, `users/{uid}/privat/akun`, dan
/// `nim/{nim}` (docs/firebase/model-firestore.md).
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    required this._auth,
    required this._db,
    required this._storage,
  });

  static const pakaiEmailMessage = 'Masuk pakai email kampus ya.';
  static const tautanTidakBerlakuMessage =
      'Tautan reset ini tidak berlaku. Minta tautan baru, ya.';
  static const _nim = r'^\d{9}$';

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// Id user ikut disimpan di sesi supaya fitur yang masih memakai data
  /// contoh (belum ada di fiturSiapFirebase) tetap mengenali akun seed.
  final SessionStorage _storage;

  User? _terakhir;

  /// Status terakhir yang sudah dibuatkan notifikasinya (per sesi).
  final _sudahDiberitahu = <String>{};

  DocumentReference<Map<String, dynamic>> _profil(String uid) =>
      _db.doc('users/$uid');
  DocumentReference<Map<String, dynamic>> _privat(String uid) =>
      _db.doc('users/$uid/privat/akun');

  @override
  User? get currentUser => _terakhir;

  @override
  bool get emailTerverifikasi => _auth.currentUser?.emailVerified ?? false;

  Future<T> _jaga<T>(Future<T> Function() aksi) =>
      lewatFirebase(aksi, AuthException.new);

  /// Membaca dua dokumen akun lalu menyimpan hasilnya di [_terakhir].
  Future<User?> _muat(fb.User fbUser) async {
    final profil = await _profil(fbUser.uid).get();
    if (!profil.exists) return null;
    final privat = await _privat(fbUser.uid).get();
    return _simpan(fbUser, profil.data()!, privat.data());
  }

  User _simpan(
    fb.User fbUser,
    Map<String, dynamic> profil,
    Map<String, dynamic>? privat,
  ) {
    final user = userDariFirestore(
      fbUser.uid,
      profil,
      privat,
      emailAuth: fbUser.email,
    );
    _terakhir = user;
    return user;
  }

  Future<User> _mulaiSesi(fb.User fbUser) async {
    final user = await _muat(fbUser);
    if (user == null) {
      // Daftar sebelumnya gagal di tengah jalan: akun Auth tanpa profil.
      await _auth.signOut();
      throw const AuthException(AppTeks.kredensialSalah);
    }
    await _storage.saveSession(user.id);
    return user;
  }

  @override
  Future<User> login(String identifier, String password) => _jaga(() async {
    final id = identifier.trim();
    if (RegExp(_nim).hasMatch(id)) {
      throw const AuthException(pakaiEmailMessage, field: AuthField.email);
    }
    final cred = await _auth.signInWithEmailAndPassword(
      email: id.toLowerCase(),
      password: password,
    );
    return _mulaiSesi(cred.user!);
  });

  @override
  Future<User> register({
    required String nama,
    required String nim,
    required String email,
    required String password,
  }) => _jaga(() async {
    final nimBersih = nim.trim();
    final emailBersih = email.trim().toLowerCase();
    final cred = await _auth.createUserWithEmailAndPassword(
      email: emailBersih,
      password: password,
    );
    final fbUser = cred.user!;
    final uid = fbUser.uid;
    try {
      final batch = _db.batch()
        ..set(_profil(uid), {
          ...profilBaru(nama),
          'dibuatPada': FieldValue.serverTimestamp(),
        })
        ..set(_privat(uid), {'nim': nimBersih, 'email': emailBersih})
        ..set(_db.doc('nim/$nimBersih'), {'uid': uid});
      await batch.commit();
    } on FirebaseException catch (e) {
      // NIM sudah dipakai: dokumen nim/{nim} ada, batch ditolak rules.
      final nimTerpakai =
          e.code == 'permission-denied' &&
          await _db
              .doc('nim/$nimBersih')
              .get()
              .then((d) => d.exists, onError: (_) => false);
      await fbUser.delete();
      if (nimTerpakai) {
        throw const AuthException(AppTeks.akunSudahAda, field: AuthField.nim);
      }
      rethrow;
    }
    await fbUser.sendEmailVerification();
    return _mulaiSesi(fbUser);
  });

  @override
  Future<User?> restoreSession() async {
    final fbUser = await _auth.authStateChanges().first;
    if (fbUser == null) {
      _terakhir = null;
      return null;
    }
    try {
      final user = await _muat(fbUser);
      if (user == null) {
        await _auth.signOut();
        return null;
      }
      await _storage.saveSession(user.id);
      return user;
    } on FirebaseException {
      return null;
    }
  }

  @override
  Stream<User?> pantauUser() => _auth.authStateChanges().asyncExpand((fbUser) {
    if (fbUser == null) {
      _terakhir = null;
      return Stream<User?>.value(null);
    }
    return _profil(fbUser.uid).snapshots().asyncMap((snap) async {
      final data = snap.data();
      if (data == null) return null;
      // Dokumen privat tidak pernah berubah setelah daftar.
      final privat = _terakhir?.id == fbUser.uid && _terakhir!.nim.isNotEmpty
          ? {'nim': _terakhir!.nim, 'email': _terakhir!.email}
          : (await _privat(fbUser.uid).get()).data();
      final user = _simpan(fbUser, data, privat);
      await _beriTahuHasilVerifikasi(user);
      return user;
    });
  });

  /// Admin mengubah status di Console; notifikasi dibuat sendiri oleh klien.
  /// Hanya untuk akun yang memang pernah mengirim KTM lewat aplikasi.
  Future<void> _beriTahuHasilVerifikasi(User user) async {
    final status = user.statusVerifikasi;
    if (status != StatusVerifikasi.terverifikasi &&
        status != StatusVerifikasi.ditolak) {
      return;
    }
    final id = 'ntf-verifikasi-${user.id}-${status.name}';
    if (!_sudahDiberitahu.add(id)) return;
    try {
      if (!(await _db.doc('verifikasi/${user.id}').get()).exists) return;
    } on FirebaseException {
      return;
    }
    final diterima = status == StatusVerifikasi.terverifikasi;
    await FirebaseNotificationRepository.buatPribadi(
      _db,
      uid: user.id,
      id: id,
      tipe: diterima
          ? TipeNotifikasi.verifikasiDisetujui
          : TipeNotifikasi.verifikasiDitolak,
      judul: diterima
          ? 'Akunmu sudah terverifikasi'
          : 'KTM-mu belum bisa disetujui',
      isi: diterima
          ? 'Sekarang kamu bisa sewa dan menyewakan barang di HobbySwap.'
          : '${user.alasanTolakKtm ?? 'Foto KTM kurang jelas.'} '
                'Kirim ulang KTM-mu, ya.',
      tautan: diterima ? '/beranda' : '/verifikasi/status',
    );
  }

  @override
  Future<void> logout() async {
    await _auth.signOut();
    await _storage.clearSession();
    _terakhir = null;
  }

  @override
  Future<User> updateProfile({
    required String nama,
    String? bio,
    required WarnaAvatar warnaAvatar,
  }) => _jaga(() async {
    final user = _terakhir;
    if (user == null) throw const AuthException(AppTeks.sesiHabis);
    final namaBersih = nama.trim();
    if (namaBersih.length < 3 || namaBersih.length > 40) {
      throw const AuthException('Nama 3–40 karakter, ya.');
    }
    final bioBersih = bio?.trim() ?? '';
    if (bioBersih.length > maksBio) {
      throw const AuthException('Bio maksimal $maksBio karakter.');
    }
    final baru = user.copyWith(
      nama: namaBersih,
      bio: bioBersih.isEmpty ? null : bioBersih,
      warnaAvatar: warnaAvatar,
    );
    await _profil(user.id).update({
      'nama': baru.nama,
      'bio': baru.bio,
      'warnaAvatar': baru.warnaAvatar.name,
    });
    return _terakhir = baru;
  });

  @override
  Future<void> kirimUlangVerifikasiEmail() => _jaga(() async {
    final fbUser = _auth.currentUser;
    if (fbUser == null) throw const AuthException(AppTeks.sesiHabis);
    await fbUser.sendEmailVerification();
  });

  @override
  Future<bool> periksaVerifikasiEmail() => _jaga(() async {
    final fbUser = _auth.currentUser;
    if (fbUser == null) throw const AuthException(AppTeks.sesiHabis);
    await fbUser.reload();
    // Token baru membawa email_verified terbaru untuk rules.
    await _auth.currentUser?.getIdToken(true);
    return _auth.currentUser?.emailVerified ?? false;
  });

  @override
  Future<void> requestPasswordReset(String email) async {
    if (AuthValidators.campusEmail(email) != null) {
      throw const AuthException(
        'Pakai email @students.usu.ac.id',
        field: AuthField.email,
      );
    }
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on fb.FirebaseAuthException catch (e) {
      // Respons selalu sama, terdaftar atau tidak.
      if (e.code == 'user-not-found' || e.code == 'invalid-email') return;
      throw petakanErrorFirebase(e, AuthException.new);
    }
  }

  @override
  Future<void> resetPassword(String token, String passwordBaru) async {
    final masalah = AuthValidators.newPassword(passwordBaru);
    if (masalah != null) throw AuthException(masalah);
    try {
      await _auth.confirmPasswordReset(code: token, newPassword: passwordBaru);
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'expired-action-code' || e.code == 'invalid-action-code') {
        throw const AuthException(tautanTidakBerlakuMessage);
      }
      throw petakanErrorFirebase(e, AuthException.new);
    }
  }

  @override
  Future<void> hapusAkun() => throw UnimplementedError(
    'Hapus akun dengan Firebase belum tersedia (dikerjakan di B7).',
  );
}
