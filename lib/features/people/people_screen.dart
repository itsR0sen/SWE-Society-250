import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

enum _PeopleTab { committee, members, alumni }

enum _AlumniSort { newestBatch, oldestBatch, nameAZ }

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  _PeopleTab _tab = _PeopleTab.committee;
  final _searchCtrl = TextEditingController();
  String _query = '';

  // Alumni filters
  String? _batchFilter;
  String? _domainFilter;
  String? _locationFilter;
  bool _mentorOnly = false;
  _AlumniSort _sort = _AlumniSort.newestBatch;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _resetAlumniFilters() {
    setState(() {
      _batchFilter = null;
      _domainFilter = null;
      _locationFilter = null;
      _mentorOnly = false;
      _sort = _AlumniSort.newestBatch;
      _searchCtrl.clear();
      _query = '';
    });
  }

  void _openAlumniFilterSheet(List<AppUser> allAlumni) {
    final batches = allAlumni
        .map((a) => a.session)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    final locations = allAlumni
        .map((a) => a.location)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    const domains = ['Software', 'ML/AI', 'Product', 'Research', 'Academia', 'Other'];

    String? batch = _batchFilter;
    String? domain = _domainFilter;
    String? location = _locationFilter;
    bool mentorOnly = _mentorOnly;
    _AlumniSort sort = _sort;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final previewCount = allAlumni.where((a) {
            if (batch != null && a.session != batch) return false;
            if (domain != null && a.domain != domain) return false;
            if (location != null && a.location != location) return false;
            if (mentorOnly && !a.openToMentor) return false;
            return true;
          }).length;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Filter & sort',
                        style: Theme.of(ctx).textTheme.headlineMedium),
                    const SizedBox(height: AppSpacing.lg),
                    Text('Batch', style: Theme.of(ctx).textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All'),
                          selected: batch == null,
                          onSelected: (_) => setSheetState(() => batch = null),
                        ),
                        for (final b in batches)
                          ChoiceChip(
                            label: Text(b),
                            selected: batch == b,
                            onSelected: (_) => setSheetState(
                                () => batch = (batch == b ? null : b)),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('Domain', style: Theme.of(ctx).textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final d in domains)
                          ChoiceChip(
                            label: Text(d),
                            selected: domain == d,
                            onSelected: (_) => setSheetState(
                                () => domain = (domain == d ? null : d)),
                          ),
                      ],
                    ),
                    if (locations.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.lg),
                      DropdownButtonFormField<String?>(
                        initialValue: location,
                        decoration: const InputDecoration(labelText: 'Location'),
                        items: [
                          const DropdownMenuItem(
                              value: null, child: Text('Any location')),
                          ...locations.map(
                            (l) => DropdownMenuItem(value: l, child: Text(l)),
                          ),
                        ],
                        onChanged: (v) => setSheetState(() => location = v),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Open to mentoring'),
                      value: mentorOnly,
                      activeTrackColor: AppColors.primary,
                      onChanged: (v) => setSheetState(() => mentorOnly = v),
                    ),
                    const Divider(),
                    const SizedBox(height: AppSpacing.md),
                    Text('Sort by', style: Theme.of(ctx).textTheme.titleSmall),
                    RadioGroup<_AlumniSort>(
                      groupValue: sort,
                      onChanged: (v) {
                        if (v != null) setSheetState(() => sort = v);
                      },
                      child: const Column(
                        children: [
                          RadioListTile<_AlumniSort>(
                            contentPadding: EdgeInsets.zero,
                            title: Text('Newest batch first'),
                            value: _AlumniSort.newestBatch,
                            activeColor: AppColors.primary,
                          ),
                          RadioListTile<_AlumniSort>(
                            contentPadding: EdgeInsets.zero,
                            title: Text('Oldest batch first'),
                            value: _AlumniSort.oldestBatch,
                            activeColor: AppColors.primary,
                          ),
                          RadioListTile<_AlumniSort>(
                            contentPadding: EdgeInsets.zero,
                            title: Text('Name A–Z'),
                            value: _AlumniSort.nameAZ,
                            activeColor: AppColors.primary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _resetAlumniFilters();
                          },
                          child: const Text('Reset'),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              setState(() {
                                _batchFilter = batch;
                                _domainFilter = domain;
                                _locationFilter = location;
                                _mentorOnly = mentorOnly;
                                _sort = sort;
                              });
                              Navigator.of(ctx).pop();
                            },
                            child: Text('Show $previewCount results'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    final committeeAsync = ref.watch(committeeProvider);
    final usersAsync = ref.watch(allUsersProvider);
    final connections = me == null
        ? const <ConnectionRecord>[]
        : (ref.watch(myConnectionsProvider(me.uid)).value ?? const []);

    return Scaffold(
      appBar: AppBar(
        title: const Text('People'),
        actions: [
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
              ],
              selected: _tab,
              onChanged: (t) => setState(() => _tab = t),
            ),
          ),
          const Divider(),
          Expanded(
            child: switch (_tab) {
              _PeopleTab.committee => _buildCommittee(committeeAsync),
              _PeopleTab.members =>
                _buildMembers(usersAsync, me, connections),
              _PeopleTab.alumni => _buildAlumni(usersAsync, me),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCommittee(AsyncValue<List<CommitteeMember>> async) {
    return async.when(
      loading: () => const SkeletonList(),
      error: (_, _) => const EmptyStateView(
        icon: Icons.error_outline,
        title: 'Could not load committee',
      ),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyStateView(
            icon: Icons.groups_outlined,
            title: 'Committee not published yet',
          );
        }
        final leadership = list.where((m) => m.group == 'Leadership').toList();
        final secretaries = list.where((m) => m.group != 'Leadership').toList();

        return ListView(
          children: [
            const SectionHeader(
              title: 'Executive Committee 2025–26',
              trailing: 'Current term',
            ),
            if (leadership.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Text('Leadership',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              ..._committeeRows(leadership),
            ],
            if (secretaries.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
                child: Text('Secretaries',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              ..._committeeRows(secretaries),
            ],
            const SizedBox(height: AppSpacing.xl),
          ],
        );
      },
    );
  }

  List<Widget> _committeeRows(List<CommitteeMember> members) {
    final rows = <Widget>[];
    for (int i = 0; i < members.length; i++) {
      final m = members[i];
      rows.add(
        ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 4),
          leading: AppAvatar(name: m.name, photoUrl: m.photoUrl, size: 48),
          title: Text(m.name, style: Theme.of(context).textTheme.titleSmall),
          subtitle: Text(
            m.roleTitle,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
          onTap: () => context.push('/people/committee/${m.id}', extra: m),
        ),
      );
      if (i < members.length - 1) rows.add(const Divider(indent: 76));
    }
    return rows;
  }

  Widget _buildMembers(
    AsyncValue<List<AppUser>> async,
    AppUser? me,
    List<ConnectionRecord> connections,
  ) {
    return async.when(
      loading: () => const SkeletonList(),
      error: (_, _) => const EmptyStateView(
        icon: Icons.error_outline,
        title: 'Could not load members',
      ),
      data: (users) {
        final students = users
            .where((u) =>
                u.approved &&
                u.type == UserType.student &&
                u.uid != me?.uid &&
                (_query.isEmpty ||
                    u.name.toLowerCase().contains(_query) ||
                    u.regNo.toLowerCase().contains(_query) ||
                    u.session.toLowerCase().contains(_query)))
            .toList()
          ..sort((a, b) => b.session.compareTo(a.session));

        final grouped = <String, List<AppUser>>{};
        for (final s in students) {
          final key = s.session.isEmpty ? 'Other' : s.session;
          grouped.putIfAbsent(key, () => []).add(s);
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Search name, reg no, or session',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
            Expanded(
              child: students.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.people_outline,
                      title: 'No members found',
                    )
                  : ListView(
                      children: [
                        for (final entry in grouped.entries) ...[
                          Container(
                            color: AppColors.surface2,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.sm,
                            ),
                            child: Text(
                              '${entry.key} · ${entry.value.length} ${entry.value.length == 1 ? 'member' : 'members'}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.merge(AppTheme.tabular),
                            ),
                          ),
                          for (int i = 0; i < entry.value.length; i++) ...[
                            _memberTile(entry.value[i], me, connections),
                            if (i < entry.value.length - 1)
                              const Divider(indent: 76),
                          ],
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _memberTile(
    AppUser person,
    AppUser? me,
    List<ConnectionRecord> connections,
  ) {
    final pairId = me == null ? '' : ConnectionRecord.pairId(me.uid, person.uid);
    ConnectionRecord? rec;
    for (final c in connections) {
      if (c.id == pairId) {
        rec = c;
        break;
      }
    }

    Widget trailing;
    if (me == null) {
      trailing = const SizedBox.shrink();
    } else if (rec?.status == 'accepted') {
      trailing = const Text(
        'Connected',
        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
      );
    } else if (rec?.status == 'pending' && rec?.from == me.uid) {
      trailing = const Text(
        'Pending',
        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
      );
    } else if (rec?.status == 'pending' && rec?.to == me.uid) {
      trailing = TextButton(
        onPressed: () =>
            ref.read(repositoryProvider).acceptConnectionRequest(pairId),
        style: TextButton.styleFrom(foregroundColor: AppColors.primary),
        child: const Text('Accept'),
      );
    } else {
      trailing = OutlinedButton(
        onPressed: () =>
            ref.read(repositoryProvider).sendConnectionRequest(me.uid, person.uid),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(84, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
        ),
        child: const Text('Connect'),
      );
    }

    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 4),
      leading: AppAvatar(name: person.name, photoUrl: person.photoUrl, size: 48),
      title: Text(person.name, style: Theme.of(context).textTheme.titleSmall),
      subtitle: Text(
        person.memberId ?? person.regNo,
        style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular),
      ),
      trailing: trailing,
      onTap: () => context.push('/people/user/${person.uid}', extra: person),
    );
  }

  Widget _buildAlumni(AsyncValue<List<AppUser>> async, AppUser? me) {
    return async.when(
      loading: () => const SkeletonList(),
      error: (_, _) => const EmptyStateView(
        icon: Icons.error_outline,
        title: 'Could not load alumni',
      ),
      data: (users) {
        final allAlumni = users
            .where((u) => u.approved && u.type == UserType.alumni)
            .toList();

        final filtered = allAlumni.where((a) {
          if (_batchFilter != null && a.session != _batchFilter) return false;
          if (_domainFilter != null && a.domain != _domainFilter) return false;
          if (_locationFilter != null && a.location != _locationFilter) {
            return false;
          }
          if (_mentorOnly && !a.openToMentor) return false;
          if (_query.isNotEmpty) {
            final match = a.name.toLowerCase().contains(_query) ||
                a.company.toLowerCase().contains(_query) ||
                a.jobRole.toLowerCase().contains(_query);
            if (!match) return false;
          }
          return true;
        }).toList();

        filtered.sort((a, b) => switch (_sort) {
              _AlumniSort.newestBatch => b.session.compareTo(a.session),
              _AlumniSort.oldestBatch => a.session.compareTo(b.session),
              _AlumniSort.nameAZ => a.name.compareTo(b.name),
            });

        final grouped = <String, List<AppUser>>{};
        for (final a in filtered) {
          final key = _sort == _AlumniSort.nameAZ
              ? 'All batches'
              : (a.session.isEmpty ? 'Other' : a.session);
          grouped.putIfAbsent(key, () => []).add(a);
        }

        final hasActiveFilter = _batchFilter != null ||
            _domainFilter != null ||
            _locationFilter != null ||
            _mentorOnly;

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
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Search name or company',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.tune, size: 16),
                    label: Text(hasActiveFilter ? 'Filters (active)' : 'Filter & sort'),
                    backgroundColor:
                        hasActiveFilter ? AppColors.ink : AppColors.surface,
                    labelStyle: TextStyle(
                      color: hasActiveFilter ? Colors.white : AppColors.ink,
                    ),
                    onPressed: () => _openAlumniFilterSheet(allAlumni),
                  ),
                  if (_batchFilter != null) ...[
                    const SizedBox(width: 8),
                    InputChip(
                      label: Text('Batch: $_batchFilter'),
                      onDeleted: () => setState(() => _batchFilter = null),
                    ),
                  ],
                  if (_domainFilter != null) ...[
                    const SizedBox(width: 8),
                    InputChip(
                      label: Text(_domainFilter!),
                      onDeleted: () => setState(() => _domainFilter = null),
                    ),
                  ],
                  if (_mentorOnly) ...[
                    const SizedBox(width: 8),
                    InputChip(
                      label: const Text('Mentoring'),
                      onDeleted: () => setState(() => _mentorOnly = false),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Divider(),
            Expanded(
              child: filtered.isEmpty
                  ? EmptyStateView(
                      icon: Icons.school_outlined,
                      title: 'No alumni match these filters',
                      actionLabel: 'Reset filters',
                      onAction: _resetAlumniFilters,
                    )
                  : ListView(
                      children: [
                        for (final entry in grouped.entries) ...[
                          Container(
                            color: AppColors.surface2,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.sm,
                            ),
                            child: Text(
                              '${entry.key} · ${entry.value.length} alumni',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.merge(AppTheme.tabular),
                            ),
                          ),
                          for (int i = 0; i < entry.value.length; i++) ...[
                            _alumniTile(entry.value[i]),
                            if (i < entry.value.length - 1)
                              const Divider(indent: 76),
                          ],
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _alumniTile(AppUser a) {
    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 6),
      leading: AppAvatar(name: a.name, photoUrl: a.photoUrl, size: 48),
      title: Text(a.name, style: Theme.of(context).textTheme.titleSmall),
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
                  Icon(Icons.handshake_outlined, size: 14, color: AppColors.ink),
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
      onTap: () => context.push('/people/user/${a.uid}', extra: a),
    );
  }
}
