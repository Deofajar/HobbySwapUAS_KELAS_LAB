import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/repository_providers.dart';
import '../../ai/domain/ai_repository.dart';

export '../../ai/domain/ai_repository.dart' show perluCekPenipuan;

/// Alasan singkat bila AI menilai [teks] mencurigakan; `null` = aman / AI mati.
final peringatanPenipuanProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, teks) async {
      final ai = ref.watch(aiRepositoryProvider);
      if (!ai.aktif || !perluCekPenipuan(teks)) return null;
      try {
        final alasan = await ai.periksaPenipuan(teks);
        ref.keepAlive();
        return alasan;
      } on AiException {
        return null;
      }
    });
