import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/app_back_button.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_foto.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/admin_providers.dart';
import '../domain/admin_repository.dart';

/// /admin/ktm — daftar KTM yang menunggu + foto KTM & selfie + Setujui/Tolak.
/// Hanya untuk akun yang tercatat di `admins/{uid}`.
class AdminKtmPage extends ConsumerWidget {
  const AdminKtmPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final admin = ref.watch(apakahAdminProvider);

    final Widget isi = switch (admin) {
      AsyncData(value: false) => const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xxl),
        child: AppEmptyState(
          icon: Icons.lock_outline_rounded,
          title: AdminException.bukanAdmin,
        ),
      ),
      AsyncData() => const _DaftarPengajuan(),
      AsyncError() => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xxl),
        child: AppEmptyState(
          icon: Icons.wifi_off_rounded,
          title: AppTeks.koneksiPutus,
          actionLabel: AppTeks.cobaLagi,
          onAction: () => ref.invalidate(apakahAdminProvider),
        ),
      ),
      _ => const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xxl),
        child: Center(child: CircularProgressIndicator()),
      ),
    };

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.md,
            AppSpacing.pageHorizontal,
            AppSpacing.xxl,
          ),
          children: [
            Row(
              children: [
                AppBackButton(
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go(AppRoutes.profil),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Tinjau KTM',
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            isi,
          ],
        ),
      ),
    );
  }
}

class _DaftarPengajuan extends ConsumerWidget {
  const _DaftarPengajuan();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(pengajuanKtmProvider)) {
      AsyncData(:final value) when value.isEmpty => const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xxl),
        child: AppEmptyState(
          icon: Icons.task_alt_rounded,
          title: 'Belum ada KTM yang perlu ditinjau.',
          message: 'Pengajuan baru muncul di sini secara otomatis.',
        ),
      ),
      AsyncData(:final value) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in value) ...[
            _KartuPengajuan(p, key: Key('ktm-${p.user.id}')),
            const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
      AsyncError() => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xxl),
        child: AppEmptyState(
          icon: Icons.wifi_off_rounded,
          title: AppTeks.koneksiPutus,
          actionLabel: AppTeks.cobaLagi,
          onAction: () => ref.invalidate(pengajuanKtmProvider),
        ),
      ),
      _ => const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xxl),
        child: Center(child: CircularProgressIndicator()),
      ),
    };
  }
}

class _KartuPengajuan extends ConsumerStatefulWidget {
  const _KartuPengajuan(this.pengajuan, {super.key});

  final PengajuanKtm pengajuan;

  @override
  ConsumerState<_KartuPengajuan> createState() => _KartuPengajuanState();
}

class _KartuPengajuanState extends ConsumerState<_KartuPengajuan> {
  bool _sibuk = false;

  Future<void> _jalan(Future<void> Function() aksi, String berhasil) async {
    setState(() => _sibuk = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await aksi();
      messenger.showSnackBar(SnackBar(content: Text(berhasil)));
    } on AdminException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text(AppTeks.koneksiPutus)),
      );
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _tolak() async {
    final alasan = await showAppBottomSheet<String>(
      context,
      builder: (_) => const _AlasanTolakSheet(),
    );
    if (alasan == null || !mounted) return;
    await _jalan(
      () => ref
          .read(adminRepositoryProvider)
          .tolakKtm(widget.pengajuan.user.id, alasan),
      'KTM ${widget.pengajuan.user.nama} ditolak.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final p = widget.pengajuan;

    Widget foto(String judul, String? ref) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            judul,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          AspectRatio(
            aspectRatio: AppSizes.fotoPesan.aspectRatio,
            child: ClipRRect(
              borderRadius: AppRadius.previewAll,
              child: AppFoto(
                ref,
                semanticLabel: '$judul ${p.user.nama}',
                pengganti: ColoredBox(
                  color: colors.surfaceAlt,
                  child: Icon(
                    Icons.hide_image_outlined,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppAvatar(user: p.user),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.user.nama, style: theme.textTheme.titleMedium),
                    if (p.dikirimPada case final t?)
                      Text(
                        'Dikirim ${formatWaktuRelatif(t, ref.watch(clockProvider)())} · ${formatJam(t)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              foto('Foto KTM', p.ktmFoto),
              const SizedBox(width: AppSpacing.md),
              foto('Selfie dengan KTM', p.selfieFoto),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  key: Key('tolak-${p.user.id}'),
                  label: 'Tolak',
                  variant: AppButtonVariant.outline,
                  onPressed: _sibuk ? null : _tolak,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: AppButton(
                  key: Key('setujui-${p.user.id}'),
                  label: 'Setujui',
                  isLoading: _sibuk,
                  onPressed: _sibuk
                      ? null
                      : () => _jalan(
                          () => ref
                              .read(adminRepositoryProvider)
                              .setujuiKtm(p.user.id),
                          'KTM ${p.user.nama} disetujui.',
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlasanTolakSheet extends StatefulWidget {
  const _AlasanTolakSheet();

  @override
  State<_AlasanTolakSheet> createState() => _AlasanTolakSheetState();
}

class _AlasanTolakSheetState extends State<_AlasanTolakSheet> {
  final _alasan = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _alasan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppSheetTitle('Alasan penolakan'),
          AppTextField(
            key: const Key('alasan-tolak-ktm'),
            label: 'Alasan',
            hint: 'Contoh: Foto KTM buram, nama tidak terbaca.',
            controller: _alasan,
            maxLength: 300,
            minLines: 2,
            maxLines: 4,
            validator: (v) {
              final t = v?.trim() ?? '';
              return t.length < 3 ? AdminException.alasanKosong : null;
            },
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: 'Tolak KTM',
            variant: AppButtonVariant.danger,
            onPressed: () {
              if (_form.currentState!.validate()) {
                Navigator.pop(context, _alasan.text.trim());
              }
            },
          ),
        ],
      ),
    );
  }
}
