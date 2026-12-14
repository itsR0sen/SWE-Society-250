import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/link_launcher.dart';
import '../../core/widgets/common_widgets.dart';
import 'events_screen.dart';

/// Event info-only detail screen.
/// Shows a Register button ONLY if the organizer provided an external link.
class EventDetailScreen extends ConsumerWidget {
  final EventItem event;
  const EventDetailScreen({super.key, required this.event});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final liveEvent = ref.watch(eventByIdProvider(event.id)).value ?? event;
    final text = Theme.of(context).textTheme;
    final hasRegister = liveEvent.registerUrl != null &&
        liveEvent.registerUrl!.trim().isNotEmpty;
    final canManage = user != null && user.isCommitteeOrAbove;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Event'),
        actions: [
          if (canManage) ...[
            IconButton(
              tooltip: 'Edit event',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () =>
                  showEventEditorSheet(context, ref, editing: liveEvent),
            ),
            IconButton(
              tooltip: 'Delete event',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showConfirmDialog(
                  context,
                  title: 'Delete event',
                  message: 'Remove "${liveEvent.title}"?',
                  confirmLabel: 'Delete',
                );
                if (!ok) return;
                try {
                  await ref
                      .read(appRepositoryProvider)
                      .deleteEvent(liveEvent.id);
                  ref.invalidate(eventsProvider);
                  if (context.mounted) Navigator.of(context).pop();
                } on ApiException catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(e.message)));
                  }
                }
              },
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (liveEvent.coverUrl != null &&
                    liveEvent.coverUrl!.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: Image.network(
                      liveEvent.coverUrl!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                Text(liveEvent.title, style: text.headlineMedium),
                const SizedBox(height: AppSpacing.lg),
                _DetailRow(
                  icon: Icons.schedule,
                  text:
                      '${AppFormatters.fullDate(liveEvent.startAt)} · ${AppFormatters.eventMeta(liveEvent.startAt)}',
                ),
                if (liveEvent.venue.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _DetailRow(icon: Icons.place_outlined, text: liveEvent.venue),
                ],
                const SizedBox(height: AppSpacing.sm),
                _DetailRow(
                  icon: Icons.groups_outlined,
                  text: liveEvent.organizer,
                ),
                if (liveEvent.description.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  const Divider(),
                  const SizedBox(height: AppSpacing.lg),
                  Text('About', style: text.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text(liveEvent.description, style: text.bodyMedium),
                ],
              ],
            ),
          ),
          const Divider(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => LinkLauncher.addEventToGoogleCalendar(
                        context,
                        liveEvent,
                      ),
                      child: const Text('Add to calendar'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: hasRegister
                        ? FilledButton.icon(
                            onPressed: () => LinkLauncher.openUrl(
                              context,
                              liveEvent.registerUrl!,
                            ),
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: const Text('Register'),
                          )
                        : OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(
                                  text:
                                      '${liveEvent.title} — ${AppFormatters.fullDate(liveEvent.startAt)}${liveEvent.venue.isNotEmpty ? ' at ${liveEvent.venue}' : ''}',
                                ),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Event info copied'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.share_outlined, size: 16),
                            label: const Text('Share'),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _DetailRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.merge(AppTheme.tabular),
          ),
        ),
      ],
    );
  }
}
