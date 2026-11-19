import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

export '../../../core/data/repository_providers.dart'
    show supportRepositoryProvider;

/// Versi aplikasi dari build (pubspec), untuk layar Tentang.
final packageInfoProvider = FutureProvider<PackageInfo>(
  (ref) => PackageInfo.fromPlatform(),
);
