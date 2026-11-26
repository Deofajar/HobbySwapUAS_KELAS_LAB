import 'dart:convert';
import 'dart:typed_data';

import '../../../core/ai/groq_client.dart';
import '../../item/domain/item.dart';
import '../../review/domain/review.dart';
import '../domain/ai_repository.dart';

/// AI lewat Groq. API key dari `--dart-define=GROQ_API_KEY=...`; saat backend
/// siap, panggilan ini pindah ke server supaya key tidak ikut di APK.
class GroqAiRepository implements AiRepository {
  GroqAiRepository(this._ai);

  final GroqClient _ai;

  @override
  bool get aktif => _ai.aktif;

  @override
  Future<SaranBarter?> saranBarter(Item target, List<Item> milikku) async {
    final hasil = await _ai.json(
      instruksi:
          'Pilih SATU barang dari "barangku" yang paling cocok ditukar '
          '(barter) dengan "incaran". Utamakan kategori yang ada di '
          'minat_barter pemilik incaran, lalu harga sewa yang mirip. '
          'Balas JSON: {"id": "...", "alasan": "maks 15 kata, bahasa '
          'Indonesia santai"}',
      data: jsonEncode({
        'incaran': {
          'judul': target.judul,
          'kategori': target.kategori.name,
          'harga_per_hari': target.hargaPerHari,
          'minat_barter': [for (final k in target.minatBarter) k.name],
        },
        'barangku': [
          for (final i in milikku)
            {
              'id': i.id,
              'judul': i.judul,
              'kategori': i.kategori.name,
              'harga_per_hari': i.hargaPerHari,
            },
        ],
      }),
      maxTokens: 80,
    );
    final id = '${hasil['id'] ?? ''}';
    // Jangan percaya id karangan AI: harus salah satu barangku.
    if (!milikku.any((i) => i.id == id)) return null;
    return (itemId: id, alasan: '${hasil['alasan'] ?? ''}'.trim());
  }

  @override
  Future<String?> periksaPenipuan(String teks) async {
    final hasil = await _ai.json(
      instruksi:
          'Kamu penjaga keamanan aplikasi sewa barang antar mahasiswa. '
          'Pembayaran yang aman hanya lewat aplikasi atau tunai saat COD. '
          'Nilai apakah pesan dari lawan bicara ini mencurigakan (minta '
          'transfer/DP di luar aplikasi, minta OTP, link aneh, desakan). '
          'Balas JSON: {"curiga": true/false, "alasan": "maks 12 kata"}',
      data: teks,
      maxTokens: 60,
    );
    if (hasil['curiga'] != true) return null;
    final alasan = '${hasil['alasan'] ?? ''}'.trim();
    return alasan.isEmpty ? 'Pesan ini mirip modus penipuan.' : alasan;
  }

  @override
  Future<String?> ringkasUlasan(List<Review> ulasan) async {
    final hasil = await _ai.json(
      instruksi:
          'Ringkas ulasan penyewa tentang seorang pemilik barang sewaan '
          'jadi 1-2 kalimat bahasa Indonesia santai (maks 160 karakter). '
          'Sebut hal yang paling sering dipuji dan keluhan bila ada. '
          'Balas JSON: {"ringkasan": "..."}',
      // ponytail: 20 ulasan terbaru cukup untuk ringkasan & hemat token.
      data: ulasan
          .take(20)
          .map((r) => '${r.bintang}★ ${[...r.tag, r.teks].join('. ')}')
          .join('\n'),
      maxTokens: 120,
    );
    final teks = '${hasil['ringkasan'] ?? ''}'.trim();
    return teks.isEmpty ? null : teks;
  }

  /// Gambar 1 = KTM, gambar 2 = selfie memegang KTM. Hanya `setuju: true`
  /// yang eksplisit dianggap setuju; jawaban ragu → ditolak dengan alasan
  /// supaya pengguna bisa mengirim ulang foto yang lebih jelas.
  @override
  Future<HasilCekKtm?> periksaKtm({
    required Uint8List ktm,
    required Uint8List selfie,
    required String nama,
    required String nim,
  }) async {
    final hasil = await _ai.jsonDenganGambar(
      instruksi:
          'Kamu pemeriksa verifikasi akun aplikasi sewa barang mahasiswa '
          'Universitas Sumatera Utara (USU). Gambar 1 = foto Kartu Tanda '
          'Mahasiswa (KTM). Gambar 2 = selfie orang yang memegang KTM. '
          'Setujui HANYA bila semua benar: (1) gambar 1 jelas KTM/kartu '
          'mahasiswa USU, (2) nama akun cocok dengan nama di KTM: boleh '
          'hanya sebagian (mis. nama depan saja) dari nama lengkap di KTM; '
          'abaikan huruf besar/kecil, gelar, dan singkatan, (3) NIM di '
          'KTM sama persis dengan NIM akun, (4) gambar 2 memperlihatkan wajah '
          'orang yang memegang kartu yang sama. Bila tulisan tidak terbaca '
          'atau ragu, tolak. Balas JSON: {"setuju": true/false, "alasan": '
          '"maks 20 kata bahasa Indonesia sopan, ditujukan ke pemilik akun"}',
      data: jsonEncode({'nama_akun': nama, 'nim_akun': nim}),
      gambar: [ktm, selfie],
      maxTokens: 120,
    );
    final setuju = hasil['setuju'] == true;
    final alasan = '${hasil['alasan'] ?? ''}'.trim();
    return (
      setuju: setuju,
      alasan: setuju || alasan.length >= 3
          ? alasan
          : 'Foto KTM atau selfie kurang jelas. Coba kirim ulang, ya.',
    );
  }
}
