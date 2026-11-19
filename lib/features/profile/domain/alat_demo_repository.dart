/// Alat pengembang yang hanya berarti untuk data contoh. Provider-nya `null`
/// saat aplikasi memakai API sungguhan, sehingga menunya tidak tampil.
abstract interface class AlatDemoRepository {
  /// Mengembalikan semua data contoh ke awal.
  Future<void> resetDataContoh();

  /// Permintaan barang berikutnya gagal sekali (uji state error).
  void gagalkanMuatBerikutnya();

  /// Token dari "tautan reset" untuk [email]; pengganti email sungguhan.
  String? tokenReset(String email);
}
