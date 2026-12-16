import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

enum _EventTab { upcoming, past }

Future<bool> showEventEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  EventItem? editing,
}) async {
  final formKey = GlobalKey<FormState>();
  final titleCtrl = TextEditingController(text: editing?.title ?? '');
  final venueCtrl = TextEditingController(text: editing?.venue ?? '');
  final orgCtrl =
      TextEditingController(text: editing?.organizer ?? 'SUST SWE Society');
  final descCtrl = TextEditingController(text: editing?.description ?? '');
  final coverCtrl = TextEditingController(text: editing?.coverUrl ?? '');
  final regCtrl = TextEditingController(text: editing?.registerUrl ?? '');
  DateTime startAt =
      editing?.startAt ?? DateTime.now().add(const Duration(days: 3));
  TimeOfDay time = TimeOfDay.fromDateTime(startAt);
  bool saving = false;

  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        Future<void> pickDateTime() async {
          final d = await showDatePicker(
            context: ctx,
            initialDate: startAt,
            firstDate: DateTime(2020),
            lastDate: DateTime(2030),
          );
          if (d == null || !ctx.mounted) return;
          final t = await showTimePicker(context: ctx, initialTime: time);
          setState(() {
            time = t ?? time;
            startAt = DateTime(
              d.year,
              d.month,
              d.day,
              time.hour,
              time.minute,
            );
          });
        }

        return Padding(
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
                    editing == null ? 'New event' : 'Edit event',
                    style: Theme.of(ctx).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: titleCtrl,
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Enter event title.'
                        : null,
                    decoration: const InputDecoration(labelText: 'Title *'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Date & time'),
                    trailing: Text(
                      '${AppFormatters.fullDate(startAt)} · ${time.format(ctx)}',
                      style: AppTheme.tabular,
                    ),
                    onTap: pickDateTime,
                  ),
                  TextFormField(
                    controller: venueCtrl,
                    decoration: const InputDecoration(labelText: 'Venue'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: orgCtrl,
                    decoration: const InputDecoration(labelText: 'Organizer'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: coverCtrl,
                    validator: AuthValidators.validateOptionalHttpsUrl,
                    decoration: const InputDecoration(
                      labelText: 'Cover image URL (optional, https://)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: regCtrl,
                    validator: AuthValidators.validateOptionalHttpsUrl,
                    decoration: const InputDecoration(
                      labelText: 'Registration link (optional, https://)',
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
                                  'title': titleCtrl.text.trim(),
                                  'startAt': startAt.toUtc().toIso8601String(),
                                  'venue': venueCtrl.text.trim(),
                                  'organizer': orgCtrl.text.trim().isEmpty
                                      ? 'SUST SWE Society'
                                      : orgCtrl.text.trim(),
                                  'description': descCtrl.text.trim(),
                                  if (coverCtrl.text.trim().isNotEmpty)
                                    'coverUrl': coverCtrl.text.trim(),
                                  if (regCtrl.text.trim().isNotEmpty)
                                    'registerUrl': regCtrl.text.trim(),
                                };
                                final repo = ref.read(appRepositoryProvider);
                                if (editing == null) {
                                  await repo.createEvent(payload);
                                } else {
                                  await repo.updateEvent(editing.id, payload);
                                  ref.invalidate(eventByIdProvider(editing.id));
                                }
                                ref.invalidate(eventsProvider);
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
                          : Text(
                              editing == null ? 'Publish event' : 'Save changes',
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  Future<void>.delayed(const Duration(milliseconds: 500), () {
    titleCtrl.dispose();
    venueCtrl.dispose();
    orgCtrl.dispose();
    descCtrl.dispose();
    coverCtrl.dispose();
    regCtrl.dispose();
  });
  return saved ?? false;
}

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  _EventTab _tab = _EventTab.upcoming;
  final List<EventItem> _extraEvents = [];
  String? _extraCursor;
  bool _extraHasMore = false;
  bool _hasLoadedExtra = false;
  bool _loadingMore = false;

  void _resetPagination() {
    _extraEvents.clear();
    _extraCursor = null;
    _extraHasMore = false;
    _hasLoadedExtra = false;
  }

  Future<void> _refresh() async {
    _resetPagination();
    ref.invalidate(eventsProvider);
    await ref.read(eventsProvider.future);
  }

  Future<void> _loadMore(CursorPage<EventItem> page) async {
    if (_loadingMore) return;
    final cursor = _hasLoadedExtra ? _extraCursor : page.nextCursor;
    final hasMore = _hasLoadedExtra ? _extraHasMore : page.hasMore;
    if (!hasMore || cursor == null) return;

    setState(() => _loadingMore = true);
    try {
      final next =
          await ref.read(appRepositoryProvider).listEvents(cursor: cursor);
      if (!mounted) return;
      setState(() {
        _extraEvents.addAll(next.items);
        _extraCursor = next.nextCursor;
        _extraHasMore = next.hasMore;
        _hasLoadedExtra = true;
      });
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appResumedProvider, (prev, next) {
      if (prev == false && next == true) {
        _resetPagination();
        ref.invalidate(eventsProvider);
      }
    });

    final user = ref.watch(authProvider).value;
    final eventsAsync = ref.watch(eventsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Events'),
        actions: [
          if (user != null) const NotificationBellButton(),
          if (user != null && user.isCommitteeOrAbove)
            IconButton(
              tooltip: 'Create event',
              icon: const Icon(Icons.add),
              onPressed: () async {
                final created = await showEventEditorSheet(context, ref);
                if (created) _resetPagination();
              },
            ),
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
              error: (err, _) => ErrorRetryView(
                title: "Couldn't load events",
                subtitle: err is ApiException
                    ? err.message
                    : 'Check your connection and try again.',
                onRetry: _refresh,
              ),
              data: (page) {
                final allEvents = [...page.items, ..._extraEvents];
                final hasMore =
                    _hasLoadedExtra ? _extraHasMore : page.hasMore;

                final filtered = allEvents
                    .where(
                      (e) => _tab == _EventTab.upcoming
                          ? e.isUpcoming
                          : !e.isUpcoming,
                    )
                    .toList();
                if (_tab == _EventTab.past) {
                  filtered.sort((a, b) => b.startAt.compareTo(a.startAt));
                }

                if (filtered.isEmpty) {
                  return RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: _refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.55,
                          child: EmptyStateView(
                            icon: Icons.event_outlined,
                            title: _tab == _EventTab.upcoming
                                ? 'No upcoming events'
                                : 'No past events',
                            actionLabel: hasMore
                                ? 'Load more events'
                                : 'Open academic calendar',
                            onAction: hasMore
                                ? () => _loadMore(page)
                                : () => context.push('/events/calendar'),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _refresh,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: filtered.length + (hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, idx) {
                      if (idx >= filtered.length) {
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Center(
                            child: _loadingMore
                                ? const CircularProgressIndicator(
                                    strokeWidth: 2,
                                  )
                                : OutlinedButton(
                                    onPressed: () => _loadMore(page),
                                    child: const Text('Load more'),
                                  ),
                          ),
                        );
                      }
                      return _EventRow(event: filtered[idx]);
                    },
                  ),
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
                    '${AppFormatters.eventMeta(event.startAt)}${event.venue.isNotEmpty ? ' · ${event.venue}' : ''}',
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
