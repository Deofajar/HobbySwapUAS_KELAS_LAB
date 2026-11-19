import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import '../../features/auth/domain/auth_repository.dart';
import '../constants/app_strings.dart';

/// Membuat exception milik fitur pemanggil, mis. `BookingException.new`.
typedef BuatException = Exception Function(String pesan);

/// Error Firebase → exception yang sudah dipakai layar, dengan pesan
/// [AppTeks]. Error Auth selalu menjadi [AuthException]; error Firestore
/// memakai [buat]. Error lain (termasuk exception fitur yang dilempar
/// repository sendiri) dikembalikan apa adanya.
Object petakanErrorFirebase(Object error, BuatException buat) =>
    switch (error) {
      FirebaseAuthException() => _errorAuth(error),
      FirebaseException(:final code) => buat(_pesanFirestore(code)),
      TimeoutException() => buat(AppTeks.koneksiPutus),
      _ => error,
    };

AuthException _errorAuth(FirebaseAuthException e) => switch (e.code) {
  'email-already-in-use' => const AuthException(
    AppTeks.akunSudahAda,
    field: AuthField.email,
  ),
  // Satu pesan untuk akun tidak ada dan password salah (tidak membocorkan
  // akun mana yang terdaftar).
  'wrong-password' ||
  'invalid-credential' ||
  'invalid-login-credentials' ||
  'user-not-found' ||
  'invalid-email' => const AuthException(AppTeks.kredensialSalah),
  'too-many-requests' => const AuthException(AppTeks.terlaluSering),
  'network-request-failed' => const AuthException(AppTeks.koneksiPutus),
  'user-token-expired' ||
  'requires-recent-login' ||
  'user-mismatch' => const AuthException(AppTeks.sesiHabis),
  _ => const AuthException(AppTeks.gagalUmum),
};

String _pesanFirestore(String code) => switch (code) {
  'permission-denied' => AppTeks.tidakDiizinkan,
  'unauthenticated' => AppTeks.sesiHabis,
  'not-found' => AppTeks.dataTidakDitemukan,
  'unavailable' || 'deadline-exceeded' => AppTeks.koneksiPutus,
  // Transaksi bentrok dengan tulisan lain dan sudah dicoba ulang oleh SDK.
  'aborted' => AppTeks.dataBerubah,
  'resource-exhausted' => AppTeks.terlaluSering,
  _ => AppTeks.gagalUmum,
};

/// Menjalankan [aksi] dan memetakan error Firebase-nya lewat
/// [petakanErrorFirebase].
Future<T> lewatFirebase<T>(
  Future<T> Function() aksi,
  BuatException buat,
) async {
  try {
    return await aksi();
  } catch (e, st) {
    final hasil = petakanErrorFirebase(e, buat);
    if (identical(hasil, e)) rethrow;
    Error.throwWithStackTrace(hasil, st);
  }
}

/// Versi stream dari [lewatFirebase].
Stream<T> lewatFirebaseStream<T>(Stream<T> sumber, BuatException buat) =>
    sumber.transform(
      StreamTransformer.fromHandlers(
        handleError: (e, st, sink) =>
            sink.addError(petakanErrorFirebase(e, buat), st),
      ),
    );
