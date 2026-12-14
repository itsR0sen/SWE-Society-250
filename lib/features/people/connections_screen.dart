import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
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

  Future<void> _refresh() async {
    ref.invalidate(connectionsProvider);
    await ref.read(connectionsProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appResumedProvider, (prev, next) {
      if (prev == false && next == true) {
        ref.invalidate(connectionsProvider);
      }
    });

    final me = ref.watch(authProvider).value;
    if (me == null) return const Scaffold(body: SizedBox.shrink());

    final connsAsync = ref.watch(connectionsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Connections')),
      body: connsAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load connections',
          subtitle: err is ApiException ? err.message : null,
          onRetry: _refresh,
        ),
        data: (records) {
          final accepted = records.where((c) => c.isAccepted).toList();
          final incoming = records
              .where((c) => !c.isAccepted && c.toPersonId == me.personId)
              .toList();
          final outgoing = records
              .where((c) => !c.isAccepted && c.fromPersonId == me.personId)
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
                    ? RefreshIndicator(
                        color: AppColors.primary,
                        onRefresh: _refresh,
                        child: accepted.isEmpty
                            ? ListView(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                children: [
                                  SizedBox(
                                    height:
                                        MediaQuery.of(context).size.height *
                                            0.55,
                                    child: const EmptyStateView(
                                      icon: Icons.people_outline,
                                      title: 'No connections yet',
                                      subtitle:
                                          'Connect with students, alumni, and faculty from the People tab.',
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                itemCount: accepted.length,
                                separatorBuilder: (_, _) =>
                                    const Divider(indent: 76),
                                itemBuilder: (_, idx) {
                                  final c = accepted[idx];
                                  final otherId = c.fromPersonId == me.personId
                                      ? c.toPersonId
                                      : c.fromPersonId;
                                  final person = c.otherPerson;
                                  final name = person?.fullName ?? 'Member';
                                  final subtitle = person?.subtitle ?? '';

                                  return ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.lg,
                                      vertical: 4,
                                    ),
                                    leading: AppAvatar(
                                      name: name,
                                      photoUrl: person?.photoUrl ?? '',
                                      size: 48,
                                    ),
                                    title: Text(
                                      name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    subtitle: subtitle.isNotEmpty
                                        ? Text(
                                            subtitle,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          )
                                        : null,
                                    trailing: person != null &&
                                            person.links.hasAny
                                        ? OutlinedButton(
                                            onPressed: () =>
                                                showConnectEverywhereSheet(
                                              context,
                                              name: person.fullName,
                                              links: person.links,
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(68, 36),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                              ),
                                            ),
                                            child: const Text('Links'),
                                          )
                                        : null,
                                    onTap: () => context.push(
                                      '/people/user/$otherId',
                                      extra: person,
                                    ),
                                  );
                                },
                              ),
                      )
                    : RefreshIndicator(
                        color: AppColors.primary,
                        onRefresh: _refresh,
                        child: incoming.isEmpty && outgoing.isEmpty
                            ? ListView(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                children: [
                                  SizedBox(
                                    height:
                                        MediaQuery.of(context).size.height *
                                            0.55,
                                    child: const EmptyStateView(
                                      icon: Icons.mail_outline,
                                      title: 'No pending requests',
                                    ),
                                  ),
                                ],
                              )
                            : ListView(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                children: [
                                  if (incoming.isNotEmpty) ...[
                                    const SectionHeader(title: 'Incoming'),
                                    for (int i = 0;
                                        i < incoming.length;
                                        i++) ...[
                                      _IncomingTile(
                                        item: incoming[i],
                                        onIgnore: () async {
                                          try {
                                            await ref
                                                .read(appRepositoryProvider)
                                                .removeConnection(
                                                  incoming[i].pairId,
                                                );
                                            ref.invalidate(connectionsProvider);
                                          } on ApiException catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                SnackBar(
                                                  content: Text(e.message),
                                                ),
                                              );
                                            }
                                          }
                                        },
                                        onAccept: () async {
                                          try {
                                            await ref
                                                .read(appRepositoryProvider)
                                                .acceptConnection(
                                                  incoming[i].pairId,
                                                );
                                            ref.invalidate(connectionsProvider);
                                            ref.invalidate(
                                              directoryPersonProvider(
                                                incoming[i].fromPersonId,
                                              ),
                                            );
                                          } on ApiException catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                SnackBar(
                                                  content: Text(e.message),
                                                ),
                                              );
                                            }
                                          }
                                        },
                                      ),
                                      if (i < incoming.length - 1)
                                        const Divider(indent: 76),
                                    ],
                                  ],
                                  if (outgoing.isNotEmpty) ...[
                                    const SectionHeader(title: 'Sent'),
                                    for (int i = 0;
                                        i < outgoing.length;
                                        i++) ...[
                                      ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.lg,
                                          vertical: 4,
                                        ),
                                        leading: AppAvatar(
                                          name: outgoing[i]
                                                  .otherPerson
                                                  ?.fullName ??
                                              'Member',
                                          photoUrl: outgoing[i]
                                                  .otherPerson
                                                  ?.photoUrl ??
                                              '',
                                          size: 48,
                                        ),
                                        title: Text(
                                          outgoing[i].otherPerson?.fullName ??
                                              'Member',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall,
                                        ),
                                        subtitle: Text(
                                          outgoing[i].otherPerson?.subtitle ??
                                              'Pending',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                        trailing: TextButton(
                                          onPressed: () async {
                                            try {
                                              await ref
                                                  .read(appRepositoryProvider)
                                                  .removeConnection(
                                                    outgoing[i].pairId,
                                                  );
                                              ref.invalidate(
                                                connectionsProvider,
                                              );
                                            } on ApiException catch (e) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(e.message),
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          child: const Text('Cancel'),
                                        ),
                                      ),
                                      if (i < outgoing.length - 1)
                                        const Divider(indent: 76),
                                    ],
                                  ],
                                ],
                              ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _IncomingTile extends StatelessWidget {
  final ConnectionItem item;
  final VoidCallback onIgnore;
  final VoidCallback onAccept;

  const _IncomingTile({
    required this.item,
    required this.onIgnore,
    required this.onAccept,
  });

  @override
  Widget build(BuildContext context) {
    final person = item.otherPerson;
    final name = person?.fullName ?? 'Member';
    final subtitle = person?.subtitle ?? '';

    return InkWell(
      onTap: () => context.push(
        '/people/user/${item.fromPersonId}',
        extra: person,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            AppAvatar(
              name: name,
              photoUrl: person?.photoUrl ?? '',
              size: 48,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: Theme.of(context).textTheme.titleSmall),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            TextButton(
              onPressed: onIgnore,
              child: const Text('Ignore'),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: onAccept,
              style: FilledButton.styleFrom(
                minimumSize: const Size(76, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('Accept'),
            ),
          ],
        ),
      ),
    );
  }
}
