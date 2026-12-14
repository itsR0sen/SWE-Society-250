import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/link_launcher.dart';
import '../../core/widgets/common_widgets.dart';

class PersonProfileScreen extends ConsumerWidget {
  final String personId;
  final PersonSummary? initialPerson;

  const PersonProfileScreen({
    super.key,
    required this.personId,
    this.initialPerson,
  });

  Future<void> _reportPerson(
    BuildContext context,
    WidgetRef ref,
    PersonSummary person,
  ) async {
    const reasons = ['Impersonation', 'Harassment', 'Spam', 'Other'];
    String selected = reasons.first;
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Report ${person.fullName}',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              RadioGroup<String>(
                groupValue: selected,
                onChanged: (v) {
                  if (v != null) setState(() => selected = v);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: reasons
                      .map(
                        (r) => RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          title: Text(r),
                          value: r,
                          activeColor: AppColors.primary,
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(selected),
                  child: const Text('Submit report'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (reason == null) return;
    try {
      await ref.read(appRepositoryProvider).submitReport(
            targetType: ReportTargetType.person,
            targetId: person.personId,
            reason: reason,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report sent to moderators')),
        );
      }
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authProvider).value;
    final personAsync = ref.watch(directoryPersonProvider(personId));
    final connections =
        ref.watch(connectionsProvider).value ?? const <ConnectionItem>[];

    final person = personAsync.value ?? initialPerson;

    if (personAsync.isLoading && person == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const SkeletonList(count: 3),
      );
    }

    if (personAsync.hasError && person == null) {
      final err = personAsync.error;
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: ErrorRetryView(
          title: 'Could not load profile',
          subtitle: err is ApiException ? err.message : null,
          onRetry: () => ref.invalidate(directoryPersonProvider(personId)),
        ),
      );
    }

    if (person == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const EmptyStateView(
          icon: Icons.person_off_outlined,
          title: 'Member not found',
        ),
      );
    }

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

    final isSelf = me?.personId == person.personId;
    final isConnected = rec?.isAccepted ?? false;
    final linksVisible =
        isSelf || isConnected || person.isCommitteeMember || person.links.hasAny;
    final text = Theme.of(context).textTheme;

    final badges = <String>[
      if (person.isPrimaryAdmin) 'Primary Admin (GS)',
      if (!person.isPrimaryAdmin && person.isAdmin) 'Admin',
      if (person.isAdvisor) 'Advisor',
      if (person.isModerator) 'Moderator',
      if (person.isCommitteeMember) 'Committee',
      if (person.isPaidMember) 'Paid Member',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(person.fullName),
        actions: [
          if (!isSelf && me != null)
            IconButton(
              tooltip: 'Report',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => _reportPerson(context, ref, person),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(directoryPersonProvider(personId));
          ref.invalidate(connectionsProvider);
          await ref.read(directoryPersonProvider(personId).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Row(
              children: [
                AppAvatar(
                  name: person.fullName,
                  photoUrl: person.photoUrl,
                  size: 76,
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person.fullName, style: text.headlineMedium),
                      const SizedBox(height: 2),
                      Text(person.subtitle, style: text.bodySmall),
                      if (person.regNo != null && person.regNo!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          person.regNo!,
                          style: text.bodySmall?.merge(AppTheme.tabular),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (badges.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: badges
                    .map(
                      (b) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: b.startsWith('Primary Admin')
                              ? AppColors.ink
                              : AppColors.surface2,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          b,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: b.startsWith('Primary Admin')
                                ? Colors.white
                                : AppColors.ink,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            if (!isSelf && me != null) ...[
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: _buildConnectButton(
                      context,
                      ref,
                      me,
                      person,
                      rec,
                      pairId,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: linksVisible
                          ? () => showConnectEverywhereSheet(
                                context,
                                name: person.fullName,
                                links: person.links,
                              )
                          : null,
                      child: Text(linksVisible ? 'Links' : 'Links gated'),
                    ),
                  ),
                ],
              ),
              if (!linksVisible) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Social links are visible once you connect with ${person.fullName}.',
                  style: text.bodySmall,
                ),
              ],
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
                        child: Text(
                          s,
                          style: text.bodySmall?.copyWith(color: AppColors.ink),
                        ),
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
            _infoRow('Type', person.kind.label),
            if (person.session != null && person.session!.isNotEmpty)
              _infoRow('Session', person.session!),
            if (person.regNo != null && person.regNo!.isNotEmpty)
              _infoRow('Registration', person.regNo!),
            if (person.deptCode != null && person.deptCode!.isNotEmpty)
              _infoRow('Department', person.deptCode!.toUpperCase()),
            if (person.designation.isNotEmpty)
              _infoRow('Designation', person.designation),
            if (person.company.isNotEmpty) _infoRow('Company', person.company),
            if (person.jobRole.isNotEmpty) _infoRow('Role', person.jobRole),
            if (person.location.isNotEmpty)
              _infoRow('Location', person.location),
            if (person.domain.isNotEmpty) _infoRow('Domain', person.domain),
            if (person.openToMentor)
              _infoRow('Mentoring', 'Open to mentoring students'),
            if (person.memberCode != null && person.memberCode!.isNotEmpty)
              _infoRow('Member ID', person.memberCode!),
          ],
        ),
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
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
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
    PersonSummary person,
    ConnectionItem? rec,
    String pairId,
  ) {
    if (rec != null && rec.isAccepted) {
      return OutlinedButton.icon(
        onPressed: () async {
          final ok = await showConfirmDialog(
            context,
            title: 'Remove connection',
            message: 'Disconnect from ${person.fullName}?',
            confirmLabel: 'Remove',
          );
          if (!ok) return;
          try {
            await ref.read(appRepositoryProvider).removeConnection(pairId);
            ref.invalidate(connectionsProvider);
            ref.invalidate(directoryPersonProvider(person.personId));
          } on ApiException catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          }
        },
        icon: const Icon(Icons.check, size: 18),
        label: const Text('Connected'),
      );
    }
    if (rec != null && rec.fromPersonId == me.personId) {
      return OutlinedButton(
        onPressed: () async {
          try {
            await ref.read(appRepositoryProvider).removeConnection(pairId);
            ref.invalidate(connectionsProvider);
          } on ApiException catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          }
        },
        child: const Text('Pending'),
      );
    }
    if (rec != null && rec.toPersonId == me.personId) {
      return FilledButton(
        onPressed: () async {
          try {
            await ref.read(appRepositoryProvider).acceptConnection(pairId);
            ref.invalidate(connectionsProvider);
            ref.invalidate(directoryPersonProvider(person.personId));
            final refreshed =
                await ref.read(directoryPersonProvider(person.personId).future);
            if (context.mounted && refreshed.links.hasAny) {
              await showConnectEverywhereSheet(
                context,
                name: refreshed.fullName,
                links: refreshed.links,
              );
            }
          } on ApiException catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          }
        },
        child: const Text('Accept'),
      );
    }
    return FilledButton(
      onPressed: () async {
        try {
          await ref
              .read(appRepositoryProvider)
              .sendConnectionRequest(person.personId);
          ref.invalidate(connectionsProvider);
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

/// "Connect everywhere" sheet: opens each social profile in its own app via url_launcher.
Future<void> showConnectEverywhereSheet(
  BuildContext context, {
  required String name,
  required SocialLinks links,
}) async {
  final rows = <(String, String, String, IconData)>[
    if (links.linkedin.isNotEmpty)
      ('LinkedIn', links.linkedin, 'linkedin', Icons.work_outline),
    if (links.github.isNotEmpty)
      ('GitHub', links.github, 'github', Icons.code),
    if (links.codeforces.isNotEmpty)
      ('Codeforces', links.codeforces, 'codeforces', Icons.terminal),
    if (links.website.isNotEmpty)
      ('Portfolio / Website', links.website, 'website', Icons.link),
  ];

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Connect everywhere',
              style: Theme.of(ctx).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Open $name\'s profile in each app.',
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
                  subtitle: Text(
                    r.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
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
