import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/link_launcher.dart';
import '../../core/widgets/common_widgets.dart';

Future<bool> showCalendarEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  CalendarEntry? editing,
}) async {
  final formKey = GlobalKey<FormState>();
  final titleCtrl = TextEditingController(text: editing?.title ?? '');
  final sourceCtrl = TextEditingController(
    text: editing?.sourceUrl ?? 'https://www.sust.edu/d/swe',
  );
  CalendarCategory cat = editing?.category ?? CalendarCategory.exam;
  DateTime date =
      editing?.entryDate ?? DateTime.now().add(const Duration(days: 7));
  bool saving = false;

  String fmtDateOnly(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  editing == null
                      ? 'New calendar entry'
                      : 'Edit calendar entry',
                  style: Theme.of(ctx).textTheme.headlineMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: titleCtrl,
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? 'Enter a title.'
                      : null,
                  decoration: const InputDecoration(labelText: 'Title *'),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<CalendarCategory>(
                  initialValue: cat,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: CalendarCategory.values
                      .map(
                        (c) => DropdownMenuItem(value: c, child: Text(c.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => cat = v);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Date'),
                  trailing: Text(
                    AppFormatters.fullDate(date),
                    style: AppTheme.tabular,
                  ),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (d != null) setState(() => date = d);
                  },
                ),
                TextFormField(
                  controller: sourceCtrl,
                  validator: AuthValidators.validateOptionalHttpsUrl,
                  decoration: const InputDecoration(
                    labelText: 'Official department notice URL (https://)',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (!(formKey.currentState?.validate() ?? false)) {
                              return;
                            }
                            setState(() => saving = true);
                            try {
                              final payload = <String, dynamic>{
                                'entryDate': fmtDateOnly(date),
                                'title': titleCtrl.text.trim(),
                                'category': cat.wire,
                                if (sourceCtrl.text.trim().isNotEmpty)
                                  'sourceUrl': sourceCtrl.text.trim(),
                              };
                              final repo = ref.read(appRepositoryProvider);
                              if (editing == null) {
                                await repo.createCalendarEntry(payload);
                              } else {
                                await repo.updateCalendarEntry(
                                  editing.id,
                                  payload,
                                );
                              }
                              ref.invalidate(calendarProvider);
                              if (ctx.mounted) Navigator.of(ctx).pop(true);
                            } on ApiException catch (e) {
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(e.message)),
                                );
                              }
                            } finally {
                              if (ctx.mounted) setState(() => saving = false);
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(editing == null ? 'Save entry' : 'Save changes'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Future<void>.delayed(const Duration(milliseconds: 500), () {
    titleCtrl.dispose();
    sourceCtrl.dispose();
  });
  return saved ?? false;
}

/// Official SWE Department academic calendar grouped by month.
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

  Future<void> _refresh() async {
    ref.invalidate(calendarProvider);
    await ref.read(calendarProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appResumedProvider, (prev, next) {
      if (prev == false && next == true) {
        ref.invalidate(calendarProvider);
      }
    });

    final user = ref.watch(authProvider).value;
    final canManage = user != null && user.isCommitteeOrAbove;
    final calAsync = ref.watch(calendarProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic calendar'),
        actions: [
          if (canManage)
            IconButton(
              tooltip: 'Add entry',
              icon: const Icon(Icons.add),
              onPressed: () => showCalendarEditorSheet(context, ref),
            ),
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
        error: (err, _) => ErrorRetryView(
          title: 'Could not load calendar',
          subtitle: err is ApiException ? err.message : null,
          onRetry: _refresh,
        ),
        data: (entries) {
          final visible = entries
              .where(
                (e) =>
                    _showSocietyEvents ||
                    e.category != CalendarCategory.society,
              )
              .toList();

          final sourceUrl = entries
              .map((e) => e.sourceUrl)
              .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);

          final grouped = <String, List<CalendarEntry>>{};
          for (final e in visible) {
            final key = AppFormatters.monthYear(e.entryDate);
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
                            border: filled
                                ? null
                                : Border.all(color: color, width: 1.5),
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
                child: RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _refresh,
                  child: visible.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.45,
                              child: const EmptyStateView(
                                icon: Icons.calendar_today_outlined,
                                title: 'No calendar entries yet',
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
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
                                _buildRow(group.value[i], text, canManage),
                                if (i < group.value.length - 1) const Divider(),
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

  Widget _buildRow(CalendarEntry entry, TextTheme text, bool canManage) {
    final (label, color, filled) = _categoryStyle(entry.category);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              AppFormatters.shortDate(entry.entryDate),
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
                        border: filled
                            ? null
                            : Border.all(color: color, width: 1.5),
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
          if (canManage)
            PopupMenuButton<String>(
              icon: const Icon(
                Icons.more_horiz,
                size: 18,
                color: AppColors.textSecondary,
              ),
              onSelected: (v) async {
                if (v == 'edit') {
                  await showCalendarEditorSheet(context, ref, editing: entry);
                } else if (v == 'delete') {
                  final ok = await showConfirmDialog(
                    context,
                    title: 'Delete entry',
                    message: 'Remove "${entry.title}"?',
                    confirmLabel: 'Delete',
                  );
                  if (!ok) return;
                  try {
                    await ref
                        .read(appRepositoryProvider)
                        .deleteCalendarEntry(entry.id);
                    ref.invalidate(calendarProvider);
                  } on ApiException catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(e.message)));
                    }
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
        ],
      ),
    );
  }
}
