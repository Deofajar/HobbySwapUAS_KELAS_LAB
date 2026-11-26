import 'dart:typed_data';

import '../../item/domain/item.dart';
import '../../review/domain/review.dart';
import '../domain/ai_repository.dart';

/// Tanpa API key: fitur AI mati dan bagiannya disembunyikan dari layar.
class FakeAiRepository implements AiRepository {
  const FakeAiRepository();

  @override
  bool get aktif => false;

  @override
  Future<SaranBarter?> saranBarter(Item target, List<Item> milikku) async =>
      null;

  @override
  Future<String?> periksaPenipuan(String teks) async => null;

  @override
  Future<String?> ringkasUlasan(List<Review> ulasan) async => null;

  @override
  Future<HasilCekKtm?> periksaKtm({
    required Uint8List ktm,
    required Uint8List selfie,
    required String nama,
    required String nim,
  }) async => null;
}
