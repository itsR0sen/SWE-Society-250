import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/widgets/common_widgets.dart';
import 'admin_queues_screen.dart';

class AdminPersonsScreen extends ConsumerStatefulWidget {
  const AdminPersonsScreen({super.key});

  @override
  ConsumerState<AdminPersonsScreen> createState() => _AdminPersonsScreenState();
}

class _AdminPersonsScreenState extends ConsumerState<AdminPersonsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  PersonKind? _kindFilter;
  final List<PersonSummary> _extraPeople = [];
  String? _extraCursor;
  bool _extraHasMore = false;
  bool _hasLoadedExtra = false;
  bool _loadingMore = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _resetPagination() {
    _extraPeople.clear();
    _extraCursor = null;
    _extraHasMore = false;
    _hasLoadedExtra = false;
  }

  ({
    String? q,
    PersonKind? kind,
    UserStatus? status,
    bool? pendingApproval,
  }) get _args => (
        q: _query.isEmpty ? null : _query,
        kind: _kindFilter,
        status: null,
        pendingApproval: null,
      );

  Future<void> _refresh() async {
    _resetPagination();
    ref.invalidate(adminPersonsProvider(_args));
    await ref.read(adminPersonsProvider(_args).future);
  }

  Future<void> _loadMore(CursorPage<PersonSummary> page) async {
    if (_loadingMore) return;
    final cursor = _hasLoadedExtra ? _extraCursor : page.nextCursor;
    final hasMore = _hasLoadedExtra ? _extraHasMore : page.hasMore;
    if (!hasMore || cursor == null) return;

    setState(() => _loadingMore = true);
    try {
      final next = await ref.read(appRepositoryProvider).listPersons(
            q: _args.q,
            kind: _args.kind,
            cursor: cursor,
          );
      if (!mounted) return;
      setState(() {
        _extraPeople.addAll(next.items);
        _extraCursor = next.nextCursor;
        _extraHasMore = next.hasMore;
        _hasLoadedExtra = true;
      });
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _openPersonEditor({PersonSummary? editing}) async {
    final formKey = GlobalKey<FormState>();
    PersonKind kind = editing?.kind ?? PersonKind.student;
    final nameCtrl = TextEditingController(text: editing?.fullName ?? '');
    final emailCtrl = TextEditingController(text: editing?.email ?? '');
    final regCtrl = TextEditingController(text: editing?.regNo ?? '');
    final sessionCtrl = TextEditingController(text: editing?.session ?? '');
    final deptCtrl = TextEditingController(text: editing?.deptCode ?? 'swe');
    final desigCtrl = TextEditingController(text: editing?.designation ?? '');
    final companyCtrl = TextEditingController(text: editing?.company ?? '');
    final jobRoleCtrl = TextEditingController(text: editing?.jobRole ?? '');
    final locationCtrl = TextEditingController(text: editing?.location ?? '');
    final domainCtrl = TextEditingController(text: editing?.domain ?? '');
    bool openToMentor = editing?.openToMentor ?? false;
    bool saving = false;

    final saved = await showModalBottomSheet<bool>(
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
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    editing == null ? 'Add person' : 'Edit person',
                    style: Theme.of(ctx).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<PersonKind>(
                    initialValue: kind,
                    decoration: const InputDecoration(labelText: 'Kind'),
                    items: PersonKind.values
                        .map(
                          (k) => DropdownMenuItem(
                            value: k,
                            child: Text(k.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => kind = v);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: nameCtrl,
                    validator: AuthValidators.validateName,
                    decoration: const InputDecoration(labelText: 'Full name *'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email (optional for historical records)',
                    ),
                  ),
                  if (kind != PersonKind.faculty) ...[
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: regCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Registration No (10 digits)',
                        hintText: '2023831042',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: sessionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Session (e.g. 2023-24)',
                      ),
                    ),
                  ],
                  if (kind == PersonKind.faculty) ...[
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: deptCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Department code (swe, iict, cse)',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: desigCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Designation',
                        hintText: 'Professor, Lecturer, etc.',
                      ),
                    ),
                  ],
                  if (kind == PersonKind.alumni) ...[
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: companyCtrl,
                      decoration: const InputDecoration(labelText: 'Company'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: jobRoleCtrl,
                      decoration: const InputDecoration(labelText: 'Job role'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: locationCtrl,
                      decoration: const InputDecoration(labelText: 'Location'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: domainCtrl,
                      decoration: const InputDecoration(labelText: 'Domain'),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Open to mentor'),
                      value: openToMentor,
                      activeTrackColor: AppColors.primary,
                      onChanged: (v) => setSheetState(() => openToMentor = v),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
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
                                final email = emailCtrl.text.trim();
                                final reg = regCtrl.text.trim();
                                final session = sessionCtrl.text.trim();
                                final payload = <String, dynamic>{
                                  'fullName': nameCtrl.text.trim(),
                                  'kind': kind.wire,
                                  if (email.isNotEmpty) 'email': email,
                                };
                                if (kind != PersonKind.faculty) {
                                  if (reg.isNotEmpty) payload['regNo'] = reg;
                                  if (session.isNotEmpty) {
                                    payload['session'] = session;
                                  } else if (reg.length >= 4) {
                                    final derived =
                                        AuthValidators.deriveSessionFromRegNo(
                                      reg,
                                    );
                                    if (derived != null) {
                                      payload['session'] = derived;
                                    }
                                  }
                                } else {
                                  if (deptCtrl.text.trim().isNotEmpty) {
                                    payload['deptCode'] =
                                        deptCtrl.text.trim().toLowerCase();
                                  }
                                  payload['designation'] =
                                      desigCtrl.text.trim();
                                }
                                if (kind == PersonKind.alumni) {
                                  payload['company'] = companyCtrl.text.trim();
                                  payload['jobRole'] = jobRoleCtrl.text.trim();
                                  payload['location'] =
                                      locationCtrl.text.trim();
                                  payload['domain'] = domainCtrl.text.trim();
                                  payload['openToMentor'] = openToMentor;
                                }

                                final repo = ref.read(appRepositoryProvider);
                                if (editing == null) {
                                  await repo.createPerson(payload);
                                } else {
                                  await repo.updatePerson(
                                    editing.personId,
                                    payload,
                                  );
                                }
                                _resetPagination();
                                ref.invalidate(adminPersonsProvider(_args));
                                if (ctx.mounted) Navigator.of(ctx).pop(true);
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
                      child: saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              editing == null ? 'Create person' : 'Save changes',
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 500), () {
      nameCtrl.dispose();
      emailCtrl.dispose();
      regCtrl.dispose();
      sessionCtrl.dispose();
      deptCtrl.dispose();
      desigCtrl.dispose();
      companyCtrl.dispose();
      jobRoleCtrl.dispose();
      locationCtrl.dispose();
      domainCtrl.dispose();
    });
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(editing == null ? 'Person created' : 'Person updated'),
        ),
      );
    }
  }

  Future<void> _openCsvImportSheet() async {
    final csvCtrl = TextEditingController();
    PersonKind selectedKind = _kindFilter ?? PersonKind.student;
    CsvImportResult? preview;
    bool busy = false;
    String? error;

    String headersFor(PersonKind k) => k == PersonKind.faculty
        ? 'full_name,email,dept_code,designation'
        : 'full_name,email,reg_no,session';

    String hintFor(PersonKind k) {
      switch (k) {
        case PersonKind.student:
          return 'full_name,email,reg_no,session\nTahmid Hasan,2023831041@student.sust.edu,2023831041,2023-24';
        case PersonKind.alumni:
          return 'full_name,email,reg_no,session\nKazi Tanvir,2019831009@student.sust.edu,2019831009,2019-20';
        case PersonKind.faculty:
          return 'full_name,email,dept_code,designation\nDr. Fazle Rabbi,frabbi-swe@sust.edu,swe,Assistant Professor';
      }
    }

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
                  'CSV ${selectedKind.label.toLowerCase()} import',
                  style: Theme.of(ctx).textTheme.headlineMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<PersonKind>(
                    segments: const [
                      ButtonSegment(
                        value: PersonKind.student,
                        label: Text('Students'),
                      ),
                      ButtonSegment(
                        value: PersonKind.alumni,
                        label: Text('Alumni'),
                      ),
                      ButtonSegment(
                        value: PersonKind.faculty,
                        label: Text('Faculty'),
                      ),
                    ],
                    selected: {selectedKind},
                    onSelectionChanged: busy
                        ? null
                        : (selection) => setSheetState(() {
                              selectedKind = selection.first;
                              preview = null;
                              error = null;
                            }),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Headers: ${headersFor(selectedKind)}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: csvCtrl,
                  maxLines: 6,
                  style: AppTheme.mono(fontSize: 12),
                  onChanged: (_) => setSheetState(() {
                    preview = null;
                    error = null;
                  }),
                  decoration: InputDecoration(
                    labelText: 'Paste ${selectedKind.label.toLowerCase()} CSV content',
                    hintText: hintFor(selectedKind),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    error!,
                    style: Theme.of(ctx)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.pendingText),
                  ),
                ],
                if (preview != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.surface2,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dry-run summary',
                          style: Theme.of(ctx).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Total: ${preview!.totalRows} · Valid: ${preview!.validRows} · Errors: ${preview!.errorCount} · Skipped: ${preview!.skippedCount}',
                          style: Theme.of(ctx)
                              .textTheme
                              .bodySmall
                              ?.merge(AppTheme.tabular),
                        ),
                        if (preview!.errors.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.sm),
                          for (final err in preview!.errors.take(5))
                            Text(
                              'Row ${err.row}: ${err.message}',
                              style: Theme.of(ctx)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.pendingText),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy || csvCtrl.text.trim().isEmpty
                            ? null
                            : () async {
                                setSheetState(() {
                                  busy = true;
                                  error = null;
                                });
                                try {
                                  final res = await ref
                                      .read(appRepositoryProvider)
                                      .importPersonsCsv(
                                        csv: csvCtrl.text,
                                        dryRun: true,
                                        kind: selectedKind,
                                      );
                                  setSheetState(() => preview = res);
                                } on ApiException catch (e) {
                                  setSheetState(() => error = e.message);
                                } finally {
                                  setSheetState(() => busy = false);
                                }
                              },
                        child: const Text('Preview (Dry run)'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton(
                        onPressed: busy ||
                                preview == null ||
                                preview!.validRows == 0
                            ? null
                            : () async {
                                setSheetState(() {
                                  busy = true;
                                  error = null;
                                });
                                try {
                                  final res = await ref
                                      .read(appRepositoryProvider)
                                      .importPersonsCsv(
                                        csv: csvCtrl.text,
                                        dryRun: false,
                                        kind: selectedKind,
                                      );
                                  _resetPagination();
                                  ref.invalidate(adminPersonsProvider(_args));
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Imported ${res.createdCount} persons (${res.skippedCount} skipped).',
                                        ),
                                      ),
                                    );
                                  }
                                } on ApiException catch (e) {
                                  setSheetState(() => error = e.message);
                                } finally {
                                  setSheetState(() => busy = false);
                                }
                              },
                        child: const Text('Confirm import'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      csvCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).value;
    if (me == null || !me.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Persons directory')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'Admin access required',
        ),
      );
    }

    final args = _args;
    final async = ref.watch(adminPersonsProvider(args));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Persons directory'),
        actions: [
          IconButton(
            tooltip: 'Import CSV',
            icon: const Icon(Icons.upload_file_outlined),
            onPressed: _openCsvImportSheet,
          ),
          IconButton(
            tooltip: 'Add person',
            icon: const Icon(Icons.person_add_outlined),
            onPressed: () => _openPersonEditor(),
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
              onChanged: (v) => setState(() {
                _query = v.trim();
                _resetPagination();
              }),
              decoration: const InputDecoration(
                hintText: 'Search by name, reg no, email, or session',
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
                  selected: _kindFilter == null,
                  onSelected: (_) => setState(() {
                    _kindFilter = null;
                    _resetPagination();
                  }),
                ),
                for (final k in PersonKind.values) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(k.label),
                    selected: _kindFilter == k,
                    onSelected: (_) => setState(() {
                      _kindFilter = k;
                      _resetPagination();
                    }),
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
                title: 'Could not load persons',
                subtitle: err is ApiException ? err.message : null,
                onRetry: _refresh,
              ),
              data: (page) {
                final items = [...page.items, ..._extraPeople];
                final hasMore =
                    _hasLoadedExtra ? _extraHasMore : page.hasMore;

                if (items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.people_outline,
                    title: 'No persons found',
                    actionLabel: 'Add person',
                    onAction: () => _openPersonEditor(),
                  );
                }

                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _refresh,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: items.length + (hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, idx) {
                      if (idx >= items.length) {
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Center(
                            child: _loadingMore
                                ? const CircularProgressIndicator(
                                    strokeWidth: 2,
                                  )
                                : OutlinedButton(
                                    onPressed: () => _loadMore(page),
                                    child: const Text('Load more'),
                                  ),
                          ),
                        );
                      }

                      final p = items[idx];
                      final roleLabels = [
                        if (p.isPrimaryAdmin) 'GS',
                        ...p.roles.map((r) => r.label),
                      ];

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: 4,
                        ),
                        leading: AppAvatar(
                          name: p.fullName,
                          photoUrl: p.photoUrl,
                          size: 40,
                        ),
                        title: Text(
                          p.fullName,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        subtitle: Text(
                          '${p.kind.label}${p.regNo != null ? ' · ${p.regNo}' : ''}${p.email != null ? ' · ${p.email}' : ''}${roleLabels.isNotEmpty ? ' · ${roleLabels.join(', ')}' : ''}',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.merge(AppTheme.tabular),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            if (v == 'edit') _openPersonEditor(editing: p);
                            if (v == 'roles') {
                              showPersonRolesDialog(
                                context,
                                ref,
                                me: me,
                                person: p,
                                onUpdated: () {
                                  _resetPagination();
                                  ref.invalidate(adminPersonsProvider(_args));
                                },
                              );
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit details'),
                            ),
                            PopupMenuItem(
                              value: 'roles',
                              child: Text('Manage roles'),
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
