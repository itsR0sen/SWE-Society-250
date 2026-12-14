import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

enum _EventTab { upcoming, past }

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  _EventTab _tab = _EventTab.upcoming;

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(eventsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Events'),
        actions: [
          IconButton(
            tooltip: 'Academic calendar',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => context.push('/events/calendar'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SegmentedBar<_EventTab>(
              items: const [
                (_EventTab.upcoming, 'Upcoming'),
                (_EventTab.past, 'Past'),
              ],
              selected: _tab,
              onChanged: (t) => setState(() => _tab = t),
            ),
          ),
          const Divider(),
          Expanded(
            child: eventsAsync.when(
              loading: () => const SkeletonList(count: 3),
              error: (_, _) => EmptyStateView(
                icon: Icons.wifi_off_outlined,
                title: "Couldn't load events",
                subtitle: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(eventsProvider),
              ),
              data: (events) {
                final filtered = events
                    .where((e) => _tab == _EventTab.upcoming
                        ? e.isUpcoming
                        : !e.isUpcoming)
                    .toList();
                if (_tab == _EventTab.past) {
                  filtered.sort((a, b) => b.startAt.compareTo(a.startAt));
                }

                if (filtered.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.event_outlined,
                    title: _tab == _EventTab.upcoming
                        ? 'No upcoming events'
                        : 'No past events',
                    actionLabel: 'Open academic calendar',
                    onAction: () => context.push('/events/calendar'),
                  );
                }

                return ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (_, idx) => _EventRow(event: filtered[idx]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  final EventItem event;
  const _EventRow({required this.event});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => context.push('/events/detail/${event.id}', extra: event),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Column(
                children: [
                  Text(
                    AppFormatters.monthAbbr(event.startAt).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    AppFormatters.dayNum(event.startAt),
                    style: text.headlineMedium?.merge(AppTheme.tabular),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.title, style: text.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    '${AppFormatters.eventMeta(event.startAt)} · ${event.venue}',
                    style: text.bodySmall?.merge(AppTheme.tabular),
                  ),
                  const SizedBox(height: 2),
                  Text(event.organizer, style: text.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
