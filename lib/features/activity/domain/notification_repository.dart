import '../../../core/data/page.dart';
import 'notification_item.dart';

class NotificationException implements Exception {
  const NotificationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Kontrak notifikasi (Aktivitas).
abstract interface class NotificationRepository {
  /// Terbaru dulu, tanpa yang sudah dihapus. Memancarkan ulang setiap ada
  /// perubahan pada halaman itu.
  Stream<Page<NotificationItem>> list(
    String userId, {
    String? cursor,
    int limit = ukuranHalamanBawaan,
  });

  /// Jumlah belum dibaca; memancarkan ulang setiap ada perubahan.
  Stream<int> unreadCount(String userId);

  Future<void> markRead(String id);

  Future<void> markAllRead(String userId);

  Future<void> delete(String id);

  /// Mengembalikan notifikasi yang baru dihapus ("Urungkan").
  Future<void> restore(NotificationItem item);

  /// Selama didengarkan, membuat pengingat ([hitungPengingat]) untuk sewa
  /// aktif [userId] setiap kali sewanya berubah. Id pengingat tetap per
  /// hari, jadi tidak dobel.
  Stream<void> pantauPengingat(String userId);
}
