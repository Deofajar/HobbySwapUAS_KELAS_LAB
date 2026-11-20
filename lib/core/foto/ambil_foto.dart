import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_strings.dart';
import '../data/repository_providers.dart';
import '../widgets/app_bottom_sheet.dart';
import 'pemilih_foto.dart';
import 'penyimpan_foto.dart';

/// Pilihan di lembar foto.
enum PilihanFoto { kamera, galeri, hapus }

/// Lembar "Ambil foto / Pilih dari galeri / (Hapus foto)".
Future<PilihanFoto?> pilihSumberFoto(
  BuildContext context, {
  required String judul,
  bool bisaHapus = false,
}) => showAppBottomSheet<PilihanFoto>(
  context,
  builder: (sheet) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppSheetTitle(judul),
      AppSheetAction(
        icon: Icons.photo_camera_outlined,
        label: 'Ambil foto',
        onTap: () => Navigator.pop(sheet, PilihanFoto.kamera),
      ),
      AppSheetAction(
        icon: Icons.photo_library_outlined,
        label: 'Pilih dari galeri',
        onTap: () => Navigator.pop(sheet, PilihanFoto.galeri),
      ),
      if (bisaHapus)
        AppSheetAction(
          icon: Icons.delete_outline_rounded,
          label: 'Hapus foto',
          destructive: true,
          onTap: () => Navigator.pop(sheet, PilihanFoto.hapus),
        ),
    ],
  ),
);

/// Hasil [pilihDanUnggahFoto].
sealed class HasilFoto {
  const HasilFoto();
}

class FotoBatal extends HasilFoto {
  const FotoBatal();
}

class FotoDihapus extends HasilFoto {
  const FotoDihapus();
}

class FotoTerunggah extends HasilFoto {
  const FotoTerunggah(this.ref);

  final String ref;
}

/// Lembar sumber → kamera/galeri (sudah dikecilkan) → unggah. Kegagalan
/// ditampilkan sebagai snackbar dan dianggap batal.
Future<HasilFoto> pilihDanUnggahFoto(
  BuildContext context,
  WidgetRef ref, {
  required String judul,
  required TujuanFoto tujuan,
  bool bisaHapus = false,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final pilihan = await pilihSumberFoto(
    context,
    judul: judul,
    bisaHapus: bisaHapus,
  );
  if (pilihan == null) return const FotoBatal();
  if (pilihan == PilihanFoto.hapus) return const FotoDihapus();
  try {
    final foto = await ref
        .read(pemilihFotoProvider)
        .pilih(
          pilihan == PilihanFoto.kamera
              ? PhotoSource.camera
              : PhotoSource.gallery,
        );
    if (foto == null) return const FotoBatal();
    final hasil = await ref
        .read(penyimpanFotoProvider)
        .unggah(foto, tujuan: tujuan);
    return FotoTerunggah(hasil);
  } on FotoException catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger?.showSnackBar(
      const SnackBar(content: Text(AppTeks.koneksiPutus)),
    );
  }
  return const FotoBatal();
}
