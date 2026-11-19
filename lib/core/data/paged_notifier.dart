import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show AsyncNotifierProviderFamily;

import 'page.dart';

/// Ukuran halaman layar daftar (di-override di test paging).
final ukuranHalamanProvider = Provider<int>((_) => ukuranHalamanBawaan);

/// Mengambil satu halaman. Sumber Future dibungkus `Stream.fromFuture`.
typedef SumberHalaman<T> = Stream<Page<T>> Function(String? cursor, int limit);

/// Sumber kosong (mis. belum ada user yang masuk).
Stream<Page<T>> halamanKosong<T>(String? cursor, int limit) =>
    Stream.value(Page<T>(items: <T>[]));

/// Daftar berhalaman: state-nya tetap `List<T>` (semua item yang sudah dimuat),
/// jadi layar memakainya seperti provider daftar biasa, lalu memanggil
/// [muatLagi] saat digulir ke bawah.
///
/// Halaman pertama tetap didengarkan, sehingga sumber realtime (pesan,
/// laporan) terus memperbarui daftar.
class PagedNotifier<T> extends AsyncNotifier<List<T>> {
  PagedNotifier(this._sumber, this._kunci, {this.terbaruDiAkhir = false});

  final SumberHalaman<T> Function(Ref ref) _sumber;
  final Object Function(T item) _kunci;

  /// `true` = halaman lanjutan berisi item lebih lama yang tampil sebelum
  /// halaman pertama (pesan di ruang obrolan).
  final bool terbaruDiAkhir;

  /// Sedang memuat halaman berikutnya (untuk indikator di ujung daftar).
  final sedangMuat = ValueNotifier<bool>(false);

  late SumberHalaman<T> _ambil;
  late int _limit;
  List<T> _pertama = const [];
  List<T> _lanjutan = const [];
  String? _cursor;

  bool get adaLagi => _cursor != null;

  List<T> _gabung() {
    final terlihat = <Object>{};
    final urut = terbaruDiAkhir
        ? [..._lanjutan, ..._pertama]
        : [..._pertama, ..._lanjutan];
    return [
      for (final item in urut)
        if (terlihat.add(_kunci(item))) item,
    ];
  }

  @override
  Future<List<T>> build() {
    _ambil = _sumber(ref);
    _limit = ref.watch(ukuranHalamanProvider);
    _pertama = const [];
    _lanjutan = const [];
    _cursor = null;
    final selesai = Completer<List<T>>();
    final langganan = _ambil(null, _limit).listen(
      (halaman) {
        // Item baru menggeser halaman pertama: yang tergeser tetap ditampilkan.
        if (_lanjutan.isNotEmpty) {
          final tersisa = {for (final i in halaman.items) _kunci(i)};
          final tergeser = _pertama.where((i) => !tersisa.contains(_kunci(i)));
          _lanjutan = terbaruDiAkhir
              ? [..._lanjutan, ...tergeser]
              : [...tergeser, ..._lanjutan];
        }
        _pertama = halaman.items;
        if (_lanjutan.isEmpty) _cursor = halaman.nextCursor;
        if (selesai.isCompleted) {
          state = AsyncData(_gabung());
        } else {
          selesai.complete(_gabung());
        }
      },
      onError: (Object e, StackTrace st) {
        if (selesai.isCompleted) {
          state = AsyncError(e, st);
        } else {
          selesai.completeError(e, st);
        }
      },
    );
    ref.onDispose(langganan.cancel);
    return selesai.future;
  }

  /// Memuat halaman berikutnya bila ada. Kegagalan tidak membuang daftar yang
  /// sudah tampil; gulir berikutnya mencoba lagi.
  Future<void> muatLagi() async {
    final cursor = _cursor;
    if (cursor == null || sedangMuat.value || !state.hasValue) return;
    sedangMuat.value = true;
    try {
      final halaman = await _ambil(cursor, _limit).first;
      if (!ref.mounted) return;
      _lanjutan = terbaruDiAkhir
          ? [...halaman.items, ..._lanjutan]
          : [..._lanjutan, ...halaman.items];
      _cursor = halaman.nextCursor;
      state = AsyncData(_gabung());
    } catch (e) {
      debugPrint('Gagal memuat halaman berikutnya: $e');
    } finally {
      sedangMuat.value = false;
    }
  }
}

/// Provider daftar berhalaman.
AsyncNotifierProvider<PagedNotifier<T>, List<T>> pagedProvider<T>(
  SumberHalaman<T> Function(Ref ref) sumber,
  Object Function(T item) kunci,
) => AsyncNotifierProvider.autoDispose<PagedNotifier<T>, List<T>>(
  () => PagedNotifier<T>(sumber, kunci),
  retry: (_, _) => null,
);

/// Provider daftar berhalaman dengan parameter.
AsyncNotifierProviderFamily<PagedNotifier<T>, List<T>, A> pagedFamily<T, A>(
  SumberHalaman<T> Function(Ref ref, A arg) sumber,
  Object Function(T item) kunci, {
  bool terbaruDiAkhir = false,
}) => AsyncNotifierProvider.autoDispose.family<PagedNotifier<T>, List<T>, A>(
  (arg) => PagedNotifier<T>(
    (ref) => sumber(ref, arg),
    kunci,
    terbaruDiAkhir: terbaruDiAkhir,
  ),
  retry: (_, _) => null,
);
