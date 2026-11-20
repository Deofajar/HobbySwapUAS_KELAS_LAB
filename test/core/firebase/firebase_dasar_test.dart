// Query, dokumen, dan referensi tiruan untuk menguji paging tanpa emulator.
// ignore_for_file: subtype_of_sealed_class

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/constants/app_strings.dart';
import 'package:hobby_swab/core/data/repository_providers.dart';
import 'package:hobby_swab/core/firebase/firebase_error_mapper.dart';
import 'package:hobby_swab/core/firebase/firestore_paging.dart';
import 'package:hobby_swab/core/firebase/tanggal_wib.dart';
import 'package:hobby_swab/features/auth/domain/auth_repository.dart';
import 'package:hobby_swab/features/booking/domain/booking_repository.dart';

void main() {
  group('tanggal_wib', () {
    test('format dan parse yyyy-MM-dd', () {
      expect(formatTanggal(DateTime(2026, 3, 7, 23, 59)), '2026-03-07');
      expect(parseTanggal('2026-12-31'), DateTime(2026, 12, 31));
      expect(() => parseTanggal('2026-2-1'), throwsFormatException);
      expect(() => parseTanggal('2026-02-30'), throwsFormatException);
    });

    test('tengahMalamWib = 00.00 WIB = 17.00 UTC hari sebelumnya', () {
      final ts = tengahMalamWib(DateTime(2026, 12, 1, 15, 30));
      expect(ts.toDate().toUtc(), DateTime.utc(2026, 11, 30, 17));
    });

    test('daftarHari inklusif, lintas bulan dan tahun', () {
      expect(daftarHari(DateTime(2026, 12, 30), DateTime(2027, 1, 2)), [
        '2026-12-30',
        '2026-12-31',
        '2027-01-01',
        '2027-01-02',
      ]);
      expect(daftarHari(DateTime(2026, 5, 4), DateTime(2026, 5, 4)), [
        '2026-05-04',
      ]);
      expect(daftarHari(DateTime(2026, 5, 4), DateTime(2026, 5, 3)), isEmpty);
    });

    test('hariIniWib mengikuti WIB, bukan zona perangkat', () {
      // 17.30 UTC = 00.30 WIB hari berikutnya.
      expect(
        hariIniWib(DateTime.utc(2026, 11, 19, 17, 30)),
        DateTime(2026, 11, 20),
      );
      expect(
        hariIniWib(DateTime.utc(2026, 11, 19, 16, 59)),
        DateTime(2026, 11, 19),
      );
    });
  });

  group('firebase_error_mapper', () {
    Object firestore(String code) => petakanErrorFirebase(
      FirebaseException(plugin: 'cloud_firestore', code: code),
      BookingException.new,
    );

    String pesan(Object e) => (e as BookingException).message;

    test('kode Firestore → exception fitur dengan teks AppTeks', () {
      expect(pesan(firestore('permission-denied')), AppTeks.tidakDiizinkan);
      expect(pesan(firestore('not-found')), AppTeks.dataTidakDitemukan);
      expect(pesan(firestore('unavailable')), AppTeks.koneksiPutus);
      expect(pesan(firestore('aborted')), AppTeks.dataBerubah);
      expect(pesan(firestore('unauthenticated')), AppTeks.sesiHabis);
      expect(pesan(firestore('internal')), AppTeks.gagalUmum);
    });

    test('kode Auth → AuthException', () {
      AuthException auth(String code) =>
          petakanErrorFirebase(_AuthError(code), BookingException.new)
              as AuthException;
      final terpakai = auth('email-already-in-use');
      expect(terpakai.message, AppTeks.akunSudahAda);
      expect(terpakai.field, AuthField.email);
      // Akun tidak ada dan password salah: pesan yang sama.
      expect(auth('wrong-password').message, AppTeks.kredensialSalah);
      expect(auth('invalid-credential').message, AppTeks.kredensialSalah);
      expect(auth('user-not-found').message, AppTeks.kredensialSalah);
      expect(auth('too-many-requests').message, AppTeks.terlaluSering);
    });

    test('exception fitur dan error lain diteruskan apa adanya', () {
      const konflik = BookingConflictException();
      expect(
        petakanErrorFirebase(konflik, BookingException.new),
        same(konflik),
      );
      expect(
        pesan(
          petakanErrorFirebase(TimeoutException('x'), BookingException.new),
        ),
        AppTeks.koneksiPutus,
      );
    });

    test('lewatFirebase memetakan Future dan Stream', () async {
      await expectLater(
        lewatFirebase<void>(
          () async => throw FirebaseException(plugin: 'p', code: 'aborted'),
          BookingException.new,
        ),
        throwsA(
          isA<BookingException>().having(
            (e) => e.message,
            'pesan',
            AppTeks.dataBerubah,
          ),
        ),
      );
      await expectLater(
        lewatFirebaseStream(
          Stream<int>.error(
            FirebaseException(plugin: 'p', code: 'permission-denied'),
          ),
          BookingException.new,
        ),
        emitsError(isA<BookingException>()),
      );
    });
  });

  group('PagingFirestore', () {
    final semua = [for (var i = 1; i <= 5; i++) _Dok('d$i')];

    test(
      'halaman bertahap sampai habis, cursor = id dokumen terakhir',
      () async {
        final paging = PagingFirestore();
        final q = _Query(semua);
        final a = await paging.ambil(q, limit: 2);
        expect(a.items.map((d) => d.id), ['d1', 'd2']);
        expect(a.nextCursor, 'd2');
        final b = await paging.ambil(q, cursor: a.nextCursor, limit: 2);
        expect(b.items.map((d) => d.id), ['d3', 'd4']);
        final c = await paging.ambil(q, cursor: b.nextCursor, limit: 2);
        expect(c.items.map((d) => d.id), ['d5']);
        expect(c.nextCursor, isNull);
      },
    );

    test(
      'jumlah pas dengan limit: tidak ada halaman kosong berikutnya',
      () async {
        final page = await PagingFirestore().ambil(_Query(semua), limit: 5);
        expect(page.items, hasLength(5));
        expect(page.nextCursor, isNull);
      },
    );

    test('cursor yang tidak ada di cache diambil lewat dokumen()', () async {
      final diminta = <String>[];
      final page = await PagingFirestore().ambil(
        _Query(semua),
        cursor: 'd3',
        limit: 10,
        dokumen: (id) {
          diminta.add(id);
          return _Ref(_Dok(id));
        },
      );
      expect(diminta, ['d3']);
      expect(page.items.map((d) => d.id), ['d4', 'd5']);
    });

    test('cursor tak dikenal tanpa dokumen() ditolak', () {
      expect(
        PagingFirestore().ambil(_Query(semua), cursor: 'd3'),
        throwsStateError,
      );
    });

    test('pantau memancarkan halaman, petakan menjaga cursor', () async {
      final page = await PagingFirestore()
          .pantau(_Query(semua), limit: 3)
          .first;
      final ids = page.petakan((d) => d.id);
      expect(ids.items, ['d1', 'd2', 'd3']);
      expect(ids.nextCursor, 'd3');
    });
  });

  test('B6b: fitur siap Firebase sampai laporan & bantuan; bawaan data '
      'contoh', () {
    expect(fiturSiapFirebase, {
      FiturData.auth,
      FiturData.verifikasi,
      FiturData.barang,
      FiturData.favorit,
      FiturData.sewa,
      FiturData.checklist,
      FiturData.ulasan,
      FiturData.pesan,
      FiturData.notifikasi,
      FiturData.laporan,
      FiturData.bantuan,
      FiturData.foto,
    });
    for (final f in FiturData.values) {
      expect(pakaiFirebase(f), isFalse);
    }
  });
}

class _AuthError extends FirebaseAuthException {
  _AuthError(String code) : super(code: code);
}

class _Dok extends Fake implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _Dok(this.id);

  @override
  final String id;
}

class _Snap extends Fake implements QuerySnapshot<Map<String, dynamic>> {
  _Snap(this.docs);

  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
}

class _Ref extends Fake implements DocumentReference<Map<String, dynamic>> {
  _Ref(this._dok);

  final _Dok _dok;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async => _dok;
}

/// Query tiruan: cukup untuk startAfterDocument + limit + get/snapshots.
class _Query extends Fake implements Query<Map<String, dynamic>> {
  _Query(this._semua, {this._setelah, this._batas});

  final List<_Dok> _semua;
  final String? _setelah;
  final int? _batas;

  List<_Dok> get _hasil {
    final mulai = _setelah == null
        ? 0
        : _semua.indexWhere((d) => d.id == _setelah) + 1;
    return _semua.skip(mulai).take(_batas ?? _semua.length).toList();
  }

  @override
  Query<Map<String, dynamic>> startAfterDocument(
    DocumentSnapshot documentSnapshot,
  ) => _Query(_semua, setelah: documentSnapshot.id, batas: _batas);

  @override
  Query<Map<String, dynamic>> limit(int limit) =>
      _Query(_semua, setelah: _setelah, batas: limit);

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async => _Snap(_hasil);

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream.value(_Snap(_hasil));
}
