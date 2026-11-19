import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/paged_notifier.dart';
import '../../../core/data/repository_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../item/domain/item.dart';
import '../domain/booking.dart';
import '../domain/owner_stats.dart';

export '../../../core/data/repository_providers.dart'
    show bookingRepositoryProvider;

final bookingByIdProvider = FutureProvider.autoDispose
    .family<BookingDetail?, String>(
      (ref, id) => ref.watch(bookingRepositoryProvider).bookingById(id),
      retry: (_, _) => null,
    );

/// Gabungan tanggal terblokir barang pemilik & barang tawaran (barter).
final barterBlockedProvider = FutureProvider.autoDispose
    .family<List<RentangTanggal>, (String, String)>(
      (ref, k) =>
          ref.watch(bookingRepositoryProvider).blockedDatesBarter(k.$1, k.$2),
      retry: (_, _) => null,
    );

final blockedDatesProvider = FutureProvider.autoDispose
    .family<List<RentangTanggal>, String>(
      (ref, itemId) =>
          ref.watch(bookingRepositoryProvider).blockedDates(itemId),
      retry: (_, _) => null,
    );

/// Pengajuan milik user yang sedang masuk sebagai penyewa (terbaru dulu).
final myBookingsProvider = pagedProvider<BookingDetail>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    final repo = ref.watch(bookingRepositoryProvider);
    if (userId == null) return halamanKosong;
    return (cursor, limit) => Stream.fromFuture(
          repo.bookingsForRenter(userId, cursor: cursor, limit: limit),
        );
  },
  (d) => d.booking.id,
);

/// Semua sewa atas barang milik user yang sedang masuk (terbaru dulu).
final ownerBookingsProvider = pagedProvider<BookingDetail>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    final repo = ref.watch(bookingRepositoryProvider);
    if (userId == null) return halamanKosong;
    return (cursor, limit) => Stream.fromFuture(
          repo.bookingsForOwner(userId, cursor: cursor, limit: limit),
        );
  },
  (d) => d.booking.id,
);

/// Angka ringkasan (Profil, Barang Saya, badge); ikut berubah saat daftar sewa
/// dimuat ulang.
final ringkasanSewaProvider = FutureProvider.autoDispose<RingkasanSewa>(
  (ref) {
    final userId = ref.watch(authControllerProvider.select((u) => u?.id));
    if (userId == null) return const RingkasanSewa();
    ref
      ..watch(myBookingsProvider)
      ..watch(ownerBookingsProvider);
    return ref.watch(bookingRepositoryProvider).ringkasan();
  },
  retry: (_, _) => null,
);

/// Jumlah pengajuan masuk yang menunggu jawaban (badge tab Barang).
final pendingIncomingCountProvider = Provider.autoDispose<int>(
  (ref) => ref.watch(ringkasanSewaProvider).value?.pengajuanMenunggu ?? 0,
);
