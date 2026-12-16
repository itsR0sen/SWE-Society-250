import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import 'achievement_detail_screen.dart';

class WallScreen extends ConsumerStatefulWidget {
  const WallScreen({super.key});

  @override
  ConsumerState<WallScreen> createState() => _WallScreenState();
}

class _WallScreenState extends ConsumerState<WallScreen> {
  AchievementCategory? _categoryFilter;
  final List<AchievementItem> _extraItems = [];
  String? _extraCursor;
  bool _extraHasMore = false;
  bool _hasLoadedExtra = false;
  bool _loadingMore = false;

  void _resetPagination() {
    _extraItems.clear();
    _extraCursor = null;
    _extraHasMore = false;
    _hasLoadedExtra = false;
  }

  Future<void> _refresh() async {
    _resetPagination();
    ref.invalidate(achievementsProvider(_categoryFilter));
    await ref.read(achievementsProvider(_categoryFilter).future);
  }

  Future<void> _loadMore(CursorPage<AchievementItem> page) async {
    if (_loadingMore) return;
    final cursor = _hasLoadedExtra ? _extraCursor : page.nextCursor;
    final hasMore = _hasLoadedExtra ? _extraHasMore : page.hasMore;
    if (!hasMore || cursor == null) return;

    setState(() => _loadingMore = true);
    try {
      final next = await ref.read(appRepositoryProvider).listAchievements(
            category: _categoryFilter,
            cursor: cursor,
          );
      if (!mounted) return;
      setState(() {
        _extraItems.addAll(next.items);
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

  String _catLabel(AchievementCategory c) => switch (c) {
        AchievementCategory.contest => 'Contest',
        AchievementCategory.research => 'Research',
        AchievementCategory.job => 'Job',
        AchievementCategory.hackathon => 'Hackathon',
        AchievementCategory.scholarship => 'Scholarship',
      };

  String _fmtDateOnly(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  void _openDetail(AchievementItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AchievementDetailScreen(
          item: item,
          categoryLabel: _catLabel(item.category),
        ),
      ),
    );
  }

  void _openSubmitSheet(AppUser user) {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final peopleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final imageCtrl = TextEditingController();
    AchievementCategory category = AchievementCategory.contest;
    DateTime date = DateTime.now();
    bool submitting = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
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
                    'Submit achievement',
                    style: Theme.of(ctx).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextFormField(
                    controller: titleCtrl,
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Enter achievement title.'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Title *',
                      hintText: 'e.g. Champion — NCPC 2026',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: peopleCtrl,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter person or team names.'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Person or team names *',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<AchievementCategory>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: AchievementCategory.values
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(_catLabel(c)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => category = v);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Date'),
                    trailing: Text(
                      AppFormatters.fullDate(date),
                      style: AppTheme.tabular,
                    ),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: date,
                        firstDate: DateTime(2015),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) setSheetState(() => date = picked);
                    },
                  ),
                  TextFormField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description (Bangla or English)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: imageCtrl,
                    validator: AuthValidators.validateOptionalHttpsUrl,
                    decoration: const InputDecoration(
                      labelText: 'Photo URL (optional, https://)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    user.isModeratorOrAbove
                        ? 'Moderators and admins publish achievements immediately.'
                        : 'A moderator reviews this before publishing.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: submitting
                          ? null
                          : () async {
                              if (!(formKey.currentState?.validate() ??
                                  false)) {
                                return;
                              }
                              setSheetState(() => submitting = true);
                              try {
                                final created = await ref
                                    .read(appRepositoryProvider)
                                    .createAchievement({
                                  'title': titleCtrl.text.trim(),
                                  'people': peopleCtrl.text.trim(),
                                  'category': category.wire,
                                  'achievedDate': _fmtDateOnly(date),
                                  'description': descCtrl.text.trim(),
                                  if (imageCtrl.text.trim().isNotEmpty)
                                    'imageUrl': imageCtrl.text.trim(),
                                });
                                _resetPagination();
                                ref.invalidate(
                                  achievementsProvider(_categoryFilter),
                                );
                                ref.invalidate(achievementsProvider(null));
                                ref.invalidate(pendingAchievementsProvider);
                                if (ctx.mounted) Navigator.of(ctx).pop();
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        created.status == PostStatus.live
                                            ? 'Achievement published'
                                            : 'Submitted for admin review',
                                      ),
                                    ),
                                  );
                                }
                              } on ApiException catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setSheetState(() => submitting = false);
                                }
                              }
                            },
                      child: submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Submit'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        titleCtrl.dispose();
        peopleCtrl.dispose();
        descCtrl.dispose();
        imageCtrl.dispose();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appResumedProvider, (prev, next) {
      if (prev == false && next == true) {
        _resetPagination();
        ref.invalidate(achievementsProvider(_categoryFilter));
      }
    });

    final user = ref.watch(authProvider).value;
    final achievementsAsync = ref.watch(achievementsProvider(_categoryFilter));
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Achievement wall'),
        actions: [
          if (user != null) const NotificationBellButton(),
          if (user != null && user.canSubmitAchievement)
            IconButton(
              tooltip: 'Submit achievement',
              icon: const Icon(Icons.add),
              onPressed: () => _openSubmitSheet(user),
            ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 8,
              ),
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _categoryFilter == null,
                  onSelected: (_) => setState(() {
                    _categoryFilter = null;
                    _resetPagination();
                  }),
                ),
                for (final c in AchievementCategory.values) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(_catLabel(c)),
                    selected: _categoryFilter == c,
                    onSelected: (_) => setState(() {
                      _categoryFilter = c;
                      _resetPagination();
                    }),
                  ),
                ],
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: achievementsAsync.when(
              loading: () => const SkeletonList(count: 3),
              error: (err, _) => ErrorRetryView(
                title: 'Could not load achievements',
                subtitle: err is ApiException ? err.message : null,
                onRetry: _refresh,
              ),
              data: (page) {
                final items = [...page.items, ..._extraItems];
                final hasMore =
                    _hasLoadedExtra ? _extraHasMore : page.hasMore;

                if (items.isEmpty) {
                  return RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: _refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.55,
                          child: EmptyStateView(
                            icon: Icons.emoji_events_outlined,
                            title: _categoryFilter == null
                                ? 'No achievements yet'
                                : 'No achievements in this category',
                            actionLabel: user != null && user.canSubmitAchievement
                                ? 'Submit achievement'
                                : null,
                            onAction: user != null && user.canSubmitAchievement
                                ? () => _openSubmitSheet(user)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                AchievementItem? featured;
                if (_categoryFilter == null) {
                  for (final a in items) {
                    if (a.featured) {
                      featured = a;
                      break;
                    }
                  }
                }

                final listItems = featured == null
                    ? items
                    : items.where((a) => a.id != featured!.id).toList();

                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (featured != null) ...[
                        InkWell(
                          onTap: () => _openDetail(featured!),
                          child: Container(
                            color: AppColors.surface2,
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.emoji_events_outlined,
                                      size: 16,
                                      color: AppColors.ink,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Featured · ${_catLabel(featured.category)}',
                                      style: text.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      AppFormatters.fullDate(
                                        featured.achievedDate,
                                      ),
                                      style: text.bodySmall
                                          ?.merge(AppTheme.tabular),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(featured.title, style: text.titleMedium),
                                const SizedBox(height: 4),
                                Text(featured.people, style: text.bodySmall),
                                if (featured.description.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    featured.description,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodyMedium,
                                  ),
                                ],
                                if (featured.imageUrl != null &&
                                    featured.imageUrl!.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.md),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    child: Image.network(
                                      featured.imageUrl!,
                                      width: double.infinity,
                                      height: 170,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const Divider(),
                      ],
                      for (int i = 0; i < listItems.length; i++) ...[
                        _AchievementRow(
                          item: listItems[i],
                          catLabel: _catLabel(listItems[i].category),
                          onTap: () => _openDetail(listItems[i]),
                        ),
                        if (i < listItems.length - 1) const Divider(indent: 84),
                      ],
                      if (hasMore)
                        Padding(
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
                        ),
                    ],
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

class _AchievementRow extends StatelessWidget {
  final AchievementItem item;
  final String catLabel;
  final VoidCallback onTap;

  const _AchievementRow({
    required this.item,
    required this.catLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasImage = item.imageUrl != null && item.imageUrl!.trim().isNotEmpty;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Container(
                width: 56,
                height: 56,
                color: AppColors.surface2,
                child: hasImage
                    ? Image.network(
                        item.imageUrl!,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.emoji_events_outlined,
                          color: AppColors.ink,
                        ),
                      )
                    : const Icon(
                        Icons.emoji_events_outlined,
                        color: AppColors.ink,
                      ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, style: text.titleSmall),
                  const SizedBox(height: 2),
                  Text(item.people, style: text.bodySmall),
                  if (item.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    '$catLabel · ${AppFormatters.fullDate(item.achievedDate)}',
                    style: text.bodySmall?.merge(AppTheme.tabular),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
