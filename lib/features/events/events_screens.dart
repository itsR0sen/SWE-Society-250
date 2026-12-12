import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_utils.dart';
import '../../core/widgets/common_widgets.dart';

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});
  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  bool _upcoming = true;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Events'),
        actions: [
          IconButton(tooltip: 'Academic calendar', icon: const Icon(Icons.calendar_month_outlined), onPressed: () => context.push('/events/calendar')),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SegmentedBar<bool>(
              items: const [(true, 'Upcoming'), (false, 'Past')],
              selected: _upcoming,
              onChanged: (v) => setState(() => _upcoming = v),
            ),
          ),
          const Divider(),
          Expanded(
            child: ref.watch(eventsProvider).when(
                  loading: () => const SkeletonList(count: 3),
                  error: (_, _) => EmptyStateView(
                    icon: Icons.wifi_off_outlined,
                    title: "Couldn't load events",
                    subtitle: 'Check your connection and try again.',
                    actionLabel: 'Retry',
                    onAction: () => ref.invalidate(eventsProvider),
                  ),
                  data: (events) {
                    final list = events.where((e) => _upcoming ? e.isUpcoming : !e.isUpcoming).toList();
                    if (!_upcoming) list.sort((a, b) => b.startAt.compareTo(a.startAt));
                    if (list.isEmpty) {
                      return EmptyStateView(
                        icon: Icons.event_outlined,
                        title: _upcoming ? 'No upcoming events' : 'No past events',
                        actionLabel: 'Open academic calendar',
                        onAction: () => context.push('/events/calendar'),
                      );
                    }
                    return ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) {
                        final e = list[i];
                        return InkWell(
                          onTap: () => context.push('/events/detail/${e.id}', extra: e),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 52,
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.sm)),
                                  child: Column(
                                    children: [
                                      Text(AppUtils.monthAbbr(e.startAt).toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                                      Text(AppUtils.dayNum(e.startAt), style: text.headlineMedium?.merge(AppTheme.tabular)),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(e.title, style: text.titleSmall),
                                      const SizedBox(height: 4),
                                      Text('${AppUtils.eventMeta(e.startAt)} · ${e.venue}', style: text.bodySmall?.merge(AppTheme.tabular)),
                                      Text(e.organizer, style: text.bodySmall),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
          ),
        ],
      ),
    );
  }
}

class EventDetailScreen extends StatelessWidget {
  final EventItem event;
  const EventDetailScreen({super.key, required this.event});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasReg = event.registerUrl != null && event.registerUrl!.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Event')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (event.coverUrl != null && event.coverUrl!.isNotEmpty) ...[
                  ClipRRect(borderRadius: BorderRadius.circular(AppRadius.md), child: Image.network(event.coverUrl!, height: 180, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())),
                  const SizedBox(height: AppSpacing.lg),
                ],
                Text(event.title, style: text.headlineMedium),
                const SizedBox(height: AppSpacing.lg),
                for (final (icon, val) in [
                  (Icons.schedule, '${AppUtils.fullDate(event.startAt)} · ${AppUtils.eventMeta(event.startAt)}'),
                  (Icons.place_outlined, event.venue),
                  (Icons.groups_outlined, event.organizer),
                ]) ...[
                  Row(children: [Icon(icon, size: 20, color: AppColors.textSecondary), const SizedBox(width: 12), Expanded(child: Text(val, style: text.bodyMedium?.merge(AppTheme.tabular)))]),
                  const SizedBox(height: AppSpacing.sm),
                ],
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
                  Expanded(child: OutlinedButton(onPressed: () => AppUtils.addEventToCalendar(context, event), child: const Text('Add to calendar'))),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: hasReg
                        ? FilledButton.icon(onPressed: () => AppUtils.openUrl(context, event.registerUrl!), icon: const Icon(Icons.open_in_new, size: 16), label: const Text('Register'))
                        : OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: '${event.title} — ${AppUtils.fullDate(event.startAt)} at ${event.venue}'));
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Event info copied')));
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

class AcademicCalendarScreen extends ConsumerStatefulWidget {
  const AcademicCalendarScreen({super.key});
  @override
  ConsumerState<AcademicCalendarScreen> createState() => _AcademicCalendarScreenState();
}

class _AcademicCalendarScreenState extends ConsumerState<AcademicCalendarScreen> {
  bool _showSociety = true;

  (Color, bool) _dot(CalendarCategory c) => switch (c) {
        CalendarCategory.exam => (AppColors.ink, true),
        CalendarCategory.holiday => (AppColors.textSecondary, false),
        CalendarCategory.deadline => (AppColors.pendingText, true),
        CalendarCategory.society => (AppColors.primary, true),
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic calendar'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: FilterChip(label: const Text('Society'), selected: _showSociety, onSelected: (v) => setState(() => _showSociety = v)),
          ),
        ],
      ),
      body: ref.watch(calendarProvider).when(
            loading: () => const SkeletonList(count: 4),
            error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load calendar'),
            data: (entries) {
              final visible = entries.where((e) => _showSociety || e.category != CalendarCategory.society).toList();
              final source = entries.map((e) => e.sourceUrl).where((u) => u != null && u.isNotEmpty).firstOrNull;
              final grouped = <String, List<CalendarEntry>>{};
              for (final e in visible) {
                grouped.putIfAbsent(AppUtils.monthYear(e.date), () => []).add(e);
              }
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                    child: Row(
                      children: [
                        Expanded(child: Text('Source: SWE Department', style: text.bodySmall)),
                        if (source != null)
                          GestureDetector(
                            onTap: () => AppUtils.openUrl(context, source),
                            child: Text('View official notice', style: text.bodySmall?.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Wrap(
                      spacing: AppSpacing.lg,
                      runSpacing: 6,
                      children: [
                        for (final c in CalendarCategory.values)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _marker(c),
                              const SizedBox(width: 6),
                              Text(c.label, style: text.bodySmall),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: visible.isEmpty
                        ? const EmptyStateView(icon: Icons.calendar_today_outlined, title: 'No calendar entries')
                        : ListView(
                            children: [
                              for (final g in grouped.entries) ...[
                                Container(color: AppColors.surfaceSubtle, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text(g.key, style: text.bodySmall)),
                                for (int i = 0; i < g.value.length; i++) ...[
                                  Padding(
                                    padding: const EdgeInsets.all(AppSpacing.lg),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(width: 64, child: Text(AppUtils.shortDate(g.value[i].date), style: text.titleSmall?.merge(AppTheme.tabular))),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(g.value[i].title, style: text.bodyMedium),
                                              const SizedBox(height: 4),
                                              Row(children: [_marker(g.value[i].category), const SizedBox(width: 6), Text(g.value[i].category.label, style: text.bodySmall)]),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (i < g.value.length - 1) const Divider(),
                                ],
                              ],
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
    );
  }

  Widget _marker(CalendarCategory c) {
    final (color, filled) = _dot(c);
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(shape: BoxShape.circle, color: filled ? color : Colors.transparent, border: filled ? null : Border.all(color: color, width: 1.5)),
    );
  }
}
