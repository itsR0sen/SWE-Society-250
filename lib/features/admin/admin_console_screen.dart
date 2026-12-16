import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../events/academic_calendar_screen.dart';
import '../events/events_screen.dart';
import 'admin_membership_requests_screen.dart';
import 'admin_queues_screen.dart';

class AdminConsoleScreen extends ConsumerWidget {
  const AdminConsoleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authProvider).value;
    if (me == null || !me.isCommitteeOrAbove) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin console')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'Access restricted',
        ),
      );
    }

    final isAdvisorOnly = me.isAdvisor && !me.isAdmin;
    final showModQueues = me.canModerateContent;

    final pendingPostsCount = showModQueues
        ? (ref.watch(pendingPostsProvider).value?.items.length ?? 0)
        : 0;
    final pendingAchCount = me.isAdmin
        ? (ref.watch(pendingAchievementsProvider).value?.items.length ?? 0)
        : 0;
    final pendingAlumniCount = showModQueues
        ? (ref
                .watch(
                  adminPersonsProvider((
                    q: null,
                    kind: PersonKind.alumni,
                    status: UserStatus.pendingApproval,
                    pendingApproval: true,
                  )),
                )
                .value
                ?.items
                .length ??
            0)
        : 0;
    final pendingMembershipReqsCount = me.isPrimaryAdmin
        ? (ref.watch(pendingMembershipRequestsProvider).value?.length ?? 0)
        : 0;
    final reportsCount = me.canManageReports
        ? (ref.watch(reportsProvider).value?.items.length ?? 0)
        : 0;
    final concernsArgs = (
      status: null,
      route: me.isAdvisor ? null : ConcernRoute.society,
    );
    final openConcernsCount = me.canHandleConcerns
        ? (ref.watch(concernsProvider(concernsArgs)).value?.items ??
                const <ConcernItem>[])
            .where((c) => !c.isClosed)
            .length
        : 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(isAdvisorOnly ? 'Advisor console' : 'Admin console'),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          if (showModQueues) {
            ref.invalidate(pendingPostsProvider);
            ref.invalidate(pendingAchievementsProvider);
            ref.invalidate(
              adminPersonsProvider((
                q: null,
                kind: PersonKind.alumni,
                status: UserStatus.pendingApproval,
                pendingApproval: true,
              )),
            );
          }
          if (me.canManageReports) ref.invalidate(reportsProvider);
          if (me.canHandleConcerns) {
            ref.invalidate(concernsProvider(concernsArgs));
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  if (showModQueues) ...[
                    _StatTile(label: 'Posts', count: pendingPostsCount),
                    const SizedBox(width: AppSpacing.sm),
                    _StatTile(label: 'Alumni', count: pendingAlumniCount),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  if (me.canManageReports)
                    _StatTile(label: 'Reports', count: reportsCount),
                  if (me.canHandleConcerns) ...[
                    if (me.canManageReports) const SizedBox(width: AppSpacing.sm),
                    _StatTile(label: 'Concerns', count: openConcernsCount),
                  ],
                ],
              ),
            ),
            const Divider(),
            if (showModQueues) ...[
              ListTile(
                title: const Text('Post approval queue'),
                trailing: _CountChevron(count: pendingPostsCount),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminPostQueueScreen(),
                  ),
                ),
              ),
              const Divider(),
              if (me.isAdmin) ...[
                ListTile(
                  title: const Text('Achievement queue'),
                  subtitle: const Text(
                    'Verify & approve or reject student achievements',
                  ),
                  trailing: _CountChevron(count: pendingAchCount),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AdminAchievementQueueScreen(),
                    ),
                  ),
                ),
                const Divider(),
              ],
              ListTile(
                title: const Text('Alumni verification'),
                trailing: _CountChevron(count: pendingAlumniCount),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminAlumniQueueScreen(),
                  ),
                ),
              ),
              const Divider(),
              ListTile(
                title: const Text('Paid memberships'),
                subtitle: const Text('Record ৳1,000 payments & toggle status'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminMembershipsScreen(),
                  ),
                ),
              ),
              const Divider(),
            ],
            if (me.canManageReports) ...[
              ListTile(
                title: const Text('Reports queue'),
                trailing: _CountChevron(count: reportsCount),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminReportsQueueScreen(),
                  ),
                ),
              ),
              const Divider(),
            ],
            if (me.canHandleConcerns) ...[
              ListTile(
                title: const Text('Concerns inbox'),
                subtitle: Text(
                  me.isAdvisor
                      ? 'All routes (Society & Advisor only)'
                      : 'Society grievance route',
                ),
                trailing: _CountChevron(count: openConcernsCount),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AdminConcernsInboxScreen(handler: me),
                  ),
                ),
              ),
              const Divider(),
            ],
            ListTile(
              title: const Text('Add event'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showEventEditorSheet(context, ref),
            ),
            const Divider(),
            ListTile(
              title: const Text('Add academic calendar entry'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showCalendarEditorSheet(context, ref),
            ),
            if (me.isAdmin) ...[
              const Divider(),
              ListTile(
                title: const Text('Persons directory & CSV import'),
                subtitle: const Text(
                  'Create/edit persons, manage roles, and dry-run CSV import',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin/persons'),
              ),
            ],
            if (me.isPrimaryAdmin) ...[
              const Divider(),
              ListTile(
                title: const Text('Membership requests'),
                subtitle: const Text(
                  'Approve or reject offline bank-payment requests (GS only)',
                ),
                trailing: _CountChevron(count: pendingMembershipReqsCount),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminMembershipRequestsScreen(),
                  ),
                ),
              ),
              const Divider(),
              ListTile(
                title: const Text('Admin panel management'),
                subtitle: const Text(
                  'Add or remove admins (General Secretary only)',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin/admins'),
              ),
              const Divider(),
              ListTile(
                title: const Text('Committees & GS handover'),
                subtitle: const Text(
                  'Add/remove committee members, manage terms, and transfer GS authority (GS only)',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin/committees'),
              ),
              const Divider(),
              ListTile(
                title: const Text('Identity & society settings'),
                subtitle: const Text(
                  'Email domains, roll range, faculty dept codes, fee & overdue days',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin/settings'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final int count;
  const _StatTile({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.merge(AppTheme.tabular),
            ),
            const SizedBox(height: 2),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _CountChevron extends StatelessWidget {
  final int count;
  const _CountChevron({required this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (count > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            child: Text(
              '$count',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)
                  .merge(AppTheme.tabular),
            ),
          ),
        const SizedBox(width: 4),
        const Icon(Icons.chevron_right),
      ],
    );
  }
}
