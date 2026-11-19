import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/repository_providers.dart';
import '../domain/handover_checklist.dart';

export '../../../core/data/repository_providers.dart'
    show checklistRepositoryProvider;

/// Jeda pihak lawan menyetujui otomatis (repository palsu). `null` di test.
final checklistAutoApproveDelayProvider = Provider<Duration?>(
  (ref) => const Duration(seconds: 2),
);

/// Kunci: (sewa, tahap, barang). Barang `null` = barang utama; untuk barter
/// barang tawaran punya checklist sendiri.
final checklistProvider = StreamProvider.autoDispose
    .family<HandoverChecklist, (String, TahapChecklist, String?)>(
      (ref, key) => ref
          .watch(checklistRepositoryProvider)
          .watch(key.$1, key.$2, itemId: key.$3),
      retry: (_, _) => null,
    );
