import 'dart:convert';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../constants/app_strings.dart';
import '../firebase/firebase_error_mapper.dart';
import 'penyimpan_foto.dart';

/// Foto sebagai base64 di Firestore (keputusan foto B7a opsi B, tanpa
/// Firebase Storage):
/// - umum: `fotos/{id}` {pemilikId, tujuan, data, dibuatPada} → `foto://{id}`;
/// - KTM/selfie: `fotoPrivat/{uid}/foto/{id}` {jenis, data, dibuatPada} →
///   `fotoPrivat://{uid}/{id}`.
///
/// Foto sudah dikecilkan saat dipilih (maks. 800 px, kualitas 70); batas
/// [maksBase64] menjaga dokumen jauh di bawah 1 MiB dan sama dengan rules.
class PenyimpanFotoFirestore implements PenyimpanFoto {
  PenyimpanFotoFirestore({required this._auth, required this._db});

  static const maksBase64 = 450000;
  static const _umum = 'foto://';
  static const _privat = 'fotoPrivat://';

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;

  @override
  Future<String> unggah(FotoDipilih foto, {required TujuanFoto tujuan}) =>
      lewatFirebase(() async {
        final uid = _auth.currentUser?.uid;
        if (uid == null) throw const FotoException(AppTeks.sesiHabis);
        final bytes = foto.bytes;
        if (bytes == null || bytes.isEmpty) {
          throw const FotoException(FotoException.belumTerbaca);
        }
        final data = base64Encode(bytes);
        if (data.length > maksBase64) {
          throw const FotoException(FotoException.terlaluBesar);
        }
        if (tujuan.privat) {
          final ref = await _db.collection('fotoPrivat/$uid/foto').add({
            'jenis': tujuan.name,
            'data': data,
            'dibuatPada': FieldValue.serverTimestamp(),
          });
          return '$_privat$uid/${ref.id}';
        }
        final ref = await _db.collection('fotos').add({
          'pemilikId': uid,
          'tujuan': tujuan.name,
          'data': data,
          'dibuatPada': FieldValue.serverTimestamp(),
        });
        return '$_umum${ref.id}';
      }, FotoException.new);

  /// Path dokumen untuk penanda [ref]; `null` bila bukan foto Firestore
  /// (mis. `simulasi://` dari data contoh).
  static String? pathDari(String ref) {
    if (ref.startsWith(_umum)) {
      final id = ref.substring(_umum.length);
      return id.isEmpty || id.contains('/') ? null : 'fotos/$id';
    }
    if (ref.startsWith(_privat)) {
      final bagian = ref.substring(_privat.length).split('/');
      if (bagian.length != 2 || bagian.any((b) => b.isEmpty)) return null;
      return 'fotoPrivat/${bagian[0]}/foto/${bagian[1]}';
    }
    return null;
  }

  @override
  ImageProvider? gambar(String ref) => switch (pathDari(ref)) {
    final path? => FotoFirestore(_db, path),
    null => null,
  };
}

/// [ImageProvider] yang membaca satu dokumen foto base64. Kuncinya path
/// dokumen, jadi foto yang sama memakai cache gambar Flutter.
@immutable
class FotoFirestore extends ImageProvider<FotoFirestore> {
  const FotoFirestore(this._db, this.path);

  final FirebaseFirestore _db;
  final String path;

  @override
  Future<FotoFirestore> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    FotoFirestore key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _muat(decode),
    scale: 1,
    debugLabel: path,
  );

  Future<ui.Codec> _muat(ImageDecoderCallback decode) async {
    final data = (await _db.doc(path).get()).data()?['data'];
    if (data is! String) throw StateError('Foto $path tidak ada.');
    return decode(await ui.ImmutableBuffer.fromUint8List(base64Decode(data)));
  }

  @override
  bool operator ==(Object other) =>
      other is FotoFirestore && other.path == path;

  @override
  int get hashCode => path.hashCode;
}
