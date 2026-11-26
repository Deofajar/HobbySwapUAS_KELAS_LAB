import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/foto/ambil_foto.dart';
import '../../../core/foto/pemilih_foto.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_error_banner.dart';
import '../../../core/widgets/app_info_note.dart';
import '../../../core/widgets/app_step_header.dart';
import '../../../core/widgets/app_sticky_bottom.dart';
import '../../../core/widgets/app_upload_slot.dart';
import '../../auth/data/auth_providers.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/domain/user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/verification_repository.dart';
import 'verification_actions.dart';
import 'verification_previews.dart';
import '../../../core/constants/app_strings.dart';

enum _Slot { ktm, selfie }

class VerifikasiPage extends ConsumerStatefulWidget {
  const VerifikasiPage({super.key});

  @override
  ConsumerState<VerifikasiPage> createState() => _VerifikasiPageState();
}

class _VerifikasiPageState extends ConsumerState<VerifikasiPage> {
  VerificationPhoto? _ktm;
  VerificationPhoto? _selfie;
  bool _submitting = false;
  String? _errorMessage;

  /// Firebase: KTM baru bisa dikirim setelah email kampus diverifikasi.
  late bool _emailOk = ref.read(authRepositoryProvider).emailTerverifikasi;
  bool _cekEmail = false;

  bool get _complete => _ktm != null && _selfie != null;

  void _snack(String pesan) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(pesan)));

  Future<void> _aksiEmail(Future<void> Function() aksi) async {
    setState(() => _cekEmail = true);
    try {
      await aksi();
    } on AuthException catch (e) {
      if (mounted) _snack(e.message);
    } catch (_) {
      if (mounted) _snack(AppTeks.koneksiPutus);
    } finally {
      if (mounted) setState(() => _cekEmail = false);
    }
  }

  Future<void> _kirimUlangEmail() => _aksiEmail(() async {
    await ref.read(authRepositoryProvider).kirimUlangVerifikasiEmail();
    if (mounted) {
      _snack('Email verifikasi dikirim ulang. Cek juga folder spam.');
    }
  });

  Future<void> _sudahVerifikasi() => _aksiEmail(() async {
    final ok = await ref.read(authRepositoryProvider).periksaVerifikasiEmail();
    if (!mounted) return;
    setState(() => _emailOk = ok);
    if (!ok) {
      _snack('Email belum terverifikasi. Buka tautan di email dulu, ya.');
    }
  });

  void _back() =>
      context.canPop() ? context.pop() : context.go(AppRoutes.beranda);

  Future<void> _pick(_Slot slot) async {
    final filled = (slot == _Slot.ktm ? _ktm : _selfie) != null;
    final choice = await pilihSumberFoto(
      context,
      judul: slot == _Slot.ktm ? 'Foto KTM' : 'Selfie dengan KTM',
      bisaHapus: filled,
    );
    if (choice == null || !mounted) return;

    VerificationPhoto? photo;
    if (choice != PilihanFoto.hapus) {
      final source = choice == PilihanFoto.kamera
          ? PhotoSource.camera
          : PhotoSource.gallery;
      try {
        final foto = await ref.read(pemilihFotoProvider).pilih(source);
        if (foto == null || !mounted) return;
        photo = VerificationPhoto(source: source, bytes: foto.bytes);
      } catch (_) {
        if (mounted) _snack('Kamera atau galeri belum bisa dibuka.');
        return;
      }
    }
    setState(() {
      if (slot == _Slot.ktm) {
        _ktm = photo;
      } else {
        _selfie = photo;
      }
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    final ktm = _ktm;
    final selfie = _selfie;
    if (_submitting || ktm == null || selfie == null) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      await ref.read(verificationActionsProvider).submit(ktm, selfie);
      if (!mounted) return;
      // Direset dulu: bila redirect mengembalikan ke halaman ini, tombol
      // tidak terus berputar.
      setState(() => _submitting = false);
      context.go(AppRoutes.verifikasiStatus);
    } on VerificationException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = AppTeks.koneksiPutus;
      });
    }
  }

  /// Foto asli bila sudah terbaca; ilustrasi bila simulasi.
  Widget _pratinjau(VerificationPhoto foto, Widget ilustrasi) =>
      switch (foto.bytes) {
        final bytes? => Image.memory(bytes, fit: BoxFit.cover),
        null => ilustrasi,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final user = ref.watch(authControllerProvider);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal,
                  AppSpacing.md,
                  AppSpacing.pageHorizontal,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppStepHeader(
                      current: 2,
                      total: 3,
                      onBack: _submitting ? null : _back,
                    ),
                    const SizedBox(height: AppSpacing.group),
                    Semantics(
                      header: true,
                      child: Text(
                        'Verifikasi KTM kamu',
                        style: text.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Biar semua yang sewa-menyewa di HobbySwap benar-benar '
                      'mahasiswa. Datamu hanya dilihat tim peninjau.',
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (user != null) ...[
                      const SizedBox(height: AppSpacing.lg),
                      _AccountLine(user: user),
                    ],
                    if (!_emailOk && user != null) ...[
                      const SizedBox(height: AppSpacing.lg),
                      _EmailBelumTerverifikasi(
                        email: user.email,
                        sibuk: _cekEmail,
                        onKirimUlang: _kirimUlangEmail,
                        onSudah: _sudahVerifikasi,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    AppUploadSlot(
                      key: const Key('slot-ktm'),
                      icon: Icons.badge_outlined,
                      emptyTitle: 'Unggah foto KTM',
                      emptySubtitle: 'Foto bagian depan, semua tulisan terbaca',
                      filledTitle: 'Foto KTM',
                      filledStatus: 'Terunggah · jelas terbaca',
                      preview: _ktm == null
                          ? null
                          : _pratinjau(_ktm!, const KtmPreviewArt()),
                      enabled: !_submitting,
                      onTap: () => _pick(_Slot.ktm),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppUploadSlot(
                      key: const Key('slot-selfie'),
                      icon: Icons.face_retouching_natural_outlined,
                      emptyTitle: 'Ambil selfie sambil pegang KTM',
                      emptySubtitle:
                          'Pastikan wajah dan KTM terlihat jelas, '
                          'tanpa masker atau kacamata hitam.',
                      filledTitle: 'Selfie dengan KTM',
                      filledStatus: 'Terunggah · wajah & KTM jelas',
                      preview: _selfie == null
                          ? null
                          : _pratinjau(_selfie!, const SelfiePreviewArt()),
                      enabled: !_submitting,
                      onTap: () => _pick(_Slot.selfie),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    const AppInfoNote(
                      icon: Icons.shield_outlined,
                      message:
                          'Peninjauan biasanya selesai kurang dari 1×24 '
                          'jam. Sambil menunggu, kamu tetap bisa jelajah barang.',
                    ),
                  ],
                ),
              ),
            ),
            AppStickyBottom(
              children: [
                AppErrorSlot(message: _errorMessage),
                AppButton(
                  key: const Key('verification-submit'),
                  label: 'Kirim untuk ditinjau',
                  isLoading: _submitting,
                  onPressed: _complete && _emailOk ? _submit : null,
                ),
                if (_complete)
                  const SizedBox(height: AppSpacing.sm)
                else
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Lengkapi foto KTM dan selfie dulu, atau',
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      TextButton(
                        onPressed: () => context.go(AppRoutes.beranda),
                        child: const Text('jelajah barang dulu'),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Syarat sebelum kirim KTM: email kampus sudah diverifikasi (satu-satunya
/// bukti pemilik email kampus).
class _EmailBelumTerverifikasi extends StatelessWidget {
  const _EmailBelumTerverifikasi({
    required this.email,
    required this.sibuk,
    required this.onKirimUlang,
    required this.onSudah,
  });

  final String email;
  final bool sibuk;
  final VoidCallback onKirimUlang;
  final VoidCallback onSudah;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('email-belum'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInfoNote(
          icon: Icons.mark_email_unread_outlined,
          message:
              'Verifikasi email kampus dulu, ya. Kami sudah kirim tautan '
              'ke $email. Buka tautannya (cek juga folder spam), lalu ketuk '
              '"Sudah verifikasi".',
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          key: const Key('email-sudah'),
          label: 'Sudah verifikasi',
          variant: AppButtonVariant.secondary,
          isLoading: sibuk,
          onPressed: onSudah,
        ),
        TextButton(
          key: const Key('email-kirim-ulang'),
          onPressed: sibuk ? null : onKirimUlang,
          child: const Text('Kirim ulang email'),
        ),
      ],
    );
  }
}

class _AccountLine extends StatelessWidget {
  const _AccountLine({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.person_outline_rounded, size: AppSizes.iconXs, color: muted),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: 'Nama dan NIM di KTM harus sama dengan akunmu: ',
                ),
                TextSpan(
                  text: '${user.nama} · ${user.nim}',
                  style: TextStyle(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ),
      ],
    );
  }
}
