import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/link_launcher.dart';

/// Event info-only detail screen.
/// Shows a Register button ONLY if the organizer provided an external link (e.g. Google Form).
class EventDetailScreen extends StatelessWidget {
  final EventItem event;
  const EventDetailScreen({super.key, required this.event});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasRegister =
        event.registerUrl != null && event.registerUrl!.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Event')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (event.coverUrl != null && event.coverUrl!.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: Image.network(
                      event.coverUrl!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                Text(event.title, style: text.headlineMedium),
                const SizedBox(height: AppSpacing.lg),
                _DetailRow(
                  icon: Icons.schedule,
                  text:
                      '${AppFormatters.fullDate(event.startAt)} · ${AppFormatters.eventMeta(event.startAt)}',
                ),
                const SizedBox(height: AppSpacing.sm),
                _DetailRow(icon: Icons.place_outlined, text: event.venue),
                const SizedBox(height: AppSpacing.sm),
                _DetailRow(icon: Icons.groups_outlined, text: event.organizer),
                const SizedBox(height: AppSpacing.lg),
                const Divider(),
                const SizedBox(height: AppSpacing.lg),
                Text('About', style: text.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                Text(event.description, style: text.bodyMedium),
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
                      onPressed: () =>
                          LinkLauncher.addEventToGoogleCalendar(context, event),
                      child: const Text('Add to calendar'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: hasRegister
                        ? FilledButton.icon(
                            onPressed: () => LinkLauncher.openUrl(
                              context,
                              event.registerUrl!,
                            ),
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: const Text('Register'),
                          )
                        : OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(
                                text:
                                    '${event.title} — ${AppFormatters.fullDate(event.startAt)} at ${event.venue}',
                              ));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Event info copied')),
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
