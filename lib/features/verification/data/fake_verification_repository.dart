import 'package:flutter/foundation.dart';

import '../../../core/storage/session_storage.dart';
import '../../../data/fake/fake_account_store.dart';
import '../../../data/fake/fake_notification_store.dart';
import '../../activity/domain/notification_item.dart';
import '../../auth/domain/user.dart';
import '../domain/verification_repository.dart';
import '../../../core/constants/app_strings.dart';

class FakeVerificationRepository implements VerificationRepository {
  FakeVerificationRepository({
    required this._storage,
    required this._store,
    this._notifications,
    this.delay = const Duration(milliseconds: 1200),
  });

  final SessionStorage _storage;
  final FakeAccountStore _store;
  final FakeNotificationStore? _notifications;
  final Duration delay;

  User _sessionUser() {
    final id = _storage.sessionUserId;
    final account = id == null ? null : _store.byId(id);
    if (account == null) {
      throw const VerificationException(AppTeks.sesiHabis);
    }
    return account.user;
  }

  @override
  Future<StatusVerifikasi> submit(
      VerificationPhoto ktmPhoto, VerificationPhoto selfiePhoto) async {
    await Future<void>.delayed(delay);
    final user = _sessionUser();
    if (user.statusVerifikasi == StatusVerifikasi.terverifikasi) {
      return user.statusVerifikasi;
    }
    if (user.statusVerifikasi == StatusVerifikasi.menunggu) {
      return user.statusVerifikasi;
    }
    return _store
        .updateUser(user.copyWith(
          statusVerifikasi: StatusVerifikasi.menunggu,
          alasanTolakKtm: null,
        ))
        .statusVerifikasi;
  }

  @override
  Stream<StatusVerifikasi> statusFor(String userId) => Stream.value(
      _store.byId(userId)?.user.statusVerifikasi ?? StatusVerifikasi.belum);

  @override
  Future<StatusVerifikasi> debugApprove() async {
    if (!kDebugMode) throw UnsupportedError('debugApprove hanya untuk debug');
    final user = _sessionUser();
    final status = _store
        .updateUser(
            user.copyWith(
          statusVerifikasi: StatusVerifikasi.terverifikasi,
          alasanTolakKtm: null,
        ))
        .statusVerifikasi;
    _notifications?.kirim(
      userId: user.id,
      tipe: TipeNotifikasi.verifikasiDisetujui,
      judul: 'Akunmu sudah terverifikasi',
      isi: 'Sekarang kamu bisa sewa dan menyewakan barang di HobbySwap.',
      tautan: '/beranda',
    );
    return status;
  }

  @override
  Future<StatusVerifikasi> debugTolak(String alasan) async {
    if (!kDebugMode) throw UnsupportedError('debugTolak hanya untuk debug');
    final user = _sessionUser();
    final status = _store
        .updateUser(user.copyWith(
          statusVerifikasi: StatusVerifikasi.ditolak,
          alasanTolakKtm: alasan,
        ))
        .statusVerifikasi;
    _notifications?.kirim(
      userId: user.id,
      tipe: TipeNotifikasi.verifikasiDitolak,
      judul: 'KTM-mu belum bisa disetujui',
      isi: '$alasan Kirim ulang KTM-mu, ya.',
      tautan: '/verifikasi/status',
    );
    return status;
  }
}
