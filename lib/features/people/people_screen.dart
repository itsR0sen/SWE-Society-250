import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

enum _PeopleTab { committee, members, alumni }

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  _PeopleTab _tab = _PeopleTab.committee;
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
                  hintText: 'Search by name or session/batch',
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
        person.regNo,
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
          if (_query.isNotEmpty) {
            final match = a.name.toLowerCase().contains(_query) ||
                a.session.toLowerCase().contains(_query);
            if (!match) return false;
          }
          return true;
        }).toList()
          ..sort((a, b) => b.session.compareTo(a.session));

        final grouped = <String, List<AppUser>>{};
        for (final a in filtered) {
          final key = a.session.isEmpty ? 'Other' : a.session;
          grouped.putIfAbsent(key, () => []).add(a);
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Search by name or session/batch',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
            const Divider(),
            Expanded(
              child: filtered.isEmpty
                  ? EmptyStateView(
                      icon: Icons.school_outlined,
                      title: 'No alumni found',
                      actionLabel: _query.isNotEmpty ? 'Clear search' : null,
                      onAction: _query.isNotEmpty
                          ? () {
                              setState(() {
                                _searchCtrl.clear();
                                _query = '';
                              });
                            }
                          : null,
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
