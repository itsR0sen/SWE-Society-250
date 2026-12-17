import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/step_up_dialog.dart';

class AdminCommitteesScreen extends ConsumerWidget {
  const AdminCommitteesScreen({super.key});

  Future<void> _openCreateTermSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final sessionCtrl = TextEditingController();
    TermStatus status = TermStatus.draft;
    DateTime? startsAt;
    DateTime? endsAt;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => OwnedControllers(
        controllers: [nameCtrl, sessionCtrl],
        child: StatefulBuilder(
          builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Create committee term',
                    style: Theme.of(ctx).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: nameCtrl,
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Enter term name.'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Term name *',
                      hintText: 'e.g. Executive Committee 2026–27',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: sessionCtrl,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter session.'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Session *',
                      hintText: 'e.g. 2026-27',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<TermStatus>(
                    initialValue: status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Term type'),
                    items: const [
                      DropdownMenuItem(
                        value: TermStatus.draft,
                        child: Text(
                          'Draft (upcoming / handover)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: TermStatus.archived,
                        child: Text(
                          'Archived (past historical committee)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setSheetState(() => status = v);
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Start date (optional)'),
                    trailing: Text(
                      startsAt == null
                          ? 'Not set'
                          : AppFormatters.fullDate(startsAt!),
                    ),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: startsAt ?? DateTime.now(),
                        firstDate: DateTime(2016),
                        lastDate: DateTime(2032),
                      );
                      if (d != null) setSheetState(() => startsAt = d);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('End date (optional)'),
                    trailing: Text(
                      endsAt == null
                          ? 'Not set'
                          : AppFormatters.fullDate(endsAt!),
                    ),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: endsAt ?? (startsAt ?? DateTime.now()),
                        firstDate: DateTime(2016),
                        lastDate: DateTime(2032),
                      );
                      if (d != null) setSheetState(() => endsAt = d);
                    },
                  ),
                  if (status == TermStatus.archived)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Text(
                        'Historical archived terms preserve past committees (including alumni) without changing current roles.',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              if (!(formKey.currentState?.validate() ??
                                  false)) {
                                return;
                              }
                              setSheetState(() => saving = true);
                              try {
                                await ref
                                    .read(appRepositoryProvider)
                                    .createCommitteeTerm(
                                      name: nameCtrl.text.trim(),
                                      session: sessionCtrl.text.trim(),
                                      status: status,
                                      startsAt: startsAt,
                                      endsAt: endsAt,
                                    );
                                ref.invalidate(committeeTermsProvider);
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              } on ApiException catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setSheetState(() => saving = false);
                                }
                              }
                            },
                      child: const Text('Create term'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authProvider).value;
    if (me == null || !me.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Committees')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'Admin access required',
        ),
      );
    }

    final termsAsync = ref.watch(committeeTermsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Committees & Handover'),
        actions: [
          IconButton(
            tooltip: 'Create committee term',
            icon: const Icon(Icons.add),
            onPressed: () => _openCreateTermSheet(context, ref),
          ),
        ],
      ),
      body: termsAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load committee terms',
          subtitle: err is ApiException ? err.message : null,
          onRetry: () => ref.invalidate(committeeTermsProvider),
        ),
        data: (terms) {
          if (terms.isEmpty) {
            return EmptyStateView(
              icon: Icons.groups_outlined,
              title: 'No committee terms yet',
              subtitle:
                  'Create an archived historical term or a draft term for handover.',
              actionLabel: 'Create term',
              onAction: () => _openCreateTermSheet(context, ref),
            );
          }

          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              ref.invalidate(committeeTermsProvider);
              await ref.read(committeeTermsProvider.future);
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: terms.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (_, idx) {
                final t = terms[idx];
                return ListTile(
                  contentPadding: const EdgeInsets.all(AppSpacing.lg),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      _TermStatusChip(status: t.status),
                    ],
                  ),
                  subtitle: Text(
                    'Session: ${t.session} · ${t.memberCount} members${t.gsName != null ? ' · GS: ${t.gsName}' : ''}',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.merge(AppTheme.tabular),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/admin/committees/${t.id}'),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _TermStatusChip extends StatelessWidget {
  final TermStatus status;
  const _TermStatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (status) {
      TermStatus.active => ('Active', AppColors.ink, Colors.white),
      TermStatus.draft => ('Draft', AppColors.pendingBg, AppColors.pendingText),
      TermStatus.archived =>
        ('Archived', AppColors.surface2, AppColors.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}

class AdminCommitteeTermDetailScreen extends ConsumerStatefulWidget {
  final String termId;
  const AdminCommitteeTermDetailScreen({super.key, required this.termId});

  @override
  ConsumerState<AdminCommitteeTermDetailScreen> createState() =>
      _AdminCommitteeTermDetailScreenState();
}

class _AdminCommitteeTermDetailScreenState
    extends ConsumerState<AdminCommitteeTermDetailScreen> {
  bool _handoverInProgress = false;

  Future<void> _openEditTermSheet(CommitteeTerm term) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: term.name);
    final sessionCtrl = TextEditingController(text: term.session);
    DateTime? startsAt = term.startsAt;
    DateTime? endsAt = term.endsAt;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => OwnedControllers(
        controllers: [nameCtrl, sessionCtrl],
        child: StatefulBuilder(
          builder: (ctx, setSheetState) => Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              0,
              24,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Edit committee term',
                      style: Theme.of(ctx).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: nameCtrl,
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? 'Enter term name.'
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Term name *',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: sessionCtrl,
                      validator: (v) => (v == null || v.trim().length < 4)
                          ? 'Enter session (e.g. 2026-27).'
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Session *',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Start date (optional)'),
                      trailing: Text(
                        startsAt == null
                            ? 'Not set'
                            : AppFormatters.fullDate(startsAt!),
                      ),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate: startsAt ?? DateTime.now(),
                          firstDate: DateTime(2016),
                          lastDate: DateTime(2032),
                        );
                        if (d != null) setSheetState(() => startsAt = d);
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('End date (optional)'),
                      trailing: Text(
                        endsAt == null
                            ? 'Not set'
                            : AppFormatters.fullDate(endsAt!),
                      ),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate: endsAt ?? (startsAt ?? DateTime.now()),
                          firstDate: DateTime(2016),
                          lastDate: DateTime(2032),
                        );
                        if (d != null) setSheetState(() => endsAt = d);
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: saving
                            ? null
                            : () async {
                                if (!(formKey.currentState?.validate() ??
                                    false)) {
                                  return;
                                }
                                setSheetState(() => saving = true);
                                try {
                                  await ref
                                      .read(appRepositoryProvider)
                                      .updateCommitteeTerm(
                                        term.id,
                                        name: nameCtrl.text.trim(),
                                        session: sessionCtrl.text.trim(),
                                        startsAt: startsAt,
                                        endsAt: endsAt,
                                      );
                                  ref.invalidate(committeeTermProvider(term.id));
                                  ref.invalidate(committeeTermsProvider);
                                  if (term.status == TermStatus.active) {
                                    ref.invalidate(activeCommitteeProvider);
                                  }
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                } on ApiException catch (e) {
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(content: Text(e.message)),
                                    );
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setSheetState(() => saving = false);
                                  }
                                }
                              },
                        child: const Text('Save changes'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Map<String, dynamic> _serializeMember(CommitteeMember m) => <String, dynamic>{
        'personId': m.personId,
        'positionId': m.positionId,
        if (m.roleTitleOverride != null &&
            m.roleTitleOverride!.trim().isNotEmpty)
          'roleTitleOverride': m.roleTitleOverride!.trim(),
        'responsibilities': m.responsibilities,
        'sortOrder': m.sortOrder > 0 ? m.sortOrder : 1,
      };

  Future<void> _addOrEditMember(
    CommitteeTerm term,
    List<CommitteeMember> existing,
    List<CommitteePosition> positions, {
    CommitteeMember? editing,
  }) async {
    if (positions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Committee positions not loaded yet.')),
      );
      return;
    }

    final isLockedActiveGs =
        editing != null && term.status == TermStatus.active && editing.isGs;
    CommitteePosition selectedPos = editing != null
        ? positions.firstWhere(
            (p) => p.id == editing.positionId,
            orElse: () => positions.first,
          )
        : positions.first;
    final searchCtrl = TextEditingController();
    final overrideCtrl =
        TextEditingController(text: editing?.roleTitleOverride ?? '');
    final respCtrl = TextEditingController(
      text: editing != null
          ? editing.responsibilities.join('\n')
          : selectedPos.defaultResponsibilities.join('\n'),
    );
    PersonSummary? selectedPerson = editing != null
        ? PersonSummary(
            personId: editing.personId,
            fullName: editing.fullName,
            kind: editing.kind,
            session: editing.session,
            photoUrl: editing.photoUrl,
          )
        : null;
    List<PersonSummary> searchResults = const [];
    bool hasSearched = false;
    bool searching = false;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => OwnedControllers(
        controllers: [searchCtrl, overrideCtrl, respCtrl],
        child: StatefulBuilder(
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
                    editing == null
                        ? 'Assign committee member'
                        : 'Edit ${editing.fullName}',
                    style: Theme.of(ctx).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<CommitteePosition>(
                    initialValue: selectedPos,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Position'),
                    items: positions
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(
                              '${p.title} (${p.groupName})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: isLockedActiveGs
                        ? null
                        : (v) {
                            if (v != null) {
                              setSheetState(() {
                                selectedPos = v;
                                if (editing == null ||
                                    respCtrl.text.trim().isEmpty) {
                                  respCtrl.text =
                                      v.defaultResponsibilities.join('\n');
                                }
                              });
                            }
                          },
                  ),
                  if (isLockedActiveGs) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Active GS position can only be changed through a draft term handover.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ],
                  if (editing == null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: searchCtrl,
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
                                  setSheetState(() => searching = true);
                                  try {
                                    final q = searchCtrl.text.trim();
                                    final page = await ref
                                        .read(appRepositoryProvider)
                                        .listPersons(
                                          q: q.isEmpty ? null : q,
                                          limit: 10,
                                        );
                                    if (ctx.mounted) {
                                      setSheetState(() {
                                        searchResults = page.items;
                                        hasSearched = true;
                                      });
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
                    if (hasSearched && searchResults.isEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'No matching people found.',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ],
                    if (searchResults.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      RadioGroup<String>(
                        groupValue: selectedPerson?.personId,
                        onChanged: (pid) {
                          if (pid == null) return;
                          final match = searchResults
                              .where((e) => e.personId == pid)
                              .firstOrNull;
                          if (match != null) {
                            setSheetState(() => selectedPerson = match);
                          }
                        },
                        child: Column(
                          children: [
                            for (final p in searchResults)
                              RadioListTile<String>(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                value: p.personId,
                                activeColor: AppColors.primary,
                                title: Text(p.fullName),
                                subtitle: Text(
                                  '${p.kind.label}${p.regNo != null ? ' · ${p.regNo}' : ''}${p.email != null ? ' · ${p.email}' : ''}${p.hasAccount ? '' : ' · No account yet'}',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: overrideCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Custom role title override (optional)',
                    ),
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
                      onPressed: saving || selectedPerson == null
                          ? null
                          : () async {
                              setSheetState(() => saving = true);
                              try {
                                final updatedList = existing
                                    .where(
                                      (m) =>
                                          m.personId !=
                                              selectedPerson!.personId &&
                                          (selectedPos.allowMultiple ||
                                              m.positionId != selectedPos.id),
                                    )
                                    .map(_serializeMember)
                                    .toList();

                                final resps = respCtrl.text
                                    .split('\n')
                                    .map((s) => s.trim())
                                    .where((s) => s.isNotEmpty)
                                    .toList();

                                updatedList.add(<String, dynamic>{
                                  'personId': selectedPerson!.personId,
                                  'positionId': selectedPos.id,
                                  if (overrideCtrl.text.trim().isNotEmpty)
                                    'roleTitleOverride':
                                        overrideCtrl.text.trim(),
                                  'responsibilities': resps,
                                  'sortOrder': selectedPos.sortOrder > 0
                                      ? selectedPos.sortOrder
                                      : 1,
                                });

                                await ref
                                    .read(appRepositoryProvider)
                                    .replaceCommitteeMembers(
                                      term.id,
                                      updatedList,
                                    );
                                ref.invalidate(committeeTermProvider(term.id));
                                ref.invalidate(committeeTermsProvider);
                                if (term.status == TermStatus.active) {
                                  ref.invalidate(activeCommitteeProvider);
                                }
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              } on ApiException catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setSheetState(() => saving = false);
                                }
                              }
                            },
                      child: const Text('Save member'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _removeMember(
    CommitteeTerm term,
    List<CommitteeMember> existing,
    CommitteeMember target,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Remove member',
      message: 'Remove ${target.fullName} from ${term.name}?',
      confirmLabel: 'Remove',
    );
    if (!ok) return;

    try {
      final remaining = existing
          .where((m) => m.id != target.id)
          .map(_serializeMember)
          .toList();
      await ref
          .read(appRepositoryProvider)
          .replaceCommitteeMembers(term.id, remaining);
      ref.invalidate(committeeTermProvider(term.id));
      ref.invalidate(committeeTermsProvider);
      if (term.status == TermStatus.active) {
        ref.invalidate(activeCommitteeProvider);
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _startGsHandover(
    CommitteeTerm term,
    List<CommitteeMember> members,
  ) async {
    CommitteeMember? gsMember;
    for (final m in members) {
      if (m.isGs) {
        gsMember = m;
        break;
      }
    }
    if (gsMember == null) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Assign General Secretary first'),
          content: const Text(
            'Assign a person to the General Secretary position in this draft term before activating and handing over GS authority.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    bool keepOutgoingAsAdmin = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('GS Authority Handover'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Activate "${term.name}" and transfer Primary Admin (GS) authority to ${gsMember!.fullName}?',
              ),
              const SizedBox(height: AppSpacing.md),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Keep outgoing GS as Admin'),
                subtitle: const Text(
                  'Default is off so authority transfers cleanly.',
                ),
                value: keepOutgoingAsAdmin,
                activeTrackColor: AppColors.primary,
                onChanged: (v) =>
                    setDialogState(() => keepOutgoingAsAdmin = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    final stepUpToken = await showStepUpDialog(
      context,
      ref,
      title: 'Confirm GS Handover',
      subtitle:
          'Enter your password to transfer General Secretary authority to ${gsMember.fullName}.',
    );
    if (stepUpToken == null || !mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _handoverInProgress = true);
    try {
      await ref.read(appRepositoryProvider).activateCommitteeTerm(
            term.id,
            gsPersonId: gsMember.personId,
            keepOutgoingAsAdmin: keepOutgoingAsAdmin,
            stepUpToken: stepUpToken,
          );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _handoverInProgress = false);
      if (e.code == 'gs_needs_account') {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Incoming GS needs an account'),
            content: Text(
              '${gsMember!.fullName} must sign up and verify their email before receiving GS authority.\n\n(${e.message})',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() => _handoverInProgress = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not complete handover. Please try again.'),
          ),
        );
      }
      return;
    }

    // Handover succeeded on backend (which revokes caller's old tokens).
    // Sign out locally without firing a 401 request, show success banner, and go to Sign in.
    if (mounted) {
      setState(() => _handoverInProgress = false);
    }
    await ref.read(tokenStoreProvider).clear();
    ref.read(authProvider.notifier).handleSessionExpired();

    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          'GS handover complete! ${term.name} is now active and ${gsMember.fullName} is Primary Admin. Please sign in again.',
        ),
      ),
    );
    if (mounted) {
      context.go('/auth');
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).value;
    final termAsync = ref.watch(committeeTermProvider(widget.termId));
    final positions =
        ref.watch(committeePositionsProvider).value ?? const <CommitteePosition>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Committee term'),
        actions: [
          if (termAsync.value != null)
            IconButton(
              tooltip: 'Edit term details',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _openEditTermSheet(termAsync.value!.term),
            ),
        ],
      ),
      body: termAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load committee term',
          subtitle: err is ApiException ? err.message : null,
          onRetry: () => ref.invalidate(committeeTermProvider(widget.termId)),
        ),
        data: (data) {
          final term = data.term;
          final members = data.members;

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      term.name,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  _TermStatusChip(status: term.status),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Session: ${term.session}'
                '${term.startsAt != null ? ' · Starts ${AppFormatters.fullDate(term.startsAt!)}' : ''}'
                '${term.endsAt != null ? ' · Ends ${AppFormatters.fullDate(term.endsAt!)}' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              if (term.status == TermStatus.draft &&
                  me != null &&
                  me.isPrimaryAdmin) ...[
                FilledButton.icon(
                  onPressed: _handoverInProgress
                      ? null
                      : () => _startGsHandover(term, members),
                  icon: _handoverInProgress
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.swap_horiz),
                  label: const Text('Activate term & handover GS'),
                ),
                const SizedBox(height: AppSpacing.md),
              ] else if (term.status == TermStatus.draft) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    'Only the current General Secretary (Primary Admin) can activate this draft term and perform GS handover.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Members (${members.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _addOrEditMember(term, members, positions),
                    icon: const Icon(Icons.person_add_outlined, size: 18),
                    label: const Text('Assign'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (members.isEmpty)
                const EmptyStateView(
                  icon: Icons.groups_outlined,
                  title: 'No members assigned yet',
                )
              else
                for (final m in members) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => _addOrEditMember(
                      term,
                      members,
                      positions,
                      editing: m,
                    ),
                    leading: AppAvatar(
                      name: m.fullName,
                      photoUrl: m.photoUrl,
                      size: 40,
                    ),
                    title: Text(m.fullName),
                    subtitle: Text(
                      '${m.roleTitle} (${m.groupName})${m.kind == PersonKind.alumni ? ' · Alumni' : ''}',
                    ),
                    trailing: (term.status == TermStatus.active && m.isGs)
                        ? const Text(
                            'Active GS',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          )
                        : IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _removeMember(term, members, m),
                          ),
                  ),
                  const Divider(),
                ],
            ],
          );
        },
      ),
    );
  }
}
