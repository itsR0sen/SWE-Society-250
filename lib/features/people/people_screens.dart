import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_utils.dart';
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
  final _search = TextEditingController();
  String _q = '';
  String? _batch, _domain, _location;
  bool _mentorOnly = false;
  _AlumniSort _sort = _AlumniSort.newestBatch;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _resetFilters() => setState(() {
        _batch = _domain = _location = null;
        _mentorOnly = false;
        _sort = _AlumniSort.newestBatch;
        _search.clear();
        _q = '';
      });

  void _openFilterSheet(List<AppUser> allAlumni) {
    final batches = allAlumni.map((a) => a.session).where((s) => s.isNotEmpty).toSet().toList()..sort((a, b) => b.compareTo(a));
    final locs = allAlumni.map((a) => a.location).where((s) => s.isNotEmpty).toSet().toList()..sort();
    const domains = ['Software', 'ML/AI', 'Product', 'Research', 'Academia', 'Other'];
    String? batch = _batch, domain = _domain, loc = _location;
    bool mentor = _mentorOnly;
    var sort = _sort;

    showAppSheet(
      context,
      StatefulBuilder(
        builder: (ctx, setS) {
          final count = allAlumni.where((a) =>
              (batch == null || a.session == batch) &&
              (domain == null || a.domain == domain) &&
              (loc == null || a.location == loc) &&
              (!mentor || a.openToMentor)).length;
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filter & sort', style: Theme.of(ctx).textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.lg),
                Text('Batch', style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(label: const Text('All'), selected: batch == null, onSelected: (_) => setS(() => batch = null)),
                    for (final b in batches)
                      ChoiceChip(label: Text(b), selected: batch == b, onSelected: (_) => setS(() => batch = batch == b ? null : b)),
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
                      ChoiceChip(label: Text(d), selected: domain == d, onSelected: (_) => setS(() => domain = domain == d ? null : d)),
                  ],
                ),
                if (locs.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  DropdownButtonFormField<String?>(
                    initialValue: loc,
                    decoration: const InputDecoration(labelText: 'Location'),
                    items: [const DropdownMenuItem(value: null, child: Text('Any location')), ...locs.map((l) => DropdownMenuItem(value: l, child: Text(l)))],
                    onChanged: (v) => setS(() => loc = v),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Open to mentoring'),
                  value: mentor,
                  activeTrackColor: AppColors.primary,
                  onChanged: (v) => setS(() => mentor = v),
                ),
                const Divider(),
                RadioGroup<_AlumniSort>(
                  groupValue: sort,
                  onChanged: (v) => setS(() => sort = v ?? sort),
                  child: const Column(
                    children: [
                      RadioListTile(contentPadding: EdgeInsets.zero, title: Text('Newest batch first'), value: _AlumniSort.newestBatch, activeColor: AppColors.primary),
                      RadioListTile(contentPadding: EdgeInsets.zero, title: Text('Oldest batch first'), value: _AlumniSort.oldestBatch, activeColor: AppColors.primary),
                      RadioListTile(contentPadding: EdgeInsets.zero, title: Text('Name A–Z'), value: _AlumniSort.nameAZ, activeColor: AppColors.primary),
                    ],
                  ),
                ),
                Row(
                  children: [
                    TextButton(onPressed: () { Navigator.of(ctx).pop(); _resetFilters(); }, child: const Text('Reset')),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          setState(() { _batch = batch; _domain = domain; _location = loc; _mentorOnly = mentor; _sort = sort; });
                          Navigator.of(ctx).pop();
                        },
                        child: Text('Show $count results'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    final conns = me == null ? const <ConnectionRecord>[] : (ref.watch(myConnectionsProvider(me.uid)).value ?? const []);
    return Scaffold(
      backgroundColor: _tab == _PeopleTab.committee ? AppColors.background : AppColors.surface,
      appBar: AppBar(
        title: const Text('People'),
        actions: [
          IconButton(tooltip: 'Connections', icon: const Icon(Icons.person_add_alt_1_outlined), onPressed: () => context.push('/people/connections')),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SegmentedBar<_PeopleTab>(
              items: const [(_PeopleTab.committee, 'Committee'), (_PeopleTab.members, 'Members'), (_PeopleTab.alumni, 'Alumni')],
              selected: _tab,
              onChanged: (t) => setState(() => _tab = t),
            ),
          ),
          const Divider(),
          Expanded(
            child: switch (_tab) {
              _PeopleTab.committee => _buildCommittee(),
              _PeopleTab.members => _buildMembers(me, conns),
              _PeopleTab.alumni => _buildAlumni(),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCommittee() => ref.watch(committeeProvider).when(
        loading: () => const SkeletonList(),
        error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load committee'),
        data: (list) {
          if (list.isEmpty) return const EmptyStateView(icon: Icons.groups_outlined, title: 'Committee not published yet');
          final lead = list.where((m) => m.group == 'Leadership').toList();
          final sec = list.where((m) => m.group != 'Leadership').toList();
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text('Executive Committee 2025–26', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.md),
              if (lead.isNotEmpty) ...[
                Text('Leadership', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: AppSpacing.sm),
                InsetGroup(children: [for (final m in lead) _committeeRow(m)]),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (sec.isNotEmpty) ...[
                Text('Secretaries', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: AppSpacing.sm),
                InsetGroup(children: [for (final m in sec) _committeeRow(m)]),
              ],
            ],
          );
        },
      );

  Widget _committeeRow(CommitteeMember m) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 4),
        leading: AppAvatar(name: m.name, photoUrl: m.photoUrl, size: 48),
        title: Text(m.name, style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(m.roleTitle, style: Theme.of(context).textTheme.bodySmall),
        trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
        onTap: () => context.push('/people/committee/${m.id}', extra: m),
      );

  Widget _buildMembers(AppUser? me, List<ConnectionRecord> conns) => ref.watch(allUsersProvider).when(
        loading: () => const SkeletonList(),
        error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load members'),
        data: (users) {
          final list = users
              .where((u) => u.approved && u.type == UserType.student && u.uid != me?.uid && (_q.isEmpty || u.name.toLowerCase().contains(_q) || u.regNo.toLowerCase().contains(_q) || u.session.toLowerCase().contains(_q)))
              .toList()
            ..sort((a, b) => b.session.compareTo(a.session));
          final grouped = <String, List<AppUser>>{};
          for (final u in list) {
            grouped.putIfAbsent(u.session.isEmpty ? 'Other' : u.session, () => []).add(u);
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                  decoration: const InputDecoration(hintText: 'Search name, reg no, or session', prefixIcon: Icon(Icons.search), isDense: true),
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? const EmptyStateView(icon: Icons.people_outline, title: 'No members found')
                    : ListView(
                        children: [
                          for (final e in grouped.entries) ...[
                            Container(
                              color: AppColors.surfaceSubtle,
                              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                              child: Text('${e.key} · ${e.value.length} members', style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular)),
                            ),
                            for (int i = 0; i < e.value.length; i++) ...[
                              _memberTile(e.value[i], me, conns),
                              if (i < e.value.length - 1) const Divider(indent: 76),
                            ],
                          ],
                        ],
                      ),
              ),
            ],
          );
        },
      );

  Widget _memberTile(AppUser p, AppUser? me, List<ConnectionRecord> conns) {
    final pairId = me == null ? '' : ConnectionRecord.pairId(me.uid, p.uid);
    final rec = conns.where((c) => c.id == pairId).firstOrNull;
    final trailing = me == null
        ? const SizedBox.shrink()
        : rec?.status == 'accepted'
            ? const Text('Connected', style: TextStyle(fontSize: 13, color: AppColors.textSecondary))
            : rec?.status == 'pending' && rec?.from == me.uid
                ? const Text('Pending', style: TextStyle(fontSize: 13, color: AppColors.textSecondary))
                : rec?.status == 'pending'
                    ? TextButton(
                        onPressed: () => ref.read(repositoryProvider).acceptConnectionRequest(pairId),
                        style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                        child: const Text('Accept'),
                      )
                    : OutlinedButton(
                        onPressed: () => ref.read(repositoryProvider).sendConnectionRequest(me.uid, p.uid),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(84, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                        ),
                        child: const Text('Connect'),
                      );
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 4),
      leading: AppAvatar(name: p.name, photoUrl: p.photoUrl, size: 48),
      title: Text(p.name, style: Theme.of(context).textTheme.titleSmall),
      subtitle: Text(p.memberId ?? p.regNo, style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular)),
      trailing: trailing,
      onTap: () => context.push('/people/user/${p.uid}', extra: p),
    );
  }

  Widget _buildAlumni() => ref.watch(allUsersProvider).when(
        loading: () => const SkeletonList(),
        error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load alumni'),
        data: (users) {
          final all = users.where((u) => u.approved && u.type == UserType.alumni).toList();
          final list = all.where((a) {
            if (_batch != null && a.session != _batch) return false;
            if (_domain != null && a.domain != _domain) return false;
            if (_location != null && a.location != _location) return false;
            if (_mentorOnly && !a.openToMentor) return false;
            if (_q.isNotEmpty && !a.name.toLowerCase().contains(_q) && !a.company.toLowerCase().contains(_q) && !a.jobRole.toLowerCase().contains(_q)) return false;
            return true;
          }).toList()
            ..sort((a, b) => switch (_sort) {
                  _AlumniSort.newestBatch => b.session.compareTo(a.session),
                  _AlumniSort.oldestBatch => a.session.compareTo(b.session),
                  _AlumniSort.nameAZ => a.name.compareTo(b.name),
                });

          final grouped = <String, List<AppUser>>{};
          for (final a in list) {
            grouped.putIfAbsent(_sort == _AlumniSort.nameAZ ? 'All batches' : (a.session.isEmpty ? 'Other' : a.session), () => []).add(a);
          }
          final active = _batch != null || _domain != null || _location != null || _mentorOnly;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                  decoration: const InputDecoration(hintText: 'Search name or company', prefixIcon: Icon(Icons.search), isDense: true),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  children: [
                    ActionChip(
                      avatar: Icon(Icons.tune, size: 16, color: active ? Colors.white : AppColors.ink),
                      label: Text(active ? 'Filters (active)' : 'Filter & sort'),
                      backgroundColor: active ? AppColors.ink : AppColors.surface,
                      labelStyle: TextStyle(color: active ? Colors.white : AppColors.ink),
                      onPressed: () => _openFilterSheet(all),
                    ),
                    if (_batch != null) ...[const SizedBox(width: 8), InputChip(label: Text('Batch: $_batch'), onDeleted: () => setState(() => _batch = null))],
                    if (_domain != null) ...[const SizedBox(width: 8), InputChip(label: Text(_domain!), onDeleted: () => setState(() => _domain = null))],
                    if (_mentorOnly) ...[const SizedBox(width: 8), InputChip(label: const Text('Mentoring'), onDeleted: () => setState(() => _mentorOnly = false))],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              const Divider(),
              Expanded(
                child: list.isEmpty
                    ? EmptyStateView(icon: Icons.school_outlined, title: 'No alumni match these filters', actionLabel: 'Reset filters', onAction: _resetFilters)
                    : ListView(
                        children: [
                          for (final e in grouped.entries) ...[
                            Container(
                              color: AppColors.surfaceSubtle,
                              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                              child: Text('${e.key} · ${e.value.length} alumni', style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular)),
                            ),
                            for (int i = 0; i < e.value.length; i++) ...[
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 6),
                                leading: AppAvatar(name: e.value[i].name, photoUrl: e.value[i].photoUrl, size: 48),
                                title: Text(e.value[i].name, style: Theme.of(context).textTheme.titleSmall),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(e.value[i].subtitle, style: Theme.of(context).textTheme.bodySmall),
                                    if (e.value[i].openToMentor)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 2),
                                        child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.handshake_outlined, size: 14), SizedBox(width: 4), Text('Open to mentor', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))]),
                                      ),
                                  ],
                                ),
                                trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                                onTap: () => context.push('/people/user/${e.value[i].uid}', extra: e.value[i]),
                              ),
                              if (i < e.value.length - 1) const Divider(indent: 76),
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

class CommitteeDetailScreen extends ConsumerWidget {
  final CommitteeMember member;
  const CommitteeDetailScreen({super.key, required this.member});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Committee')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          Center(child: AppAvatar(name: member.name, photoUrl: member.photoUrl, size: 88)),
          const SizedBox(height: AppSpacing.md),
          Text(member.name, style: text.headlineMedium, textAlign: TextAlign.center),
          Text(member.roleTitle, style: text.titleSmall, textAlign: TextAlign.center),
          if (member.session.isNotEmpty) Text(member.session, style: text.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.xl),
          const Divider(),
          const SizedBox(height: AppSpacing.lg),
          Text('Responsibilities', style: text.titleMedium),
          const SizedBox(height: AppSpacing.md),
          for (final r in member.responsibilities)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  '), Expanded(child: Text(r))]),
            ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          const SizedBox(height: AppSpacing.lg),
          Text('Reach out', style: text.titleMedium),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              if (member.email.isNotEmpty) OutlinedButton.icon(onPressed: () => AppUtils.openUrl(context, 'mailto:${member.email}'), icon: const Icon(Icons.email_outlined, size: 18), label: const Text('Email')),
              if (member.links.linkedin.isNotEmpty) OutlinedButton.icon(onPressed: () => AppUtils.openUrl(context, AppUtils.socialUrl('linkedin', member.links.linkedin)), icon: const Icon(Icons.work_outline, size: 18), label: const Text('LinkedIn')),
              if (member.links.github.isNotEmpty) OutlinedButton.icon(onPressed: () => AppUtils.openUrl(context, AppUtils.socialUrl('github', member.links.github)), icon: const Icon(Icons.code, size: 18), label: const Text('GitHub')),
              if (member.links.facebook.isNotEmpty) OutlinedButton.icon(onPressed: () => AppUtils.openUrl(context, AppUtils.socialUrl('facebook', member.links.facebook)), icon: const Icon(Icons.public, size: 18), label: const Text('Facebook')),
            ],
          ),
          if (me != null && member.uid != null && member.uid != me.uid) ...[
            const SizedBox(height: AppSpacing.xxl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  await ref.read(repositoryProvider).sendConnectionRequest(me.uid, member.uid!);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Connection request sent')));
                },
                child: const Text('Connect'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class PersonProfileScreen extends ConsumerWidget {
  final String uid;
  final AppUser? initialUser;
  const PersonProfileScreen({super.key, required this.uid, this.initialUser});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    final person = (ref.watch(allUsersProvider).value ?? const <AppUser>[]).where((u) => u.uid == uid).firstOrNull ?? initialUser;
    if (person == null) {
      return Scaffold(appBar: AppBar(title: const Text('Profile')), body: const EmptyStateView(icon: Icons.person_off_outlined, title: 'Member not found'));
    }
    final conns = me == null ? const <ConnectionRecord>[] : (ref.watch(myConnectionsProvider(me.uid)).value ?? const []);
    final pairId = me == null ? '' : ConnectionRecord.pairId(me.uid, person.uid);
    final rec = conns.where((c) => c.id == pairId).firstOrNull;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text(person.name)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              AppAvatar(name: person.name, photoUrl: person.photoUrl, size: 76),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(person.name, style: text.headlineMedium),
                    Text(person.subtitle, style: text.bodySmall),
                    if (person.memberId != null) Text(person.memberId!, style: AppTheme.mono(13)),
                  ],
                ),
              ),
            ],
          ),
          if (me != null && me.uid != person.uid) ...[
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: rec?.status == 'accepted'
                      ? OutlinedButton.icon(onPressed: () => showConnectEverywhereSheet(context, person), icon: const Icon(Icons.check, size: 18), label: const Text('Connected'))
                      : rec?.status == 'pending' && rec?.from == me.uid
                          ? OutlinedButton(onPressed: () => ref.read(repositoryProvider).removeConnection(pairId), child: const Text('Pending'))
                          : rec?.status == 'pending'
                              ? FilledButton(
                                  onPressed: () async {
                                    await ref.read(repositoryProvider).acceptConnectionRequest(pairId);
                                    if (context.mounted) await showConnectEverywhereSheet(context, person);
                                  },
                                  child: const Text('Accept'),
                                )
                              : FilledButton(onPressed: () => ref.read(repositoryProvider).sendConnectionRequest(me.uid, person.uid), child: const Text('Connect')),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: OutlinedButton(onPressed: () => showConnectEverywhereSheet(context, person), child: const Text('Links'))),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          if (person.bio.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('About', style: text.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(person.bio),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
          ],
          if (person.skills.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('Skills', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final s in person.skills.take(5)) StatusChip(label: s)],
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> showConnectEverywhereSheet(BuildContext context, AppUser person) async {
  final rows = [
    if (person.links.linkedin.isNotEmpty) ('LinkedIn', person.links.linkedin, 'linkedin', Icons.work_outline),
    if (person.links.github.isNotEmpty) ('GitHub', person.links.github, 'github', Icons.code),
    if (person.links.facebook.isNotEmpty) ('Facebook', person.links.facebook, 'facebook', Icons.public),
    if (person.links.instagram.isNotEmpty) ('Instagram', person.links.instagram, 'instagram', Icons.camera_alt_outlined),
    if (person.links.codeforces.isNotEmpty) ('Codeforces', person.links.codeforces, 'codeforces', Icons.terminal),
    if (person.links.portfolio.isNotEmpty) ('Portfolio', person.links.portfolio, 'portfolio', Icons.link),
  ];
  await showAppSheet(
    context,
    Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Connect everywhere', style: Theme.of(context).textTheme.headlineMedium),
        Text("Open ${person.name}'s profile in each app.", style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpacing.md),
        if (rows.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg), child: Text('No social links added yet.', style: Theme.of(context).textTheme.bodySmall))
        else
          for (final (label, handle, key, icon) in rows) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon),
              title: Text(label, style: Theme.of(context).textTheme.titleSmall),
              subtitle: Text(handle, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: OutlinedButton.icon(
                onPressed: () => AppUtils.openUrl(context, AppUtils.socialUrl(key, handle)),
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('Open'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(80, 36), padding: const EdgeInsets.symmetric(horizontal: 10)),
              ),
            ),
            const Divider(),
          ],
        const SizedBox(height: AppSpacing.sm),
        Text('Requests are sent from each app, not from here.', style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class ConnectionsScreen extends ConsumerStatefulWidget {
  const ConnectionsScreen({super.key});
  @override
  ConsumerState<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends ConsumerState<ConnectionsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    final users = ref.watch(allUsersProvider).value ?? const <AppUser>[];
    if (me == null) return const Scaffold(body: SizedBox.shrink());

    return Scaffold(
      appBar: AppBar(title: const Text('Connections')),
      body: ref.watch(myConnectionsProvider(me.uid)).when(
            loading: () => const SkeletonList(count: 3),
            error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load connections'),
            data: (recs) {
              final accepted = recs.where((c) => c.status == 'accepted').toList();
              final incoming = recs.where((c) => c.status == 'pending' && c.to == me.uid).toList();
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: SegmentedBar<int>(
                      items: [(0, 'Connections (${accepted.length})'), (1, 'Requests (${incoming.length})')],
                      selected: _tab,
                      onChanged: (v) => setState(() => _tab = v),
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: _tab == 0
                        ? accepted.isEmpty
                            ? const EmptyStateView(icon: Icons.people_outline, title: 'No connections yet')
                            : ListView.separated(
                                itemCount: accepted.length,
                                separatorBuilder: (_, _) => const Divider(indent: 76),
                                itemBuilder: (_, i) {
                                  final c = accepted[i];
                                  final p = users.where((u) => u.uid == (c.from == me.uid ? c.to : c.from)).firstOrNull;
                                  if (p == null) return const SizedBox.shrink();
                                  return ListTile(
                                    leading: AppAvatar(name: p.name, photoUrl: p.photoUrl, size: 48),
                                    title: Text(p.name, style: Theme.of(context).textTheme.titleSmall),
                                    subtitle: Text(p.subtitle, style: Theme.of(context).textTheme.bodySmall),
                                    trailing: OutlinedButton(
                                      onPressed: () => showConnectEverywhereSheet(context, p),
                                      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 36)),
                                      child: const Text('Links'),
                                    ),
                                    onTap: () => context.push('/people/user/${p.uid}', extra: p),
                                  );
                                },
                              )
                        : incoming.isEmpty
                            ? const EmptyStateView(icon: Icons.mail_outline, title: 'No pending requests')
                            : ListView.separated(
                                itemCount: incoming.length,
                                separatorBuilder: (_, _) => const Divider(indent: 76),
                                itemBuilder: (_, i) {
                                  final c = incoming[i];
                                  final p = users.where((u) => u.uid == c.from).firstOrNull;
                                  if (p == null) return const SizedBox.shrink();
                                  return Padding(
                                    padding: const EdgeInsets.all(AppSpacing.lg),
                                    child: Row(
                                      children: [
                                        AppAvatar(name: p.name, photoUrl: p.photoUrl, size: 48),
                                        const SizedBox(width: AppSpacing.md),
                                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.name, style: Theme.of(context).textTheme.titleSmall), Text(p.subtitle, style: Theme.of(context).textTheme.bodySmall)])),
                                        TextButton(onPressed: () => ref.read(repositoryProvider).removeConnection(c.id), child: const Text('Ignore')),
                                        FilledButton(
                                          onPressed: () async {
                                            await ref.read(repositoryProvider).acceptConnectionRequest(c.id);
                                            if (context.mounted) await showConnectEverywhereSheet(context, p);
                                          },
                                          style: FilledButton.styleFrom(minimumSize: const Size(76, 40)),
                                          child: const Text('Accept'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                  ),
                ],
              );
            },
          ),
    );
  }
}
