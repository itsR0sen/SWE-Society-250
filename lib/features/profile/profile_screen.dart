import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

/// Profile screen matching Stitch profile/code.html:
/// White header with full-width Edit profile button, completion bar, and inset grouped lists.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  void _showGuidelines(BuildContext context) {
    showModalBottomSheet(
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    final user = ref.watch(currentUserProvider).value;
    if (user == null) {
      return const Scaffold(body: SizedBox.shrink());
    }

    final myPosts = ref.watch(myPostsProvider(user.uid)).value ?? const [];
    final pendingCount =
        myPosts.where((p) => p.status == PostStatus.pending).length;
    final conns = ref.watch(myConnectionsProvider(user.uid)).value ?? const [];
    final acceptedConns = conns.where((c) => c.status == 'accepted').length;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        children: [
          // Header & Profile Completion on pure white surface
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
                      name: user.name,
                      photoUrl: user.photoUrl,
                      size: 64,
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name, style: text.headlineMedium),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            user.subtitle,
                            style: text.bodyMedium
                                ?.copyWith(color: AppColors.textSecondary)
                                .merge(AppTheme.tabular),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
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
                if (!user.isMember && user.type == UserType.student) ...[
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
                          "You're not a paid member yet — ৳1,000",
                          style: text.titleSmall?.merge(AppTheme.tabular),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pay the membership fee to the Treasurer to unlock posting and your digital Member ID.',
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ] else if (user.profileCompletionSteps < 6) ...[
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

          // Inset Grouped Lists (iOS Settings-inspired Stitch layout)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _InsetGroup(
                  children: [
                    if (user.isMember || user.regNo.isNotEmpty)
                      _GroupRow(
                        label: 'Member ID card',
                        trailingText:
                            user.regNo.isNotEmpty ? user.regNo : null,
                        onTap: () => context.push('/profile/id-card'),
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
                        trailingText: user.role.name.toUpperCase(),
                        onTap: () => context.push('/admin'),
                      ),
                    ],
                  ),
                ],
                if (repo.isDemoMode) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text('Preview mode: test roles', style: text.bodySmall),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('GS'),
                        selected: user.role == UserRole.gs,
                        onSelected: (_) =>
                            repo.switchDemoRole(UserRole.gs, isMember: true),
                      ),
                      ChoiceChip(
                        label: const Text('Advisor'),
                        selected: user.role == UserRole.advisor,
                        onSelected: (_) => repo.switchDemoRole(
                            UserRole.advisor,
                            isMember: true),
                      ),
                      ChoiceChip(
                        label: const Text('Paid Member'),
                        selected: user.role == UserRole.user && user.isMember,
                        onSelected: (_) =>
                            repo.switchDemoRole(UserRole.user, isMember: true),
                      ),
                      ChoiceChip(
                        label: const Text('Unpaid Student'),
                        selected: user.role == UserRole.user && !user.isMember,
                        onSelected: (_) => repo.switchDemoRole(
                            UserRole.user,
                            isMember: false),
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
                        if (ok) await repo.signOut();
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
