import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/step_up_dialog.dart';

// ==================== POST APPROVAL QUEUE ====================

class AdminPostQueueScreen extends ConsumerWidget {
  const AdminPostQueueScreen({super.key});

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
            24,
            0,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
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
                      .map(
                        (r) => RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(r),
                          value: r,
                          activeColor: AppColors.primary,
                        ),
                      )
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
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      customCtrl.dispose();
    });
    if (reason == null) return;
    try {
      await ref.read(appRepositoryProvider).updatePost(
            post.id,
            status: targetStatus,
            rejectReason: reason,
          );
      ref.invalidate(pendingPostsProvider);
      ref.invalidate(livePostsProvider('all'));
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingAsync = ref.watch(pendingPostsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Post approval queue')),
      body: pendingAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load queue',
          subtitle: err is ApiException ? err.message : null,
          onRetry: () => ref.invalidate(pendingPostsProvider),
        ),
        data: (page) {
          final posts = page.items;
          if (posts.isEmpty) {
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(pendingPostsProvider);
                await ref.read(pendingPostsProvider.future);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.55,
                    child: const EmptyStateView(
                      icon: Icons.check_circle_outline,
                      title: 'No posts waiting for review',
                    ),
                  ),
                ],
              ),
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              ref.invalidate(pendingPostsProvider);
              await ref.read(pendingPostsProvider.future);
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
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
                          AppAvatar(
                            name: p.authorName,
                            photoUrl: p.authorPhoto,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.authorName,
                                  style:
                                      Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  '${p.authorSession.isNotEmpty ? '${p.authorSession} · ' : ''}${AppFormatters.relativeTime(p.createdAt)}',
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
                              context,
                              ref,
                              p,
                              PostStatus.rejected,
                            ),
                            child: const Text('Reject'),
                          ),
                          const SizedBox(width: 4),
                          OutlinedButton(
                            onPressed: () => _rejectWithReason(
                              context,
                              ref,
                              p,
                              PostStatus.needsEdit,
                            ),
                            child: const Text('Edit'),
                          ),
                          const Spacer(),
                          FilledButton(
                            onPressed: () async {
                              try {
                                await ref
                                    .read(appRepositoryProvider)
                                    .updatePost(p.id, status: PostStatus.live);
                                ref.invalidate(pendingPostsProvider);
                                ref.invalidate(livePostsProvider('all'));
                                ref.invalidate(livePostsProvider('students'));
                              } on ApiException catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              }
                            },
                            child: const Text('Approve'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ==================== ACHIEVEMENT MODERATION QUEUE ====================

class AdminAchievementQueueScreen extends ConsumerStatefulWidget {
  const AdminAchievementQueueScreen({super.key});

  @override
  ConsumerState<AdminAchievementQueueScreen> createState() =>
      _AdminAchievementQueueScreenState();
}

class _AdminAchievementQueueScreenState
    extends ConsumerState<AdminAchievementQueueScreen> {
  bool _showLive = false;

  Future<void> _updateStatus(
    String id, {
    PostStatus? status,
    bool? featured,
  }) async {
    try {
      await ref.read(appRepositoryProvider).updateAchievement(
            id,
            status: status,
            featured: featured,
          );
      ref.invalidate(pendingAchievementsProvider);
      ref.invalidate(achievementsProvider(null));
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = _showLive
        ? ref.watch(achievementsProvider(null))
        : ref.watch(pendingAchievementsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Achievement queue')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SegmentedBar<bool>(
              items: const [
                (false, 'Pending'),
                (true, 'Live & Featured'),
              ],
              selected: _showLive,
              onChanged: (v) => setState(() => _showLive = v),
            ),
          ),
          const Divider(),
          Expanded(
            child: async.when(
              loading: () => const SkeletonList(count: 2),
              error: (err, _) => ErrorRetryView(
                title: 'Could not load achievements',
                subtitle: err is ApiException ? err.message : null,
                onRetry: () => ref.invalidate(
                  _showLive
                      ? achievementsProvider(null)
                      : pendingAchievementsProvider,
                ),
              ),
              data: (page) {
                final items = page.items;
                if (items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.check_circle_outline,
                    title: _showLive
                        ? 'No live achievements'
                        : 'No pending achievements',
                  );
                }
                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async {
                    if (_showLive) {
                      ref.invalidate(achievementsProvider(null));
                      await ref.read(achievementsProvider(null).future);
                    } else {
                      ref.invalidate(pendingAchievementsProvider);
                      await ref.read(pendingAchievementsProvider.future);
                    }
                  },
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, idx) {
                      final a = items[idx];
                      return Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    a.title,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                ),
                                if (a.featured)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.ink,
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.sm),
                                    ),
                                    child: const Text(
                                      'Featured',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            Text(
                              '${a.people} · ${AppFormatters.fullDate(a.achievedDate)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (a.description.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(a.description),
                            ],
                            const SizedBox(height: AppSpacing.md),
                            if (_showLive)
                              Row(
                                children: [
                                  TextButton(
                                    onPressed: () async {
                                      try {
                                        await ref
                                            .read(appRepositoryProvider)
                                            .deleteAchievement(a.id);
                                        ref.invalidate(
                                          achievementsProvider(null),
                                        );
                                      } on ApiException catch (e) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(content: Text(e.message)),
                                          );
                                        }
                                      }
                                    },
                                    child: const Text('Delete'),
                                  ),
                                  const Spacer(),
                                  OutlinedButton(
                                    onPressed: () => _updateStatus(
                                      a.id,
                                      featured: !a.featured,
                                    ),
                                    child: Text(
                                      a.featured
                                          ? 'Remove featured'
                                          : 'Set as single featured',
                                    ),
                                  ),
                                ],
                              )
                            else
                              Row(
                                children: [
                                  TextButton(
                                    onPressed: () => _updateStatus(
                                      a.id,
                                      status: PostStatus.rejected,
                                    ),
                                    child: const Text('Reject'),
                                  ),
                                  const Spacer(),
                                  OutlinedButton(
                                    onPressed: () => _updateStatus(
                                      a.id,
                                      status: PostStatus.live,
                                      featured: true,
                                    ),
                                    child: const Text('Approve & Feature'),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    onPressed: () => _updateStatus(
                                      a.id,
                                      status: PostStatus.live,
                                    ),
                                    child: const Text('Approve'),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== ALUMNI VERIFICATION QUEUE ====================

class AdminAlumniQueueScreen extends ConsumerWidget {
  const AdminAlumniQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const args = (
      q: null,
      kind: PersonKind.alumni,
      status: UserStatus.pendingApproval,
      pendingApproval: true,
    );
    final async = ref.watch(adminPersonsProvider(args));

    return Scaffold(
      appBar: AppBar(title: const Text('Alumni verification')),
      body: async.when(
        loading: () => const SkeletonList(count: 2),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load alumni queue',
          subtitle: err is ApiException ? err.message : null,
          onRetry: () => ref.invalidate(adminPersonsProvider(args)),
        ),
        data: (page) {
          final pending = page.items;
          if (pending.isEmpty) {
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(adminPersonsProvider(args));
                await ref.read(adminPersonsProvider(args).future);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.55,
                    child: const EmptyStateView(
                      icon: Icons.check_circle_outline,
                      title: 'No alumni waiting for verification',
                    ),
                  ),
                ],
              ),
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              ref.invalidate(adminPersonsProvider(args));
              await ref.read(adminPersonsProvider(args).future);
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: pending.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (_, idx) {
                final u = pending[idx];
                return Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        u.fullName,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Reg: ${u.regNo ?? '—'} · Batch: ${u.session ?? '—'}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.merge(AppTheme.tabular),
                      ),
                      if (u.email != null)
                        Text(
                          u.email!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      Text(
                        u.subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            onPressed: () async {
                              try {
                                await ref
                                    .read(appRepositoryProvider)
                                    .approveAlumni(u.personId, approved: false);
                                ref.invalidate(adminPersonsProvider(args));
                              } on ApiException catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              }
                            },
                            child: const Text('Reject'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          FilledButton(
                            onPressed: () async {
                              try {
                                await ref
                                    .read(appRepositoryProvider)
                                    .approveAlumni(u.personId, approved: true);
                                ref.invalidate(adminPersonsProvider(args));
                                ref.invalidate(
                                  directoryAlumniProvider((
                                    q: null,
                                    session: null,
                                    domain: null,
                                    openToMentor: null,
                                  )),
                                );
                              } on ApiException catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              }
                            },
                            child: const Text('Approve alumni'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ==================== PAID MEMBERSHIPS & ROLES ====================

class AdminMembershipsScreen extends ConsumerStatefulWidget {
  const AdminMembershipsScreen({super.key});

  @override
  ConsumerState<AdminMembershipsScreen> createState() =>
      _AdminMembershipsScreenState();
}

class _AdminMembershipsScreenState
    extends ConsumerState<AdminMembershipsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  MembershipStatus? _statusFilter;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _recordPaymentSheet() async {
    final settings =
        ref.read(publicSettingsProvider).value ?? const PublicSettings.defaults();
    final personSearchCtrl = TextEditingController();
    final amountCtrl =
        TextEditingController(text: '${settings.membershipFeeBdt}');
    final refCtrl = TextEditingController();
    PaymentMethod method = PaymentMethod.cash;
    PersonSummary? selectedPerson;
    List<PersonSummary> results = const [];
    bool searching = false;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Record membership payment',
                  style: Theme.of(ctx).textTheme.headlineMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: personSearchCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Find person (name / reg no / email)',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      onPressed: searching
                          ? null
                          : () async {
                              final me = ref.read(authProvider).value;
                              setSheetState(() => searching = true);
                              try {
                                final q = personSearchCtrl.text.trim();
                                final repo = ref.read(appRepositoryProvider);
                                final List<PersonSummary> found;
                                if (me != null && me.isAdmin) {
                                  final page = await repo.listPersons(
                                    q: q.isEmpty ? null : q,
                                    limit: 10,
                                  );
                                  found = page.items;
                                } else {
                                  final pages = await Future.wait([
                                    repo.listMembers(
                                      q: q.isEmpty ? null : q,
                                      limit: 10,
                                    ),
                                    repo.listAlumni(
                                      q: q.isEmpty ? null : q,
                                      limit: 10,
                                    ),
                                  ]);
                                  final seen = <String>{};
                                  found = [
                                    for (final page in pages)
                                      for (final p in page.items)
                                        if (seen.add(p.personId)) p,
                                  ];
                                }
                                if (ctx.mounted) {
                                  setSheetState(() => results = found);
                                }
                              } on ApiException catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              } catch (_) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not search people. Try again.',
                                      ),
                                    ),
                                  );
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setSheetState(() => searching = false);
                                }
                              }
                            },
                      child: const Text('Find'),
                    ),
                  ],
                ),
                if (results.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  RadioGroup<String>(
                    groupValue: selectedPerson?.personId,
                    onChanged: (pid) {
                      if (pid == null) return;
                      final match =
                          results.where((e) => e.personId == pid).firstOrNull;
                      if (match != null) {
                        setSheetState(() => selectedPerson = match);
                      }
                    },
                    child: Column(
                      children: [
                        for (final p in results)
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: p.personId,
                            activeColor: AppColors.primary,
                            title: Text(p.fullName),
                            subtitle: Text(
                              '${p.regNo ?? p.email ?? p.kind.label}${p.memberCode != null ? ' · ${p.memberCode}' : ''}',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Amount (BDT)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<PaymentMethod>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'Payment method'),
                  items: PaymentMethod.values
                      .map(
                        (m) => DropdownMenuItem(value: m, child: Text(m.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => method = v);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: refCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Receipt / Transaction reference (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saving || selectedPerson == null
                        ? null
                        : () async {
                            setSheetState(() => saving = true);
                            try {
                              final amount = int.tryParse(amountCtrl.text.trim());
                              await ref
                                  .read(appRepositoryProvider)
                                  .recordMembershipPayment(
                                    personId: selectedPerson!.personId,
                                    amountBdt: amount,
                                    paymentMethod: method,
                                    reference: refCtrl.text.trim(),
                                  );
                              ref.invalidate(
                                membershipsProvider((
                                  q: _query.isEmpty ? null : _query,
                                  status: _statusFilter,
                                )),
                              );
                              if (ctx.mounted) Navigator.of(ctx).pop();
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Membership activated for ${selectedPerson!.fullName}',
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
                              if (ctx.mounted) setSheetState(() => saving = false);
                            }
                          },
                    child: const Text('Record ৳1,000 payment & activate'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 500), () {
      personSearchCtrl.dispose();
      amountCtrl.dispose();
      refCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final args = (
      q: _query.isEmpty ? null : _query,
      status: _statusFilter,
    );
    final async = ref.watch(membershipsProvider(args));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Paid memberships'),
        actions: [
          IconButton(
            tooltip: 'Record payment',
            icon: const Icon(Icons.add),
            onPressed: _recordPaymentSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: const InputDecoration(
                hintText: 'Search by name, reg no, or SWE-YYYY-NNNN',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _statusFilter == null,
                  onSelected: (_) => setState(() => _statusFilter = null),
                ),
                for (final s in MembershipStatus.values) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(s.name),
                    selected: _statusFilter == s,
                    onSelected: (_) => setState(() => _statusFilter = s),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          Expanded(
            child: async.when(
              loading: () => const SkeletonList(count: 4),
              error: (err, _) => ErrorRetryView(
                title: 'Could not load memberships',
                subtitle: err is ApiException ? err.message : null,
                onRetry: () => ref.invalidate(membershipsProvider(args)),
              ),
              data: (page) {
                final items = page.items;
                if (items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.badge_outlined,
                    title: 'No memberships found',
                    actionLabel: 'Record payment',
                    onAction: _recordPaymentSheet,
                  );
                }
                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async {
                    ref.invalidate(membershipsProvider(args));
                    await ref.read(membershipsProvider(args).future);
                  },
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, idx) {
                      final m = items[idx];
                      final isActive = m.status == MembershipStatus.active;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: 4,
                        ),
                        title: Text(
                          m.fullName.isNotEmpty ? m.fullName : m.personId,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        subtitle: Text(
                          '${m.memberCode}${m.regNo != null ? ' · ${m.regNo}' : ''} · ${m.status.name}',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.merge(AppTheme.tabular),
                        ),
                        trailing: Switch(
                          value: isActive,
                          activeTrackColor: AppColors.primary,
                          onChanged: (val) async {
                            try {
                              await ref
                                  .read(appRepositoryProvider)
                                  .updateMembership(
                                    m.id,
                                    status: val
                                        ? MembershipStatus.active
                                        : MembershipStatus.revoked,
                                  );
                              ref.invalidate(membershipsProvider(args));
                            } on ApiException catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(e.message)),
                                );
                              }
                            }
                          },
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable role editor sheet (Admin grants moderator; GS grants admin & advisor with step-up).
Future<void> showPersonRolesDialog(
  BuildContext context,
  WidgetRef ref, {
  required AppUser me,
  required PersonSummary person,
  VoidCallback? onUpdated,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _PersonRolesDialog(
      me: me,
      person: person,
      onUpdated: onUpdated,
    ),
  );
}

class _PersonRolesDialog extends ConsumerStatefulWidget {
  final AppUser me;
  final PersonSummary person;
  final VoidCallback? onUpdated;

  const _PersonRolesDialog({
    required this.me,
    required this.person,
    this.onUpdated,
  });

  @override
  ConsumerState<_PersonRolesDialog> createState() => _PersonRolesDialogState();
}

class _PersonRolesDialogState extends ConsumerState<_PersonRolesDialog> {
  late Set<PersonRole> _roles;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _roles = widget.person.roles.toSet();
  }

  Future<void> _toggleRole(PersonRole role, bool grant) async {
    if (_busy) return;
    if (role == PersonRole.advisor &&
        widget.person.kind != PersonKind.faculty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Advisor role requires a faculty person.')),
      );
      return;
    }

    String? stepUpToken;
    if (role == PersonRole.admin || role == PersonRole.advisor) {
      if (!widget.me.isPrimaryAdmin) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Only the Primary Admin (GS) can grant or revoke this role.'),
          ),
        );
        return;
      }
      stepUpToken = await showStepUpDialog(
        context,
        ref,
        title: 'Authorize role change',
        subtitle:
            'Enter your password to ${grant ? 'grant' : 'revoke'} ${role.label} for ${widget.person.fullName}.',
      );
      if (stepUpToken == null) return;
    }

    setState(() => _busy = true);
    try {
      final repo = ref.read(appRepositoryProvider);
      if (grant) {
        await repo.grantRole(
          widget.person.personId,
          role,
          stepUpToken: stepUpToken,
        );
        _roles.add(role);
      } else {
        await repo.revokeRole(
          widget.person.personId,
          role,
          stepUpToken: stepUpToken,
        );
        _roles.remove(role);
      }
      widget.onUpdated?.call();
      if (mounted) setState(() {});
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManageElevated = widget.me.isPrimaryAdmin;
    return AlertDialog(
      title: Text('Roles · ${widget.person.fullName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.person.isPrimaryAdmin)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                'Primary Admin (GS) — transfer via Committee Handover.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Moderator'),
            subtitle: const Text('Content queues, alumni approvals, memberships'),
            value: _roles.contains(PersonRole.moderator),
            activeTrackColor: AppColors.primary,
            onChanged: _busy ? null : (v) => _toggleRole(PersonRole.moderator, v),
          ),
          if (canManageElevated) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Admin'),
              subtitle: const Text('Persons, committees, roles (Step-Up required)'),
              value: _roles.contains(PersonRole.admin),
              activeTrackColor: AppColors.primary,
              onChanged: (_busy || widget.person.isPrimaryAdmin)
                  ? null
                  : (v) => _toggleRole(PersonRole.admin, v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Faculty Advisor'),
              subtitle: Text(
                widget.person.kind == PersonKind.faculty
                    ? 'Full concerns & reports oversight (Step-Up required)'
                    : 'Requires faculty account',
              ),
              value: _roles.contains(PersonRole.advisor),
              activeTrackColor: AppColors.primary,
              onChanged: (_busy || widget.person.kind != PersonKind.faculty)
                  ? null
                  : (v) => _toggleRole(PersonRole.advisor, v),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

// ==================== REPORTS QUEUE ====================

class AdminReportsQueueScreen extends ConsumerWidget {
  const AdminReportsQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(reportsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Reports queue')),
      body: async.when(
        loading: () => const SkeletonList(count: 2),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load reports',
          subtitle: err is ApiException ? err.message : null,
          onRetry: () => ref.invalidate(reportsProvider),
        ),
        data: (page) {
          final reports = page.items;
          if (reports.isEmpty) {
            return const EmptyStateView(
              icon: Icons.check_circle_outline,
              title: 'No open reports',
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              ref.invalidate(reportsProvider);
              await ref.read(reportsProvider.future);
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: reports.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (_, idx) {
                final r = reports[idx];
                return Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            r.targetType.name.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            AppFormatters.relativeTime(r.createdAt),
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.merge(AppTheme.tabular),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        r.reason,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (r.targetPreview.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          r.targetPreview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () async {
                              try {
                                await ref
                                    .read(appRepositoryProvider)
                                    .resolveReport(
                                      r.id,
                                      status: ReportStatus.dismissed,
                                    );
                                ref.invalidate(reportsProvider);
                              } on ApiException catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              }
                            },
                            child: const Text('Dismiss'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          FilledButton(
                            onPressed: () async {
                              try {
                                await ref
                                    .read(appRepositoryProvider)
                                    .resolveReport(
                                      r.id,
                                      status: ReportStatus.resolved,
                                    );
                                ref.invalidate(reportsProvider);
                              } on ApiException catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              }
                            },
                            child: const Text('Mark resolved'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ==================== ANONYMOUS CONCERNS INBOX ====================

enum _ConcernTab { open, escalated, closed }

class AdminConcernsInboxScreen extends ConsumerStatefulWidget {
  final AppUser handler;
  const AdminConcernsInboxScreen({super.key, required this.handler});

  @override
  ConsumerState<AdminConcernsInboxScreen> createState() =>
      _AdminConcernsInboxScreenState();
}

class _AdminConcernsInboxScreenState
    extends ConsumerState<AdminConcernsInboxScreen> {
  _ConcernTab _tab = _ConcernTab.open;

  ({ConcernStatus? status, ConcernRoute? route}) get _queryArgs => (
        status: null,
        route: widget.handler.isAdvisor ? null : ConcernRoute.society,
      );

  @override
  Widget build(BuildContext context) {
    final args = _queryArgs;
    final async = ref.watch(concernsProvider(args));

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
              error: (err, _) => ErrorRetryView(
                title: 'Could not load concerns',
                subtitle: err is ApiException ? err.message : null,
                onRetry: () => ref.invalidate(concernsProvider(args)),
              ),
              data: (page) {
                final filtered = page.items.where((c) {
                  return switch (_tab) {
                    _ConcernTab.open =>
                      c.status == ConcernStatus.submitted ||
                          c.status == ConcernStatus.underReview,
                    _ConcernTab.escalated =>
                      c.status == ConcernStatus.escalated ||
                          c.status == ConcernStatus.forwarded,
                    _ConcernTab.closed => c.isClosed,
                  };
                }).toList();

                if (filtered.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.shield_outlined,
                    title: 'No concerns in this view',
                  );
                }

                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async {
                    ref.invalidate(concernsProvider(args));
                    await ref.read(concernsProvider(args).future);
                  },
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, idx) {
                      final c = filtered[idx];
                      return ListTile(
                        contentPadding: const EdgeInsets.all(AppSpacing.lg),
                        title: Row(
                          children: [
                            Text(
                              c.trackingHint.isNotEmpty
                                  ? c.trackingHint
                                  : 'Anonymous',
                              style: AppTheme.mono(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (c.isOverdue)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(color: AppColors.ink),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'Overdue',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              '${c.category} · ${c.route == ConcernRoute.advisor ? 'Advisor only' : 'Society'} · ${AppFormatters.relativeTime(c.createdAt)}',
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
                          MaterialPageRoute<void>(
                            builder: (_) => AdminConcernDetailScreen(
                              concern: c,
                              handler: widget.handler,
                              onUpdated: () =>
                                  ref.invalidate(concernsProvider(args)),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AdminConcernDetailScreen extends ConsumerStatefulWidget {
  final ConcernItem concern;
  final AppUser handler;
  final VoidCallback onUpdated;

  const AdminConcernDetailScreen({
    super.key,
    required this.concern,
    required this.handler,
    required this.onUpdated,
  });

  @override
  ConsumerState<AdminConcernDetailScreen> createState() =>
      _AdminConcernDetailScreenState();
}

class _AdminConcernDetailScreenState
    extends ConsumerState<AdminConcernDetailScreen> {
  late ConcernStatus _status;
  final _replyCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.concern.status;
  }

  @override
  void dispose() {
    _replyCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({
    ConcernStatus? overrideStatus,
    ConcernRoute? escalateToRoute,
  }) async {
    setState(() => _saving = true);
    try {
      await ref.read(appRepositoryProvider).updateConcern(
            widget.concern.id,
            status: overrideStatus ?? _status,
            route: escalateToRoute,
            replyMessage: _replyCtrl.text.trim().isEmpty
                ? null
                : _replyCtrl.text.trim(),
          );
      widget.onUpdated();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Concern updated')),
        );
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.concern;
    final text = Theme.of(context).textTheme;
    final titleCode =
        c.trackingHint.isNotEmpty ? c.trackingHint : 'Concern detail';

    return Scaffold(
      appBar: AppBar(title: Text(titleCode)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              ConcernStatusChip(status: c.status),
              const SizedBox(width: 8),
              Text(
                c.route == ConcernRoute.advisor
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
          if (c.isOverdue) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.pendingBg,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                'This concern is overdue for review.',
                style: text.bodySmall?.copyWith(color: AppColors.pendingText),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Text(c.category, style: text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(c.text, style: text.bodyLarge),
          if (c.replies.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Previous replies', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            for (final r in c.replies)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(r.handlerRoleLabel, style: text.titleSmall),
                        const Spacer(),
                        Text(
                          AppFormatters.fullDate(r.createdAt),
                          style: text.bodySmall?.merge(AppTheme.tabular),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(r.message, style: text.bodyMedium),
                  ],
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          const SizedBox(height: AppSpacing.lg),
          DropdownButtonFormField<ConcernStatus>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: ConcernStatus.values
                .map((s) => DropdownMenuItem(value: s, child: Text(s.wire)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _status = v);
            },
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _replyCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Add reply (visible via tracking code)',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (widget.handler.isPrimaryAdmin &&
              c.route == ConcernRoute.society) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _saving
                    ? null
                    : () => _save(
                          overrideStatus: ConcernStatus.escalated,
                          escalateToRoute: ConcernRoute.advisor,
                        ),
                child: const Text('Escalate to Faculty Advisor'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (widget.handler.isAdvisor &&
              c.status != ConcernStatus.forwarded) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _saving
                    ? null
                    : () => _save(overrideStatus: ConcernStatus.forwarded),
                child: const Text('Forward to Department Head'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : () => _save(),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Update concern'),
            ),
          ),
        ],
      ),
    );
  }
}
