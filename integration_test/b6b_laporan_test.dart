// Alur B6b terhadap Firebase Emulator Suite + data seed, di emulator Android:
//
//   firebase emulators:start --only auth,firestore
//   node tool/seed/seed.mjs --reset
//   flutter test integration_test/b6b_laporan_test.dart -d emulator-5554 \
//     --dart-define=USE_EMULATOR=true
//
// Seed: lpr-001 (Sarah melaporkan kerusakan tenda bkg-024 oleh Gregorian,
// menunggu tanggapan) dan bkg-belum-diulas (Gregorian menyewa itm-004 milik
// Sarah, selesai).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/firebase/bootstrap.dart';
import 'package:hobby_swab/core/firebase/kejadian_writer.dart';
import 'package:hobby_swab/core/firebase/public_user_cache.dart';
import 'package:hobby_swab/features/laporan/data/firebase_laporan_repository.dart';
import 'package:hobby_swab/features/laporan/domain/laporan.dart';
import 'package:hobby_swab/features/laporan/domain/laporan_repository.dart';
import 'package:hobby_swab/features/support/data/firebase_support_repository.dart';
import 'package:hobby_swab/features/support/domain/support_repository.dart';
import 'package:integration_test/integration_test.dart';

const _greg = 'usr-001';
const _sarah = 'usr-004';
const _dimas = 'usr-005';
const _waktu = Duration(seconds: 20);

final _db = FirebaseFirestore.instance;

FirebaseLaporanRepository _repo() => FirebaseLaporanRepository(
  auth: fb.FirebaseAuth.instance,
  db: _db,
  users: PublicUserCache(_db),
  kejadian: KejadianWriter(_db),
);

Future<void> _masuk(String nama) async {
  await fb.FirebaseAuth.instance.signOut();
  await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
    email: '$nama@students.usu.ac.id',
    password: 'hobbyswap2026',
  );
}

Matcher _pesan(String pesan) =>
    throwsA(isA<LaporanException>().having((e) => e.message, 'pesan', pesan));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late String idBaru;

  setUpAll(siapkanFirebase);

  testWidgets('pelapor mengirim laporan kerusakan dari pengembalian', (
    _,
  ) async {
    await _masuk('sarah');
    final repo = _repo();
    await expectLater(
      repo.kirim(
        bookingId: 'bkg-belum-diulas',
        terlaporId: _greg,
        jenis: JenisLaporan.kerusakan,
        itemBermasalah: const ['Frame, pasak, atau tali lengkap'],
        deskripsi: 'Terlalu pendek',
        usulan: UsulanPenyelesaian.diskusi,
      ),
      _pesan(LaporanException.panjangDeskripsi),
    );
    await expectLater(
      repo.kirim(
        bookingId: 'bkg-belum-diulas',
        terlaporId: _greg,
        jenis: JenisLaporan.kerusakan,
        itemBermasalah: const ['Frame, pasak, atau tali lengkap'],
        deskripsi: 'Satu frame tenda bengkok setelah dikembalikan.',
        usulan: UsulanPenyelesaian.gantiRugi,
      ),
      _pesan(LaporanException.isiNominal),
    );
    await expectLater(
      repo.kirim(
        terlaporId: _sarah,
        jenis: JenisLaporan.perilaku,
        deskripsi: 'Mencoba melaporkan diriku sendiri di sini.',
      ),
      _pesan(LaporanException.diriSendiri),
    );

    final l = await repo.kirim(
      bookingId: 'bkg-belum-diulas',
      terlaporId: _greg,
      jenis: JenisLaporan.kerusakan,
      itemBermasalah: const ['Frame, pasak, atau tali lengkap'],
      deskripsi: 'Satu frame tenda bengkok setelah dikembalikan.',
      fotoBukti: const ['simulasi://laporan/b6b/0'],
      usulan: UsulanPenyelesaian.perbaikanPenyewa,
    );
    idBaru = l.id;
    expect(l.status, StatusLaporan.menungguTanggapan);
    final view = await repo.watch(l.id, _sarah).firstWhere((v) => v != null);
    expect(view!.item?.id, 'itm-004');
    expect(view.sayaPelapor, isTrue);
  });

  testWidgets('terlapor melihat realtime, menerima satu dan banding satu', (
    _,
  ) async {
    await _masuk('gregorian');
    final repo = _repo();
    // Cache perangkat (tulisan Sarah barusan) bisa terkirim dulu; tunggu
    // sampai hasil server berisi laporan seed juga.
    final p = await repo
        .laporanku(_greg)
        .firstWhere((p) {
          final ids = {for (final v in p.items) v.laporan.id};
          return ids.contains(idBaru) && ids.contains('lpr-001');
        })
        .timeout(_waktu);
    final baru = p.items.firstWhere((v) => v.laporan.id == idBaru);
    expect(baru.bisaDitanggapi, isTrue);

    final notif = await _db
        .collection('users/$_greg/notifikasi')
        .where('laporanId', isEqualTo: idBaru)
        .get();
    expect(notif.docs.single['tipe'], 'laporanBaru');

    final diterima = await repo.terimaUsulan(idBaru);
    expect(diterima.status, StatusLaporan.diterima);
    await expectLater(
      repo.ajukanBanding(idBaru),
      _pesan(LaporanException.sudahDitanggapi),
    );
    await expectLater(
      repo.tandaiSelesai(idBaru),
      _pesan(LaporanException.belumBisaSelesai),
    );

    final banding = await repo.ajukanBanding('lpr-001');
    expect(banding.status, StatusLaporan.dibanding);
    final v = await repo
        .watch('lpr-001', _greg)
        .firstWhere((v) => v?.laporan.status == StatusLaporan.dibanding)
        .timeout(_waktu);
    expect(v!.laporan.riwayat.map((r) => r.judul), [
      'Laporan dikirim',
      'Banding diajukan',
    ]);
  });

  testWidgets('pelapor menandai selesai', (_) async {
    await _masuk('sarah');
    final repo = _repo();
    final selesai = await repo.tandaiSelesai(idBaru);
    expect(selesai.status, StatusLaporan.selesai);
    final dok = (await _db.doc('laporan/$idBaru').get()).data()!;
    expect(dok['status'], 'selesai');
    expect(
      [for (final r in dok['riwayat'] as List) r['judul']],
      ['Laporan dikirim', 'Usulan diterima', 'Laporan selesai'],
    );
  });

  testWidgets('laporan perilaku tidak terlihat terlapor; bantuan tersimpan', (
    _,
  ) async {
    await _masuk('gregorian');
    final l = await _repo().kirim(
      terlaporId: _dimas,
      jenis: JenisLaporan.perilaku,
      deskripsi: 'Mengirim pesan kasar berkali-kali di chat.',
    );
    expect(l.riwayat, hasLength(2));
    await FirebaseSupportRepository(
      auth: fb.FirebaseAuth.instance,
      db: _db,
    ).kirimLaporan(
      KategoriLaporan.aplikasiError,
      'Aplikasi keluar sendiri saat membuka chat.',
    );
    await expectLater(
      FirebaseSupportRepository(
        auth: fb.FirebaseAuth.instance,
        db: _db,
      ).kirimLaporan(KategoriLaporan.akun, 'Error'),
      throwsA(isA<SupportException>()),
    );

    await _masuk('dimas');
    // Cache perangkat (tulisan Gregorian barusan) bisa terkirim dulu; server
    // menolak dan stream berakhir dengan null.
    await expectLater(
      _repo().watch(l.id, _dimas).timeout(_waktu),
      emitsThrough(isNull),
    );
    final p = await _repo().laporanku(_dimas).first;
    expect(p.items.where((v) => v.laporan.id == l.id), isEmpty);
    await fb.FirebaseAuth.instance.signOut();
  });
}
