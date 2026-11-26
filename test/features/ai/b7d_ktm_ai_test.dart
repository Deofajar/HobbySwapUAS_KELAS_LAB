import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hobby_swab/core/ai/groq_client.dart';
import 'package:hobby_swab/features/ai/data/fake_ai_repository.dart';
import 'package:hobby_swab/features/ai/data/groq_ai_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Groq tiruan yang membalas [isi] dan mencatat permintaan.
({GroqAiRepository repo, List<Map<String, dynamic>> body}) _groq(
  Map<String, dynamic> isi,
) {
  final body = <Map<String, dynamic>>[];
  final client = GroqClient(
    apiKey: 'test-key',
    client: MockClient((req) async {
      body.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': jsonEncode(isi)},
            },
          ],
        }),
        200,
      );
    }),
  );
  return (repo: GroqAiRepository(client), body: body);
}

final _ktm = Uint8List.fromList([1, 2, 3]);
final _selfie = Uint8List.fromList([4, 5, 6]);

void main() {
  test(
    'KTM cocok → setuju; model visi menerima dua foto + data akun',
    () async {
      final g = _groq({'setuju': true, 'alasan': 'Nama dan NIM cocok.'});
      final hasil = await g.repo.periksaKtm(
        ktm: _ktm,
        selfie: _selfie,
        nama: 'Aulia Putri',
        nim: '220402011',
      );
      expect(hasil!.setuju, isTrue);

      final req = g.body.single;
      expect(req['model'], 'qwen/qwen3.8-27b');
      expect(req['response_format'], {'type': 'json_object'});
      final isi = (req['messages'] as List).last['content'] as List;
      final gambar = [
        for (final p in isi)
          if (p['type'] == 'image_url') p['image_url']['url'] as String,
      ];
      expect(gambar, [
        'data:image/jpeg;base64,${base64Encode(_ktm)}',
        'data:image/jpeg;base64,${base64Encode(_selfie)}',
      ]);
      final teks = isi.firstWhere((p) => p['type'] == 'text')['text'] as String;
      expect(teks, contains('220402011'));
      expect(teks, contains('Aulia Putri'));
    },
  );

  test('NIM beda → ditolak dengan alasan dari AI', () async {
    final g = _groq({'setuju': false, 'alasan': 'NIM di KTM tidak sesuai.'});
    final hasil = await g.repo.periksaKtm(
      ktm: _ktm,
      selfie: _selfie,
      nama: 'Aulia Putri',
      nim: '220402011',
    );
    expect(hasil, (setuju: false, alasan: 'NIM di KTM tidak sesuai.'));
  });

  test('jawaban ragu/tanpa alasan → ditolak dengan alasan bawaan', () async {
    final g = _groq({'setuju': 'mungkin'});
    final hasil = await g.repo.periksaKtm(
      ktm: _ktm,
      selfie: _selfie,
      nama: 'Aulia Putri',
      nim: '220402011',
    );
    expect(hasil!.setuju, isFalse);
    expect(hasil.alasan, contains('kirim ulang'));
  });

  test('tanpa API key: AI mati, KTM tidak diputuskan', () async {
    const ai = FakeAiRepository();
    expect(ai.aktif, isFalse);
    expect(
      await ai.periksaKtm(ktm: _ktm, selfie: _selfie, nama: 'x', nim: '1'),
      isNull,
    );
    expect(
      () =>
          GroqClient(apiKey: '')
              .jsonDenganGambar(instruksi: 'x', data: 'y', gambar: [_ktm]),
      throwsA(isA<AiException>()),
    );
  });
}
