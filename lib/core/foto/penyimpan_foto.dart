import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../../features/verification/domain/verification_repository.dart';

export '../../features/verification/domain/verification_repository.dart'
    show PhotoSource;

/// Untuk apa foto diunggah. KTM & selfie disimpan privat (hanya pemilik dan
/// admin yang bisa membaca).
enum TujuanFoto {
  barang,
  checklist,
  pesan,
  laporan,
  ktm,
  selfie;

  bool get privat => this == ktm || this == selfie;
}

/// Foto yang sudah dipilih dari kamera/galeri dan dikecilkan. [bytes] `null`
/// = pilihan simulasi (tes widget, tanpa plugin kamera).
@immutable
class FotoDipilih {
  const FotoDipilih({required this.sumber, this.bytes});

  final PhotoSource sumber;
  final Uint8List? bytes;
}

class FotoException implements Exception {
  const FotoException(this.message);

  static const terlaluBesar = 'Fotonya terlalu besar. Coba foto lain, ya.';
  static const belumTerbaca = 'Fotonya belum terbaca. Coba pilih lagi, ya.';

  final String message;

  @override
  String toString() => message;
}

/// Tempat foto disimpan. [unggah] mengembalikan penanda (ref) yang dicatat di
/// dokumen lain (barang, checklist, pesan, laporan, verifikasi); [gambar]
/// mengubah penanda itu menjadi gambar, atau `null` bila tidak ada fotonya
/// (layar memakai ubin pengganti).
abstract interface class PenyimpanFoto {
  Future<String> unggah(FotoDipilih foto, {required TujuanFoto tujuan});

  ImageProvider? gambar(String ref);
}

/// Untuk data contoh: foto yang benar-benar dipilih disimpan di memori
/// (`memori://`), pilihan simulasi menjadi penanda `simulasi://`.
class PenyimpanFotoSimulasi implements PenyimpanFoto {
  PenyimpanFotoSimulasi();

  final _memori = <String, Uint8List>{};
  var _seq = 0;

  @override
  Future<String> unggah(FotoDipilih foto, {required TujuanFoto tujuan}) async {
    final n = ++_seq;
    final bytes = foto.bytes;
    if (bytes == null) {
      return 'simulasi://${tujuan.name}/${foto.sumber.name}/$n';
    }
    final ref = 'memori://${tujuan.name}/$n';
    _memori[ref] = bytes;
    return ref;
  }

  @override
  ImageProvider? gambar(String ref) => switch (_memori[ref]) {
    final bytes? => MemoryImage(bytes),
    null => null,
  };
}
