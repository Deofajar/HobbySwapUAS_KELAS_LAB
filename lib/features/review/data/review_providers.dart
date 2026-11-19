import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/page.dart';
import '../../../core/data/paged_notifier.dart';
import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/review.dart';

export '../../../core/data/repository_providers.dart'
    show reviewRepositoryProvider;

/// Ulasan yang diterima user (terbaru dulu).
final reviewsForUserProvider = pagedFamily<ReviewDetail, String>(
  (ref, userId) {
    final repo = ref.watch(reviewRepositoryProvider);
    return (cursor, limit) => Stream.fromFuture(
          repo.reviewsFor(userId, cursor: cursor, limit: limit),
        );
  },
  (d) => d.review.id,
);

/// Id sewa yang sudah dinilai user yang sedang masuk.
final myReviewedBookingIdsProvider = FutureProvider.autoDispose<Set<String>>((
  ref,
) async {
  final userId = ref.watch(authControllerProvider.select((u) => u?.id));
  if (userId == null) return const {};
  final repo = ref.watch(reviewRepositoryProvider);
  final reviews =
      await semuaHalaman((cursor) => repo.reviewsBy(userId, cursor: cursor));
  return {for (final r in reviews) r.bookingId};
}, retry: (_, _) => null);
