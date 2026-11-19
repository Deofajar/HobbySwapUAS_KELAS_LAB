import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/router/app_router.dart';
import 'package:hobby_swab/core/storage/session_storage.dart';
import 'package:hobby_swab/core/widgets/item_card.dart';
import 'package:hobby_swab/data/fake/fake_account_store.dart';
import 'package:hobby_swab/data/fake/fake_booking_store.dart';
import 'package:hobby_swab/data/fake/fake_handover_review_store.dart';
import 'package:hobby_swab/data/fake/fake_item_store.dart';
import 'package:hobby_swab/data/fake/fake_notification_store.dart';
import 'package:hobby_swab/data/fake/fake_persistence.dart';
import 'package:hobby_swab/data/fake/sample_data.dart';
import 'package:hobby_swab/features/activity/domain/notification_item.dart';
import 'package:hobby_swab/features/booking/data/fake_booking_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking.dart';
import 'package:hobby_swab/features/booking/domain/booking_repository.dart';
import 'package:hobby_swab/features/handover/data/fake_checklist_repository.dart';
import 'package:hobby_swab/features/handover/domain/handover_checklist.dart';
import 'package:hobby_swab/features/item/data/fake_item_repository.dart';
import 'package:hobby_swab/features/item/domain/item.dart';
import 'package:hobby_swab/features/item/domain/item_repository.dart';
import 'package:hobby_swab/features/item/domain/kategori.dart';

import '../../helpers/pump_app.dart';

const dimas = 'usr-005';
const tawaranMasuk = 'bkg-026'; // GoPro Dimas ⇄ Carrier Eiger Gregorian, h+8..9
const sony = 'itm-001';

const inputBarter = ItemInput(
  judul: 'Drone DJI Mini 2',
  deskripsi: 'Termasuk 3 baterai, remote, dan tas. Kondisi mulus.',
  kategori: Kategori.kamera,
  hargaPerHari: 60000,
  lokasiKampus: 'FMIPA',
  bisaBarter: true,
  minatBarter: [Kategori.game, Kategori.musik],
);

void main() {
  late SessionStorage storage;
  late FakeAccountStore accounts;
  late FakeItemStore items;
  late FakeBookingStore bookings;
  late FakeNotificationStore notifikasi;
  late FakeItemRepository itemRepo;
  late FakeBookingRepository bookingRepo;
  late FakeChecklistRepository checklist;

  setUp(() async {
    storage = await mockStorage({SessionStorage.sessionUserIdKey: gregorian});
    accounts = FakeAccountStore();
    items = FakeItemStore(sampleItemsFor(testToday));
    bookings = FakeBookingStore(sampleBookingsFor(testToday));
    notifikasi = FakeNotificationStore(const []);
    itemRepo = FakeItemRepository(
      storage: storage,
      accounts: accounts,
      items: items,
      bookings: bookings,
      now: () => testToday,
      delay: Duration.zero,
    );
    bookingRepo = FakeBookingRepository(
      storage: storage,
      accounts: accounts,
      items: items,
      bookings: bookings,
      now: () => testToday,
      delay: Duration.zero,
    );
    checklist = FakeChecklistRepository(
      store: FakeChecklistStore(sampleChecklistsFor(bookings.all)),
      bookings: bookings,
      items: items,
      now: () => testToday,
      notifications: notifikasi,
      delay: Duration.zero,
      autoApproveDelay: null,
    );
  });

  group('1. barter di form barang tersimpan', () {
    test('tambah barang menyimpan sakelar & kategori yang dicari', () async {
      final baru = await itemRepo.create(inputBarter);
      expect(baru.bisaBarter, isTrue);
      expect(baru.minatBarter, [Kategori.game, Kategori.musik]);
    });

    test('ubah barang bisa menyalakan dan mematikan barter', () async {
      final baru = await itemRepo.create(
        const ItemInput(
          judul: 'Drone DJI Mini 2',
          deskripsi: 'Termasuk 3 baterai, remote, dan tas. Kondisi mulus.',
          kategori: Kategori.kamera,
          hargaPerHari: 60000,
          lokasiKampus: 'FMIPA',
        ),
      );
      expect(baru.bisaBarter, isFalse);

      final nyala = await itemRepo.update(baru.id, inputBarter);
      expect(nyala.bisaBarter, isTrue);
      expect(nyala.minatBarter, [Kategori.game, Kategori.musik]);

      final mati = await itemRepo.update(
        baru.id,
        const ItemInput(
          judul: 'Drone DJI Mini 2',
          deskripsi: 'Termasuk 3 baterai, remote, dan tas. Kondisi mulus.',
          kategori: Kategori.kamera,
          hargaPerHari: 60000,
          lokasiKampus: 'FMIPA',
        ),
      );
      expect(mati.bisaBarter, isFalse);
      expect(mati.minatBarter, isEmpty);
    });

    test('ikut tersimpan di penyimpanan lokal', () async {
      final db = FakePersistence(storage.prefs);
      final store = FakeItemStore(sampleItemsFor(testToday), db);
      final repo = FakeItemRepository(
        storage: storage,
        accounts: accounts,
        items: store,
        bookings: bookings,
        now: () => testToday,
        delay: Duration.zero,
      );
      final baru = await repo.create(inputBarter);

      final dimuat = db.load(FakeItemStore.storageKey, Item.fromJson)!;
      final tersimpan = dimuat.firstWhere((i) => i.id == baru.id);
      expect(tersimpan.bisaBarter, isTrue);
      expect(tersimpan.minatBarter, [Kategori.game, Kategori.musik]);
    });

    testWidgets(
      'dari form sampai chip Beranda & tombol di Detail (akun lain)',
      (tester) async {
        await pumpApp(tester, sessionUserId: gregorian);
        await pushRoute(tester, AppRoutes.barangTambah);

        Finder field(String key) => find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(EditableText),
        );
        Future<void> tapVisible(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        await tester.enterText(field('form-barang-judul'), 'Drone DJI Mini 2');
        await tapVisible(find.byKey(const Key('form-kategori-kamera')));
        await tester.enterText(field('form-barang-harga'), '60000');
        await tester.enterText(
          field('form-barang-deskripsi'),
          'Termasuk 3 baterai, remote, dan tas. Kondisi mulus.',
        );
        await tester.pump();
        await tapVisible(find.byKey(const Key('denda-saran')));
        await tapVisible(find.byKey(const Key('form-bisa-barter')));
        await tapVisible(find.byKey(const Key('minat-game')));
        await tapVisible(find.byKey(const Key('form-barang-simpan')));
        await waitRepo(tester);

        final tersimpan = (appContainer(tester).read(fakeItemStoreProvider).all)
            .firstWhere((i) => i.judul == 'Drone DJI Mini 2');
        expect(tersimpan.bisaBarter, isTrue);
        expect(tersimpan.minatBarter, [Kategori.game]);

        // Tunggu SnackBar hilang supaya tidak menutupi tombol Keluar.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Barang sendiri tidak tampil di Beranda: lihat dari akun lain.
        await logoutViaProfil(tester);
        await tester.enterText(
          field('login-identifier'),
          'sarah@students.usu.ac.id',
        );
        await tester.enterText(field('login-password'), 'hobbyswap2026');
        await tester.tap(find.byKey(const Key('login-submit')));
        await waitRepo(tester);

        await tester.scrollUntilVisible(
          find.text('Drone DJI Mini 2'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final kartu = find.ancestor(
          of: find.text('Drone DJI Mini 2'),
          matching: find.byType(ItemCard),
        );
        expect(
          find.descendant(
            of: kartu.first,
            matching: find.byKey(const Key('chip-barter')),
          ),
          findsOneWidget,
        );

        await pushRoute(tester, AppRoutes.barangDetail(tersimpan.id));
        await waitRepo(tester);
        expect(find.byKey(const Key('detail-tawar-barter')), findsOneWidget);
      },
    );
  });

  group('2. barang dalam barter aktif tidak bisa dihapus', () {
    final pesan = isA<ItemException>().having(
      (e) => e.message,
      'message',
      'Masih ada sewa atau barter aktif untuk barang ini',
    );

    Future<String> barangBaruDalamBarter() async {
      final baru = await itemRepo.create(inputBarter);
      await bookingRepo.createBarter(
        itemId: sony,
        itemTawaranId: baru.id,
        mulai: hPlus(4),
        kembali: hPlus(6),
      );
      return baru.id;
    }

    test('barang tawaran, status menunggu', () async {
      final id = await barangBaruDalamBarter();
      await expectLater(itemRepo.delete(id), throwsA(pesan));
    });

    test('barang tawaran, status disetujui dan berlangsung', () async {
      final id = await barangBaruDalamBarter();
      final b = bookings.all.firstWhere((x) => x.itemTawaranId == id);
      bookings.update(b.copyWith(status: StatusBooking.disetujui));
      await expectLater(itemRepo.delete(id), throwsA(pesan));
      bookings.update(b.copyWith(status: StatusBooking.berlangsung));
      await expectLater(itemRepo.delete(id), throwsA(pesan));
    });

    test('barang pemilik dalam barter menunggu', () async {
      final milikku = await itemRepo.create(inputBarter);
      await storage.saveSession(dimas);
      await bookingRepo.createBarter(
        itemId: milikku.id,
        itemTawaranId: 'itm-006',
        mulai: hPlus(4),
        kembali: hPlus(6),
      );
      await storage.saveSession(gregorian);
      await expectLater(itemRepo.delete(milikku.id), throwsA(pesan));
    });

    test('boleh dihapus setelah barternya selesai atau batal', () async {
      final id = await barangBaruDalamBarter();
      final b = bookings.all.firstWhere((x) => x.itemTawaranId == id);
      bookings.update(b.copyWith(status: StatusBooking.dibatalkan));
      await itemRepo.delete(id);
      expect(items.byId(id), isNull);
    });
  });

  group('3. checklist terkunci & persetujuan batal saat isi berubah', () {
    Future<HandoverChecklist> siap() async {
      await bookingRepo.approve(tawaranMasuk);
      final c = await checklist.get(tawaranMasuk, TahapChecklist.awal);
      return checklist.save(
        c.copyWith(
          daftarKondisi: [
            for (final (i, k) in c.daftarKondisi.indexed)
              k.copyWith(dicek: true, foto: i < 2 ? 'foto-$i' : null),
          ],
        ),
      );
    }

    NotificationItem? notifUbah() => notifikasi.all
        .where((n) => n.judul == 'Checklist diubah, cek dan setujui ulang')
        .firstOrNull;

    test('terkunci setelah kedua pihak setuju', () async {
      await siap();
      await checklist.approve(tawaranMasuk, TahapChecklist.awal, gregorian);
      final selesai = await checklist.approve(
        tawaranMasuk,
        TahapChecklist.awal,
        dimas,
      );
      expect(selesai.selesai, isTrue);
      await expectLater(
        checklist.save(selesai.copyWith(catatan: 'ubah')),
        throwsA(isA<ChecklistException>()),
      );
    });

    test('isi diubah: persetujuan batal, pihak itu dapat notifikasi', () async {
      await siap();
      final setuju = await checklist.approve(
        tawaranMasuk,
        TahapChecklist.awal,
        gregorian,
      );
      expect(setuju.disetujuiPemilik, isTrue);

      final diubah = await checklist.save(
        setuju.copyWith(
          daftarKondisi: [
            setuju.daftarKondisi.first.copyWith(dicek: false),
            ...setuju.daftarKondisi.skip(1),
          ],
          catatan: 'Ada baret halus.',
        ),
      );

      expect(diubah.disetujuiPemilik, isFalse);
      expect(diubah.disetujuiPemilikPada, isNull);
      expect(diubah.catatan, 'Ada baret halus.');
      final n = notifUbah();
      expect(n, isNotNull);
      expect(n!.userId, gregorian);
      expect(n.tautan, '/sewa/$tawaranMasuk/checklist');
    });

    test('peminjam yang setuju juga batal bila pemilik mengubah', () async {
      await siap();
      final setuju = await checklist.approve(
        tawaranMasuk,
        TahapChecklist.awal,
        dimas,
      );
      expect(setuju.disetujuiPenyewa, isTrue);
      final diubah = await checklist.save(setuju.copyWith(catatan: 'Lecet.'));
      expect(diubah.disetujuiPenyewa, isFalse);
      expect(notifUbah()!.userId, dimas);
    });

    test('simpan tanpa perubahan tidak membatalkan persetujuan', () async {
      await siap();
      final setuju = await checklist.approve(
        tawaranMasuk,
        TahapChecklist.awal,
        gregorian,
      );
      final sama = await checklist.save(setuju);
      expect(sama.disetujuiPemilik, isTrue);
      expect(notifUbah(), isNull);
    });

    testWidgets('layar read-only setelah kedua pihak setuju', (tester) async {
      await pumpApp(tester, sessionUserId: gregorian);
      final c = appContainer(tester);
      final b = c
          .read(fakeBookingStoreProvider)
          .all
          .firstWhere(
            (x) => x.status == StatusBooking.berlangsung && !x.barter,
          );
      final store = c.read(fakeChecklistStoreProvider);
      final awal = store.get(b.id, TahapChecklist.awal)!;
      expect(awal.selesai, isTrue);

      await pushRoute(tester, AppRoutes.checklist(b.id));
      await waitRepo(tester);

      final kondisi = tester.widget<InkWell>(
        find.byKey(const Key('kondisi-0')),
      );
      expect(kondisi.onTap, isNull);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const Key('checklist-catatan')),
                matching: find.byType(TextField),
              ),
            )
            .enabled,
        isFalse,
      );
      expect(find.byKey(const Key('checklist-setujui')), findsNothing);
    });
  });

  group('4. status lunas terkunci setelah serah terima', () {
    Booking sewaSiap() => bookings.all.firstWhere(
      (b) =>
          !b.barter &&
          b.status == StatusBooking.disetujui &&
          items.byId(b.itemId)?.ownerId == 'usr-005',
    );

    test('sebelum serah terima masih boleh diubah', () async {
      await storage.saveSession(dimas);
      final b = sewaSiap();
      final lunas = await bookingRepo.catatPembayaran(
        b.id,
        metode: MetodeBayar.tunai,
        diterima: true,
      );
      expect(lunas.statusBayar, StatusBayar.lunas);
      final belum = await bookingRepo.catatPembayaran(
        b.id,
        metode: MetodeBayar.tunai,
        diterima: false,
      );
      expect(belum.statusBayar, StatusBayar.belum);
      expect(belum.dibayarPada, isNull);
    });

    test('setelah kedua pihak setuju tidak bisa kembali ke belum', () async {
      await storage.saveSession(dimas);
      final b = sewaSiap();
      await bookingRepo.catatPembayaran(
        b.id,
        metode: MetodeBayar.tunai,
        diterima: true,
      );
      final c = await checklist.get(b.id, TahapChecklist.awal);
      await checklist.save(
        c.copyWith(
          daftarKondisi: [
            for (final (i, k) in c.daftarKondisi.indexed)
              k.copyWith(dicek: true, foto: i < 2 ? 'foto-$i' : null),
          ],
        ),
      );
      await checklist.approve(b.id, TahapChecklist.awal, dimas);
      await checklist.approve(b.id, TahapChecklist.awal, gregorian);
      expect(bookings.byId(b.id)!.status, StatusBooking.berlangsung);

      await expectLater(
        bookingRepo.catatPembayaran(
          b.id,
          metode: MetodeBayar.tunai,
          diterima: false,
        ),
        throwsA(isA<BookingException>()),
      );
      expect(bookings.byId(b.id)!.statusBayar, StatusBayar.lunas);
    });
  });
}
