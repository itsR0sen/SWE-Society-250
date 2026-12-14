import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/link_launcher.dart';
import '../../core/widgets/common_widgets.dart';
import 'person_profile_screen.dart';

class CommitteeDetailScreen extends ConsumerWidget {
  final CommitteeMember member;
  const CommitteeDetailScreen({super.key, required this.member});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authProvider).value;
    final connections =
        ref.watch(connectionsProvider).value ?? const <ConnectionItem>[];
    final text = Theme.of(context).textTheme;

    final isSelf = me != null && me.personId == member.personId;
    ConnectionItem? rec;
    if (me != null && !isSelf) {
      final pairId = ConnectionItem.pairIdFor(me.personId, member.personId);
      for (final c in connections) {
        if (c.pairId == pairId) {
          rec = c;
          break;
        }
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Committee')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          Center(
            child: AppAvatar(
              name: member.fullName,
              photoUrl: member.photoUrl,
              size: 88,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            member.fullName,
            style: text.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            member.roleTitle,
            style: text.titleSmall,
            textAlign: TextAlign.center,
          ),
          if (member.session.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              member.session,
              style: text.bodySmall?.merge(AppTheme.tabular),
              textAlign: TextAlign.center,
            ),
          ],
          if (member.responsibilities.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xl),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Responsibilities', style: text.titleMedium),
            const SizedBox(height: AppSpacing.md),
            for (final item in member.responsibilities)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '•  ',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Expanded(child: Text(item, style: text.bodyMedium)),
                  ],
                ),
              ),
          ],
          if ((member.email != null && member.email!.isNotEmpty) ||
              member.links.hasAny) ...[
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Reach out', style: text.titleMedium),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                if (member.email != null && member.email!.isNotEmpty)
                  _ReachButton(
                    icon: Icons.email_outlined,
                    label: 'Email',
                    onTap: () => LinkLauncher.openEmail(context, member.email!),
                  ),
                if (member.links.linkedin.isNotEmpty)
                  _ReachButton(
                    icon: Icons.work_outline,
                    label: 'LinkedIn',
                    onTap: () => LinkLauncher.openUrl(
                      context,
                      LinkLauncher.socialUrl('linkedin', member.links.linkedin),
                    ),
                  ),
                if (member.links.github.isNotEmpty)
                  _ReachButton(
                    icon: Icons.code,
                    label: 'GitHub',
                    onTap: () => LinkLauncher.openUrl(
                      context,
                      LinkLauncher.socialUrl('github', member.links.github),
                    ),
                  ),
                if (member.links.codeforces.isNotEmpty)
                  _ReachButton(
                    icon: Icons.terminal,
                    label: 'Codeforces',
                    onTap: () => LinkLauncher.openUrl(
                      context,
                      LinkLauncher.socialUrl('codeforces', member.links.codeforces),
                    ),
                  ),
                if (member.links.website.isNotEmpty)
                  _ReachButton(
                    icon: Icons.link,
                    label: 'Portfolio / Website',
                    onTap: () => LinkLauncher.openUrl(
                      context,
                      LinkLauncher.socialUrl('website', member.links.website),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton(
            onPressed: () =>
                context.push('/people/user/${member.personId}'),
            child: const Text('View full profile'),
          ),
          if (me != null && !isSelf) ...[
            const SizedBox(height: AppSpacing.md),
            _buildConnectionAction(context, ref, me, rec),
          ],
        ],
      ),
    );
  }

  Widget _buildConnectionAction(
    BuildContext context,
    WidgetRef ref,
    AppUser me,
    ConnectionItem? rec,
  ) {
    if (rec != null && rec.isAccepted) {
      return OutlinedButton.icon(
        onPressed: () => showConnectEverywhereSheet(
          context,
          name: member.fullName,
          links: member.links,
        ),
        icon: const Icon(Icons.check, size: 18),
        label: const Text('Connected'),
      );
    }
    if (rec != null && rec.fromPersonId == me.personId) {
      return OutlinedButton(
        onPressed: () async {
          try {
            await ref.read(appRepositoryProvider).removeConnection(rec.pairId);
            ref.invalidate(connectionsProvider);
          } on ApiException catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          }
        },
        child: const Text('Pending — Cancel'),
      );
    }
    if (rec != null && rec.toPersonId == me.personId) {
      return FilledButton(
        onPressed: () async {
          try {
            await ref.read(appRepositoryProvider).acceptConnection(rec.pairId);
            ref.invalidate(connectionsProvider);
            ref.invalidate(directoryPersonProvider(member.personId));
          } on ApiException catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          }
        },
        child: const Text('Accept request'),
      );
    }
    return FilledButton(
      onPressed: () async {
        try {
          await ref
              .read(appRepositoryProvider)
              .sendConnectionRequest(member.personId);
          ref.invalidate(connectionsProvider);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Connection request sent')),
            );
          }
        } on ApiException catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
      },
      child: const Text('Connect'),
    );
  }
}

class _ReachButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ReachButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
