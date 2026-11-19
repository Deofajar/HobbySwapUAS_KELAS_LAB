import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/repository_providers.dart';
import '../../ai/domain/ai_repository.dart';
import '../../item/data/item_providers.dart';

/// Barang milikku yang paling cocok ditawarkan untuk barter barang [targetId].
/// `null` = AI mati, pilihan kurang dari 2, atau AI gagal (saran disembunyikan).
final saranBarterProvider = FutureProvider.autoDispose
    .family<SaranBarter?, String>((ref, targetId) async {
      final ai = ref.watch(aiRepositoryProvider);
      if (!ai.aktif) return null;
      final target = (await ref.watch(itemByIdProvider(targetId).future))?.item;
      final milikku = [
        for (final l in await ref.watch(myItemsProvider.future))
          if (l.item.aktif) l.item,
      ];
      if (target == null || milikku.length < 2) return null;

      try {
        final saran = await ai.saranBarter(target, milikku);
        ref.keepAlive();
        return saran;
      } on AiException {
        return null;
      }
    });
