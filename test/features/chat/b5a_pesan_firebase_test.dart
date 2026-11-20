import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/features/chat/data/firebase_chat_mapper.dart';
import 'package:hobby_swab/features/chat/domain/chat_message.dart';

void main() {
  final kirim = DateTime(2026, 11, 20, 10);
  final thread = {
    'participantIds': ['usr-001', 'usr-003'],
    'itemId': 'itm-001',
    'bookingId': 'bkg-1',
    'lastMessageAt': Timestamp.fromDate(kirim),
    'terakhir': {'isi': 'Halo', 'tipe': 'teks', 'senderId': 'usr-001'},
    'unread': {'usr-001': 0, 'usr-003': 2},
    'muted': {'usr-001': false, 'usr-003': true},
    'dibacaSampai': {'usr-003': Timestamp.fromDate(kirim)},
  };

  test('id thread: barang + dua uid urut naik, tidak pernah ganda', () {
    expect(
      idThread('itm-001', 'usr-003', 'usr-001'),
      'itm-001_usr-001_usr-003',
    );
    expect(
      idThread('itm-001', 'usr-001', 'usr-003'),
      'itm-001_usr-001_usr-003',
    );
  });

  test('thread baru: peserta urut, unread nol', () {
    final d = threadBaru(itemId: 'itm-001', a: 'usr-003', b: 'usr-001');
    expect(d['participantIds'], ['usr-001', 'usr-003']);
    expect(d['unread'], {'usr-001': 0, 'usr-003': 0});
    expect(d['muted'], {'usr-001': false, 'usr-003': false});
  });

  test('dokumen → ChatThread + pesan terakhir', () {
    final t = threadDariFirestore('itm-001_usr-001_usr-003', thread);
    expect(t.unreadUntuk('usr-003'), 2);
    expect(t.dibisukanUntuk('usr-003'), isTrue);
    expect(t.lawanDari('usr-001'), 'usr-003');
    final terakhir = terakhirDariFirestore(t.id, thread)!;
    expect(terakhir.isi, 'Halo');
    expect(terakhir.sentAt, kirim);
  });

  test('readAt diturunkan dari dibacaSampai lawan', () {
    final dibaca = dibacaSampai(thread, 'usr-003');
    final sebelum = pesanDariFirestore(
      't',
      'm1',
      {
        'senderId': 'usr-001',
        'tipe': 'teks',
        'isi': 'a',
        'sentAt': Timestamp.fromDate(
          kirim.subtract(const Duration(minutes: 1)),
        ),
      },
      viewerId: 'usr-001',
      dibacaLawan: dibaca,
    );
    final sesudah = pesanDariFirestore(
      't',
      'm2',
      {
        'senderId': 'usr-001',
        'tipe': 'teks',
        'isi': 'b',
        'sentAt': Timestamp.fromDate(kirim.add(const Duration(minutes: 1))),
      },
      viewerId: 'usr-001',
      dibacaLawan: dibaca,
    );
    final dariLawan = pesanDariFirestore(
      't',
      'm3',
      {
        'senderId': 'usr-003',
        'tipe': 'teks',
        'isi': 'c',
        'sentAt': Timestamp.fromDate(kirim),
      },
      viewerId: 'usr-001',
      dibacaLawan: dibaca,
    );
    expect(sebelum.readAt, isNotNull);
    expect(sesudah.readAt, isNull);
    expect(dariLawan.readAt, isNull);
  });

  test('pesan sistem dan COD terbaca dari payload', () {
    final m = pesanDariFirestore('t', 'm', {
      'senderId': null,
      'tipe': 'sistem',
      'isi': 'Pengajuan sewa dikirim',
      'payload': {'kejadian': 'dikirim', 'bookingId': 'bkg-1'},
    }, viewerId: 'usr-001');
    expect(m.sistem, isTrue);
    expect(m.kejadian, KejadianSewa.dikirim);
  });

  test('total unread tanpa thread yang dibisukan', () {
    expect(hitungUnread([thread], 'usr-003'), 0);
    expect(
      hitungUnread([
        thread,
        {
          'unread': {'usr-003': 3},
          'muted': {'usr-003': false},
        },
      ], 'usr-003'),
      3,
    );
  });
}
