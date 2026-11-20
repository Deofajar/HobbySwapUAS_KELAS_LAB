import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repository_providers.dart';

/// Foto dari penanda [PenyimpanFoto] (`foto://`, `memori://`, ...). Selama
/// dimuat, bila gagal, atau bila penandanya simulasi, [pengganti] yang tampil.
class AppFoto extends ConsumerWidget {
  const AppFoto(
    this.fotoRef, {
    super.key,
    required this.pengganti,
    this.fit = BoxFit.cover,
    this.semanticLabel,
  });

  final String? fotoRef;
  final Widget pengganti;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = fotoRef;
    final gambar = r == null
        ? null
        : ref.watch(penyimpanFotoProvider).gambar(r);
    if (gambar == null) return pengganti;
    return Image(
      image: gambar,
      fit: fit,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      gaplessPlayback: true,
      frameBuilder: (_, child, frame, sinkron) =>
          frame == null && !sinkron ? pengganti : child,
      errorBuilder: (_, _, _) => pengganti,
    );
  }
}
