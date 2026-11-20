// Konfigurasi proyek Firebase HobbySwap (hobbyswap-44cc9), hasil:
//
//   flutterfire configure --project=hobbyswap-44cc9 --platforms=android
//
// Boleh di-commit: ini identitas proyek yang memang ikut di setiap APK, bukan
// rahasia (keamanan dijaga firestore.rules). Lihat README "Backend Firebase".
// Dengan --dart-define=USE_EMULATOR=true, bootstrap.dart mengganti projectId
// dengan proyek demo emulator, jadi tes tidak pernah menyentuh proyek ini.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => android;

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBtlWOLOssR2qvBmKdGDq2sROrUdrUctVI',
    appId: '1:303183672543:android:8086f16b30d04e76f4e56a',
    messagingSenderId: '303183672543',
    projectId: 'hobbyswap-44cc9',
    storageBucket: 'hobbyswap-44cc9.firebasestorage.app',
  );
}
