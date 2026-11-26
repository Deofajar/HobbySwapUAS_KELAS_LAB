import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_providers.dart';
import '../domain/user.dart';

/// Sesi pengguna yang sedang masuk (`null` = belum masuk). Satu-satunya sumber
/// `currentUser` untuk UI; panggil [refresh] setelah data user berubah.
final authControllerProvider =
    NotifierProvider<AuthController, User?>(AuthController.new);

class AuthController extends Notifier<User?> {
  @override
  User? build() {
    final repo = ref.read(authRepositoryProvider);
    // Perubahan dari server (mis. admin menyetujui KTM) langsung terlihat.
    final langganan = repo.pantauUser().listen(
      (user) => state = user,
      onError: (Object _) {},
    );
    ref.onDispose(langganan.cancel);
    return repo.currentUser;
  }

  Future<User?> restoreSession() async =>
      state = await ref.read(authRepositoryProvider).restoreSession();

  Future<User> login(String identifier, String password) async {
    final user =
        await ref.read(authRepositoryProvider).login(identifier, password);
    state = user;
    return user;
  }

  Future<void> register({
    required String nama,
    required String nim,
    required String email,
    required String password,
  }) async {
    state = await ref.read(authRepositoryProvider).register(
          nama: nama,
          nim: nim,
          email: email,
          password: password,
        );
  }

  Future<void> updateProfile({
    required String nama,
    String? bio,
    required WarnaAvatar warnaAvatar,
  }) async {
    state = await ref
        .read(authRepositoryProvider)
        .updateProfile(nama: nama, bio: bio, warnaAvatar: warnaAvatar);
  }

  Future<void> hapusAkun() async {
    await ref.read(authRepositoryProvider).hapusAkun();
    state = null;
  }

  /// Menyalin ulang user terbaru dari repository (mis. setelah status berubah).
  void refresh() => state = ref.read(authRepositoryProvider).currentUser;

  /// Status verifikasi yang baru saja ditulis (mis. hasil AI). Dipasang
  /// langsung supaya redirect tidak melihat status lama sebelum listener
  /// Firestore menyusul; alasan penolakan ikut tiba lewat listener itu.
  void pasangStatusVerifikasi(StatusVerifikasi status) {
    final user = ref.read(authRepositoryProvider).currentUser ?? state;
    if (user == null) return;
    state = user.statusVerifikasi == status
        ? user
        : user.copyWith(statusVerifikasi: status);
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = null;
  }
}
