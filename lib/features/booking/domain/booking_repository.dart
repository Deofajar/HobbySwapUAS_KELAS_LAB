import '../../../core/data/page.dart';
import '../../item/domain/item.dart';
import 'booking.dart';
import 'owner_stats.dart';

class BookingException implements Exception {
  const BookingException(this.message);

  static const barangSendiri = 'Ini barangmu sendiri.';
  static const pengajuanGanda =
      'Kamu sudah mengajukan tanggal ini. Tunggu jawaban pemilik dulu.';
  static const barangTidakAda = 'Barang ini sudah tidak tersedia.';
  static const barangNonaktif = 'Barang ini sedang tidak disewakan.';

  /// Alasan tolak otomatis; `Kedaluwarsa` dicocokkan persis oleh rules.
  static const autoTolak = 'Tanggal sudah diambil penyewa lain';
  static const kedaluwarsa = 'Kedaluwarsa';

  static const pengajuanTidakAda = 'Pengajuan ini sudah tidak ada.';
  static const bukanPengajuanMu = 'Ini bukan pengajuan untuk barangmu.';
  static const sudahDiproses = 'Pengajuan ini sudah diproses.';
  static const menungguPengaju =
      'Menunggu tanggapan pengaju atas barang yang kamu minta.';
  static const alasanTolakKosong = 'Tulis alasan penolakannya dulu, ya.';
  static const pengajuanTidakDitemukan = 'Pengajuan ini tidak ditemukan.';
  static const sudahDijawab =
      'Pengajuan ini sudah dijawab pemilik, jadi tidak bisa dibatalkan.';
  static const alasanBatalKosong = 'Pilih atau tulis alasannya dulu, ya.';
  static const bukanPihak = 'Kamu bukan pihak dalam sewa ini.';
  static const sudahBerlangsung =
      'Sewa yang sudah berlangsung tidak bisa dibatalkan.';
  static const tidakBisaBatal = 'Sewa ini tidak bisa dibatalkan lagi.';
  static const hanyaPemilikBayar = 'Hanya pemilik yang mencatat pembayaran.';
  static const barterTanpaBayar = 'Barter tidak memakai pembayaran.';
  static const tidakMenungguBayar = 'Sewa ini tidak menunggu pembayaran.';
  static const bayarTerkunci =
      'Pembayaran tidak bisa diubah lagi setelah serah terima.';
  static const hanyaPemilikDenda = 'Hanya pemilik barang yang mencatat denda.';
  static const dendaBukanSaatnya =
      'Denda dicatat saat pengembalian, ketika sewa sedang berlangsung.';
  static const mulaiLewat =
      'Tanggal mulai pengajuan ini sudah lewat, jadi tidak bisa disetujui.';

  // Barter
  static const tidakMenerimaBarter = 'Barang ini tidak menerima barter.';
  static const pilihBarangSendiri = 'Pilih barang aktif milikmu untuk ditukar.';
  static const bukanBarter = 'Ini bukan tawaran barter.';
  static const pilihBarangPengaju = 'Pilih barang aktif milik pengaju.';
  static const sudahDitawarkan = 'Barang itu sudah ditawarkan.';
  static const tawaranTidakAda = 'Tawaran barter ini tidak ditemukan.';
  static const tidakMenungguJawaban = 'Tawaran ini tidak menunggu jawabanmu.';

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Rentang yang diajukan bertumpuk dengan tanggal yang sudah terkunci.
class BookingConflictException extends BookingException {
  const BookingConflictException([
    super.message =
        'Ada tanggal yang sudah disewa orang lain. Pilih tanggal lain, ya.',
  ]);
}

/// Kontrak data sewa. Penyewa/pemilik = user yang sedang masuk.
/// Melempar [BookingException] (atau turunannya) bila ditolak.
abstract interface class BookingRepository {
  Future<Booking> create({
    required String itemId,
    required DateTime mulai,
    required DateTime kembali,
    String? pesan,
  });

  /// Terbaru dulu.
  Future<Page<BookingDetail>> bookingsForRenter(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  });

  /// Semua sewa atas barang milik [userId], terbaru dulu.
  Future<Page<BookingDetail>> bookingsForOwner(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  });

  /// Angka ringkasan user yang sedang masuk. Dihitung dari semua sewa, bukan
  /// hanya halaman yang sudah dimuat layar.
  Future<RingkasanSewa> ringkasan();

  /// Tanggal yang tidak bisa disewa: blokir pemilik + sewa disetujui/berlangsung.
  Future<List<RentangTanggal>> blockedDates(String itemId);

  /// Pemilik menyetujui. Pengajuan menunggu lain yang bertumpuk untuk barang
  /// yang sama otomatis ditolak; mengembalikan jumlahnya.
  Future<int> approve(String bookingId);

  Future<void> reject(String bookingId, String alasan);

  /// Penyewa membatalkan; hanya untuk status menunggu.
  Future<void> cancel(String bookingId);

  /// Penyewa atau pemilik membatalkan sewa yang sudah disetujui ([alasan]
  /// wajib). Hari H tercatat sebagai pembatalan mendadak; sewa berlangsung
  /// tidak bisa dibatalkan. Tanggalnya kembali terbuka.
  Future<void> batalkanSewa(String bookingId, String alasan);

  /// Pemilik mencatat pembayaran COD (checklist awal).
  Future<Booking> catatPembayaran(
    String bookingId, {
    required MetodeBayar metode,
    required bool diterima,
  });

  /// Pemilik barang mengonfirmasi denda keterlambatan diterima (checklist
  /// akhir). Untuk barter, [itemId] = barang tawaran → dicatat pengaju.
  Future<Booking> catatDenda(
    String bookingId, {
    required bool diterima,
    String? itemId,
  });

  // Barter (M11): tukar pinjam sementara tanpa uang.

  /// Pengaju menawarkan [itemTawaranId] (miliknya) untuk dipinjam pemilik
  /// [itemId] pada tanggal yang sama.
  Future<Booking> createBarter({
    required String itemId,
    required String itemTawaranId,
    required DateTime mulai,
    required DateTime kembali,
    String? pesan,
  });

  /// Pemilik meminta barang lain milik pengaju; pengajuan kembali menunggu
  /// tanggapan pengaju.
  Future<Booking> counterBarter(String bookingId, String itemTawaranBaruId);

  /// Pengaju menyetujui barang yang diminta pemilik → barter disepakati.
  Future<Booking> setujuiCounter(String bookingId);

  /// Gabungan tanggal terblokir kedua barang (tanggal barter harus kosong
  /// di keduanya).
  Future<List<RentangTanggal>> blockedDatesBarter(
    String itemId,
    String itemTawaranId,
  );

  /// Detail satu sewa (untuk checklist & rating); `null` bila tidak ada.
  Future<BookingDetail?> bookingById(String bookingId);
}
