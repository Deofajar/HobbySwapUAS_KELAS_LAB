// Sementara: konfigurasi proyek DEMO khusus Firebase Emulator.
//
// Belum ada proyek Firebase sungguhan. Setelah proyek dibuat, ganti file ini
// dengan hasil:
//
//   flutterfire configure --project=<PROJECT_ID> --platforms=android
//
// Isi file hasil flutterfire boleh di-commit: itu identitas proyek, bukan
// rahasia (keamanan dijaga firestore.rules). Lihat README "Backend Firebase".
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => android;

  /// Proyek `demo-*` hanya bisa dipakai dengan emulator.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'demo-api-key',
    appId: '1:000000000000:android:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: 'demo-hobbyswap',
  );
}
