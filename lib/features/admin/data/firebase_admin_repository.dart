import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firebase_error_mapper.dart';
import '../../auth/data/firebase_user_mapper.dart';
import '../../auth/domain/user.dart';
import '../domain/admin_repository.dart';

/// Peninjauan KTM dari aplikasi. Rules: admin = ada dokumen `admins/{uid}`
/// (dibuat lewat Console); admin boleh membaca `verifikasi/*` dan
/// `fotoPrivat/*`, dan hanya mengubah `statusVerifikasi`/`alasanTolakKtm`.
/// Notifikasi hasilnya dibuat oleh aplikasi pengguna itu sendiri saat
/// statusnya berubah (FirebaseAuthRepository).
class FirebaseAdminRepository implements AdminRepository {
  FirebaseAdminRepository({required this._db});

  final FirebaseFirestore _db;

  @override
  Stream<bool> apakahAdmin(String userId) => _db
      .doc('admins/$userId')
      .snapshots()
      .map((s) => s.exists)
      .handleError((Object _) => false);

  @override
  Stream<List<PengajuanKtm>> pengajuanKtm() => lewatFirebaseStream(
    _db
        .collection('users')
        .where('statusVerifikasi', isEqualTo: StatusVerifikasi.menunggu.name)
        .snapshots()
        .asyncMap((s) async {
          final hasil = await Future.wait([
            for (final d in s.docs)
              _db.doc('verifikasi/${d.id}').get().then((v) {
                final f = v.data();
                return PengajuanKtm(
                  user: publicUserDariFirestore(d.id, d.data()),
                  ktmFoto: f?['ktmPath'] as String?,
                  selfieFoto: f?['selfiePath'] as String?,
                  dikirimPada: (f?['dikirimPada'] as Timestamp?)?.toDate(),
                );
              }),
          ]);
          return hasil..sort(
            (a, b) => (a.dikirimPada ?? DateTime(0)).compareTo(
              b.dikirimPada ?? DateTime(0),
            ),
          );
        }),
    AdminException.new,
  );

  Future<void> _ubah(String userId, Map<String, Object?> data) =>
      lewatFirebase(
        () => _db.doc('users/$userId').update(data),
        AdminException.new,
      );

  @override
  Future<void> setujuiKtm(String userId) => _ubah(userId, {
    'statusVerifikasi': StatusVerifikasi.terverifikasi.name,
    'alasanTolakKtm': null,
  });

  @override
  Future<void> tolakKtm(String userId, String alasan) async {
    final teks = alasan.trim();
    if (teks.length < 3 || teks.length > 300) {
      throw const AdminException(AdminException.alasanKosong);
    }
    await _ubah(userId, {
      'statusVerifikasi': StatusVerifikasi.ditolak.name,
      'alasanTolakKtm': teks,
    });
  }
}
