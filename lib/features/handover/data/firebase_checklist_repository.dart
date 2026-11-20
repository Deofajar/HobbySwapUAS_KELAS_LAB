import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/kejadian_writer.dart';
import '../../../core/firebase/tanggal_wib.dart';
import '../../../core/firebase/transaksi_aman.dart';
import '../../activity/domain/notification_item.dart';
import '../../booking/domain/booking.dart';
import '../../chat/domain/chat_message.dart';
import '../../item/domain/kategori.dart';
import '../domain/checklist_repository.dart';
import '../domain/handover_checklist.dart';
import 'firebase_checklist_mapper.dart';

/// Sewa + barang yang dicek + pemilik & peminjam barang itu. Barang tawaran
/// barter: pemilik = pengaju, peminjam = pemilik barang utama.
typedef _Konteks = ({
  Map<String, dynamic> booking,
  String itemUtamaId,
  String barangId,
  String pemilik,
  String peminjam,
  Kategori kategori,
  String judul,
});

/// [ChecklistRepository] di `bookings/{id}/checklists/{tahap}_{itemId}`.
/// Persetujuan terakhir tahap itu sekaligus mengubah status sewa dan status
/// barang dalam satu transaksi (rules `mulaiBerlangsung`/`selesai` +
/// `ubahStatusPinjam`).
class FirebaseChecklistRepository implements ChecklistRepository {
  FirebaseChecklistRepository({
    required this._auth,
    required this._db,
    required this._kejadian,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final KejadianWriter _kejadian;
  final DateTime Function() _now;

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const ChecklistException(AppTeks.sesiHabis);
    return uid;
  }

  Future<T> _jalan<T>(Future<T> Function() aksi) =>
      lewatFirebase(aksi, ChecklistException.new);

  DocumentReference<Map<String, dynamic>> _ref(
    String bookingId,
    TahapChecklist tahap,
    String itemId,
  ) => _db.doc('bookings/$bookingId/checklists/${idChecklist(tahap, itemId)}');

  Future<_Konteks> _konteks(String bookingId, String? itemId) async {
    final b = (await _db.doc('bookings/$bookingId').get()).data();
    if (b == null) throw const ChecklistException(AppTeks.sewaTidakDitemukan);
    final utama = b['itemId'] as String;
    final barangId = itemId ?? utama;
    final String pemilik;
    final String peminjam;
    if (barangId == utama) {
      (pemilik, peminjam) = (
        b['pemilikId'] as String,
        b['penyewaId'] as String,
      );
    } else if (b['jenis'] == JenisTransaksi.barter.name &&
        barangId == b['itemTawaranId']) {
      (pemilik, peminjam) = (
        b['penyewaId'] as String,
        b['pemilikId'] as String,
      );
    } else {
      throw const ChecklistException(ChecklistException.bukanBarangSewa);
    }
    final item = (await _db.doc('items/$barangId').get()).data() ?? const {};
    return (
      booking: b,
      itemUtamaId: utama,
      barangId: barangId,
      pemilik: pemilik,
      peminjam: peminjam,
      kategori:
          Kategori.values
              .where((k) => k.name == item['kategori'])
              .firstOrNull ??
          Kategori.lainnya,
      judul: item['judul'] as String? ?? 'barang',
    );
  }

  /// Dokumen checklist; dibuat dari template bila belum ada dan tahapnya
  /// terbuka. Bila tahap belum terbuka, template ditampilkan tanpa disimpan.
  Future<HandoverChecklist> _ambil(
    String bookingId,
    TahapChecklist tahap,
    _Konteks k,
  ) async {
    final ref = _ref(bookingId, tahap, k.barangId);
    final ada = (await ref.get()).data();
    if (ada != null) {
      return checklistDariFirestore(bookingId, ada, k.itemUtamaId);
    }
    final baru = checklistBaru(
      tahap: tahap,
      itemId: k.barangId,
      pemilikBarangId: k.pemilik,
      peminjamId: k.peminjam,
      kategori: k.kategori,
    );
    if (!tahapTerbuka(k.booking, tahap)) {
      return checklistDariFirestore(bookingId, baru, k.itemUtamaId);
    }
    final data = await transaksiAman(_db, (tx) async {
      final lagi = (await tx.get(ref)).data();
      if (lagi != null) return lagi;
      tx.set(ref, baru);
      return baru;
    });
    return checklistDariFirestore(bookingId, data, k.itemUtamaId);
  }

  @override
  Future<HandoverChecklist> get(
    String bookingId,
    TahapChecklist tahap, {
    String? itemId,
  }) => _jalan(() async {
    final k = await _konteks(bookingId, itemId);
    return _ambil(bookingId, tahap, k);
  });

  @override
  Stream<HandoverChecklist> watch(
    String bookingId,
    TahapChecklist tahap, {
    String? itemId,
  }) async* {
    final k = await _jalan(() => _konteks(bookingId, itemId));
    yield await _jalan(() => _ambil(bookingId, tahap, k));
    yield* lewatFirebaseStream(
      _ref(bookingId, tahap, k.barangId)
          .snapshots()
          .where((s) => s.exists)
          .map(
            (s) => checklistDariFirestore(bookingId, s.data()!, k.itemUtamaId),
          ),
      ChecklistException.new,
    );
  }

  @override
  Future<HandoverChecklist> save(HandoverChecklist checklist) =>
      _jalan(() async {
        final uid = _uid();
        final k = await _konteks(checklist.bookingId, checklist.itemId);
        if (uid != k.pemilik && uid != k.peminjam) {
          throw const ChecklistException(ChecklistException.bukanPihak);
        }
        if (!tahapTerbuka(k.booking, checklist.tahap)) {
          throw ChecklistException(
            checklist.tahap == TahapChecklist.awal
                ? ChecklistException.awalBelumTerbuka
                : ChecklistException.akhirBelumTerbuka,
          );
        }
        final current = await _ambil(checklist.bookingId, checklist.tahap, k);
        if (current.selesai) {
          throw const ChecklistException(ChecklistException.sudahDisetujui);
        }
        if (!isiChecklistBerubah(current, checklist)) return current;

        final catatan = checklist.catatan?.trim();
        // Rules: mengubah isi selalu membatalkan semua persetujuan.
        await _ref(checklist.bookingId, checklist.tahap, k.barangId).update({
          'daftarKondisi': kondisiKeFirestore(checklist.daftarKondisi),
          'catatan': catatan == null || catatan.isEmpty ? null : catatan,
          'disetujuiPemilik': false,
          'disetujuiPenyewa': false,
          'disetujuiPemilikPada': null,
          'disetujuiPenyewaPada': null,
        });

        final akhir = checklist.tahap == TahapChecklist.akhir;
        for (final (batal, pihak) in [
          (current.disetujuiPemilik, k.pemilik),
          (current.disetujuiPenyewa, k.peminjam),
        ]) {
          if (!batal || pihak == uid) continue;
          await _kejadian.catat(
            pemicuId: uid,
            lawanId: pihak,
            itemId: k.itemUtamaId,
            bookingId: checklist.bookingId,
            tipe: TipeNotifikasi.giliranChecklist,
            judul: ChecklistException.diubah,
            isi:
                'Isi checklist ${akhir ? 'pengembalian' : 'ambil barang'} '
                '${k.judul} berubah setelah kamu menyetujui.',
            tautan: _tautan(checklist.bookingId, akhir),
          );
        }
        return current.copyWith(
          daftarKondisi: checklist.daftarKondisi,
          catatan: catatan == null || catatan.isEmpty ? null : catatan,
          disetujuiPemilik: false,
          disetujuiPenyewa: false,
          disetujuiPemilikPada: null,
          disetujuiPenyewaPada: null,
        );
      });

  String _tautan(String bookingId, bool akhir) =>
      '/sewa/$bookingId/checklist${akhir ? '?tahap=akhir' : ''}';

  @override
  Future<HandoverChecklist> approve(
    String bookingId,
    TahapChecklist tahap,
    String userId, {
    String? itemId,
  }) => _jalan(() async {
    final uid = _uid();
    final k = await _konteks(bookingId, itemId);
    final sebagaiPemilik = uid == k.pemilik;
    if (userId != uid || (!sebagaiPemilik && uid != k.peminjam)) {
      throw const ChecklistException(ChecklistException.bukanPihak);
    }
    await _ambil(bookingId, tahap, k);

    final bookingRef = _db.doc('bookings/$bookingId');
    final hasil = await transaksiAman(_db, (tx) async {
      // 1. Semua baca dulu: sewa, checklist tahap ini (dua untuk barter).
      final b = (await tx.get(bookingRef)).data()!;
      final barangIds = [
        b['itemId'] as String,
        if (b['jenis'] == JenisTransaksi.barter.name)
          b['itemTawaranId'] as String,
      ];
      final cls = {
        for (final id in barangIds)
          id: (await tx.get(_ref(bookingId, tahap, id))).data(),
      };

      // 2. Periksa.
      if (!tahapTerbuka(b, tahap)) {
        throw ChecklistException(
          tahap == TahapChecklist.awal
              ? ChecklistException.awalBelumTerbuka
              : ChecklistException.akhirBelumTerbuka,
        );
      }
      final data = cls[k.barangId];
      if (data == null) {
        throw const ChecklistException(AppTeks.sewaTidakDitemukan);
      }
      final current = checklistDariFirestore(bookingId, data, k.itemUtamaId);
      final sudah = sebagaiPemilik
          ? current.disetujuiPemilik
          : current.disetujuiPenyewa;
      if (current.selesai || sudah) {
        return (checklist: current, beres: false, baru: false, booking: b);
      }
      final masalah = periksaChecklist(current);
      if (masalah.isNotEmpty) throw ChecklistException(masalah.first);
      if (sebagaiPemilik) {
        final syarat = syaratPemilikChecklist(
          b,
          tahap,
          tawaran: k.barangId != k.itemUtamaId,
          hariIni: hariIniWib(_now()),
        );
        if (syarat != null) throw ChecklistException(syarat);
      }

      // 3. Tulis persetujuan; bila semua checklist tahap ini beres, pindah
      //    status sewa dan status barang di commit yang sama.
      final waktu = _now();
      final updated = sebagaiPemilik
          ? current.copyWith(
              disetujuiPemilik: true,
              disetujuiPemilikPada: waktu,
            )
          : current.copyWith(
              disetujuiPenyewa: true,
              disetujuiPenyewaPada: waktu,
            );
      tx.update(
        _ref(bookingId, tahap, k.barangId),
        sebagaiPemilik
            ? {
                'disetujuiPemilik': true,
                'disetujuiPemilikPada': FieldValue.serverTimestamp(),
              }
            : {
                'disetujuiPenyewa': true,
                'disetujuiPenyewaPada': FieldValue.serverTimestamp(),
              },
      );
      final beres = barangIds.every(
        (id) => id == k.barangId
            ? updated.selesai
            : cls[id]?['disetujuiPemilik'] == true &&
                  cls[id]?['disetujuiPenyewa'] == true,
      );
      if (beres) {
        final akhir = tahap == TahapChecklist.akhir;
        tx.update(bookingRef, {
          'status':
              (akhir ? StatusBooking.selesai : StatusBooking.berlangsung).name,
          akhir ? 'selesaiPada' : 'berlangsungPada':
              FieldValue.serverTimestamp(),
        });
        for (final id in barangIds) {
          tx.update(
            _db.doc('items/$id'),
            akhir
                ? {
                    'sedangDipinjam': null,
                    'dipinjamSampai': null,
                    'dipinjamJenis': null,
                    'jumlahDisewa': FieldValue.increment(1),
                    'transaksiTerakhir': bookingId,
                  }
                : {
                    'sedangDipinjam': bookingId,
                    'dipinjamSampai': b['kembali'],
                    'dipinjamJenis': b['jenis'],
                    'transaksiTerakhir': bookingId,
                  },
          );
        }
      }
      return (checklist: updated, beres: beres, baru: true, booking: b);
    });

    // 4. Setelah transaksi: giliran lawan, atau pesan sistem bila beres.
    final akhir = tahap == TahapChecklist.akhir;
    final b = hasil.booking;
    if (hasil.beres) {
      await _kejadian.catat(
        pemicuId: uid,
        lawanId:
            (uid == b['pemilikId'] ? b['penyewaId'] : b['pemilikId']) as String,
        itemId: k.itemUtamaId,
        bookingId: bookingId,
        kejadian: akhir ? KejadianSewa.pengembalian : KejadianSewa.serahTerima,
      );
    } else if (hasil.baru && !hasil.checklist.selesai) {
      await _kejadian.catat(
        pemicuId: uid,
        lawanId: sebagaiPemilik ? k.peminjam : k.pemilik,
        itemId: k.itemUtamaId,
        bookingId: bookingId,
        tipe: TipeNotifikasi.giliranChecklist,
        judul: 'Giliranmu konfirmasi serah terima',
        isi:
            '${sebagaiPemilik ? 'Pemilik' : 'Peminjam'} sudah menyetujui '
            'checklist ${akhir ? 'pengembalian' : 'ambil barang'} ${k.judul}.',
        tautan: _tautan(bookingId, akhir),
      );
    }
    return hasil.checklist;
  });
}
