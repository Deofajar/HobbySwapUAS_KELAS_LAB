import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/data/page.dart';
import 'package:hobby_swab/core/data/paged_notifier.dart';
import 'package:hobby_swab/core/data/repository_providers.dart';
import 'package:hobby_swab/core/router/app_router.dart';
import 'package:hobby_swab/core/storage/session_storage.dart';
import 'package:hobby_swab/data/fake/fake_account_store.dart';
import 'package:hobby_swab/data/fake/fake_booking_store.dart';
import 'package:hobby_swab/data/fake/fake_chat_store.dart';
import 'package:hobby_swab/data/fake/fake_item_store.dart';
import 'package:hobby_swab/data/fake/sample_data.dart';
import 'package:hobby_swab/features/ai/data/fake_ai_repository.dart';
import 'package:hobby_swab/features/auth/data/fake_auth_repository.dart';
import 'package:hobby_swab/features/auth/domain/auth_repository.dart';
import 'package:hobby_swab/features/auth/presentation/lupa_password_pages.dart';
import 'package:hobby_swab/features/booking/data/fake_booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';
import 'package:hobby_swab/features/chat/data/fake_chat_repository.dart';
import 'package:hobby_swab/features/chat/domain/chat_message.dart';
import 'package:hobby_swab/features/chat/domain/chat_repository.dart';
import 'package:hobby_swab/features/chat/domain/chat_thread.dart';
import 'package:hobby_swab/features/home/presentation/home_controller.dart';
import 'package:hobby_swab/features/item/data/fake_item_repository.dart';
import 'package:hobby_swab/features/item/domain/item.dart';
import 'package:hobby_swab/features/item/domain/kategori.dart';
import 'package:hobby_swab/features/laporan/domain/laporan.dart';
import 'package:hobby_swab/features/laporan/domain/laporan_repository.dart';
import 'package:hobby_swab/features/review/domain/review.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/text_scale.dart';

void main() {
  group('Page & halaman', () {
    test('halamanDari memotong dan memberi cursor berikutnya', () {
      final semua = List.generate(5, (i) => i);
      final a = halamanDari(semua, null, 2);
      expect(a.items, [0, 1]);
      expect(a.nextCursor, isNotNull);
      final b = halamanDari(semua, a.nextCursor, 2);
      expect(b.items, [2, 3]);
      final c = halamanDari(semua, b.nextCursor, 2);
      expect(c.items, [4]);
      expect(c.nextCursor, isNull);
      expect(c.adaLagi, isFalse);
    });

    test('halamanDariAkhir: terbaru dulu, isi tetap lama ke baru', () {
      final semua = List.generate(5, (i) => i);
      final a = halamanDariAkhir(semua, null, 2);
      expect(a.items, [3, 4]);
      final b = halamanDariAkhir(semua, a.nextCursor, 2);
      expect(b.items, [1, 2]);
      final c = halamanDariAkhir(semua, b.nextCursor, 2);
      expect(c.items, [0]);
      expect(c.nextCursor, isNull);
    });

    test('semuaHalaman mengumpulkan sampai habis', () async {
      final semua = List.generate(7, (i) => i);
      final hasil = await semuaHalaman<int>(
        (cursor) async => halamanDari(semua, cursor, 3),
      );
      expect(hasil, semua);
    });

    test('Page bolak-balik JSON', () {
      final page = Page<RentangTanggal>(
        items: [RentangTanggal(mulai: testToday, selesai: hPlus(1))],
        nextCursor: 'x',
      );
      final json = jsonDecode(
        jsonEncode(page.toJson((r) => r.toJson())),
      ) as Map<String, dynamic>;
      final balik = Page.fromJson(json, RentangTanggal.fromJson);
      expect(balik.items, page.items);
      expect(balik.nextCursor, 'x');
    });
  });

  group('repository menerima cursor & limit', () {
    late SessionStorage storage;
    late FakeAccountStore accounts;
    late FakeItemStore items;
    late FakeBookingStore bookings;

    setUp(() async {
      storage = await mockStorage({SessionStorage.sessionUserIdKey: gregorian});
      accounts = FakeAccountStore();
      items = FakeItemStore(sampleItemsFor(testToday));
      bookings = FakeBookingStore(sampleBookingsFor(testToday));
    });

    test('barang: semua halaman = daftar lengkap, tanpa dobel', () async {
      final repo = FakeItemRepository(
        storage: storage,
        accounts: accounts,
        items: items,
        bookings: bookings,
        now: () => testToday,
        delay: Duration.zero,
      );
      final lengkap = (await repo.fetchItems(limit: 1000)).items;
      final bertahap = await semuaHalaman(
        (cursor) => repo.fetchItems(cursor: cursor, limit: 3),
      );
      expect(bertahap.map((l) => l.item.id), lengkap.map((l) => l.item.id));
      expect((await repo.fetchItems(limit: 3)).items, hasLength(3));
    });

    test('sewa: halaman & ringkasan dari semua data', () async {
      final repo = FakeBookingRepository(
        storage: storage,
        accounts: accounts,
        items: items,
        bookings: bookings,
        now: () => testToday,
        delay: Duration.zero,
      );
      final masuk = await repo.bookingsForOwner(gregorian, limit: 2);
      expect(masuk.items, hasLength(2));
      expect(masuk.adaLagi, isTrue);

      final semua = await semuaHalaman(
        (cursor) => repo.bookingsForOwner(gregorian, cursor: cursor, limit: 2),
      );
      final r = await repo.ringkasan();
      expect(
        r.pengajuanMenunggu,
        semua.where((d) => d.booking.status == StatusBooking.menunggu).length,
      );
      expect(
        r.jumlahDisewakan,
        semua.where((d) => d.booking.status == StatusBooking.selesai).length,
      );
    });

    test('pesan: halaman pertama = pesan terbaru', () async {
      final store = FakeChatStore(
        threads: [
          ChatThread(
            id: 'thr-x',
            participantIds: const [gregorian, 'usr-003'],
            itemId: 'itm-001',
            lastMessageAt: testToday,
          ),
        ],
        now: () => testToday,
      );
      for (var i = 0; i < 5; i++) {
        store.add(
          threadId: 'thr-x',
          senderId: gregorian,
          tipe: TipePesan.teks,
          isi: 'pesan $i',
        );
      }
      final repo = FakeChatRepository(
        store: store,
        storage: storage,
        accounts: accounts,
        items: items,
        bookings: bookings,
        autoBalas: null,
        delay: Duration.zero,
      );
      addTearDown(repo.dispose);
      final a = await repo.messages('thr-x', limit: 2).first;
      expect(a.items.map((m) => m.isi), ['pesan 3', 'pesan 4']);
      final b = await repo
          .messages('thr-x', cursor: a.nextCursor, limit: 2)
          .first;
      expect(b.items.map((m) => m.isi), ['pesan 1', 'pesan 2']);
    });
  });

  group('PagedNotifier', () {
    late StreamController<Page<int>> live;
    final permintaan = <String?>[];

    final daftar = pagedProvider<int>(
      (ref) => (cursor, limit) {
        permintaan.add(cursor);
        if (cursor == null) return live.stream;
        if (cursor == 'gagal') return Stream.error('putus');
        return Stream.value(const Page(items: [3, 4]));
      },
      (i) => i,
    );

    setUp(() {
      live = StreamController.broadcast();
      permintaan.clear();
    });

    Future<ProviderContainer> siap() async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.listen(daftar, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      live.add(const Page(items: [1, 2], nextCursor: 'b'));
      await c.read(daftar.future);
      return c;
    }

    test('muatLagi menambah halaman, lalu berhenti', () async {
      final c = await siap();
      expect(c.read(daftar).value, [1, 2]);
      expect(c.read(daftar.notifier).adaLagi, isTrue);

      await c.read(daftar.notifier).muatLagi();
      expect(c.read(daftar).value, [1, 2, 3, 4]);
      expect(c.read(daftar.notifier).adaLagi, isFalse);

      final jumlah = permintaan.length;
      await c.read(daftar.notifier).muatLagi();
      expect(permintaan.length, jumlah);
    });

    test(
      'perubahan realtime tetap masuk & yang tergeser tidak hilang',
      () async {
        final c = await siap();
        await c.read(daftar.notifier).muatLagi();
        live.add(const Page(items: [0, 1], nextCursor: 'b'));
        await Future<void>.delayed(Duration.zero);
        expect(c.read(daftar).value, [0, 1, 2, 3, 4]);
      },
    );

    test('gagal memuat halaman berikut tidak membuang daftar', () async {
      final c = await siap();
      live.add(const Page(items: [1, 2], nextCursor: 'gagal'));
      await Future<void>.delayed(Duration.zero);
      await c.read(daftar.notifier).muatLagi();
      expect(c.read(daftar).value, [1, 2]);
      expect(c.read(daftar).hasError, isFalse);
      expect(c.read(daftar.notifier).sedangMuat.value, isFalse);
    });

    testWidgets('Beranda memuat halaman berikutnya saat digulir', (
      tester,
    ) async {
      await pumpApp(
        tester,
        sessionUserId: gregorian,
        overrides: [ukuranHalamanProvider.overrideWithValue(2)],
      );
      await waitRepo(tester);
      final c = appContainer(tester);
      final lengkap = (await tester.runAsync(
        () => c.read(itemRepositoryProvider).fetchItems(limit: 1000),
      ))!.items.length;
      final awal = c.read(homeItemsProvider).value!.length;
      expect(awal, lessThan(lengkap));

      final gulir = find.byKey(const Key('home-scroll'));
      for (
        var i = 0;
        i < 30 && c.read(homeItemsProvider.notifier).adaLagi;
        i++
      ) {
        await tester.drag(gulir, const Offset(0, -600));
        await waitRepo(tester);
      }
      expect(c.read(homeItemsProvider).value, hasLength(lengkap));
      final ids = c.read(homeItemsProvider).value!.map((l) => l.item.id);
      expect(ids.toSet(), hasLength(lengkap));
    });
  });

  group('DTO bolak-balik JSON', () {
    Map<String, dynamic> json(Object? Function() toJson) =>
        jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>;

    final accounts = FakeAccountStore();
    final owner = accounts.publik('usr-003')!;
    final penyewa = accounts.publik(gregorian)!;
    final item = sampleItemsFor(testToday).first;
    final booking = sampleBookingsFor(testToday).first;

    test('ItemInput', () {
      const a = ItemInput(
        judul: 'Tenda',
        deskripsi: 'Tenda dome',
        kategori: Kategori.camping,
        hargaPerHari: 20000,
        lokasiKampus: 'FMIPA',
        bisaBarter: true,
        minatBarter: [Kategori.game],
      );
      final b = ItemInput.fromJson(json(a.toJson));
      expect(b.toJson(), a.toJson());
      expect(b.minatBarter, [Kategori.game]);
    });

    test('ItemListing', () {
      final a = ItemListing(
        item: item,
        owner: owner,
        status: ItemStatus.disewa,
        disewaSampai: testToday,
      );
      final b = ItemListing.fromJson(json(a.toJson));
      expect(b.item, item);
      expect(b.owner, owner);
      expect(b.status, ItemStatus.disewa);
      expect(b.disewaSampai, testToday);
    });

    test('BookingDetail', () {
      final a = BookingDetail(
        booking: booking,
        item: item,
        penyewa: penyewa,
        pemilik: owner,
        itemTawaran: item,
      );
      final b = BookingDetail.fromJson(json(a.toJson));
      expect(b.booking, booking);
      expect(b.pemilik, owner);
      expect(b.itemTawaran, item);
    });

    test('ChatThreadView', () {
      final thread = ChatThread(
        id: 't',
        participantIds: const [gregorian, 'usr-003'],
        itemId: item.id,
        lastMessageAt: testToday,
      );
      final a = ChatThreadView(
        thread: thread,
        viewerId: gregorian,
        lawan: owner,
        item: item,
      );
      final b = ChatThreadView.fromJson(json(a.toJson));
      expect(b.thread, thread);
      expect(b.lawan, owner);
      expect(b.viewerId, gregorian);
    });

    test('LaporanView', () {
      final laporan = Laporan(
        id: 'l',
        pelaporId: gregorian,
        terlaporId: 'usr-003',
        jenis: JenisLaporan.perilaku,
        deskripsi: 'Isi laporan',
        dibuatPada: testToday,
      );
      final a = LaporanView(
        laporan: laporan,
        viewerId: gregorian,
        pelapor: penyewa,
        terlapor: owner,
      );
      final b = LaporanView.fromJson(json(a.toJson));
      expect(b.laporan, laporan);
      expect(b.terlapor, owner);
    });

    test('ReviewDetail', () {
      final review = Review(
        id: 'r',
        bookingId: 'b',
        dariUserId: gregorian,
        keUserId: 'usr-003',
        itemId: item.id,
        peran: PeranUlasan.penyewaMenilaiPemilik,
        bintang: 5,
        tanggal: testToday,
      );
      final a = ReviewDetail(review: review, dari: penyewa);
      final b = ReviewDetail.fromJson(json(a.toJson));
      expect(b.review, review);
      expect(b.dari, penyewa);
    });

    test('PublicUser tidak membawa email dan NIM', () {
      final dto = json(ItemListing(item: item, owner: owner).toJson);
      final pemilik = dto['owner'] as Map<String, dynamic>;
      expect(pemilik.containsKey('email'), isFalse);
      expect(pemilik.containsKey('nim'), isFalse);
      expect(jsonEncode(dto), isNot(contains('students.usu.ac.id')));
      expect(pemilik.keys, containsAll(['id', 'nama', 'rating', 'bio']));
    });
  });

  group('reset password memakai token', () {
    const email = 'gregorian@students.usu.ac.id';
    late FakeAccountStore store;
    late FakeAuthRepository repo;

    setUp(() async {
      final storage = await mockStorage();
      store = FakeAccountStore();
      repo = FakeAuthRepository(
        storage: storage,
        store: store,
        delay: Duration.zero,
      );
    });

    test('token dari permintaan bisa dipakai sekali', () async {
      await repo.requestPasswordReset(email);
      final token = store.tokenResetUntuk(email)!;
      await repo.resetPassword(token, 'BaruSekali123');
      expect((await repo.login(email, 'BaruSekali123')).email, email);
      await expectLater(
        repo.resetPassword(token, 'LainLagi456'),
        throwsA(isA<AuthException>()),
      );
    });

    test('email saja atau token ngawur ditolak', () async {
      await expectLater(
        repo.resetPassword(email, 'BaruSekali123'),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        repo.resetPassword('ngawur', 'BaruSekali123'),
        throwsA(isA<AuthException>()),
      );
    });

    test('email tidak terdaftar tetap sukses tanpa membuat token', () async {
      const asing = 'tidakada@students.usu.ac.id';
      await repo.requestPasswordReset(asing);
      expect(store.tokenResetUntuk(asing), isNull);
    });

    testWidgets('alur layar: tautan simulasi membawa token', (tester) async {
      await pumpApp(tester);
      final router = appContainer(tester).read(appRouterProvider);
      router.go(AppRoutes.lupaPassword);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('lupa-email')),
          matching: find.byType(EditableText),
        ),
        email,
      );
      await tester.tap(find.byKey(const Key('lupa-kirim')));
      await waitRepo(tester);
      expect(find.text('Cek email kampusmu'), findsOneWidget);

      await tester.tap(find.byKey(const Key('buka-tautan-reset')));
      await tester.pumpAndSettle();
      final halaman = tester.widget<ResetPasswordPage>(
        find.byType(ResetPasswordPage),
      );
      expect(halaman.token, isNotEmpty);
      await tester.pump(const Duration(seconds: 61));
    });
  });

  testWidgets('Tombol Google menampilkan "Segera hadir"', (tester) async {
    await pumpApp(tester);
    final tombol = find.text('Masuk dengan Google');
    await tester.ensureVisible(tombol);
    await tester.pumpAndSettle();
    await tester.tap(tombol);
    await tester.pump();
    expect(find.text('Segera hadir'), findsOneWidget);
    // Tidak ada pemilih akun dan tetap di layar masuk.
    expect(find.text('Pilih akun Google kampus'), findsNothing);
    await goRoute(tester, AppRoutes.login);
  });

  group('arsitektur', () {
    Iterable<File> dart(String folder) => Directory(folder)
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (f) =>
              f.path.endsWith('.dart') &&
              !f.path.endsWith('.g.dart') &&
              !f.path.endsWith('.freezed.dart'),
        );
    String nama(File f) => f.path.replaceAll(r'\', '/');

    test('presentation tidak mengimpor kelas palsu', () {
      final salah = [
        for (final f in dart('lib/features'))
          if (nama(f).contains('/presentation/') &&
              RegExp(r"import '[^']*(/fake/|fake_)")
                  .hasMatch(f.readAsStringSync()))
            nama(f),
      ];
      expect(salah, isEmpty);
    });

    test('repository palsu hanya dibuat di satu file provider', () {
      final pembuat = [
        for (final f in dart('lib'))
          if (RegExp(r'(?<![A-Za-z])(const )?Fake\w*Repository\(')
                  .hasMatch(f.readAsStringSync()) &&
              !nama(f).contains('/data/fake_'))
            nama(f),
      ];
      expect(pembuat, ['lib/core/data/repository_providers.dart']);
    });

    test('useFakeData default true', () {
      expect(useFakeData, isTrue);
    });

    test('AI: tanpa key memakai implementasi fake yang mati', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(aiRepositoryProvider), isA<FakeAiRepository>());
      expect(c.read(aiRepositoryProvider).aktif, isFalse);
    });

    test('tidak ada API key tertulis di kode', () {
      final pola = RegExp(r'gsk_[A-Za-z0-9]{10,}');
      final bocor = [
        for (final f in dart('lib'))
          if (pola.hasMatch(f.readAsStringSync())) nama(f),
      ];
      expect(bocor, isEmpty);
    });
  });
}
