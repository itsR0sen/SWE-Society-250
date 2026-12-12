import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_utils.dart';
import '../../core/widgets/common_widgets.dart';

class AdminConsoleScreen extends ConsumerWidget {
  const AdminConsoleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    if (me == null || !me.isCommitteeOrAbove) {
      return Scaffold(appBar: AppBar(title: const Text('Admin console')), body: const EmptyStateView(icon: Icons.lock_outline, title: 'Access restricted'));
    }

    final pendingPosts = ref.watch(pendingPostsProvider).value ?? const [];
    final pendingAch = ref.watch(pendingAchievementsProvider).value ?? const [];
    final payments = ref.watch(pendingPaymentsProvider).value ?? const [];
    final pendingAlumni = (ref.watch(allUsersProvider).value ?? const []).where((u) => u.type == UserType.alumni && !u.approved).length;
    final reports = ref.watch(reportsProvider).value ?? const [];
    final openConcerns = me.canHandleComplaints
        ? (ref.watch(complaintsForHandlerProvider(me)).value ?? const []).where((c) => !c.isClosed).length
        : 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Admin console')),
      body: ListView(
        children: [
          // Exact 4-column #EFEFEF stat tiles from desgin.zip admin_console/code.html
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                _stat(context, 'Posts', pendingPosts.length),
                const SizedBox(width: AppSpacing.sm),
                _stat(context, 'Payments', payments.length),
                const SizedBox(width: AppSpacing.sm),
                _stat(context, 'Alumni', pendingAlumni),
                const SizedBox(width: AppSpacing.sm),
                _stat(context, 'Concerns', openConcerns),
              ],
            ),
          ),
          const Divider(),
          if (me.isModeratorOrAbove) ...[
            InsetRow(title: 'Approval queue', trailingText: '${pendingPosts.length}', onTap: () => _push(context, const _PostQueueScreen())),
            const Divider(),
            InsetRow(title: 'Membership payments', trailingText: '${payments.length}', onTap: () => _push(context, const _PaymentsQueueScreen())),
            const Divider(),
            InsetRow(title: 'Achievement queue', trailingText: '${pendingAch.length}', onTap: () => _push(context, const _AchievementQueueScreen())),
            const Divider(),
            InsetRow(title: 'Alumni verification', trailingText: '$pendingAlumni', onTap: () => _push(context, const _AlumniVerifyScreen())),
            const Divider(),
            InsetRow(title: 'Reports', trailingText: reports.isEmpty ? null : '${reports.length}', onTap: () => _push(context, const _ReportsQueueScreen())),
            const Divider(),
            InsetRow(title: 'Members & roles', onTap: () => _push(context, _MembersManageScreen(me: me))),
            const Divider(),
          ],
          if (me.canHandleComplaints) ...[
            InsetRow(title: 'Concerns inbox', trailingText: '$openConcerns', onTap: () => _push(context, _ConcernsInboxScreen(handler: me))),
            const Divider(),
          ],
          InsetRow(title: 'Add event', onTap: () => _showAddEvent(context, ref)),
          const Divider(),
          InsetRow(title: 'Add academic calendar entry', onTap: () => _showAddCalendar(context, ref)),
          const Divider(),
          InsetRow(title: 'Add committee member', onTap: () => _showAddCommittee(context, ref)),
          if (!ref.watch(repositoryProvider).isDemoMode) ...[
            const Divider(),
            InsetRow(
              title: 'Seed initial data to Firestore',
              subtitle: 'Populates sample committee, events, calendar & wall',
              onTap: () async {
                final ok = await showConfirmDialog(context, title: 'Seed initial data', message: 'Write sample committee, events, calendar, and achievements to Firestore?', confirmLabel: 'Seed');
                if (ok) {
                  await ref.read(repositoryProvider).seedInitialData();
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Initial data seeded')));
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  void _push(BuildContext c, Widget w) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));

  Widget _stat(BuildContext context, String label, int n) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Column(
            children: [
              Text('$n', style: Theme.of(context).textTheme.headlineMedium?.merge(AppTheme.tabular)),
              const SizedBox(height: 2),
              Text(label, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      );

  void _showAddEvent(BuildContext context, WidgetRef ref) {
    final title = TextEditingController(), venue = TextEditingController(), org = TextEditingController(text: 'SUST SWE Society'), desc = TextEditingController(), reg = TextEditingController();
    var start = DateTime.now().add(const Duration(days: 3));
    showAppSheet(
      context,
      StatefulBuilder(
        builder: (ctx, setS) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('New event', style: Theme.of(ctx).textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Date'),
                trailing: Text(AppUtils.fullDate(start), style: AppTheme.tabular),
                onTap: () async {
                  final d = await showDatePicker(context: ctx, initialDate: start, firstDate: DateTime(2025), lastDate: DateTime(2028));
                  if (d != null) setS(() => start = d);
                },
              ),
              TextField(controller: venue, decoration: const InputDecoration(labelText: 'Venue')),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: org, decoration: const InputDecoration(labelText: 'Organizer')),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: desc, maxLines: 3, decoration: const InputDecoration(labelText: 'Description')),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: reg, decoration: const InputDecoration(labelText: 'Registration link (optional Google Form)')),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    if (title.text.trim().isEmpty) return;
                    await ref.read(repositoryProvider).createEvent(EventItem(
                          id: 'ev_${DateTime.now().microsecondsSinceEpoch}',
                          title: title.text.trim(),
                          startAt: start,
                          venue: venue.text.trim(),
                          organizer: org.text.trim(),
                          description: desc.text.trim(),
                          registerUrl: reg.text.trim().isEmpty ? null : reg.text.trim(),
                        ));
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Publish event'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddCalendar(BuildContext context, WidgetRef ref) {
    final title = TextEditingController(), src = TextEditingController(text: 'https://www.sust.edu/d/swe');
    var cat = CalendarCategory.exam;
    var date = DateTime.now().add(const Duration(days: 7));
    showAppSheet(
      context,
      StatefulBuilder(
        builder: (ctx, setS) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('New calendar entry', style: Theme.of(ctx).textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<CalendarCategory>(
                initialValue: cat,
                decoration: const InputDecoration(labelText: 'Category'),
                items: CalendarCategory.values.map((c) => DropdownMenuItem(value: c, child: Text(c.label))).toList(),
                onChanged: (v) => setS(() => cat = v ?? cat),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Date'),
                trailing: Text(AppUtils.fullDate(date), style: AppTheme.tabular),
                onTap: () async {
                  final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2025), lastDate: DateTime(2028));
                  if (d != null) setS(() => date = d);
                },
              ),
              TextField(controller: src, decoration: const InputDecoration(labelText: 'Official department notice URL')),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    if (title.text.trim().isEmpty) return;
                    await ref.read(repositoryProvider).createCalendarEntry(CalendarEntry(
                          id: 'cal_${DateTime.now().microsecondsSinceEpoch}',
                          date: date,
                          title: title.text.trim(),
                          category: cat,
                          sourceUrl: src.text.trim().isEmpty ? null : src.text.trim(),
                        ));
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Save entry'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddCommittee(BuildContext context, WidgetRef ref) {
    final name = TextEditingController(), role = TextEditingController(), session = TextEditingController(), email = TextEditingController(), resp = TextEditingController();
    var group = 'Secretaries';
    showAppSheet(
      context,
      StatefulBuilder(
        builder: (ctx, setS) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add committee member', style: Theme.of(ctx).textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: role, decoration: const InputDecoration(labelText: 'Role title')),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: group,
                decoration: const InputDecoration(labelText: 'Group'),
                items: const [DropdownMenuItem(value: 'Leadership', child: Text('Leadership')), DropdownMenuItem(value: 'Secretaries', child: Text('Secretaries'))],
                onChanged: (v) => setS(() => group = v ?? group),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: session, decoration: const InputDecoration(labelText: 'Session')),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: email, decoration: const InputDecoration(labelText: 'Email')),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: resp, maxLines: 3, decoration: const InputDecoration(labelText: 'Responsibilities (one per line)')),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    if (name.text.trim().isEmpty || role.text.trim().isEmpty) return;
                    await ref.read(repositoryProvider).saveCommitteeMember(CommitteeMember(
                          id: 'cm_${DateTime.now().microsecondsSinceEpoch}',
                          name: name.text.trim(),
                          roleTitle: role.text.trim(),
                          group: group,
                          session: session.text.trim(),
                          order: group == 'Leadership' ? 4 : 10,
                          responsibilities: resp.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
                          email: email.text.trim(),
                        ));
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Save member'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostQueueScreen extends ConsumerWidget {
  const _PostQueueScreen();

  Future<void> _reject(BuildContext context, WidgetRef ref, PostItem p, PostStatus target) async {
    const reasons = ['Off-topic', 'Inappropriate', 'Duplicate', 'Needs more info', 'Other'];
    var selected = reasons.first;
    final custom = TextEditingController();
    final res = await showAppSheet<String>(
      context,
      StatefulBuilder(
        builder: (ctx, setS) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(target == PostStatus.needsEdit ? 'Request edit' : 'Reject post', style: Theme.of(ctx).textTheme.titleMedium),
            RadioGroup<String>(
              groupValue: selected,
              onChanged: (v) => setS(() => selected = v ?? selected),
              child: Column(children: [for (final r in reasons) RadioListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text(r), value: r, activeColor: AppColors.primary)]),
            ),
            if (selected == 'Other') TextField(controller: custom, decoration: const InputDecoration(hintText: 'Write reason')),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(ctx).pop(selected == 'Other' && custom.text.trim().isNotEmpty ? custom.text.trim() : selected),
                child: const Text('Send'),
              ),
            ),
          ],
        ),
      ),
    );
    if (res != null) await ref.read(repositoryProvider).updatePostStatus(p.id, target, rejectReason: res);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Approval queue')),
        body: ref.watch(pendingPostsProvider).when(
              loading: () => const SkeletonList(count: 2),
              error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load queue'),
              data: (posts) => posts.isEmpty
                  ? const EmptyStateView(icon: Icons.check_circle_outline, title: 'No posts waiting for review')
                  : ListView.separated(
                      itemCount: posts.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) {
                        final p = posts[i];
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [AppAvatar(name: p.authorName, photoUrl: p.authorPhoto), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.authorName, style: Theme.of(context).textTheme.titleSmall), Text('${p.authorSession} · ${AppUtils.relativeTime(p.createdAt)}', style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular))]))]),
                              const SizedBox(height: AppSpacing.md),
                              Text(p.text),
                              const SizedBox(height: AppSpacing.md),
                              Row(
                                children: [
                                  TextButton(onPressed: () => _reject(context, ref, p, PostStatus.rejected), child: const Text('Reject')),
                                  OutlinedButton(onPressed: () => _reject(context, ref, p, PostStatus.needsEdit), child: const Text('Edit')),
                                  const Spacer(),
                                  FilledButton(onPressed: () => ref.read(repositoryProvider).updatePostStatus(p.id, PostStatus.live), child: const Text('Approve')),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
      );
}

class _PaymentsQueueScreen extends ConsumerWidget {
  const _PaymentsQueueScreen();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Membership payments')),
        body: ref.watch(pendingPaymentsProvider).when(
              loading: () => const SkeletonList(count: 2),
              error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load payments'),
              data: (items) => items.isEmpty
                  ? const EmptyStateView(icon: Icons.check_circle_outline, title: 'No pending payments')
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) {
                        final p = items[i];
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [Text(p.userName, style: Theme.of(context).textTheme.titleSmall), const Spacer(), Text('৳1,000', style: Theme.of(context).textTheme.titleSmall?.merge(AppTheme.tabular))]),
                              Text('${p.regNo} · ${p.method} · ${p.senderNumber}', style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular)),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Text('TrxID: ${p.trxId}', style: AppTheme.mono(14)),
                                  IconButton(
                                    icon: const Icon(Icons.copy, size: 16),
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: p.trxId));
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('TrxID copied')));
                                    },
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  TextButton(onPressed: () => ref.read(repositoryProvider).verifyMembershipPayment(p, false), child: const Text('Reject')),
                                  const Spacer(),
                                  FilledButton(onPressed: () => ref.read(repositoryProvider).verifyMembershipPayment(p, true), child: const Text('Verify')),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
      );
}

class _AchievementQueueScreen extends ConsumerWidget {
  const _AchievementQueueScreen();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Achievement queue')),
        body: ref.watch(pendingAchievementsProvider).when(
              loading: () => const SkeletonList(count: 2),
              error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load queue'),
              data: (items) => items.isEmpty
                  ? const EmptyStateView(icon: Icons.check_circle_outline, title: 'No pending achievements')
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) {
                        final a = items[i];
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.title, style: Theme.of(context).textTheme.titleSmall),
                              Text(a.people, style: Theme.of(context).textTheme.bodySmall),
                              const SizedBox(height: AppSpacing.md),
                              Row(
                                children: [
                                  TextButton(onPressed: () => ref.read(repositoryProvider).updateAchievementStatus(a.id, PostStatus.rejected), child: const Text('Reject')),
                                  const Spacer(),
                                  OutlinedButton(onPressed: () => ref.read(repositoryProvider).updateAchievementStatus(a.id, PostStatus.live, featured: true), child: const Text('Feature')),
                                  const SizedBox(width: 8),
                                  FilledButton(onPressed: () => ref.read(repositoryProvider).updateAchievementStatus(a.id, PostStatus.live), child: const Text('Approve')),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
      );
}

class _AlumniVerifyScreen extends ConsumerWidget {
  const _AlumniVerifyScreen();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Alumni verification')),
        body: ref.watch(allUsersProvider).when(
              loading: () => const SkeletonList(count: 2),
              error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load alumni'),
              data: (users) {
                final list = users.where((u) => u.type == UserType.alumni && !u.approved).toList();
                if (list.isEmpty) return const EmptyStateView(icon: Icons.check_circle_outline, title: 'No alumni waiting for verification');
                return ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (_, i) {
                    final u = list[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.all(AppSpacing.lg),
                      title: Text(u.name, style: Theme.of(context).textTheme.titleSmall),
                      subtitle: Text('Reg: ${u.regNo} · ${u.session}\n${u.subtitle}'),
                      isThreeLine: true,
                      trailing: FilledButton(onPressed: () => ref.read(repositoryProvider).approveAlumni(u.uid, true), child: const Text('Approve')),
                    );
                  },
                );
              },
            ),
      );
}

class _MembersManageScreen extends ConsumerWidget {
  final AppUser me;
  const _MembersManageScreen({required this.me});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canAssign = me.isGs || me.isAdvisor;
    return Scaffold(
      appBar: AppBar(title: const Text('Members & roles')),
      body: ref.watch(allUsersProvider).when(
            loading: () => const SkeletonList(count: 4),
            error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load users'),
            data: (users) {
              final sorted = List<AppUser>.from(users)..sort((a, b) => a.name.compareTo(b.name));
              return ListView.separated(
                itemCount: sorted.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, i) {
                  final u = sorted[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                    child: Row(
                      children: [
                        AppAvatar(name: u.name, photoUrl: u.photoUrl, size: 40),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(u.name, style: Theme.of(context).textTheme.titleSmall),
                              Text('${u.regNo} · ${u.memberId ?? 'Unpaid'} · ${u.role.name}', style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular)),
                            ],
                          ),
                        ),
                        Switch(value: u.isMember, activeTrackColor: AppColors.primary, onChanged: (v) => ref.read(repositoryProvider).toggleMembership(u.uid, v)),
                        if (canAssign && u.uid != me.uid)
                          DropdownButton<UserRole>(
                            value: u.role,
                            isDense: true,
                            underline: const SizedBox.shrink(),
                            items: UserRole.values.map((r) => DropdownMenuItem(value: r, child: Text(r.name))).toList(),
                            onChanged: (r) { if (r != null) ref.read(repositoryProvider).updateUserRole(u.uid, r); },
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
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Reports')),
        body: ref.watch(reportsProvider).when(
              loading: () => const SkeletonList(count: 2),
              error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load reports'),
              data: (items) => items.isEmpty
                  ? const EmptyStateView(icon: Icons.check_circle_outline, title: 'No open reports')
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) => ListTile(
                        contentPadding: const EdgeInsets.all(AppSpacing.lg),
                        title: Text(items[i].reason, style: Theme.of(context).textTheme.titleSmall),
                        subtitle: Text('${items[i].targetPreview}\n${items[i].targetPath}'),
                        isThreeLine: true,
                        trailing: TextButton(onPressed: () => ref.read(repositoryProvider).dismissReport(items[i].id), child: const Text('Dismiss')),
                      ),
                    ),
            ),
      );
}

class _ConcernsInboxScreen extends ConsumerStatefulWidget {
  final AppUser handler;
  const _ConcernsInboxScreen({required this.handler});
  @override
  ConsumerState<_ConcernsInboxScreen> createState() => _ConcernsInboxScreenState();
}

class _ConcernsInboxScreenState extends ConsumerState<_ConcernsInboxScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Concerns inbox')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SegmentedBar<int>(items: const [(0, 'Open'), (1, 'Escalated'), (2, 'Closed')], selected: _tab, onChanged: (v) => setState(() => _tab = v)),
          ),
          const Divider(),
          Expanded(
            child: ref.watch(complaintsForHandlerProvider(widget.handler)).when(
                  loading: () => const SkeletonList(count: 3),
                  error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load concerns'),
                  data: (items) {
                    final list = items.where((c) => switch (_tab) {
                          0 => c.status == ComplaintStatus.submitted || c.status == ComplaintStatus.underReview,
                          1 => c.status == ComplaintStatus.escalated || c.status == ComplaintStatus.forwarded,
                          _ => c.isClosed,
                        }).toList();
                    if (list.isEmpty) return const EmptyStateView(icon: Icons.shield_outlined, title: 'No concerns in this view');
                    return ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) {
                        final c = list[i];
                        return ListTile(
                          contentPadding: const EdgeInsets.all(AppSpacing.lg),
                          title: Row(
                            children: [
                              Text(c.trackingCode, style: AppTheme.mono(14, FontWeight.w700)),
                              const SizedBox(width: 8),
                              if (c.isOverdue) const StatusChip(label: 'Overdue', bordered: true),
                            ],
                          ),
                          subtitle: Text('${c.category} · ${c.route == ComplaintRoute.advisor ? 'Advisor only' : 'Society'} · ${AppUtils.relativeTime(c.createdAt)}\n${c.text}', maxLines: 3, overflow: TextOverflow.ellipsis),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ConcernDetailAdmin(complaint: c, handler: widget.handler))),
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

class _ConcernDetailAdmin extends ConsumerStatefulWidget {
  final ComplaintItem complaint;
  final AppUser handler;
  const _ConcernDetailAdmin({required this.complaint, required this.handler});
  @override
  ConsumerState<_ConcernDetailAdmin> createState() => _ConcernDetailAdminState();
}

class _ConcernDetailAdminState extends ConsumerState<_ConcernDetailAdmin> {
  late ComplaintStatus _status;
  late TextEditingController _resp;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.complaint.status;
    _resp = TextEditingController(text: widget.complaint.response);
  }

  @override
  void dispose() {
    _resp.dispose();
    super.dispose();
  }

  Future<void> _save([ComplaintStatus? override]) async {
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).updateComplaint(trackingCode: widget.complaint.trackingCode, status: override ?? _status, response: _resp.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Concern updated')));
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.complaint;
    return Scaffold(
      appBar: AppBar(title: Text(c.trackingCode, style: AppTheme.mono(18, FontWeight.w600))),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(children: [StatusChip(label: c.status.label, pending: !c.isClosed), const SizedBox(width: 8), Text(c.route == ComplaintRoute.advisor ? 'Advisor only' : 'Society', style: Theme.of(context).textTheme.bodySmall), const Spacer(), Text(AppUtils.fullDate(c.createdAt), style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular))]),
          const SizedBox(height: AppSpacing.md),
          Text(c.category, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(c.text),
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          const SizedBox(height: AppSpacing.lg),
          DropdownButtonFormField<ComplaintStatus>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: ComplaintStatus.values.map((s) => DropdownMenuItem(value: s, child: Text(s.label))).toList(),
            onChanged: (v) => setState(() => _status = v ?? _status),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(controller: _resp, maxLines: 4, decoration: const InputDecoration(labelText: 'Response to submitter')),
          const SizedBox(height: AppSpacing.lg),
          if (widget.handler.isGs && c.status != ComplaintStatus.escalated) ...[
            SizedBox(width: double.infinity, child: OutlinedButton(onPressed: _saving ? null : () => _save(ComplaintStatus.escalated), child: const Text('Escalate to Faculty Advisor'))),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (widget.handler.isAdvisor && c.status != ComplaintStatus.forwarded) ...[
            SizedBox(width: double.infinity, child: OutlinedButton(onPressed: _saving ? null : () => _save(ComplaintStatus.forwarded), child: const Text('Forward to Department Head'))),
            const SizedBox(height: AppSpacing.sm),
          ],
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _saving ? null : _save, child: const Text('Update'))),
        ],
      ),
    );
  }
}
