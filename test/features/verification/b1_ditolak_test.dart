import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/router/app_redirect.dart';
import 'package:hobby_swab/core/router/app_router.dart';
import 'package:hobby_swab/data/fake/fake_account_store.dart';
import 'package:hobby_swab/features/auth/data/firebase_user_mapper.dart';
import 'package:hobby_swab/features/auth/domain/user.dart';
import 'package:hobby_swab/features/auth/presentation/auth_controller.dart';

import '../../helpers/pump_app.dart';

const aulia = 'usr-002';
const ditolak = StatusVerifikasi.ditolak;

void main() {
  group('pemetaan dokumen Firestore → User', () {
    final publik = {
      'nama': 'Aulia Putri',
      'prodi': 'Ilmu Komunikasi',
      'fakultas': 'FISIP',
      'bio': null,
      'warnaAvatar': 'ungu',
      'statusVerifikasi': 'ditolak',
      'alasanTolakKtm': 'Foto KTM buram.',
      'totalBintang': 14,
      'jumlahUlasan': 3,
      'jumlahBatalMendadak': 1,
    };

    test('User lengkap: privat + rating dihitung dari total/jumlah', () {
      final u = userDariFirestore(aulia, publik, {
        'nim': '220402011',
        'email': 'aulia@students.usu.ac.id',
      });
      expect(u.id, aulia);
      expect(u.nim, '220402011');
      expect(u.email, 'aulia@students.usu.ac.id');
      expect(u.warnaAvatar, WarnaAvatar.ungu);
      expect(u.statusVerifikasi, ditolak);
      expect(u.alasanTolakKtm, 'Foto KTM buram.');
      expect(u.rating, 4.67);
      expect(u.jumlahUlasan, 3);
      expect(u.jumlahBatalMendadak, 1);
    });

    test('tanpa privat memakai email Auth; nilai kosong aman', () {
      final u = userDariFirestore(
        aulia,
        {'nama': 'Aulia'},
        null,
        emailAuth: 'Aulia@Students.usu.ac.id',
      );
      expect(u.email, 'aulia@students.usu.ac.id');
      expect(u.nim, '');
      expect(u.rating, 0);
      expect(u.statusVerifikasi, StatusVerifikasi.belum);
      expect(u.warnaAvatar, WarnaAvatar.hijau);
    });

    test('PublicUser tidak membawa email dan NIM', () {
      final p = publicUserDariFirestore(aulia, publik);
      expect(p.toJson().keys, isNot(contains('email')));
      expect(p.toJson().keys, isNot(contains('nim')));
      expect(p.rating, 4.67);
    });

    test('profilBaru sesuai syarat rules daftar', () {
      final d = profilBaru('  Gregorian  ');
      expect(d['nama'], 'Gregorian');
      expect(d['statusVerifikasi'], 'belum');
      expect(d['totalBintang'], 0);
      expect(d['jumlahUlasan'], 0);
      expect(d.containsKey('dibuatPada'), isFalse);
    });
  });

  group('redirect status ditolak', () {
    test('boleh membuka form KTM dan layar status', () {
      expect(
        authRedirect(location: AppRoutes.verifikasi, status: ditolak),
        isNull,
      );
      expect(
        authRedirect(location: AppRoutes.verifikasiStatus, status: ditolak),
        isNull,
      );
    });

    test('belum tetap diarahkan dari status ke form', () {
      expect(
        authRedirect(
          location: AppRoutes.verifikasiStatus,
          status: StatusVerifikasi.belum,
        ),
        AppRoutes.verifikasi,
      );
    });
  });

  testWidgets('layar status menampilkan alasan dan tombol kirim ulang', (
    tester,
  ) async {
    await pumpApp(tester, sessionUserId: aulia);
    final c = appContainer(tester);
    final akun = c.read(fakeAccountStoreProvider);
    akun.updateUser(
      akun
          .byId(aulia)!
          .user
          .copyWith(
            statusVerifikasi: ditolak,
            alasanTolakKtm: 'Foto KTM buram.',
          ),
    );
    c.read(authControllerProvider.notifier).refresh();
    await pushRoute(tester, AppRoutes.verifikasiStatus);

    expect(find.text('KTM-mu belum bisa disetujui'), findsOneWidget);
    expect(find.text('Alasan: Foto KTM buram.'), findsOneWidget);
    // Data contoh: email dianggap sudah diverifikasi, jadi tanpa syarat email.
    await tester.tap(find.byKey(const Key('kirim-ulang-ktm')));
    await tester.pumpAndSettle();
    expect(find.text('Verifikasi KTM kamu'), findsOneWidget);
    expect(find.byKey(const Key('email-belum')), findsNothing);
  });
}
