import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/data/repository_providers.dart';
import 'package:hobby_swab/core/router/app_routes.dart';
import 'package:hobby_swab/data/fake/fake_account_store.dart';
import 'package:hobby_swab/data/fake/sample_data.dart';
import 'package:hobby_swab/features/admin/data/fake_admin_repository.dart';
import 'package:hobby_swab/features/admin/domain/admin_repository.dart';
import 'package:hobby_swab/features/auth/domain/user.dart';

import '../../helpers/pump_app.dart';

const _aulia = 'usr-002';

/// Akun contoh dengan Aulia menunggu peninjauan KTM.
FakeAccountStore _akun() => FakeAccountStore([
  for (final a in sampleAccounts)
    a.user.id == _aulia
        ? SampleAccount(
            user: a.user.copyWith(statusVerifikasi: StatusVerifikasi.menunggu),
            password: a.password,
          )
        : a,
]);

void main() {
  group('FakeAdminRepository', () {
    test('setujui dan tolak mengubah status; alasan wajib', () async {
      final akun = _akun();
      final repo = FakeAdminRepository(accounts: akun, admins: {gregorian});
      expect(await repo.apakahAdmin(gregorian).first, isTrue);
      expect(await repo.apakahAdmin(_aulia).first, isFalse);
      expect((await repo.pengajuanKtm().first).map((p) => p.user.id), [_aulia]);

      await expectLater(
        repo.tolakKtm(_aulia, ' '),
        throwsA(isA<AdminException>()),
      );
      await repo.tolakKtm(_aulia, 'Foto KTM buram.');
      expect(
        akun.byId(_aulia)!.user.statusVerifikasi,
        StatusVerifikasi.ditolak,
      );
      expect(akun.byId(_aulia)!.user.alasanTolakKtm, 'Foto KTM buram.');

      await repo.setujuiKtm(_aulia);
      expect(
        akun.byId(_aulia)!.user.statusVerifikasi,
        StatusVerifikasi.terverifikasi,
      );
      expect(akun.byId(_aulia)!.user.alasanTolakKtm, isNull);
      expect(await repo.pengajuanKtm().first, isEmpty);
    });
  });

  testWidgets('admin melihat pengajuan dan menyetujuinya', (tester) async {
    final akun = _akun();
    await pumpApp(
      tester,
      sessionUserId: gregorian,
      overrides: [
        adminRepositoryProvider.overrideWithValue(
          FakeAdminRepository(accounts: akun, admins: {gregorian}),
        ),
      ],
    );
    await pushRoute(tester, AppRoutes.adminKtm);
    await tester.pumpAndSettle();

    expect(find.text('Tinjau KTM'), findsOneWidget);
    expect(find.text('Aulia Putri'), findsOneWidget);
    expect(find.text('Foto KTM'), findsOneWidget);

    await tester.tap(find.byKey(const Key('setujui-$_aulia')));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada KTM yang perlu ditinjau.'), findsOneWidget);
    expect(
      akun.byId(_aulia)!.user.statusVerifikasi,
      StatusVerifikasi.terverifikasi,
    );
  });

  testWidgets('bukan admin: halaman menolak, menu tidak tampil', (
    tester,
  ) async {
    await pumpApp(tester, sessionUserId: gregorian);
    await pushRoute(tester, AppRoutes.adminKtm);
    await tester.pumpAndSettle();
    expect(find.text(AdminException.bukanAdmin), findsOneWidget);
    expect(find.byKey(const Key('setujui-$_aulia')), findsNothing);
  });
}
