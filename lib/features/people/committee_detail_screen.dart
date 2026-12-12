import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/link_launcher.dart';
import '../../core/widgets/common_widgets.dart';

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
          Center(
            child: AppAvatar(
              name: member.name,
              photoUrl: member.photoUrl,
              size: 88,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            member.name,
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
              style: text.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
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
                  const Text('•  ', style: TextStyle(fontWeight: FontWeight.w600)),
                  Expanded(child: Text(item, style: text.bodyMedium)),
                ],
              ),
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
              if (member.email.isNotEmpty)
                _ReachButton(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  onTap: () => LinkLauncher.openEmail(context, member.email),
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
              if (member.links.facebook.isNotEmpty)
                _ReachButton(
                  icon: Icons.public,
                  label: 'Facebook',
                  onTap: () => LinkLauncher.openUrl(
                    context,
                    LinkLauncher.socialUrl('facebook', member.links.facebook),
                  ),
                ),
            ],
          ),
          if (me != null && member.uid != null && member.uid != me.uid) ...[
            const SizedBox(height: AppSpacing.xxl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  await ref
                      .read(repositoryProvider)
                      .sendConnectionRequest(me.uid, member.uid!);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Connection request sent')),
                    );
                  }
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
