import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/paged_notifier.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../item/data/item_providers.dart';
import '../../item/domain/item.dart';
import '../../item/domain/item_filter.dart';
import '../../item/domain/kategori.dart';

/// Filter Beranda; kembali ke default saat user berganti.
final homeFilterProvider =
    NotifierProvider<HomeFilterController, ItemFilter>(HomeFilterController.new);

class HomeFilterController extends Notifier<ItemFilter> {
  @override
  ItemFilter build() {
    ref.watch(authControllerProvider.select((u) => u?.id));
    return const ItemFilter();
  }

  void setQuery(String query) => state = state.copyWith(query: query);

  void setKategori(Kategori? kategori) =>
      state = state.copyWith(kategori: kategori);

  void applySheet({
    required ItemSort sort,
    required int? hargaMaks,
    required bool hanyaTersedia,
    bool hanyaBarter = false,
  }) =>
      state = state.copyWith(
        sort: sort,
        hargaMaks: hargaMaks,
        hanyaTersedia: hanyaTersedia,
        hanyaBarter: hanyaBarter,
      );

  void reset() => state = const ItemFilter();
}

final homeItemsProvider = pagedProvider<ItemListing>(
  (ref) {
    ref.watch(authControllerProvider.select((u) => u?.id));
    final f = ref.watch(homeFilterProvider);
    final repo = ref.watch(itemRepositoryProvider);
    return (cursor, limit) => Stream.fromFuture(
          repo.fetchItems(
            query: f.query,
            kategori: f.kategori,
            sort: f.sort,
            hargaMaks: f.hargaMaks,
            hanyaTersedia: f.hanyaTersedia,
            hanyaBarter: f.hanyaBarter,
            cursor: cursor,
            limit: limit,
          ),
        );
  },
  (l) => l.item.id,
);
