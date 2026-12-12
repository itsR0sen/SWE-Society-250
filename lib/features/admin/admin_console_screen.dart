import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class AdminConsoleScreen extends ConsumerWidget {
  const AdminConsoleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    if (me == null || !me.isCommitteeOrAbove) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin console')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'Access restricted',
        ),
      );
    }

    final pendingPosts = ref.watch(pendingPostsProvider).value ?? const [];
    final pendingAch = ref.watch(pendingAchievementsProvider).value ?? const [];
    final allUsers = ref.watch(allUsersProvider).value ?? const [];
    final pendingAlumni =
        allUsers.where((u) => u.type == UserType.alumni && !u.approved).length;
    final reports = ref.watch(reportsProvider).value ?? const [];
    final complaints = me.canHandleComplaints
        ? (ref.watch(complaintsForHandlerProvider(me)).value ?? const [])
        : const <ComplaintItem>[];
    final openConcerns = complaints.where((c) => !c.isClosed).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Admin console')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                _StatTile(label: 'Posts', count: pendingPosts.length),
                const SizedBox(width: AppSpacing.sm),
                _StatTile(label: 'Alumni', count: pendingAlumni),
                const SizedBox(width: AppSpacing.sm),
                _StatTile(label: 'Reports', count: reports.length),
                if (me.canHandleComplaints) ...[
                  const SizedBox(width: AppSpacing.sm),
                  _StatTile(label: 'Concerns', count: openConcerns),
                ],
              ],
            ),
          ),
          const Divider(),
          if (me.isModeratorOrAbove) ...[
            ListTile(
              title: const Text('Post approval queue'),
              trailing: _CountChevron(count: pendingPosts.length),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const _PostQueueScreen()),
              ),
            ),
            const Divider(),
            ListTile(
              title: const Text('Achievement queue'),
              trailing: _CountChevron(count: pendingAch.length),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const _AchievementQueueScreen()),
              ),
            ),
            const Divider(),
            ListTile(
              title: const Text('Alumni verification'),
              trailing: _CountChevron(count: pendingAlumni),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const _AlumniVerifyScreen()),
              ),
            ),
            const Divider(),
            ListTile(
              title: const Text('Members & roles'),
              subtitle: const Text('Mark ৳1,000 paid members and assign roles'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => _MembersManageScreen(me: me)),
              ),
            ),
            const Divider(),
            ListTile(
              title: const Text('Reports queue'),
              trailing: _CountChevron(count: reports.length),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const _ReportsQueueScreen()),
              ),
            ),
            const Divider(),
          ],
          if (me.canHandleComplaints) ...[
            ListTile(
              title: const Text('Concerns inbox'),
              subtitle: Text(
                me.isAdvisor
                    ? 'All routes (Society & Advisor only)'
                    : 'Society grievance route',
              ),
              trailing: _CountChevron(count: openConcerns),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => _ConcernsInboxScreen(handler: me)),
              ),
            ),
            const Divider(),
          ],
          ListTile(
            title: const Text('Add event'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showAddEventSheet(context, ref),
          ),
          const Divider(),
          ListTile(
            title: const Text('Add academic calendar entry'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showAddCalendarSheet(context, ref),
          ),
          const Divider(),
          ListTile(
            title: const Text('Add committee member'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showAddCommitteeSheet(context, ref),
          ),
          if (!ref.watch(repositoryProvider).isDemoMode) ...[
            const Divider(),
            ListTile(
              title: const Text('Seed initial data to Firestore'),
              subtitle:
                  const Text('Populates sample committee, events, calendar & wall'),
              trailing: const Icon(Icons.cloud_upload_outlined),
              onTap: () async {
                final ok = await showConfirmDialog(
                  context,
                  title: 'Seed initial data',
                  message:
                      'This writes sample committee, events, calendar, and achievements to Firestore.',
                  confirmLabel: 'Seed',
                );
                if (ok) {
                  await ref.read(repositoryProvider).seedInitialData();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Initial data seeded')),
                    );
                  }
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  void _showAddEventSheet(BuildContext context, WidgetRef ref) {
    final titleCtrl = TextEditingController();
    final venueCtrl = TextEditingController();
    final orgCtrl = TextEditingController(text: 'SUST SWE Society');
    final descCtrl = TextEditingController();
    final regCtrl = TextEditingController();
    DateTime startAt = DateTime.now().add(const Duration(days: 3));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
              24, 0, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('New event',
                    style: Theme.of(ctx).textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: AppSpacing.md),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Date'),
                  trailing: Text(AppFormatters.fullDate(startAt),
                      style: AppTheme.tabular),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: startAt,
                      firstDate: DateTime.now().subtract(const Duration(days: 30)),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (d != null) setState(() => startAt = d);
                  },
                ),
                TextField(
                  controller: venueCtrl,
                  decoration: const InputDecoration(labelText: 'Venue'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: orgCtrl,
                  decoration: const InputDecoration(labelText: 'Organizer'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: regCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Registration link (optional Google Form)',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      if (titleCtrl.text.trim().isEmpty) return;
                      await ref.read(repositoryProvider).createEvent(
                            EventItem(
                              id: 'ev_${DateTime.now().microsecondsSinceEpoch}',
                              title: titleCtrl.text.trim(),
                              startAt: startAt,
                              venue: venueCtrl.text.trim(),
                              organizer: orgCtrl.text.trim(),
                              description: descCtrl.text.trim(),
                              registerUrl: regCtrl.text.trim().isEmpty
                                  ? null
                                  : regCtrl.text.trim(),
                            ),
                          );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    child: const Text('Publish event'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddCalendarSheet(BuildContext context, WidgetRef ref) {
    final titleCtrl = TextEditingController();
    final sourceCtrl = TextEditingController(text: 'https://www.sust.edu/d/swe');
    CalendarCategory cat = CalendarCategory.exam;
    DateTime date = DateTime.now().add(const Duration(days: 7));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
              24, 0, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('New calendar entry',
                    style: Theme.of(ctx).textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<CalendarCategory>(
                  initialValue: cat,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: CalendarCategory.values
                      .map((c) => DropdownMenuItem(value: c, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => cat = v);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Date'),
                  trailing: Text(AppFormatters.fullDate(date),
                      style: AppTheme.tabular),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: date,
                      firstDate: DateTime(2025),
                      lastDate: DateTime(2028),
                    );
                    if (d != null) setState(() => date = d);
                  },
                ),
                TextField(
                  controller: sourceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Official department notice URL',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      if (titleCtrl.text.trim().isEmpty) return;
                      await ref.read(repositoryProvider).createCalendarEntry(
                            CalendarEntry(
                              id: 'cal_${DateTime.now().microsecondsSinceEpoch}',
                              date: date,
                              title: titleCtrl.text.trim(),
                              category: cat,
                              sourceUrl: sourceCtrl.text.trim().isEmpty
                                  ? null
                                  : sourceCtrl.text.trim(),
                            ),
                          );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    child: const Text('Save entry'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddCommitteeSheet(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final roleCtrl = TextEditingController();
    final sessionCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final respCtrl = TextEditingController();
    String group = 'Secretaries';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
              24, 0, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Add committee member',
                    style: Theme.of(ctx).textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: roleCtrl,
                  decoration: const InputDecoration(labelText: 'Role title'),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: group,
                  decoration: const InputDecoration(labelText: 'Group'),
                  items: const [
                    DropdownMenuItem(
                        value: 'Leadership', child: Text('Leadership')),
                    DropdownMenuItem(
                        value: 'Secretaries', child: Text('Secretaries')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => group = v);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: sessionCtrl,
                  decoration: const InputDecoration(labelText: 'Session'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: emailCtrl,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: respCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Responsibilities (one per line)',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      if (nameCtrl.text.trim().isEmpty ||
                          roleCtrl.text.trim().isEmpty) {
                        return;
                      }
                      final resps = respCtrl.text
                          .split('\n')
                          .map((s) => s.trim())
                          .where((s) => s.isNotEmpty)
                          .toList();
                      await ref.read(repositoryProvider).saveCommitteeMember(
                            CommitteeMember(
                              id: 'cm_${DateTime.now().microsecondsSinceEpoch}',
                              name: nameCtrl.text.trim(),
                              roleTitle: roleCtrl.text.trim(),
                              group: group,
                              session: sessionCtrl.text.trim(),
                              order: group == 'Leadership' ? 4 : 10,
                              responsibilities: resps,
                              email: emailCtrl.text.trim(),
                            ),
                          );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    child: const Text('Save member'),
                  ),
                ),
              ],
            ),
          ),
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

class _PostQueueScreen extends ConsumerWidget {
  const _PostQueueScreen();

  Future<void> _rejectWithReason(
    BuildContext context,
    WidgetRef ref,
    PostItem post,
    PostStatus targetStatus,
  ) async {
    const reasons = [
      'Off-topic',
      'Inappropriate',
      'Duplicate',
      'Needs more info',
      'Other',
    ];
    String selected = reasons.first;
    final customCtrl = TextEditingController();

    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
              24, 0, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                targetStatus == PostStatus.needsEdit
                    ? 'Request edit'
                    : 'Reject post',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              RadioGroup<String>(
                groupValue: selected,
                onChanged: (v) {
                  if (v != null) setState(() => selected = v);
                },
                child: Column(
                  children: reasons
                      .map((r) => RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: Text(r),
                            value: r,
                            activeColor: AppColors.primary,
                          ))
                      .toList(),
                ),
              ),
              if (selected == 'Other')
                TextField(
                  controller: customCtrl,
                  decoration: const InputDecoration(hintText: 'Write reason'),
                ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final finalReason = selected == 'Other' &&
                            customCtrl.text.trim().isNotEmpty
                        ? customCtrl.text.trim()
                        : selected;
                    Navigator.of(ctx).pop(finalReason);
                  },
                  child: const Text('Send'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (reason != null) {
      await ref.read(repositoryProvider).updatePostStatus(
            post.id,
            targetStatus,
            rejectReason: reason,
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingAsync = ref.watch(pendingPostsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Post approval queue')),
      body: pendingAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load queue',
        ),
        data: (posts) {
          if (posts.isEmpty) {
            return const EmptyStateView(
              icon: Icons.check_circle_outline,
              title: 'No posts waiting for review',
            );
          }
          return ListView.separated(
            itemCount: posts.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (_, idx) {
              final p = posts[idx];
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppAvatar(name: p.authorName, photoUrl: p.authorPhoto),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.authorName,
                                  style: Theme.of(context).textTheme.titleSmall),
                              Text(
                                '${p.authorSession} · ${AppFormatters.relativeTime(p.createdAt)}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.merge(AppTheme.tabular),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(p.text),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => _rejectWithReason(
                              context, ref, p, PostStatus.rejected),
                          child: const Text('Reject'),
                        ),
                        const SizedBox(width: 4),
                        OutlinedButton(
                          onPressed: () => _rejectWithReason(
                              context, ref, p, PostStatus.needsEdit),
                          child: const Text('Edit'),
                        ),
                        const Spacer(),
                        FilledButton(
                          onPressed: () => ref
                              .read(repositoryProvider)
                              .updatePostStatus(p.id, PostStatus.live),
                          child: const Text('Approve'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _AchievementQueueScreen extends ConsumerWidget {
  const _AchievementQueueScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pendingAchievementsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Achievement queue')),
      body: async.when(
        loading: () => const SkeletonList(count: 2),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load queue',
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.check_circle_outline,
              title: 'No pending achievements',
            );
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (_, idx) {
              final a = items[idx];
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.title, style: Theme.of(context).textTheme.titleSmall),
                    Text(a.people, style: Theme.of(context).textTheme.bodySmall),
                    if (a.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(a.description),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => ref
                              .read(repositoryProvider)
                              .updateAchievementStatus(
                                  a.id, PostStatus.rejected),
                          child: const Text('Reject'),
                        ),
                        const Spacer(),
                        OutlinedButton(
                          onPressed: () => ref
                              .read(repositoryProvider)
                              .updateAchievementStatus(a.id, PostStatus.live,
                                  featured: true),
                          child: const Text('Feature'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => ref
                              .read(repositoryProvider)
                              .updateAchievementStatus(a.id, PostStatus.live),
                          child: const Text('Approve'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _AlumniVerifyScreen extends ConsumerWidget {
  const _AlumniVerifyScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(allUsersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Alumni verification')),
      body: usersAsync.when(
        loading: () => const SkeletonList(count: 2),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load alumni',
        ),
        data: (users) {
          final pending = users
              .where((u) => u.type == UserType.alumni && !u.approved)
              .toList();
          if (pending.isEmpty) {
            return const EmptyStateView(
              icon: Icons.check_circle_outline,
              title: 'No alumni waiting for verification',
            );
          }
          return ListView.separated(
            itemCount: pending.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (_, idx) {
              final u = pending[idx];
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.name, style: Theme.of(context).textTheme.titleSmall),
                    Text(
                      'Reg: ${u.regNo} · Batch: ${u.session}',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.merge(AppTheme.tabular),
                    ),
                    Text(u.subtitle,
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FilledButton(
                          onPressed: () => ref
                              .read(repositoryProvider)
                              .approveAlumni(u.uid, true),
                          child: const Text('Approve alumni'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _MembersManageScreen extends ConsumerWidget {
  final AppUser me;
  const _MembersManageScreen({required this.me});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(allUsersProvider);
    final canAssignRoles = me.isGs || me.isAdvisor;

    return Scaffold(
      appBar: AppBar(title: const Text('Members & roles')),
      body: usersAsync.when(
        loading: () => const SkeletonList(count: 4),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load users',
        ),
        data: (users) {
          final sorted = List<AppUser>.from(users)
            ..sort((a, b) => a.name.compareTo(b.name));
          return ListView.separated(
            itemCount: sorted.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (_, idx) {
              final u = sorted[idx];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    AppAvatar(name: u.name, photoUrl: u.photoUrl, size: 40),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(u.name,
                              style: Theme.of(context).textTheme.titleSmall),
                          Text(
                            '${u.regNo} · ${u.memberId ?? 'Unpaid'} · ${u.role.name}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.merge(AppTheme.tabular),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('Member', style: TextStyle(fontSize: 12)),
                            Switch(
                              value: u.isMember,
                              activeTrackColor: AppColors.primary,
                              onChanged: (v) => ref
                                  .read(repositoryProvider)
                                  .toggleMembership(u.uid, v),
                            ),
                          ],
                        ),
                        if (canAssignRoles && u.uid != me.uid)
                          DropdownButton<UserRole>(
                            value: u.role,
                            isDense: true,
                            underline: const SizedBox.shrink(),
                            items: UserRole.values
                                .map((r) => DropdownMenuItem(
                                    value: r, child: Text(r.name)))
                                .toList(),
                            onChanged: (r) {
                              if (r != null) {
                                ref
                                    .read(repositoryProvider)
                                    .updateUserRole(u.uid, r);
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ReportsQueueScreen extends ConsumerWidget {
  const _ReportsQueueScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(reportsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Reports queue')),
      body: async.when(
        loading: () => const SkeletonList(count: 2),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load reports',
        ),
        data: (reports) {
          if (reports.isEmpty) {
            return const EmptyStateView(
              icon: Icons.check_circle_outline,
              title: 'No open reports',
            );
          }
          return ListView.separated(
            itemCount: reports.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (_, idx) {
              final r = reports[idx];
              return ListTile(
                contentPadding: const EdgeInsets.all(AppSpacing.lg),
                title: Text(r.reason,
                    style: Theme.of(context).textTheme.titleSmall),
                subtitle: Text('${r.targetPreview}\n${r.targetPath}'),
                isThreeLine: true,
                trailing: TextButton(
                  onPressed: () =>
                      ref.read(repositoryProvider).dismissReport(r.id),
                  child: const Text('Dismiss'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

enum _ConcernTab { open, escalated, closed }

class _ConcernsInboxScreen extends ConsumerStatefulWidget {
  final AppUser handler;
  const _ConcernsInboxScreen({required this.handler});

  @override
  ConsumerState<_ConcernsInboxScreen> createState() =>
      _ConcernsInboxScreenState();
}

class _ConcernsInboxScreenState extends ConsumerState<_ConcernsInboxScreen> {
  _ConcernTab _tab = _ConcernTab.open;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(complaintsForHandlerProvider(widget.handler));

    return Scaffold(
      appBar: AppBar(title: const Text('Concerns inbox')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SegmentedBar<_ConcernTab>(
              items: const [
                (_ConcernTab.open, 'Open'),
                (_ConcernTab.escalated, 'Escalated'),
                (_ConcernTab.closed, 'Closed'),
              ],
              selected: _tab,
              onChanged: (t) => setState(() => _tab = t),
            ),
          ),
          const Divider(),
          Expanded(
            child: async.when(
              loading: () => const SkeletonList(count: 3),
              error: (_, _) => const EmptyStateView(
                icon: Icons.error_outline,
                title: 'Could not load concerns',
              ),
              data: (items) {
                final filtered = items.where((c) {
                  return switch (_tab) {
                    _ConcernTab.open =>
                      c.status == ComplaintStatus.submitted ||
                          c.status == ComplaintStatus.underReview,
                    _ConcernTab.escalated =>
                      c.status == ComplaintStatus.escalated ||
                          c.status == ComplaintStatus.forwarded,
                    _ConcernTab.closed => c.isClosed,
                  };
                }).toList();

                if (filtered.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.shield_outlined,
                    title: 'No concerns in this view',
                  );
                }

                return ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (_, idx) {
                    final c = filtered[idx];
                    return ListTile(
                      contentPadding: const EdgeInsets.all(AppSpacing.lg),
                      title: Row(
                        children: [
                          Text(
                            c.trackingCode,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (c.isOverdue)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                border: Border.all(color: AppColors.ink),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'Overdue',
                                style: TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            '${c.category} · ${c.route == ComplaintRoute.advisor ? 'Advisor only' : 'Society'} · ${AppFormatters.relativeTime(c.createdAt)}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.merge(AppTheme.tabular),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            c.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => _ConcernDetailScreen(
                            complaint: c,
                            handler: widget.handler,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ConcernDetailScreen extends ConsumerStatefulWidget {
  final ComplaintItem complaint;
  final AppUser handler;
  const _ConcernDetailScreen({required this.complaint, required this.handler});

  @override
  ConsumerState<_ConcernDetailScreen> createState() =>
      _ConcernDetailScreenState();
}

class _ConcernDetailScreenState extends ConsumerState<_ConcernDetailScreen> {
  late ComplaintStatus _status;
  late TextEditingController _responseCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.complaint.status;
    _responseCtrl = TextEditingController(text: widget.complaint.response);
  }

  @override
  void dispose() {
    _responseCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({ComplaintStatus? overrideStatus}) async {
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).updateComplaint(
            trackingCode: widget.complaint.trackingCode,
            status: overrideStatus ?? _status,
            response: _responseCtrl.text,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Concern updated')),
        );
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.complaint;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text(c.trackingCode)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              ComplaintStatusChip(status: c.status),
              const SizedBox(width: 8),
              Text(
                c.route == ComplaintRoute.advisor
                    ? 'Faculty Advisor only'
                    : 'Society grievance',
                style: text.bodySmall,
              ),
              const Spacer(),
              Text(
                AppFormatters.fullDate(c.createdAt),
                style: text.bodySmall?.merge(AppTheme.tabular),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(c.category, style: text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(c.text, style: text.bodyLarge),
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          const SizedBox(height: AppSpacing.lg),
          DropdownButtonFormField<ComplaintStatus>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: ComplaintStatus.values
                .map((s) => DropdownMenuItem(value: s, child: Text(s.name)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _status = v);
            },
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _responseCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Response to submitter (visible via tracking code)',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (widget.handler.isGs && c.status != ComplaintStatus.escalated) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _saving
                    ? null
                    : () => _save(overrideStatus: ComplaintStatus.escalated),
                child: const Text('Escalate to Faculty Advisor'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (widget.handler.isAdvisor &&
              c.status != ComplaintStatus.forwarded) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _saving
                    ? null
                    : () => _save(overrideStatus: ComplaintStatus.forwarded),
                child: const Text('Forward to Department Head'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : () => _save(),
              child: const Text('Update'),
            ),
          ),
        ],
      ),
    );
  }
}
