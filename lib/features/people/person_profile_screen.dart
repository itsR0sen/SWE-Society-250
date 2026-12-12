import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/link_launcher.dart';
import '../../core/widgets/common_widgets.dart';

class PersonProfileScreen extends ConsumerWidget {
  final String uid;
  final AppUser? initialUser;

  const PersonProfileScreen({
    super.key,
    required this.uid,
    this.initialUser,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    final allUsers = ref.watch(allUsersProvider).value ?? const <AppUser>[];
    final person = allUsers.cast<AppUser?>().firstWhere(
          (u) => u?.uid == uid,
          orElse: () => initialUser,
        );

    if (person == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const EmptyStateView(
          icon: Icons.person_off_outlined,
          title: 'Member not found',
        ),
      );
    }

    final connections = me == null
        ? const <ConnectionRecord>[]
        : (ref.watch(myConnectionsProvider(me.uid)).value ?? const []);
    final pairId = me == null ? '' : ConnectionRecord.pairId(me.uid, person.uid);
    ConnectionRecord? rec;
    for (final c in connections) {
      if (c.id == pairId) {
        rec = c;
        break;
      }
    }

    final text = Theme.of(context).textTheme;
    final isSelf = me?.uid == person.uid;

    return Scaffold(
      appBar: AppBar(title: Text(person.name)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              AppAvatar(
                name: person.name,
                photoUrl: person.photoUrl,
                size: 76,
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(person.name, style: text.headlineMedium),
                    const SizedBox(height: 2),
                    Text(person.subtitle, style: text.bodySmall),
                    if (person.memberId != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        person.memberId!,
                        style: text.bodySmall?.merge(AppTheme.tabular),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (!isSelf && me != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: _buildConnectButton(context, ref, me, person, rec, pairId),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => showConnectEverywhereSheet(context, person),
                    child: const Text('Links'),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          if (person.bio.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('About', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(person.bio, style: text.bodyMedium),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
          ],
          if (person.skills.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('Skills', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: person.skills
                  .take(5)
                  .map(
                    (s) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(s, style: text.bodySmall?.copyWith(color: AppColors.ink)),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text('Details', style: text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          if (person.session.isNotEmpty)
            _infoRow('Session', person.session),
          if (person.regNo.isNotEmpty)
            _infoRow('Registration', person.regNo),
          if (person.openToMentor)
            _infoRow('Mentoring', 'Open to mentoring students'),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(label,
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ),
          Expanded(
            child: Text(value, style: AppTheme.tabular),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectButton(
    BuildContext context,
    WidgetRef ref,
    AppUser me,
    AppUser person,
    ConnectionRecord? rec,
    String pairId,
  ) {
    if (rec?.status == 'accepted') {
      return OutlinedButton.icon(
        onPressed: () => showConnectEverywhereSheet(context, person),
        icon: const Icon(Icons.check, size: 18),
        label: const Text('Connected'),
      );
    }
    if (rec?.status == 'pending' && rec?.from == me.uid) {
      return OutlinedButton(
        onPressed: () => ref.read(repositoryProvider).removeConnection(pairId),
        child: const Text('Pending'),
      );
    }
    if (rec?.status == 'pending' && rec?.to == me.uid) {
      return FilledButton(
        onPressed: () async {
          await ref.read(repositoryProvider).acceptConnectionRequest(pairId);
          if (context.mounted) {
            await showConnectEverywhereSheet(context, person);
          }
        },
        child: const Text('Accept'),
      );
    }
    return FilledButton(
      onPressed: () =>
          ref.read(repositoryProvider).sendConnectionRequest(me.uid, person.uid),
      child: const Text('Connect'),
    );
  }
}

/// "Connect everywhere" sheet: opens each social profile in its own app via url_launcher.
/// Never attempts to send friend/connection requests on external platforms.
Future<void> showConnectEverywhereSheet(BuildContext context, AppUser person) async {
  final rows = <(String, String, String, IconData)>[
    if (person.links.linkedin.isNotEmpty)
      ('LinkedIn', person.links.linkedin, 'linkedin', Icons.work_outline),
    if (person.links.github.isNotEmpty)
      ('GitHub', person.links.github, 'github', Icons.code),
    if (person.links.facebook.isNotEmpty)
      ('Facebook', person.links.facebook, 'facebook', Icons.public),
    if (person.links.instagram.isNotEmpty)
      ('Instagram', person.links.instagram, 'instagram', Icons.camera_alt_outlined),
    if (person.links.codeforces.isNotEmpty)
      ('Codeforces', person.links.codeforces, 'codeforces', Icons.terminal),
    if (person.links.portfolio.isNotEmpty)
      ('Portfolio', person.links.portfolio, 'portfolio', Icons.link),
  ];

  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Connect everywhere',
                style: Theme.of(ctx).textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'Open ${person.name}\'s profile in each app.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: Text(
                  'No social links added yet.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              )
            else
              for (final r in rows) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(r.$4, color: AppColors.ink),
                  title: Text(r.$1, style: Theme.of(ctx).textTheme.titleSmall),
                  subtitle: Text(r.$2,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: OutlinedButton.icon(
                    onPressed: () => LinkLauncher.openUrl(
                      ctx,
                      LinkLauncher.socialUrl(r.$3, r.$2),
                    ),
                    icon: const Icon(Icons.open_in_new, size: 15),
                    label: const Text('Open'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(84, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ),
                const Divider(),
              ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Requests are sent from each app, not from here.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ),
  );
}
