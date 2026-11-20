import 'dart:async';

import '../../../data/fake/fake_account_store.dart';
import '../../../data/fake/fake_notification_store.dart';
import '../../activity/domain/notification_item.dart';
import '../../auth/domain/user.dart';
import '../domain/admin_repository.dart';

/// Data contoh: tidak ada admin kecuali [admins] (tes); peninjauan memakai
/// alat pengembang di Profil.
class FakeAdminRepository implements AdminRepository {
  FakeAdminRepository({
    required this._accounts,
    this._notifications,
    this.admins = const {},
  });

  final FakeAccountStore _accounts;
  final FakeNotificationStore? _notifications;
  final Set<String> admins;
  final _berubah = StreamController<void>.broadcast();

  List<PengajuanKtm> _menunggu() => [
    for (final a in _accounts.all)
      if (a.user.statusVerifikasi == StatusVerifikasi.menunggu)
        PengajuanKtm(user: a.user.toPublic()),
  ];

  @override
  Stream<bool> apakahAdmin(String userId) =>
      Stream.value(admins.contains(userId));

  @override
  Stream<List<PengajuanKtm>> pengajuanKtm() async* {
    yield _menunggu();
    yield* _berubah.stream.map((_) => _menunggu());
  }

  void _ubah(String userId, StatusVerifikasi status, String? alasan) {
    final a = _accounts.byId(userId);
    if (a == null) return;
    _accounts.updateUser(
      a.user.copyWith(statusVerifikasi: status, alasanTolakKtm: alasan),
    );
    final diterima = status == StatusVerifikasi.terverifikasi;
    _notifications?.kirim(
      userId: userId,
      tipe: diterima
          ? TipeNotifikasi.verifikasiDisetujui
          : TipeNotifikasi.verifikasiDitolak,
      judul: diterima
          ? 'Akunmu sudah terverifikasi'
          : 'KTM-mu belum bisa disetujui',
      isi: diterima
          ? 'Sekarang kamu bisa sewa dan menyewakan barang di HobbySwap.'
          : '$alasan Kirim ulang KTM-mu, ya.',
      tautan: diterima ? '/beranda' : '/verifikasi/status',
    );
    _berubah.add(null);
  }

  @override
  Future<void> setujuiKtm(String userId) async =>
      _ubah(userId, StatusVerifikasi.terverifikasi, null);

  @override
  Future<void> tolakKtm(String userId, String alasan) async {
    final teks = alasan.trim();
    if (teks.length < 3 || teks.length > 300) {
      throw const AdminException(AdminException.alasanKosong);
    }
    _ubah(userId, StatusVerifikasi.ditolak, teks);
  }
}
