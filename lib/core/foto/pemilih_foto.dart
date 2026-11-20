import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'penyimpan_foto.dart';

/// Mengambil foto dari kamera atau galeri. `null` = dibatalkan.
abstract interface class PemilihFoto {
  Future<FotoDipilih?> pilih(PhotoSource sumber);
}

/// image_picker sekaligus mengecilkan foto (sisi terpanjang maks. 800 px,
/// JPEG kualitas 70 → biasanya < 150 KB).
class PemilihFotoPerangkat implements PemilihFoto {
  PemilihFotoPerangkat([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  static const sisiMaks = 800.0;
  static const kualitas = 70;

  final ImagePicker _picker;

  @override
  Future<FotoDipilih?> pilih(PhotoSource sumber) async {
    final file = await _picker.pickImage(
      source: sumber == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: sisiMaks,
      maxHeight: sisiMaks,
      imageQuality: kualitas,
    );
    if (file == null) return null;
    return FotoDipilih(sumber: sumber, bytes: await file.readAsBytes());
  }
}

/// Tanpa kamera (tes widget): langsung "terpilih" tanpa isi.
class PemilihFotoSimulasi implements PemilihFoto {
  const PemilihFotoSimulasi();

  @override
  Future<FotoDipilih?> pilih(PhotoSource sumber) async =>
      FotoDipilih(sumber: sumber);
}

/// `flutter test` tidak punya plugin kamera, jadi memakai simulasi.
final pemilihFotoProvider = Provider<PemilihFoto>(
  (_) => Platform.environment['FLUTTER_TEST'] == 'true'
      ? const PemilihFotoSimulasi()
      : PemilihFotoPerangkat(),
);
