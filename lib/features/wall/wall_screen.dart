import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class WallScreen extends ConsumerStatefulWidget {
  const WallScreen({super.key});

  @override
  ConsumerState<WallScreen> createState() => _WallScreenState();
}

class _WallScreenState extends ConsumerState<WallScreen> {
  AchievementCategory? _categoryFilter;

  String _catLabel(AchievementCategory c) => switch (c) {
        AchievementCategory.contest => 'Contest',
        AchievementCategory.research => 'Research',
        AchievementCategory.job => 'Job',
        AchievementCategory.hackathon => 'Hackathon',
        AchievementCategory.scholarship => 'Scholarship',
      };

  void _openSubmitSheet(AppUser user) {
    final titleCtrl = TextEditingController();
    final peopleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final imageCtrl = TextEditingController();
    AchievementCategory category = AchievementCategory.contest;
    DateTime date = DateTime.now();

    showModalBottomSheet(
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Submit achievement',
                    style: Theme.of(ctx).textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'e.g. Champion — NCPC 2026',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: peopleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Person or team names',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<AchievementCategory>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: AchievementCategory.values
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(_catLabel(c))))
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
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description (Bangla or English)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: imageCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Photo URL (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'A moderator reviews this before publishing.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      if (titleCtrl.text.trim().isEmpty ||
                          peopleCtrl.text.trim().isEmpty) {
                        return;
                      }
                      await ref.read(repositoryProvider).submitAchievement(
                            AchievementItem(
                              id: 'ach_${DateTime.now().microsecondsSinceEpoch}',
                              title: titleCtrl.text.trim(),
                              people: peopleCtrl.text.trim(),
                              category: category,
                              date: date,
                              description: descCtrl.text.trim(),
                              imageUrl: imageCtrl.text.trim().isEmpty
                                  ? null
                                  : imageCtrl.text.trim(),
                              status: user.isModeratorOrAbove
                                  ? PostStatus.live
                                  : PostStatus.pending,
                              submittedBy: user.uid,
                            ),
                          );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              user.isModeratorOrAbove
                                  ? 'Achievement published'
                                  : 'Submitted for moderator review',
                            ),
                          ),
                        );
                      }
                    },
                    child: const Text('Submit'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final achievementsAsync = ref.watch(liveAchievementsProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Achievement wall'),
        actions: [
          if (user != null && user.canPost)
            IconButton(
              tooltip: 'Submit achievement',
              icon: const Icon(Icons.add),
              onPressed: () => _openSubmitSheet(user),
            ),
        ],
      ),
      body: achievementsAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load achievements',
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyStateView(
              icon: Icons.emoji_events_outlined,
              title: 'No achievements yet',
              actionLabel:
                  user != null && user.canPost ? 'Submit achievement' : null,
              onAction: user != null && user.canPost
                  ? () => _openSubmitSheet(user)
                  : null,
            );
          }

          final featured = items.cast<AchievementItem?>().firstWhere(
                (a) => a?.featured == true,
                orElse: () => items.first,
              );

          final filtered = items.where((a) {
            if (_categoryFilter == null && featured != null && a.id == featured.id) {
              return false;
            }
            if (_categoryFilter != null && a.category != _categoryFilter) {
              return false;
            }
            return true;
          }).toList();

          return ListView(
            children: [
              if (featured != null && _categoryFilter == null) ...[
                // Von Restorff: single highlighted surface, no gradient/glow
                Container(
                  color: AppColors.surface2,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.emoji_events_outlined,
                              size: 16, color: AppColors.ink),
                          const SizedBox(width: 6),
                          Text(
                            _catLabel(featured.category),
                            style: text.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            AppFormatters.fullDate(featured.date),
                            style: text.bodySmall?.merge(AppTheme.tabular),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(featured.title, style: text.titleMedium),
                      const SizedBox(height: 4),
                      Text(featured.people, style: text.bodySmall),
                      if (featured.description.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(featured.description, style: text.bodyMedium),
                      ],
                    ],
                  ),
                ),
                const Divider(),
              ],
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
                      onSelected: (_) => setState(() => _categoryFilter = null),
                    ),
                    for (final c in AchievementCategory.values) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(_catLabel(c)),
                        selected: _categoryFilter == c,
                        onSelected: (_) => setState(() => _categoryFilter = c),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Center(child: Text('No achievements in this category')),
                )
              else
                for (int i = 0; i < filtered.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.surface2,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: const Icon(
                            Icons.emoji_events_outlined,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(filtered[i].title, style: text.titleSmall),
                              const SizedBox(height: 2),
                              Text(filtered[i].people, style: text.bodySmall),
                              const SizedBox(height: 4),
                              Text(
                                '${_catLabel(filtered[i].category)} · ${AppFormatters.fullDate(filtered[i].date)}',
                                style: text.bodySmall?.merge(AppTheme.tabular),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < filtered.length - 1) const Divider(indent: 76),
                ],
            ],
          );
        },
      ),
    );
  }
}
