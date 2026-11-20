import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../domain/support_repository.dart';

/// [SupportRepository] di `supportTickets/{id}`: hanya bisa dibuat pengguna
/// dan dibaca admin (lewat Console).
class FirebaseSupportRepository implements SupportRepository {
  FirebaseSupportRepository({required this._auth, required this._db});

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;

  @override
  Future<void> kirimLaporan(KategoriLaporan kategori, String deskripsi) =>
      lewatFirebase(() async {
        final uid = _auth.currentUser?.uid;
        if (uid == null) throw const SupportException(AppTeks.sesiHabis);
        final teks = deskripsi.trim();
        if (teks.length < 10 || teks.length > 1000) {
          throw const SupportException(SupportException.panjangDeskripsi);
        }
        await _db.collection('supportTickets').add({
          'userId': uid,
          'kategori': kategori.name,
          'deskripsi': teks,
          'dibuatPada': FieldValue.serverTimestamp(),
        });
      }, SupportException.new);
}
