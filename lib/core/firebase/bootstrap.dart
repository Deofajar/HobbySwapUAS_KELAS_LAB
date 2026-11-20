import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../firebase_options.dart';

/// `--dart-define=USE_EMULATOR=true`: sambung ke Firebase Emulator Suite.
const pakaiEmulator = bool.fromEnvironment('USE_EMULATOR');

/// Host emulator. Bawaan 10.0.2.2 = komputer dari emulator Android. Untuk HP
/// sungguhan isi IP laptop di jaringan yang sama, mis. 192.168.1.5.
const hostEmulator = String.fromEnvironment(
  'EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);

const portAuthEmulator = 9099;
const portFirestoreEmulator = 8080;

/// Proyek emulator. Awalan `demo-` menjamin SDK tidak pernah menghubungi
/// proyek sungguhan; sama dengan .firebaserc dan tool/seed.
const proyekEmulator = 'demo-hobbyswap';

/// Dipanggil sekali di `main()` saat aplikasi memakai Firebase.
Future<void> siapkanFirebase() async {
  final asli = DefaultFirebaseOptions.currentPlatform;
  final options = pakaiEmulator
      ? asli.copyWith(projectId: proyekEmulator)
      : asli;
  if (options.projectId.startsWith('demo-') && !pakaiEmulator) {
    throw StateError(
      'Proyek ${options.projectId} hanya untuk emulator. Jalankan dengan '
      '--dart-define=USE_EMULATOR=true, atau jalankan `flutterfire configure` '
      'untuk proyek sungguhan.',
    );
  }
  await Firebase.initializeApp(options: options);
  if (pakaiEmulator) {
    await FirebaseAuth.instance.useAuthEmulator(hostEmulator, portAuthEmulator);
    FirebaseFirestore.instance.useFirestoreEmulator(
      hostEmulator,
      portFirestoreEmulator,
    );
  }
}
