import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/link_launcher.dart';
import '../../core/widgets/common_widgets.dart';

/// Official SWE Department academic calendar (read-only agenda grouped by month).
class AcademicCalendarScreen extends ConsumerStatefulWidget {
  const AcademicCalendarScreen({super.key});

  @override
  ConsumerState<AcademicCalendarScreen> createState() =>
      _AcademicCalendarScreenState();
}

class _AcademicCalendarScreenState
    extends ConsumerState<AcademicCalendarScreen> {
  bool _showSocietyEvents = true;

  (String, Color, bool) _categoryStyle(CalendarCategory cat) => switch (cat) {
        CalendarCategory.exam => ('Exam', AppColors.ink, true),
        CalendarCategory.holiday => ('Holiday', AppColors.textSecondary, false),
        CalendarCategory.deadline => ('Deadline', AppColors.pendingText, true),
        CalendarCategory.society => ('Society', AppColors.primary, true),
      };

  @override
  Widget build(BuildContext context) {
    final calAsync = ref.watch(calendarProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic calendar'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: FilterChip(
              label: const Text('Society'),
              selected: _showSocietyEvents,
              onSelected: (v) => setState(() => _showSocietyEvents = v),
            ),
          ),
        ],
      ),
      body: calAsync.when(
        loading: () => const SkeletonList(count: 4),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load calendar',
        ),
        data: (entries) {
          final visible = entries
              .where((e) =>
                  _showSocietyEvents || e.category != CalendarCategory.society)
              .toList();

          final sourceUrl = entries
              .map((e) => e.sourceUrl)
              .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);

          final grouped = <String, List<CalendarEntry>>{};
          for (final e in visible) {
            final key = AppFormatters.monthYear(e.date);
            grouped.putIfAbsent(key, () => []).add(e);
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Source: SWE Department',
                        style: text.bodySmall,
                      ),
                    ),
                    if (sourceUrl != null)
                      GestureDetector(
                        onTap: () => LinkLauncher.openUrl(context, sourceUrl),
                        child: Text(
                          'View official notice',
                          style: text.bodySmall?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: Wrap(
                  spacing: AppSpacing.lg,
                  runSpacing: 6,
                  children: CalendarCategory.values.map((c) {
                    final (label, color, filled) = _categoryStyle(c);
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: filled ? color : Colors.transparent,
                            border: filled ? null : Border.all(color: color, width: 1.5),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(label, style: text.bodySmall),
                      ],
                    );
                  }).toList(),
                ),
              ),
              const Divider(),
              Expanded(
                child: visible.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.calendar_today_outlined,
                        title: 'No calendar entries yet',
                      )
                    : ListView(
                        children: [
                          for (final group in grouped.entries) ...[
                            Container(
                              color: AppColors.surface2,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                                vertical: AppSpacing.sm,
                              ),
                              child: Text(group.key, style: text.bodySmall),
                            ),
                            for (int i = 0; i < group.value.length; i++) ...[
                              _buildRow(group.value[i], text),
                              if (i < group.value.length - 1) const Divider(),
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

  Widget _buildRow(CalendarEntry entry, TextTheme text) {
    final (label, color, filled) = _categoryStyle(entry.category);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              AppFormatters.shortDate(entry.date),
              style: text.titleSmall?.merge(AppTheme.tabular),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.title, style: text.bodyLarge),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: filled ? color : Colors.transparent,
                        border:
                            filled ? null : Border.all(color: color, width: 1.5),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
