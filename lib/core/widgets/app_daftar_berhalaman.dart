import 'package:flutter/material.dart' hide Page;

import '../data/paged_notifier.dart';
import '../theme/app_spacing.dart';

/// Membungkus daftar berhalaman: saat digulir mendekati ujung, halaman
/// berikutnya dimuat. Selama tidak memuat, tidak mengubah tampilan sama sekali.
class AppDaftarBerhalaman extends StatelessWidget {
  const AppDaftarBerhalaman({
    super.key,
    required this.notifier,
    required this.child,
    this.indikatorDiAtas = false,
  });

  /// `null` = daftar belum siap (mis. pemiliknya masih dimuat).
  final PagedNotifier<dynamic>? notifier;
  final Widget child;

  /// Ruang obrolan: pesan lama dimuat di bagian atas.
  final bool indikatorDiAtas;

  void _cek(ScrollMetrics m, int depth) {
    if (depth != 0 || m.axis != Axis.vertical) return;
    if (m.extentAfter < AppSizes.muatLagiAmbang) notifier?.muatLagi();
  }

  @override
  Widget build(BuildContext context) {
    final indikator = notifier == null
        ? const SizedBox.shrink()
        : ValueListenableBuilder<bool>(
            valueListenable: notifier!.sedangMuat,
            builder: (context, muat, _) => muat
                ? Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Semantics(
                      label: 'Memuat lagi',
                      child: const SizedBox.square(
                        dimension: AppSizes.iconMd,
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          );

    return Column(
      children: [
        if (indikatorDiAtas) indikator,
        Expanded(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) {
              _cek(n.metrics, n.depth);
              return false;
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                _cek(n.metrics, n.depth);
                return false;
              },
              child: child,
            ),
          ),
        ),
        if (!indikatorDiAtas) indikator,
      ],
    );
  }
}
