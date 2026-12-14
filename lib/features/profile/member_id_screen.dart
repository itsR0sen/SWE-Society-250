import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/swe_wordmark.dart';

/// Digital Member ID card matching Stitch member_id_card/code.html:
/// White surface, #D3D3D3 hairline border, SWE_ pixel wordmark, tabular metadata list, bordered QR.
class MemberIdScreen extends ConsumerWidget {
  const MemberIdScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    if (user == null) return const Scaffold(body: SizedBox.shrink());

    final regNo = user.regNo.isEmpty ? 'PENDING' : user.regNo;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Member ID card')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xl,
          ),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.divider, width: 1),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SweWordmark(height: 18),
                        Text('SUST SWE Society', style: text.bodySmall),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppAvatar(
                      name: user.name,
                      photoUrl: user.photoUrl,
                      size: 88,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      user.name,
                      style: text.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    const Divider(),
                    _MetaRow(
                      label: 'Reg. number',
                      value: regNo,
                      mono: true,
                    ),
                    const Divider(),
                    _MetaRow(
                      label: 'Session',
                      value: user.session.isEmpty ? '—' : user.session,
                    ),
                    const Divider(),
                    const _MetaRow(label: 'Valid till', value: 'Jun 2027'),
                    const Divider(),
                    const SizedBox(height: AppSpacing.lg),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: AppColors.divider, width: 1),
                      ),
                      child: QrImageView(
                        data: regNo,
                        size: 120,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: AppColors.ink,
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppColors.surface,
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: regNo));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Registration number copied'),
                      ),
                    );
                  },
                  child: const Text('Copy Registration Number'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;

  const _MetaRow({
    required this.label,
    required this.value,
    this.mono = false,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: text.bodySmall),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              value,
              style: mono
                  ? AppTheme.mono(fontSize: 15)
                  : text.titleSmall?.merge(AppTheme.tabular),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
