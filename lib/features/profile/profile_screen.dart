import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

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
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                AppAvatar(
                  name: user.name,
                  photoUrl: user.photoUrl,
                  size: 64,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.name, style: text.headlineMedium),
                      const SizedBox(height: 2),
                      Text(user.subtitle, style: text.bodySmall),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: () => context.push('/profile/edit'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(64, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Edit'),
                ),
              ],
            ),
          ),

          // Goal-gradient: profile completion or membership notice
          if (!user.isMember && user.type == UserType.student)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                    'Pay the membership fee to the Treasurer (bKash or in person) to unlock posting and your digital Member ID.',
                    style: text.bodySmall,
                  ),
                ],
              ),
            )
          else if (user.profileCompletionSteps < 6)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Profile ${user.profileCompletionSteps} of 6 complete',
                        style: text.bodySmall?.merge(AppTheme.tabular),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => context.push('/profile/edit'),
                        child: Text(
                          'Complete',
                          style: text.bodySmall?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: user.profileCompletionSteps / 6,
                    minHeight: 4,
                    backgroundColor: AppColors.surface2,
                    valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                  ),
                ],
              ),
            ),

          const Divider(),
          if (user.isMember || user.memberId != null) ...[
            ListTile(
              leading: const Icon(Icons.badge_outlined, color: AppColors.ink),
              title: const Text('Member ID card'),
              subtitle: user.memberId != null
                  ? Text(user.memberId!, style: AppTheme.tabular)
                  : null,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/profile/id-card'),
            ),
            const Divider(indent: 56),
          ],
          ListTile(
            leading: const Icon(Icons.people_outline, color: AppColors.ink),
            title: const Text('Connections'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$acceptedConns',
                    style: text.bodySmall?.merge(AppTheme.tabular)),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: () => context.push('/people/connections'),
          ),
          const Divider(indent: 56),
          ListTile(
            leading: const Icon(Icons.article_outlined, color: AppColors.ink),
            title: const Text('My posts'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pendingCount > 0)
                  Text('$pendingCount pending',
                      style: text.bodySmall?.merge(AppTheme.tabular)),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: () => context.push('/profile/my-posts'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.shield_outlined, color: AppColors.ink),
            title: const Text('Raise a concern'),
            subtitle: const Text('Anonymous grievance submission'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/complaints/raise'),
          ),
          const Divider(indent: 56),
          ListTile(
            leading: const Icon(Icons.search, color: AppColors.ink),
            title: const Text('Track a concern'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/complaints/track'),
          ),
          if (user.isCommitteeOrAbove) ...[
            const Divider(),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined,
                  color: AppColors.ink),
              title: const Text('Admin console'),
              subtitle: Text('Signed in as ${user.role.name.toUpperCase()}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/admin'),
            ),
          ],

          // Local preview role switcher — only visible in Demo Mode
          if (repo.isDemoMode) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Preview mode: test roles',
                style: text.bodySmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Wrap(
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
                    onSelected: (_) =>
                        repo.switchDemoRole(UserRole.advisor, isMember: true),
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
                    onSelected: (_) =>
                        repo.switchDemoRole(UserRole.user, isMember: false),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.ink),
            title: const Text('Log out'),
            onTap: () async {
              final ok = await showConfirmDialog(
                context,
                title: 'Log out',
                message: 'You can sign back in with your Google account anytime.',
                confirmLabel: 'Log out',
              );
              if (ok) await repo.signOut();
            },
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}
