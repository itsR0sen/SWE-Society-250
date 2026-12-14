import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import 'person_profile_screen.dart';

enum _ConnTab { connections, requests }

class ConnectionsScreen extends ConsumerStatefulWidget {
  const ConnectionsScreen({super.key});

  @override
  ConsumerState<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends ConsumerState<ConnectionsScreen> {
  _ConnTab _tab = _ConnTab.connections;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).value;
    final users = ref.watch(allUsersProvider).value ?? const <AppUser>[];
    if (me == null) return const Scaffold(body: SizedBox.shrink());

    final connsAsync = ref.watch(myConnectionsProvider(me.uid));

    AppUser? findUser(String uid) {
      for (final u in users) {
        if (u.uid == uid) return u;
      }
      return null;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Connections')),
      body: connsAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load connections',
        ),
        data: (records) {
          final accepted = records.where((c) => c.status == 'accepted').toList();
          final incoming = records
              .where((c) => c.status == 'pending' && c.to == me.uid)
              .toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: SegmentedBar<_ConnTab>(
                  items: [
                    (_ConnTab.connections, 'Connections (${accepted.length})'),
                    (_ConnTab.requests, 'Requests (${incoming.length})'),
                  ],
                  selected: _tab,
                  onChanged: (t) => setState(() => _tab = t),
                ),
              ),
              const Divider(),
              Expanded(
                child: _tab == _ConnTab.connections
                    ? accepted.isEmpty
                        ? const EmptyStateView(
                            icon: Icons.people_outline,
                            title: 'No connections yet',
                            subtitle:
                                'Connect with students and alumni from the People tab.',
                          )
                        : ListView.separated(
                            itemCount: accepted.length,
                            separatorBuilder: (_, _) => const Divider(indent: 76),
                            itemBuilder: (_, idx) {
                              final c = accepted[idx];
                              final otherUid = c.from == me.uid ? c.to : c.from;
                              final person = findUser(otherUid);
                              if (person == null) return const SizedBox.shrink();
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: 4,
                                ),
                                leading: AppAvatar(
                                  name: person.name,
                                  photoUrl: person.photoUrl,
                                  size: 48,
                                ),
                                title: Text(person.name,
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                                subtitle: Text(person.subtitle,
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                                trailing: OutlinedButton(
                                  onPressed: () =>
                                      showConnectEverywhereSheet(context, person),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(68, 36),
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 10),
                                  ),
                                  child: const Text('Links'),
                                ),
                                onTap: () => context.push(
                                  '/people/user/${person.uid}',
                                  extra: person,
                                ),
                              );
                            },
                          )
                    : incoming.isEmpty
                        ? const EmptyStateView(
                            icon: Icons.mail_outline,
                            title: 'No pending requests',
                          )
                        : ListView.separated(
                            itemCount: incoming.length,
                            separatorBuilder: (_, _) => const Divider(indent: 76),
                            itemBuilder: (_, idx) {
                              final c = incoming[idx];
                              final person = findUser(c.from);
                              if (person == null) return const SizedBox.shrink();
                              return Padding(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                child: Row(
                                  children: [
                                    AppAvatar(
                                      name: person.name,
                                      photoUrl: person.photoUrl,
                                      size: 48,
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(person.name,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall),
                                          Text(person.subtitle,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => ref
                                          .read(repositoryProvider)
                                          .removeConnection(c.id),
                                      child: const Text('Ignore'),
                                    ),
                                    const SizedBox(width: 4),
                                    FilledButton(
                                      onPressed: () async {
                                        await ref
                                            .read(repositoryProvider)
                                            .acceptConnectionRequest(c.id);
                                        if (context.mounted) {
                                          await showConnectEverywhereSheet(
                                              context, person);
                                        }
                                      },
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(76, 40),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14),
                                      ),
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
