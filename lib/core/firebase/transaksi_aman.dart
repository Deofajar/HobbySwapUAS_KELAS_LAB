import 'package:cloud_firestore/cloud_firestore.dart';

/// `runTransaction` yang meneruskan exception aplikasi (mis.
/// `BookingException`) dari [aksi] apa adanya. Error yang dilempar langsung
/// dari handler bisa kalah cepat dengan error native ("unknown") di plugin,
/// jadi disimpan dulu dan transaksi diakhiri tanpa tulisan.
Future<T> transaksiAman<T>(
  FirebaseFirestore db,
  Future<T> Function(Transaction tx) aksi,
) async {
  Exception? gagal;
  final hasil = await db.runTransaction<T?>((tx) async {
    try {
      return await aksi(tx);
    } on FirebaseException {
      rethrow;
    } on Exception catch (e) {
      gagal = e;
      return null;
    }
  });
  if (gagal case final e?) throw e;
  return hasil as T;
}
