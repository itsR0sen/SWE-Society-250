import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_utils.dart';
import '../../core/widgets/common_widgets.dart';

class WallScreen extends ConsumerStatefulWidget {
  const WallScreen({super.key});
  @override
  ConsumerState<WallScreen> createState() => _WallScreenState();
}

class _WallScreenState extends ConsumerState<WallScreen> {
  AchievementCategory? _cat;

  void _openSubmit(AppUser user) {
    final title = TextEditingController(), people = TextEditingController(), desc = TextEditingController();
    var category = AchievementCategory.contest;
    var date = DateTime.now();

    showAppSheet(
      context,
      StatefulBuilder(
        builder: (ctx, setS) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Submit achievement', style: Theme.of(ctx).textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.lg),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. Champion — NCPC 2026')),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: people, decoration: const InputDecoration(labelText: 'Person or team names')),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<AchievementCategory>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: AchievementCategory.values.map((c) => DropdownMenuItem(value: c, child: Text(c.label))).toList(),
                onChanged: (v) => setS(() => category = v ?? category),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Date'),
                trailing: Text(AppUtils.fullDate(date), style: AppTheme.tabular),
                onTap: () async {
                  final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2015), lastDate: DateTime.now());
                  if (d != null) setS(() => date = d);
                },
              ),
              TextField(controller: desc, maxLines: 3, decoration: const InputDecoration(labelText: 'Description (Bangla or English)')),
              const SizedBox(height: AppSpacing.sm),
              Text('A moderator reviews this before publishing.', style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    if (title.text.trim().isEmpty || people.text.trim().isEmpty) return;
                    await ref.read(repositoryProvider).submitAchievement(AchievementItem(
                          id: 'ach_${DateTime.now().microsecondsSinceEpoch}',
                          title: title.text.trim(),
                          people: people.text.trim(),
                          category: category,
                          date: date,
                          description: desc.text.trim(),
                          status: user.isModeratorOrAbove ? PostStatus.live : PostStatus.pending,
                          submittedBy: user.uid,
                        ));
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(user.isModeratorOrAbove ? 'Achievement published' : 'Submitted for moderator review')),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Achievement wall'),
        actions: [if (user != null && user.canPost) IconButton(tooltip: 'Submit', icon: const Icon(Icons.add), onPressed: () => _openSubmit(user))],
      ),
      body: ref.watch(liveAchievementsProvider).when(
            loading: () => const SkeletonList(count: 3),
            error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load achievements'),
            data: (items) {
              if (items.isEmpty) return const EmptyStateView(icon: Icons.emoji_events_outlined, title: 'No achievements yet');
              final featured = items.where((a) => a.featured).firstOrNull ?? items.first;
              final list = items.where((a) => (_cat != null || a.id != featured.id) && (_cat == null || a.category == _cat)).toList();

              return ListView(
                children: [
                  if (_cat == null) ...[
                    Container(
                      color: AppColors.surfaceSubtle,
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.emoji_events_outlined, size: 16),
                              const SizedBox(width: 6),
                              Text(featured.category.label, style: text.labelMedium),
                              const Spacer(),
                              Text(AppUtils.fullDate(featured.date), style: text.bodySmall?.merge(AppTheme.tabular)),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(featured.title, style: text.titleMedium),
                          Text(featured.people, style: text.bodySmall),
                          if (featured.description.isNotEmpty) ...[const SizedBox(height: AppSpacing.sm), Text(featured.description)],
                        ],
                      ),
                    ),
                    const Divider(),
                  ],
                  SizedBox(
                    height: 52,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 8),
                      children: [
                        ChoiceChip(label: const Text('All'), selected: _cat == null, onSelected: (_) => setState(() => _cat = null)),
                        for (final c in AchievementCategory.values) ...[
                          const SizedBox(width: 8),
                          ChoiceChip(label: Text(c.label), selected: _cat == c, onSelected: (_) => setState(() => _cat = c)),
                        ],
                      ],
                    ),
                  ),
                  const Divider(),
                  for (int i = 0; i < list.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.sm)),
                            child: const Icon(Icons.emoji_events_outlined),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(list[i].title, style: text.titleSmall),
                                Text(list[i].people, style: text.bodySmall),
                                Text('${list[i].category.label} · ${AppUtils.fullDate(list[i].date)}', style: text.bodySmall?.merge(AppTheme.tabular)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (i < list.length - 1) const Divider(indent: 76),
                  ],
                ],
              );
            },
          ),
    );
  }
}
