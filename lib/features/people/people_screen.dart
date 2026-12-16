import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

enum _PeopleTab { committee, members, alumni, faculty }

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  _PeopleTab _tab = _PeopleTab.committee;
  String? _selectedTermId;
  final _searchCtrl = TextEditingController();
  String _query = '';
  String? _sessionFilter;
  String? _alumniDomain;
  bool _openToMentorOnly = false;
  String? _facultyDept;

  final List<PersonSummary> _extraPeople = [];
  String? _extraCursor;
  bool _extraHasMore = false;
  bool _hasLoadedExtra = false;
  bool _loadingMore = false;

  static const _alumniDomains = [
    'Software',
    'ML/AI',
    'Product',
    'Research',
    'Academia',
    'Other',
  ];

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

  void _invalidateActiveTab() {
    _resetPagination();
    switch (_tab) {
      case _PeopleTab.committee:
        ref.invalidate(activeCommitteeProvider);
      case _PeopleTab.members:
        ref.invalidate(
          directoryMembersProvider((
            q: _query.isEmpty ? null : _query,
            session: _sessionFilter,
          )),
        );
      case _PeopleTab.alumni:
        ref.invalidate(
          directoryAlumniProvider((
            q: _query.isEmpty ? null : _query,
            session: _sessionFilter,
            domain: _alumniDomain,
            openToMentor: _openToMentorOnly ? true : null,
          )),
        );
      case _PeopleTab.faculty:
        ref.invalidate(
          directoryFacultyProvider((
            q: _query.isEmpty ? null : _query,
            deptCode: _facultyDept,
          )),
        );
    }
    ref.invalidate(connectionsProvider);
  }

  Future<void> _loadMoreDirectory(
    CursorPage<PersonSummary> page,
    Future<CursorPage<PersonSummary>> Function(String cursor) fetcher,
  ) async {
    if (_loadingMore) return;
    final cursor = _hasLoadedExtra ? _extraCursor : page.nextCursor;
    final hasMore = _hasLoadedExtra ? _extraHasMore : page.hasMore;
    if (!hasMore || cursor == null) return;

    setState(() => _loadingMore = true);
    try {
      final next = await fetcher(cursor);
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

  Future<void> _pickSessionFilter() async {
    final ctrl = TextEditingController(text: _sessionFilter ?? '');
    final chosen = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Filter by session'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Session (e.g. 2023-24)',
            hintText: 'Leave blank for all batches',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(''),
            child: const Text('Clear'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      ctrl.dispose();
    });
    if (chosen == null) return;
    setState(() {
      _sessionFilter = chosen.isEmpty ? null : chosen;
      _resetPagination();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appResumedProvider, (prev, next) {
      if (prev == false && next == true) {
        _invalidateActiveTab();
      }
    });

    final me = ref.watch(authProvider).value;
    final connections =
        ref.watch(connectionsProvider).value ?? const <ConnectionItem>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('People'),
        actions: [
          if (me != null) const NotificationBellButton(),
          IconButton(
            tooltip: 'Connections',
            icon: const Icon(Icons.person_add_alt_1_outlined),
            onPressed: () => context.push('/people/connections'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SegmentedBar<_PeopleTab>(
              items: const [
                (_PeopleTab.committee, 'Committee'),
                (_PeopleTab.members, 'Members'),
                (_PeopleTab.alumni, 'Alumni'),
                (_PeopleTab.faculty, 'Faculty'),
              ],
              selected: _tab,
              onChanged: (t) => setState(() {
                _tab = t;
                _resetPagination();
              }),
            ),
          ),
          const Divider(),
          Expanded(
            child: switch (_tab) {
              _PeopleTab.committee => _buildCommittee(),
              _PeopleTab.members => _buildMembers(me, connections),
              _PeopleTab.alumni => _buildAlumni(),
              _PeopleTab.faculty => _buildFaculty(),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCommittee() {
    final termsAsync = ref.watch(committeeTermsProvider);
    final pastTerms = (termsAsync.value ?? const <CommitteeTerm>[])
        .where((t) => t.status == TermStatus.archived)
        .toList();

    final selectedPastId = _selectedTermId != null &&
            pastTerms.any((t) => t.id == _selectedTermId)
        ? _selectedTermId
        : null;

    Widget buildTermPicker(CommitteeTerm? activeTerm) {
      if (pastTerms.isEmpty) return const SizedBox.shrink();
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xs,
        ),
        child: Row(
          children: [
            ChoiceChip(
              label: Text(
                activeTerm != null && activeTerm.session.isNotEmpty
                    ? 'Current (${activeTerm.session})'
                    : 'Current',
              ),
              selected: selectedPastId == null,
              onSelected: (_) => setState(() => _selectedTermId = null),
            ),
            for (final past in pastTerms) ...[
              const SizedBox(width: AppSpacing.xs),
              ChoiceChip(
                label: Text(
                  past.session.isNotEmpty ? 'Past · ${past.session}' : past.name,
                ),
                selected: selectedPastId == past.id,
                onSelected: (_) => setState(() => _selectedTermId = past.id),
              ),
            ],
          ],
        ),
      );
    }

    Widget renderRoster({
      required CommitteeTerm? term,
      required List<CommitteeMember> list,
      required CommitteeTerm? activeTerm,
      required Future<void> Function() onRefresh,
    }) {
      if (term == null || list.isEmpty) {
        return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              buildTermPicker(activeTerm),
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.55,
                child: EmptyStateView(
                  icon: Icons.groups_outlined,
                  title: selectedPastId == null
                      ? 'Committee not published yet'
                      : 'No members recorded',
                  subtitle: selectedPastId == null
                      ? 'Active executive committee members appear here.'
                      : 'No members were archived for this past committee term.',
                ),
              ),
            ],
          ),
        );
      }

      final leadership =
          list.where((m) => m.groupName == 'Leadership').toList();
      final secretaries =
          list.where((m) => m.groupName != 'Leadership').toList();

      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            buildTermPicker(activeTerm),
            SectionHeader(
              title: term.name,
              trailing: term.status == TermStatus.archived
                  ? '${term.session.isNotEmpty ? '${term.session} · ' : ''}Past'
                  : (term.session.isNotEmpty ? term.session : 'Active'),
            ),
            if (leadership.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Text(
                  'Leadership',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              ..._committeeRows(leadership),
            ],
            if (secretaries.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
                child: Text(
                  'Secretaries',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              ..._committeeRows(secretaries),
            ],
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      );
    }

    final activeAsync = ref.watch(activeCommitteeProvider);
    final activeTerm = activeAsync.value?.term;

    if (selectedPastId != null) {
      final pastAsync = ref.watch(committeeTermProvider(selectedPastId));
      return pastAsync.when(
        loading: () => const SkeletonList(),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load past committee',
          subtitle: err is ApiException ? err.message : null,
          onRetry: () => ref.invalidate(committeeTermProvider(selectedPastId)),
        ),
        data: (data) => renderRoster(
          term: data.term,
          list: data.members,
          activeTerm: activeTerm,
          onRefresh: () async {
            ref.invalidate(committeeTermsProvider);
            ref.invalidate(committeeTermProvider(selectedPastId));
            await ref.read(committeeTermProvider(selectedPastId).future);
          },
        ),
      );
    }

    return activeAsync.when(
      loading: () => const SkeletonList(),
      error: (err, _) => ErrorRetryView(
        title: 'Could not load committee',
        subtitle: err is ApiException ? err.message : null,
        onRetry: () => ref.invalidate(activeCommitteeProvider),
      ),
      data: (data) => renderRoster(
        term: data.term,
        list: data.members,
        activeTerm: data.term,
        onRefresh: () async {
          ref.invalidate(committeeTermsProvider);
          ref.invalidate(activeCommitteeProvider);
          await ref.read(activeCommitteeProvider.future);
        },
      ),
    );
  }

  List<Widget> _committeeRows(List<CommitteeMember> members) {
    final rows = <Widget>[];
    for (int i = 0; i < members.length; i++) {
      final m = members[i];
      rows.add(
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: 4,
          ),
          leading: AppAvatar(
            name: m.fullName,
            photoUrl: m.photoUrl,
            size: 48,
          ),
          title: Text(m.fullName, style: Theme.of(context).textTheme.titleSmall),
          subtitle: Text(
            m.roleTitle,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          trailing: const Icon(
            Icons.chevron_right,
            color: AppColors.textSecondary,
          ),
          onTap: () => context.push('/people/committee/${m.id}', extra: m),
        ),
      );
      if (i < members.length - 1) rows.add(const Divider(indent: 76));
    }
    return rows;
  }

  Widget _buildMembers(AppUser? me, List<ConnectionItem> connections) {
    final args = (
      q: _query.isEmpty ? null : _query,
      session: _sessionFilter,
    );
    final async = ref.watch(directoryMembersProvider(args));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() {
                    _query = v.trim();
                    _resetPagination();
                  }),
                  decoration: const InputDecoration(
                    hintText: 'Search by name, reg no, or session',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilterChip(
                label: Text(_sessionFilter ?? 'Session'),
                selected: _sessionFilter != null,
                onSelected: (_) => _pickSessionFilter(),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: async.when(
            loading: () => const SkeletonList(),
            error: (err, _) => ErrorRetryView(
              title: 'Could not load members',
              subtitle: err is ApiException ? err.message : null,
              onRetry: () {
                _resetPagination();
                ref.invalidate(directoryMembersProvider(args));
              },
            ),
            data: (page) {
              final all = [
                ...page.items,
                ..._extraPeople,
              ].where((p) => p.personId != me?.personId).toList();
              final hasMore =
                  _hasLoadedExtra ? _extraHasMore : page.hasMore;

              if (all.isEmpty) {
                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async {
                    _resetPagination();
                    ref.invalidate(directoryMembersProvider(args));
                    await ref.read(directoryMembersProvider(args).future);
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.45,
                        child: EmptyStateView(
                          icon: Icons.people_outline,
                          title: 'No members found',
                          actionLabel:
                              (_query.isNotEmpty || _sessionFilter != null)
                                  ? 'Clear filters'
                                  : null,
                          onAction:
                              (_query.isNotEmpty || _sessionFilter != null)
                                  ? () {
                                      setState(() {
                                        _searchCtrl.clear();
                                        _query = '';
                                        _sessionFilter = null;
                                        _resetPagination();
                                      });
                                    }
                                  : null,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async {
                  _resetPagination();
                  ref.invalidate(directoryMembersProvider(args));
                  ref.invalidate(connectionsProvider);
                  await ref.read(directoryMembersProvider(args).future);
                },
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: all.length + (hasMore ? 1 : 0),
                  separatorBuilder: (_, _) => const Divider(indent: 76),
                  itemBuilder: (_, idx) {
                    if (idx >= all.length) {
                      return _LoadMoreRow(
                        loading: _loadingMore,
                        onPressed: () => _loadMoreDirectory(
                          page,
                          (cursor) => ref
                              .read(appRepositoryProvider)
                              .listMembers(
                                q: args.q,
                                session: args.session,
                                cursor: cursor,
                              ),
                        ),
                      );
                    }
                    return _memberTile(all[idx], me, connections);
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _memberTile(
    PersonSummary person,
    AppUser? me,
    List<ConnectionItem> connections,
  ) {
    final pairId = me == null
        ? ''
        : ConnectionItem.pairIdFor(me.personId, person.personId);
    ConnectionItem? rec;
    for (final c in connections) {
      if (c.pairId == pairId) {
        rec = c;
        break;
      }
    }

    Widget trailing;
    if (me == null) {
      trailing = const SizedBox.shrink();
    } else if (rec != null && rec.isAccepted) {
      trailing = const Text(
        'Connected',
        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
      );
    } else if (rec != null && rec.fromPersonId == me.personId) {
      trailing = const Text(
        'Pending',
        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
      );
    } else if (rec != null && rec.toPersonId == me.personId) {
      trailing = TextButton(
        onPressed: () async {
          try {
            await ref.read(appRepositoryProvider).acceptConnection(pairId);
            ref.invalidate(connectionsProvider);
            ref.invalidate(directoryPersonProvider(person.personId));
          } on ApiException catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          }
        },
        style: TextButton.styleFrom(foregroundColor: AppColors.primary),
        child: const Text('Accept'),
      );
    } else {
      trailing = OutlinedButton(
        onPressed: () async {
          try {
            await ref
                .read(appRepositoryProvider)
                .sendConnectionRequest(person.personId);
            ref.invalidate(connectionsProvider);
          } on ApiException catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          }
        },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(84, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
        ),
        child: const Text('Connect'),
      );
    }

    final meta = [
      if (person.regNo != null && person.regNo!.isNotEmpty) person.regNo!,
      if (person.session != null && person.session!.isNotEmpty) person.session!,
    ].join(' · ');

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 4,
      ),
      leading: AppAvatar(
        name: person.fullName,
        photoUrl: person.photoUrl,
        size: 48,
      ),
      title: Text(
        person.fullName,
        style: Theme.of(context).textTheme.titleSmall,
      ),
      subtitle: meta.isNotEmpty
          ? Text(
              meta,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.merge(AppTheme.tabular),
            )
          : null,
      trailing: trailing,
      onTap: () => context.push(
        '/people/user/${person.personId}',
        extra: person,
      ),
    );
  }

  Widget _buildAlumni() {
    final args = (
      q: _query.isEmpty ? null : _query,
      session: _sessionFilter,
      domain: _alumniDomain,
      openToMentor: _openToMentorOnly ? true : null,
    );
    final async = ref.watch(directoryAlumniProvider(args));

    return Column(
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
              hintText: 'Search alumni by name, company, or location',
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
              FilterChip(
                label: const Text('Open to mentor'),
                selected: _openToMentorOnly,
                onSelected: (v) => setState(() {
                  _openToMentorOnly = v;
                  _resetPagination();
                }),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(_sessionFilter ?? 'Session'),
                selected: _sessionFilter != null,
                onSelected: (_) => _pickSessionFilter(),
              ),
              for (final d in _alumniDomains) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(d),
                  selected: _alumniDomain == d,
                  onSelected: (selected) => setState(() {
                    _alumniDomain = selected ? d : null;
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
            loading: () => const SkeletonList(),
            error: (err, _) => ErrorRetryView(
              title: 'Could not load alumni',
              subtitle: err is ApiException ? err.message : null,
              onRetry: () {
                _resetPagination();
                ref.invalidate(directoryAlumniProvider(args));
              },
            ),
            data: (page) {
              final all = [...page.items, ..._extraPeople];
              final hasMore =
                  _hasLoadedExtra ? _extraHasMore : page.hasMore;

              if (all.isEmpty) {
                final hasFilters = _query.isNotEmpty ||
                    _sessionFilter != null ||
                    _alumniDomain != null ||
                    _openToMentorOnly;
                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async {
                    _resetPagination();
                    ref.invalidate(directoryAlumniProvider(args));
                    await ref.read(directoryAlumniProvider(args).future);
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.45,
                        child: EmptyStateView(
                          icon: Icons.school_outlined,
                          title: 'No alumni found',
                          actionLabel: hasFilters ? 'Clear filters' : null,
                          onAction: hasFilters
                              ? () {
                                  setState(() {
                                    _searchCtrl.clear();
                                    _query = '';
                                    _sessionFilter = null;
                                    _alumniDomain = null;
                                    _openToMentorOnly = false;
                                    _resetPagination();
                                  });
                                }
                              : null,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async {
                  _resetPagination();
                  ref.invalidate(directoryAlumniProvider(args));
                  await ref.read(directoryAlumniProvider(args).future);
                },
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: all.length + (hasMore ? 1 : 0),
                  separatorBuilder: (_, _) => const Divider(indent: 76),
                  itemBuilder: (_, idx) {
                    if (idx >= all.length) {
                      return _LoadMoreRow(
                        loading: _loadingMore,
                        onPressed: () => _loadMoreDirectory(
                          page,
                          (cursor) => ref
                              .read(appRepositoryProvider)
                              .listAlumni(
                                q: args.q,
                                session: args.session,
                                domain: args.domain,
                                openToMentor: args.openToMentor,
                                cursor: cursor,
                              ),
                        ),
                      );
                    }
                    return _alumniTile(all[idx]);
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _alumniTile(PersonSummary a) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 6,
      ),
      leading: AppAvatar(name: a.fullName, photoUrl: a.photoUrl, size: 48),
      title: Text(a.fullName, style: Theme.of(context).textTheme.titleSmall),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(a.subtitle, style: Theme.of(context).textTheme.bodySmall),
          if (a.openToMentor)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.handshake_outlined,
                    size: 14,
                    color: AppColors.ink,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Open to mentor',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
      onTap: () => context.push('/people/user/${a.personId}', extra: a),
    );
  }

  Widget _buildFaculty() {
    final settings =
        ref.watch(publicSettingsProvider).value ?? const PublicSettings.defaults();
    final deptCodes = settings.facultyDeptCodes;
    final args = (
      q: _query.isEmpty ? null : _query,
      deptCode: _facultyDept,
    );
    final async = ref.watch(directoryFacultyProvider(args));

    return Column(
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
              hintText: 'Search faculty by name or designation',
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
                selected: _facultyDept == null,
                onSelected: (_) => setState(() {
                  _facultyDept = null;
                  _resetPagination();
                }),
              ),
              for (final dept in deptCodes) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(dept.toUpperCase()),
                  selected: _facultyDept == dept,
                  onSelected: (_) => setState(() {
                    _facultyDept = dept;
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
            loading: () => const SkeletonList(),
            error: (err, _) => ErrorRetryView(
              title: 'Could not load faculty',
              subtitle: err is ApiException ? err.message : null,
              onRetry: () {
                _resetPagination();
                ref.invalidate(directoryFacultyProvider(args));
              },
            ),
            data: (page) {
              final all = [...page.items, ..._extraPeople];
              final hasMore =
                  _hasLoadedExtra ? _extraHasMore : page.hasMore;

              if (all.isEmpty) {
                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async {
                    _resetPagination();
                    ref.invalidate(directoryFacultyProvider(args));
                    await ref.read(directoryFacultyProvider(args).future);
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.45,
                        child: const EmptyStateView(
                          icon: Icons.school_outlined,
                          title: 'No faculty listed yet',
                        ),
                      ),
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async {
                  _resetPagination();
                  ref.invalidate(directoryFacultyProvider(args));
                  await ref.read(directoryFacultyProvider(args).future);
                },
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: all.length + (hasMore ? 1 : 0),
                  separatorBuilder: (_, _) => const Divider(indent: 76),
                  itemBuilder: (_, idx) {
                    if (idx >= all.length) {
                      return _LoadMoreRow(
                        loading: _loadingMore,
                        onPressed: () => _loadMoreDirectory(
                          page,
                          (cursor) => ref
                              .read(appRepositoryProvider)
                              .listFaculty(
                                q: args.q,
                                deptCode: args.deptCode,
                                cursor: cursor,
                              ),
                        ),
                      );
                    }
                    final f = all[idx];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: 6,
                      ),
                      leading: AppAvatar(
                        name: f.fullName,
                        photoUrl: f.photoUrl,
                        size: 48,
                      ),
                      title: Text(
                        f.fullName,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f.subtitle,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (f.isAdvisor)
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Text(
                                'Faculty Advisor',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () => context.push(
                        '/people/user/${f.personId}',
                        extra: f,
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LoadMoreRow extends StatelessWidget {
  final bool loading;
  final VoidCallback onPressed;

  const _LoadMoreRow({required this.loading, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : OutlinedButton(
                onPressed: onPressed,
                child: const Text('Load more'),
              ),
      ),
    );
  }
}
