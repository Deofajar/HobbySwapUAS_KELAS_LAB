import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../../core/constants/app_strings.dart';
import '../../../core/data/page.dart';
import '../../../core/firebase/firebase_error_mapper.dart';
import '../../../core/firebase/firestore_paging.dart';
import '../../../core/firebase/public_user_cache.dart';
import '../../booking/data/firebase_booking_mapper.dart';
import '../../booking/domain/booking.dart';
import '../../item/data/firebase_item_mapper.dart';
import '../../item/domain/item.dart';
import '../domain/chat_message.dart';
import '../domain/chat_repository.dart';
import '../domain/chat_thread.dart';
import 'firebase_chat_mapper.dart';

/// [ChatRepository] di `threads/{itemId}_{uidKecil}_{uidBesar}` +
/// `messages`. Semua daftar realtime lewat `snapshots()`. Tanda dibaca
/// memakai `thread.dibacaSampai`, bukan memperbarui setiap pesan.
///
/// Status mengetik belum ada: kontrak belum punya cara mengirimnya, jadi
/// [typing] selalu `false` (balasan otomatis hanya di repository palsu).
class FirebaseChatRepository implements ChatRepository {
  FirebaseChatRepository({
    required this._auth,
    required this._db,
    required this._users,
  });

  static const _maksWhereIn = 30;

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final PublicUserCache _users;
  final _pagingThread = PagingFirestore();
  final _pagingPesan = PagingFirestore();

  /// messageId → threadId, dari pesan yang pernah dimuat (untuk respondCod).
  final _threadPesan = <String, String>{};

  CollectionReference<Map<String, dynamic>> get _threads =>
      _db.collection('threads');

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const ChatException(AppTeks.sesiHabis);
    return uid;
  }

  Future<T> _jalan<T>(Future<T> Function() aksi) =>
      lewatFirebase(aksi, ChatException.new);

  Stream<T> _alir<T>(Stream<T> s) => lewatFirebaseStream(s, ChatException.new);

  // ------------------------------------------------------------ Tampilan

  Future<Map<String, Item>> _items(Iterable<String> ids) async {
    final semua = ids.toSet().toList();
    final hasil = <String, Item>{};
    for (var i = 0; i < semua.length; i += _maksWhereIn) {
      final potong = semua.sublist(
        i,
        i + _maksWhereIn > semua.length ? semua.length : i + _maksWhereIn,
      );
      final snap = await _db
          .collection('items')
          .where(FieldPath.documentId, whereIn: potong)
          .get();
      for (final d in snap.docs) {
        hasil[d.id] = itemDariFirestore(d.id, d.data());
      }
    }
    return hasil;
  }

  /// Sewa yang terhubung; `null` bila tidak ada atau tidak boleh dibaca.
  Future<Booking?> _booking(String? id) async {
    if (id == null) return null;
    try {
      final s = await _db.doc('bookings/$id').get();
      return s.exists ? bookingDariFirestore(s.id, s.data()!) : null;
    } on FirebaseException {
      return null;
    }
  }

  Future<List<ChatThreadView>> _views(
    List<(String, Map<String, dynamic>)> docs,
    String userId,
  ) async {
    if (docs.isEmpty) return const [];
    final threads = [for (final (id, d) in docs) threadDariFirestore(id, d)];
    final bookings = await Future.wait(
      threads.map((t) => _booking(t.bookingId)),
    );
    final (items, users) = await (
      _items([
        for (final t in threads) t.itemId,
        for (final b in bookings) ?b?.itemTawaranId,
      ]),
      _users.ambil(threads.map((t) => t.lawanDari(userId))),
    ).wait;
    return [
      for (final (i, t) in threads.indexed)
        if (items[t.itemId] case final item?)
          if (users[t.lawanDari(userId)] case final lawan?)
            ChatThreadView(
              thread: t,
              viewerId: userId,
              lawan: lawan,
              item: item,
              booking: bookings[i],
              itemTawaran: bookings[i]?.itemTawaranId == null
                  ? null
                  : items[bookings[i]!.itemTawaranId],
              terakhir: terakhirDariFirestore(t.id, docs[i].$2),
            ),
    ];
  }

  @override
  Stream<Page<ChatThreadView>> threadsFor(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) {
    final q = _threads
        .where('participantIds', arrayContains: userId)
        .orderBy('lastMessageAt', descending: true);
    final halaman = cursor == null
        ? _pagingThread.pantau(q, limit: limit, dokumen: _threads.doc)
        : Stream.fromFuture(
            _pagingThread.ambil(
              q,
              cursor: cursor,
              limit: limit,
              dokumen: _threads.doc,
            ),
          );
    return _alir(
      halaman.asyncMap(
        (p) async => Page(
          items: await _views([
            for (final d in p.items) (d.id, d.data()),
          ], userId),
          nextCursor: p.nextCursor,
        ),
      ),
    );
  }

  @override
  Stream<ChatThreadView?> thread(String threadId, String userId) => _alir(
    _threads.doc(threadId).snapshots().asyncMap((s) async {
      final d = s.data();
      if (d == null) return null;
      return (await _views([(s.id, d)], userId)).firstOrNull;
    }),
  );

  @override
  Stream<Page<ChatMessage>> messages(
    String threadId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  }) {
    final uid = _auth.currentUser?.uid ?? '';
    final col = _threads.doc(threadId).collection('messages');
    final q = col.orderBy('sentAt', descending: true);
    final halaman = cursor == null
        ? _pagingPesan.pantau(q, limit: limit, dokumen: col.doc)
        : Stream.fromFuture(
            _pagingPesan.ambil(
              q,
              cursor: cursor,
              limit: limit,
              dokumen: col.doc,
            ),
          );
    // Tanda dibaca berubah lewat dokumen thread, jadi keduanya digabung.
    return _alir(
      _gabung(halaman, _threads.doc(threadId).snapshots(), (p, t) {
        final lawan = (t.data()?['participantIds'] as List? ?? const [])
            .cast<String>()
            .where((x) => x != uid)
            .firstOrNull;
        final dibaca = lawan == null ? null : dibacaSampai(t.data(), lawan);
        final sekarang = DateTime.now();
        return Page(
          // Halaman terbaru dulu; isi tiap halaman urut lama → baru.
          items: [
            for (final d in p.items.reversed)
              _ingat(
                pesanDariFirestore(
                  threadId,
                  d.id,
                  d.data(),
                  viewerId: uid,
                  dibacaLawan: dibaca,
                  sekarang: sekarang,
                ),
              ),
          ],
          nextCursor: p.nextCursor,
        );
      }),
    );
  }

  ChatMessage _ingat(ChatMessage m) {
    _threadPesan[m.id] = m.threadId;
    return m;
  }

  @override
  Stream<bool> typing(String threadId, String userId) => Stream.value(false);

  @override
  Stream<int> totalUnread(String userId) => _alir(
    _threads
        .where('participantIds', arrayContains: userId)
        .snapshots()
        .map((s) => hitungUnread(s.docs.map((d) => d.data()), userId))
        .distinct(),
  );

  // ------------------------------------------------------------ Menulis

  Future<Map<String, dynamic>> _threadSaya(String threadId, String uid) async {
    final d = (await _threads.doc(threadId).get()).data();
    if (d == null || !(d['participantIds'] as List).contains(uid)) {
      throw const ChatException('Percakapan ini tidak ditemukan.');
    }
    return d;
  }

  @override
  Future<ChatMessage> send(
    String threadId,
    TipePesan tipe,
    String isi, {
    Map<String, dynamic> payload = const {},
  }) => _jalan(() async {
    final uid = _uid();
    final teks = isi.trim();
    if (tipe == TipePesan.sistem) {
      throw const ChatException('Pesan sistem tidak bisa dikirim manual.');
    }
    if (tipe == TipePesan.teks && teks.isEmpty) {
      throw const ChatException('Tulis pesannya dulu, ya.');
    }
    final t = await _threadSaya(threadId, uid);
    final lawan = (t['participantIds'] as List).cast<String>().firstWhere(
      (p) => p != uid,
    );
    final ref = _threads.doc(threadId).collection('messages').doc();
    await (_db.batch()
          ..set(
            ref,
            pesanBaru(
              senderId: uid,
              pemicuId: uid,
              tipe: tipe,
              isi: teks,
              payload: payload,
            ),
          )
          ..update(
            _threads.doc(threadId),
            threadSetelahPesan(
              lawanId: lawan,
              senderId: uid,
              tipe: tipe,
              isi: teks,
            ),
          ))
        .commit();
    return _ingat(
      ChatMessage(
        id: ref.id,
        threadId: threadId,
        senderId: uid,
        tipe: tipe,
        isi: teks,
        payload: payload,
        sentAt: DateTime.now(),
      ),
    );
  });

  @override
  Future<void> markRead(String threadId, String userId) => _jalan(() async {
    final uid = _uid();
    await _threads.doc(threadId).update({
      FieldPath(['unread', uid]): 0,
      FieldPath(['dibacaSampai', uid]): FieldValue.serverTimestamp(),
    });
  });

  @override
  Future<ChatThread> openOrCreate({
    required String otherUserId,
    required String itemId,
    String? bookingId,
  }) => _jalan(() async {
    final uid = _uid();
    if (uid == otherUserId) throw const ChatException('Ini barangmu sendiri.');
    final item = (await _db.doc('items/$itemId').get()).data();
    final pemilik = item?['ownerId'];
    if (item == null || (pemilik != uid && pemilik != otherUserId)) {
      throw const ChatException('Percakapan ini belum bisa dibuka.');
    }
    final ref = _threads.doc(idThread(itemId, uid, otherUserId));
    final ada = (await ref.get()).data();
    if (ada != null) {
      if (bookingId != null && ada['bookingId'] != bookingId) {
        await ref.update({'bookingId': bookingId});
        return threadDariFirestore(ref.id, {...ada, 'bookingId': bookingId});
      }
      return threadDariFirestore(ref.id, ada);
    }
    final data = threadBaru(
      itemId: itemId,
      a: uid,
      b: otherUserId,
      bookingId:
          bookingId ??
          await _sewaTerbaru(itemId, pemilik as String, uid, otherUserId),
    );
    await ref.set(data);
    return threadDariFirestore(ref.id, {
      ...data,
      'lastMessageAt': Timestamp.now(),
    });
  });

  /// Sewa terbaru antara dua user untuk barang itu (kartu transaksi).
  Future<String?> _sewaTerbaru(
    String itemId,
    String pemilik,
    String a,
    String b,
  ) async {
    final uid = _uid();
    final penyewa = pemilik == a ? b : a;
    // Query sewa wajib membawa pihak saya (rules baca sewa).
    final s = await _db
        .collection('bookings')
        .where(uid == pemilik ? 'pemilikId' : 'penyewaId', isEqualTo: uid)
        .where('itemId', isEqualTo: itemId)
        .where(
          uid == pemilik ? 'penyewaId' : 'pemilikId',
          isEqualTo: uid == pemilik ? penyewa : pemilik,
        )
        .get();
    final urut = [...s.docs]
      ..sort((x, y) {
        final tx = x.data()['dibuatPada'], ty = y.data()['dibuatPada'];
        if (tx is! Timestamp || ty is! Timestamp) return 0;
        return ty.compareTo(tx);
      });
    return urut.firstOrNull?.id;
  }

  @override
  Future<void> respondCod(String messageId, {required bool setuju}) => _jalan(
    () async {
      final uid = _uid();
      final threadId = _threadPesan[messageId];
      if (threadId == null) {
        throw const ChatException('Usulan ini tidak ditemukan.');
      }
      final ref = _threads.doc(threadId).collection('messages').doc(messageId);
      final m = (await ref.get()).data();
      if (m == null || m['tipe'] != TipePesan.lokasiCod.name) {
        throw const ChatException('Usulan ini tidak ditemukan.');
      }
      if (m['senderId'] == uid) {
        throw const ChatException('Usulanmu sendiri tidak bisa kamu jawab.');
      }
      if ((m['payload'] as Map?)?['status'] != StatusCod.menunggu.name) {
        throw const ChatException('Usulan ini sudah dijawab.');
      }
      await ref.update({
        FieldPath(const ['payload', 'status']):
            (setuju ? StatusCod.disetujui : StatusCod.usulLain).name,
      });
    },
  );

  @override
  Future<void> setMuted(
    String threadId,
    String userId, {
    required bool muted,
  }) => _jalan(() async {
    final uid = _uid();
    await _threads.doc(threadId).update({
      FieldPath(['muted', uid]): muted,
    });
  });
}

/// Nilai terbaru dua stream, digabung setiap kali salah satunya berubah.
Stream<R> _gabung<A, B, R>(
  Stream<A> a,
  Stream<B> b,
  R Function(A a, B b) gabung,
) {
  late StreamController<R> c;
  StreamSubscription<A>? sa;
  StreamSubscription<B>? sb;
  A? va;
  B? vb;
  var adaA = false, adaB = false;
  void kirim() {
    if (adaA && adaB) c.add(gabung(va as A, vb as B));
  }

  c = StreamController<R>(
    onListen: () {
      sa = a.listen((x) {
        va = x;
        adaA = true;
        kirim();
      }, onError: c.addError);
      sb = b.listen((x) {
        vb = x;
        adaB = true;
        kirim();
      }, onError: c.addError);
    },
    onCancel: () async {
      await sa?.cancel();
      await sb?.cancel();
    },
  );
  return c.stream;
}
