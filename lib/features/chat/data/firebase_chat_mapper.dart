import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/chat_message.dart';
import '../domain/chat_thread.dart';

/// Pemetaan `threads/{id}` dan `threads/{id}/messages/{id}`
/// (docs/firebase/model-firestore.md), dipakai juga oleh kejadian_writer.
/// Fungsi pembentuk dokumen tanpa akses jaringan.

/// Id thread penyewa–pemilik untuk satu barang; tidak pernah ganda.
String idThread(String itemId, String a, String b) {
  final p = [a, b]..sort();
  return '${itemId}_${p[0]}_${p[1]}';
}

DateTime _waktu(Object? v, DateTime bawaan) =>
    v is Timestamp ? v.toDate() : bawaan;

Map<String, T> _peta<T>(Object? v, T Function(Object? x) ubah) => {
  if (v is Map)
    for (final e in v.entries) e.key as String: ubah(e.value),
};

/// Dokumen thread baru antara [a] dan [b] tentang [itemId].
Map<String, dynamic> threadBaru({
  required String itemId,
  required String a,
  required String b,
  String? bookingId,
}) {
  final p = [a, b]..sort();
  return {
    'participantIds': p,
    'itemId': itemId,
    'bookingId': bookingId,
    'lastMessageAt': FieldValue.serverTimestamp(),
    'terakhir': null,
    'unread': {for (final u in p) u: 0},
    'muted': {for (final u in p) u: false},
    'dibacaSampai': <String, Object>{},
    'mengetik': <String, Object>{},
  };
}

/// Dokumen pesan. [senderId] `null` = pesan sistem yang dipicu [pemicuId].
Map<String, dynamic> pesanBaru({
  required String? senderId,
  required String pemicuId,
  required TipePesan tipe,
  required String isi,
  Map<String, dynamic> payload = const {},
}) => {
  'senderId': senderId,
  'pemicuId': pemicuId,
  'tipe': tipe.name,
  'isi': isi,
  'payload': payload,
  'sentAt': FieldValue.serverTimestamp(),
};

/// Perubahan thread setelah satu pesan: pratinjau + unread lawan +1.
Map<Object, Object?> threadSetelahPesan({
  required String lawanId,
  required String? senderId,
  required TipePesan tipe,
  required String isi,
  String? bookingId,
}) => {
  'lastMessageAt': FieldValue.serverTimestamp(),
  'terakhir': {'isi': isi, 'tipe': tipe.name, 'senderId': senderId},
  FieldPath(['unread', lawanId]): FieldValue.increment(1),
  'bookingId': ?bookingId,
};

ChatThread threadDariFirestore(String id, Map<String, dynamic> d) => ChatThread(
  id: id,
  participantIds: [
    for (final p in d['participantIds'] as List? ?? const []) p as String,
  ],
  itemId: d['itemId'] as String? ?? '',
  bookingId: d['bookingId'] as String?,
  lastMessageAt: _waktu(d['lastMessageAt'], DateTime.now()),
  unreadCount: _peta(d['unread'], (x) => x is num ? x.toInt() : 0),
  muted: _peta(d['muted'], (x) => x == true),
);

/// Pesan terakhir untuk kotak masuk, dari `thread.terakhir`.
ChatMessage? terakhirDariFirestore(String threadId, Map<String, dynamic> d) {
  final t = d['terakhir'];
  if (t is! Map) return null;
  return ChatMessage(
    id: 'terakhir-$threadId',
    threadId: threadId,
    senderId: t['senderId'] as String?,
    tipe: _tipe(t['tipe']),
    isi: t['isi'] as String? ?? '',
    sentAt: _waktu(d['lastMessageAt'], DateTime.now()),
  );
}

TipePesan _tipe(Object? v) =>
    TipePesan.values.where((t) => t.name == v).firstOrNull ?? TipePesan.teks;

/// Pesan. `readAt` diturunkan dari `dibacaSampai[lawan]` di thread: pesan
/// [viewerId] sudah dibaca bila `sentAt <= dibacaSampai[lawan]`.
ChatMessage pesanDariFirestore(
  String threadId,
  String id,
  Map<String, dynamic> d, {
  required String viewerId,
  DateTime? dibacaLawan,
  DateTime? sekarang,
}) {
  final senderId = d['senderId'] as String?;
  final sentAt = _waktu(d['sentAt'], sekarang ?? DateTime.now());
  final dibaca =
      senderId == viewerId &&
      dibacaLawan != null &&
      !sentAt.isAfter(dibacaLawan);
  return ChatMessage(
    id: id,
    threadId: threadId,
    senderId: senderId,
    tipe: _tipe(d['tipe']),
    isi: d['isi'] as String? ?? '',
    payload: d['payload'] is Map
        ? Map<String, dynamic>.from(d['payload'] as Map)
        : const {},
    sentAt: sentAt,
    readAt: dibaca ? dibacaLawan : null,
  );
}

/// `dibacaSampai[uid]` sebuah thread.
DateTime? dibacaSampai(Map<String, dynamic>? thread, String uid) {
  final v = (thread?['dibacaSampai'] as Map?)?[uid];
  return v is Timestamp ? v.toDate() : null;
}

/// Jumlah belum dibaca [uid] dari semua thread, tanpa thread yang dibisukan.
int hitungUnread(Iterable<Map<String, dynamic>> threads, String uid) {
  var total = 0;
  for (final t in threads) {
    if ((t['muted'] as Map?)?[uid] == true) continue;
    final n = (t['unread'] as Map?)?[uid];
    if (n is num) total += n.toInt();
  }
  return total;
}
