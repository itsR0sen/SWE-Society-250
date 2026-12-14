import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/swe_wordmark.dart';

/// Digital Member ID card displaying tabular Member ID (`SWE-YYYY-NNNN`), QR, and payment history.
class MemberIdScreen extends ConsumerWidget {
  const MemberIdScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    if (user == null) return const Scaffold(body: SizedBox.shrink());

    final membershipAsync = ref.watch(myMembershipProvider);
    final summary = membershipAsync.value;
    final membership = summary?.membership;
    final memberCode = membership?.memberCode ?? user.memberCode;
    final regNo = (user.regNo != null && user.regNo!.isNotEmpty)
        ? user.regNo!
        : '—';
    final displayId = (memberCode != null && memberCode.isNotEmpty)
        ? memberCode
        : (regNo != '—' ? regNo : 'ACTIVE');
    final isPaid = summary?.isPaidMember ?? user.isPaidMember;
    final validLabel = membership?.paidUntil != null
        ? AppFormatters.fullDate(membership!.paidUntil!)
        : (summary?.source == 'committee'
            ? 'Active committee term'
            : (isPaid ? 'Active' : 'Unpaid'));

    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Member ID card')),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async {
            ref.invalidate(myMembershipProvider);
            await ref.read(myMembershipProvider.future);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (membershipAsync.hasError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: ErrorRetryView(
                      title: 'Could not refresh membership details',
                      subtitle: membershipAsync.error is ApiException
                          ? (membershipAsync.error as ApiException).message
                          : null,
                      onRetry: () => ref.invalidate(myMembershipProvider),
                    ),
                  ),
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
                        name: user.fullName,
                        photoUrl: user.photoUrl,
                        size: 88,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        user.fullName,
                        style: text.headlineMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user.subtitle,
                        style: text.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      const Divider(),
                      if (memberCode != null && memberCode.isNotEmpty) ...[
                        _MetaRow(
                          label: 'Member ID',
                          value: memberCode,
                          mono: true,
                        ),
                        const Divider(),
                      ],
                      _MetaRow(
                        label: 'Reg. number',
                        value: regNo,
                        mono: true,
                      ),
                      const Divider(),
                      _MetaRow(
                        label: 'Session',
                        value: (user.session != null &&
                                user.session!.isNotEmpty)
                            ? user.session!
                            : '—',
                      ),
                      const Divider(),
                      _MetaRow(label: 'Status / Valid till', value: validLabel),
                      const Divider(),
                      const SizedBox(height: AppSpacing.lg),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border:
                              Border.all(color: AppColors.divider, width: 1),
                        ),
                        child: QrImageView(
                          data: displayId,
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
                const SizedBox(height: AppSpacing.lg),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppColors.surface,
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: displayId));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Member ID copied')),
                    );
                  },
                  child: const Text('Copy Member ID'),
                ),
                if (summary != null && summary.payments.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xl),
                  Text('Payment history', style: text.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: Column(
                      children: [
                        for (int i = 0; i < summary.payments.length; i++) ...[
                          _PaymentTile(payment: summary.payments[i]),
                          if (i < summary.payments.length - 1) const Divider(),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final MembershipPayment payment;
  const _PaymentTile({required this.payment});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '৳${payment.amountBdt} · ${payment.paymentMethod.label}',
                  style: text.titleSmall?.merge(AppTheme.tabular),
                ),
                const SizedBox(height: 2),
                Text(
                  AppFormatters.fullDate(payment.paidAt),
                  style: text.bodySmall?.merge(AppTheme.tabular),
                ),
                if (payment.reference.isNotEmpty)
                  Text(
                    'Ref: ${payment.reference}',
                    style: text.bodySmall,
                  ),
              ],
            ),
          ),
          if (payment.recordedByName != null &&
              payment.recordedByName!.isNotEmpty)
            Text(
              payment.recordedByName!,
              style: text.bodySmall,
            ),
        ],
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
