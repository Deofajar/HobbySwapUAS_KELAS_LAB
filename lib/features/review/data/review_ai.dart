import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/repository_providers.dart';
import '../../ai/domain/ai_repository.dart';
import '../domain/review.dart';
import 'review_providers.dart';

/// Minimal ulasan sebelum diringkas; di bawah ini cukup dibaca langsung.
const minimalUlasanDiringkas = 3;

/// Ringkasan AI 1–2 kalimat atas ulasan penyewa untuk seorang pemilik.
/// `null` = AI mati, ulasan terlalu sedikit, atau AI gagal (bagian disembunyikan).
/// Hasil disimpan selama sesi agar token tidak terpakai ulang.
final ringkasanUlasanProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, ownerId) async {
      final ai = ref.watch(aiRepositoryProvider);
      if (!ai.aktif) return null;
      final semua = await ref.watch(reviewsForUserProvider(ownerId).future);
      final ulasan = [
        for (final d in semua)
          if (d.review.peran == PeranUlasan.penyewaMenilaiPemilik) d.review,
      ];
      if (ulasan.length < minimalUlasanDiringkas) return null;

      try {
        final ringkasan = await ai.ringkasUlasan(ulasan);
        ref.keepAlive();
        return ringkasan;
      } on AiException {
        return null;
      }
    });
