// Alur B2a terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b2_barang_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/jadwal_reader.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/features/item/data/firebase_item_repository.dart';
import 'package:hobby_swab/features/item/domain/item.dart';
import 'package:hobby_swab/features/item/domain/item_filter.dart';
import 'package:hobby_swab/features/item/domain/item_repository.dart';
import 'package:hobby_swab/features/item/domain/kategori.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';
const _password = 'hobbyswap2026';

const _input = ItemInput(
  judul: 'Gitar Akustik Yamaha F310',
  deskripsi: 'Gitar akustik untuk latihan, senar baru diganti bulan ini.',
  kategori: Kategori.musik,
  hargaPerHari: 25000,
  lokasiKampus: 'FIB',
  dendaPerHari: 12500,
);

Future<void> _masuk(String email) async {
  await fb.FirebaseAuth.instance.signOut();
  await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
    email: email,
    password: _password,
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseItemRepository repo;

  setUpAll(() async {
    await siapkanFirebase();
    await _masuk('gregorian@students.usu.ac.id');
    repo = FirebaseItemRepository(
      auth: fb.FirebaseAuth.instance,
      db: FirebaseFirestore.instance,
      users: PublicUserCache(FirebaseFirestore.instance),
    );
  });

  testWidgets('Beranda: aktif, bukan milik sendiri, terpopuler dulu', (
    _,
  ) async {
    final p = await repo.fetchItems(limit: 50);
    expect(p.items, isNotEmpty);
    for (final l in p.items) {
      expect(l.item.ownerId, isNot(_greg));
      expect(l.status, isNot(ItemStatus.nonaktif));
      expect(l.owner.id, l.item.ownerId);
    }
    final jumlah = [for (final l in p.items) l.item.jumlahDisewa];
    expect(jumlah, [...jumlah]..sort((a, b) => b.compareTo(a)));
  });

  testWidgets('pencarian, filter, dan urutan', (_) async {
    final sony = await repo.fetchItems(query: 'son a64');
    expect(sony.items, isNotEmpty);
    for (final l in sony.items) {
      expect(l.item.judul.toLowerCase(), contains('sony'));
    }

    final murah = await repo.fetchItems(
      kategori: Kategori.kamera,
      hargaMaks: 50000,
      sort: ItemSort.termurah,
    );
    final harga = [for (final l in murah.items) l.item.hargaPerHari];
    expect(harga, [...harga]..sort());
    for (final l in murah.items) {
      expect(l.item.kategori, Kategori.kamera);
      expect(l.item.hargaPerHari, lessThanOrEqualTo(50000));
    }

    // Batas harga + urutan terpopuler (dua field berbeda).
    final populerMurah = await repo.fetchItems(hargaMaks: 30000);
    for (final l in populerMurah.items) {
      expect(l.item.hargaPerHari, lessThanOrEqualTo(30000));
    }

    final barter = await repo.fetchItems(hanyaBarter: true);
    expect(barter.items, isNotEmpty);
    expect(barter.items.every((l) => l.item.bisaBarter), isTrue);

    final tersedia = await repo.fetchItems(hanyaTersedia: true, limit: 50);
    expect(
      tersedia.items.every((l) => l.status == ItemStatus.tersedia),
      isTrue,
    );

    final rating = await repo.fetchItems(sort: ItemSort.ratingTertinggi);
    final r = [for (final l in rating.items) l.owner.rating];
    expect(r, [...r]..sort((a, b) => b.compareTo(a)));
  });

  testWidgets('paging memakai id dokumen terakhir', (_) async {
    final satu = await repo.fetchItems(limit: 3);
    expect(satu.items, hasLength(3));
    expect(satu.nextCursor, isNotNull);
    final dua = await repo.fetchItems(limit: 3, cursor: satu.nextCursor);
    expect(dua.items, isNotEmpty);
    final idSatu = satu.items.map((l) => l.item.id).toSet();
    expect(dua.items.any((l) => idSatu.contains(l.item.id)), isFalse);
  });

  testWidgets('Barang Saya: nonaktif tampil, terhapus tidak', (_) async {
    final milik = await repo.itemsByOwner(_greg, limit: 50);
    final ids = milik.items.map((l) => l.item.id).toList();
    expect(ids, contains('itm-016'));
    expect(ids, isNot(contains('itm-dihapus')));

    final orangLain = await repo.itemsByOwner('usr-003', limit: 50);
    expect(orangLain.items, isNotEmpty);
    expect(
      orangLain.items.any((l) => l.status == ItemStatus.nonaktif),
      isFalse,
    );
  });

  testWidgets('tambah → ubah → nonaktif → hapus', (_) async {
    final baru = await repo.create(_input);
    expect(baru.ownerId, _greg);
    final detail = await repo.itemById(baru.id);
    expect(detail!.item.judul, _input.judul);
    expect(detail.status, ItemStatus.tersedia);
    expect(await bacaJadwal(FirebaseFirestore.instance, [baru.id]), isEmpty);

    final ubah = await repo.update(
      baru.id,
      const ItemInput(
        judul: 'Gitar Akustik Cort AD810',
        deskripsi: 'Gitar akustik untuk latihan, senar baru diganti bulan ini.',
        kategori: Kategori.musik,
        hargaPerHari: 30000,
        lokasiKampus: 'FIB',
      ),
    );
    expect(ubah.judul, 'Gitar Akustik Cort AD810');
    final doc = await FirebaseFirestore.instance.doc('items/${baru.id}').get();
    expect(doc.data()!['kataKunci'], contains('cort'));
    expect(doc.data()!['kataKunci'], isNot(contains('yamaha')));

    await repo.setAktif(baru.id, false);
    expect((await repo.itemById(baru.id))!.status, ItemStatus.nonaktif);
    await repo.setAktif(baru.id, true);

    await repo.delete(baru.id);
    final milik = await repo.itemsByOwner(_greg, limit: 50);
    expect(milik.items.map((l) => l.item.id), isNot(contains(baru.id)));
    expect((await repo.itemById(baru.id))!.status, ItemStatus.nonaktif);
    await expectLater(
      repo.update(baru.id, _input),
      throwsA(
        isA<ItemException>().having(
          (e) => e.message,
          'pesan',
          ItemException.tidakAda,
        ),
      ),
    );
  });

  testWidgets('hapus ditolak bila masih ada sewa aktif', (_) async {
    final aktif = await FirebaseFirestore.instance
        .collection('bookings')
        .where('pemilikId', isEqualTo: _greg)
        .where('status', whereIn: ['menunggu', 'disetujui', 'berlangsung'])
        .limit(1)
        .get();
    expect(aktif.docs, isNotEmpty, reason: 'seed punya sewa aktif Gregorian');
    final itemId = aktif.docs.first.data()['itemId'] as String;
    await expectLater(
      repo.delete(itemId),
      throwsA(
        isA<ItemException>().having(
          (e) => e.message,
          'pesan',
          ItemException.sewaAktif,
        ),
      ),
    );
  });

  testWidgets('akun belum terverifikasi tidak bisa menambah barang', (_) async {
    await _masuk('aulia@students.usu.ac.id');
    await expectLater(repo.create(_input), throwsA(isA<ItemException>()));
    await fb.FirebaseAuth.instance.signOut();
  });
}
