import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  void _showGuidelines(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Community guidelines',
              style: Theme.of(ctx).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            const Text(
              '1. Keep posts relevant to SUST SWE academics, events, careers, and community.\n'
              '2. Member posts are reviewed by a society moderator before going live.\n'
              '3. Respectful comments only. Report anything abusive or off-topic.\n'
              '4. Anonymous concerns are strictly confidential and reviewed by the GS and Faculty Advisor.',
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Got it'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _roleBadges(AppUser user) {
    return [
      if (user.isPrimaryAdmin) 'Primary Admin (GS)',
      if (!user.isPrimaryAdmin && user.isAdmin) 'Admin',
      if (user.isModerator) 'Moderator',
      if (user.isAdvisor) 'Advisor',
      if (user.isCommitteeMember) 'Committee',
    ];
  }

  Future<void> _openMembershipRequestDialog(
    BuildContext context,
    WidgetRef ref,
    int feeBdt,
  ) async {
    final refCtrl = TextEditingController();
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Request society membership'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Already deposited the ৳$feeBdt membership fee at the bank? Submit this request to the current General Secretary for approval.',
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: refCtrl,
                decoration: const InputDecoration(
                  labelText: 'Bank slip / receipt reference (optional)',
                  hintText: 'e.g. Sonali Bank slip #12345',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      var popped = false;
                      setDialogState(() => submitting = true);
                      try {
                        await ref
                            .read(appRepositoryProvider)
                            .requestMembership(bankReference: refCtrl.text);
                        ref.invalidate(myMembershipProvider);
                        if (ctx.mounted) {
                          popped = true;
                          Navigator.of(ctx).pop();
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Membership request sent to the General Secretary.',
                              ),
                            ),
                          );
                        }
                      } on ApiException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text(e.message)),
                          );
                        }
                      } finally {
                        if (!popped && ctx.mounted) {
                          setDialogState(() => submitting = false);
                        }
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Send request'),
            ),
          ],
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 500), () {
      refCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    if (user == null) {
      return const Scaffold(body: SizedBox.shrink());
    }

    final settings =
        ref.watch(publicSettingsProvider).value ?? const PublicSettings.defaults();
    final membership = ref.watch(myMembershipProvider).value;
    final isPaidMember = membership?.isPaidMember ?? user.isPaidMember;
    final memberCode = membership?.membership?.memberCode ?? user.memberCode;

    final myPostsPage = ref.watch(myPostsProvider).value;
    final pendingCount = (myPostsPage?.items ?? const <PostItem>[])
        .where((p) => p.status == PostStatus.pending)
        .length;
    final conns = ref.watch(connectionsProvider).value ?? const <ConnectionItem>[];
    final acceptedConns = conns.where((c) => c.isAccepted).length;
    final unreadNotifs = ref.watch(unreadNotificationCountProvider);
    final roleBadges = _roleBadges(user);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: const [NotificationBellButton()],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          await ref.read(authProvider.notifier).refreshUser();
          ref.invalidate(myMembershipProvider);
          ref.invalidate(myPostsProvider);
          ref.invalidate(connectionsProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Container(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(
                  bottom: BorderSide(color: AppColors.divider, width: 1),
                ),
              ),
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppAvatar(
                        name: user.fullName,
                        photoUrl: user.photoUrl,
                        size: 64,
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(user.fullName, style: text.headlineMedium),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              user.subtitle,
                              style: text.bodyMedium
                                  ?.copyWith(color: AppColors.textSecondary)
                                  .merge(AppTheme.tabular),
                            ),
                            if (user.regNo != null &&
                                user.regNo!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                user.regNo!,
                                style: text.bodySmall?.merge(AppTheme.tabular),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (roleBadges.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: roleBadges
                          .map(
                            (badge) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: badge == 'Primary Admin (GS)'
                                    ? AppColors.ink
                                    : AppColors.surface2,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.sm,
                                ),
                              ),
                              child: Text(
                                badge,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: badge == 'Primary Admin (GS)'
                                      ? Colors.white
                                      : AppColors.ink,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.surface,
                      ),
                      onPressed: () => context.push('/profile/edit'),
                      child: const Text('Edit profile'),
                    ),
                  ),
                  if (!isPaidMember && user.kind == PersonKind.student) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            membership?.latestRequest?.isPending == true
                                ? 'Membership request pending GS approval'
                                : "You're not a paid member yet — ৳${settings.membershipFeeBdt}",
                            style: text.titleSmall?.merge(AppTheme.tabular),
                          ),
                          const SizedBox(height: 4),
                          if (membership?.latestRequest?.isPending == true) ...[
                            Text(
                              'Your offline bank payment request has been sent to the current General Secretary for review.',
                              style: text.bodySmall,
                            ),
                            if (membership!.latestRequest!.bankReference.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Bank ref: ${membership.latestRequest!.bankReference}',
                                style: text.bodySmall,
                              ),
                            ],
                          ] else ...[
                            Text(
                              'Pay the membership fee via bank, then request membership from your account for General Secretary approval.',
                              style: text.bodySmall,
                            ),
                            if (membership?.latestRequest?.isRejected == true) ...[
                              const SizedBox(height: 6),
                              Text(
                                membership!.latestRequest!.rejectReason != null &&
                                        membership.latestRequest!.rejectReason!.isNotEmpty
                                    ? 'Previous request rejected: ${membership.latestRequest!.rejectReason}'
                                    : 'Your previous membership request was rejected. You can request again.',
                                style: text.bodySmall
                                    ?.copyWith(color: AppColors.pendingText),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.md),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: () => _openMembershipRequestDialog(
                                  context,
                                  ref,
                                  settings.membershipFeeBdt,
                                ),
                                child: const Text('Request membership'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ] else if (isPaidMember) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.verified_outlined,
                            size: 20,
                            color: AppColors.ink,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  memberCode != null && memberCode.isNotEmpty
                                      ? 'Active member · $memberCode'
                                      : 'Active committee member',
                                  style:
                                      text.titleSmall?.merge(AppTheme.tabular),
                                ),
                                if (membership != null &&
                                    membership.payments.isNotEmpty)
                                  Text(
                                    'Last payment: ৳${membership.payments.first.amountBdt} via ${membership.payments.first.paymentMethod.label} on ${AppFormatters.fullDate(membership.payments.first.paidAt)}',
                                    style:
                                        text.bodySmall?.merge(AppTheme.tabular),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (user.profileCompletionSteps < 6) ...[
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Profile ${user.profileCompletionSteps} of 6 complete',
                          style: text.bodySmall?.merge(AppTheme.tabular),
                        ),
                        TextButton(
                          onPressed: () => context.push('/profile/edit'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          child: const Text('Complete'),
                        ),
                      ],
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.full),
                      child: LinearProgressIndicator(
                        value: user.profileCompletionSteps / 6,
                        minHeight: 6,
                        backgroundColor: AppColors.surface2,
                        valueColor:
                            const AlwaysStoppedAnimation(AppColors.primary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _InsetGroup(
                    children: [
                      if (isPaidMember ||
                          (user.regNo ?? '').isNotEmpty ||
                          (memberCode ?? '').isNotEmpty)
                        _GroupRow(
                          label: 'Member ID card',
                          trailingText: memberCode ?? user.regNo,
                          onTap: () => context.push('/profile/id-card'),
                        ),
                      _GroupRow(
                        label: 'Notifications',
                        trailingText:
                            unreadNotifs > 0 ? '$unreadNotifs unread' : null,
                        onTap: () => context.push('/notifications'),
                      ),
                      _GroupRow(
                        label: 'Connections',
                        trailingText: '$acceptedConns',
                        onTap: () => context.push('/people/connections'),
                      ),
                      _GroupRow(
                        label: 'My posts',
                        trailingText:
                            pendingCount > 0 ? '$pendingCount pending' : null,
                        onTap: () => context.push('/profile/my-posts'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _InsetGroup(
                    children: [
                      _GroupRow(
                        label: 'Raise a concern',
                        onTap: () => context.push('/complaints/raise'),
                      ),
                      _GroupRow(
                        label: 'Track a concern',
                        onTap: () => context.push('/complaints/track'),
                      ),
                      _GroupRow(
                        label: 'Account & security',
                        onTap: () => context.push('/profile/security'),
                      ),
                    ],
                  ),
                  if (user.isCommitteeOrAbove) ...[
                    const SizedBox(height: AppSpacing.lg),
                    _InsetGroup(
                      children: [
                        _GroupRow(
                          label: 'Admin console',
                          trailingText: user.primaryRoleLabel.toUpperCase(),
                          onTap: () => context.push('/admin'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  _InsetGroup(
                    children: [
                      _GroupRow(
                        label: 'Community guidelines',
                        onTap: () => _showGuidelines(context),
                      ),
                      InkWell(
                        onTap: () async {
                          final ok = await showConfirmDialog(
                            context,
                            title: 'Log out',
                            message: 'You can sign back in anytime.',
                            confirmLabel: 'Log out',
                          );
                          if (ok) {
                            await ref.read(authProvider.notifier).logout();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: 14,
                          ),
                          child: Text(
                            'Log out',
                            style: text.titleSmall,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsetGroup extends StatelessWidget {
  final List<Widget> children;
  const _InsetGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.divider, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1) const Divider(),
          ],
        ],
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  final String label;
  final String? trailingText;
  final VoidCallback onTap;

  const _GroupRow({
    required this.label,
    this.trailingText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Expanded(child: Text(label, style: text.bodyMedium)),
              if (trailingText != null && trailingText!.isNotEmpty) ...[
                Text(
                  trailingText!,
                  style: text.bodySmall?.merge(AppTheme.tabular),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
