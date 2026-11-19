import '../domain/user.dart';

/// Pemetaan dokumen Firestore → model Dart (docs/firebase/model-firestore.md).
/// Murni tanpa Firebase, supaya bisa diuji tanpa emulator.

T _enum<T extends Enum>(List<T> values, Object? nama, T bawaan) =>
    values.where((v) => v.name == nama).firstOrNull ?? bawaan;

int _int(Object? v) => v is num ? v.toInt() : 0;

/// Rata-rata 2 desimal dari `totalBintang / jumlahUlasan`; rating tidak
/// disimpan di Firestore.
double ratingDari(Object? totalBintang, Object? jumlahUlasan) {
  final jumlah = _int(jumlahUlasan);
  if (jumlah == 0) return 0;
  return double.parse((_int(totalBintang) / jumlah).toStringAsFixed(2));
}

/// `users/{uid}` → [PublicUser].
PublicUser publicUserDariFirestore(String uid, Map<String, dynamic> d) =>
    PublicUser(
      id: uid,
      nama: d['nama'] as String? ?? '',
      prodi: d['prodi'] as String?,
      fakultas: d['fakultas'] as String?,
      warnaAvatar: _enum(
        WarnaAvatar.values,
        d['warnaAvatar'],
        WarnaAvatar.hijau,
      ),
      bio: d['bio'] as String?,
      statusVerifikasi: _enum(
        StatusVerifikasi.values,
        d['statusVerifikasi'],
        StatusVerifikasi.belum,
      ),
      rating: ratingDari(d['totalBintang'], d['jumlahUlasan']),
      jumlahUlasan: _int(d['jumlahUlasan']),
      jumlahBatalMendadak: _int(d['jumlahBatalMendadak']),
    );

/// `users/{uid}` + `users/{uid}/privat/akun` → [User] lengkap milik sendiri.
/// [emailAuth] dipakai bila dokumen privat belum terbaca.
User userDariFirestore(
  String uid,
  Map<String, dynamic> publik,
  Map<String, dynamic>? privat, {
  String? emailAuth,
}) {
  final p = publicUserDariFirestore(uid, publik);
  return User(
    id: uid,
    nama: p.nama,
    nim: privat?['nim'] as String? ?? '',
    email: (privat?['email'] as String? ?? emailAuth ?? '').toLowerCase(),
    fotoProfil: publik['fotoProfil'] as String?,
    fakultas: p.fakultas,
    prodi: p.prodi,
    bio: p.bio,
    warnaAvatar: p.warnaAvatar,
    statusVerifikasi: p.statusVerifikasi,
    alasanTolakKtm: publik['alasanTolakKtm'] as String?,
    rating: p.rating,
    jumlahUlasan: p.jumlahUlasan,
    jumlahBatalMendadak: p.jumlahBatalMendadak,
  );
}

/// Isi `users/{uid}` saat daftar (harus lolos `userBaruValid` di rules).
/// `dibuatPada` diisi pemanggil dengan `FieldValue.serverTimestamp()`.
Map<String, dynamic> profilBaru(String nama) => {
  'nama': nama.trim(),
  'prodi': null,
  'fakultas': null,
  'bio': null,
  'warnaAvatar': WarnaAvatar.hijau.name,
  'fotoProfil': null,
  'statusVerifikasi': StatusVerifikasi.belum.name,
  'alasanTolakKtm': null,
  'totalBintang': 0,
  'jumlahUlasan': 0,
  'ulasanTerakhir': null,
  'jumlahBatalMendadak': 0,
  'dihapusPada': null,
};
