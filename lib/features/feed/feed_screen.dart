import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/link_launcher.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/swe_wordmark.dart';
import 'create_post_sheet.dart';

enum _FeedFilter { all, society, students }

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  _FeedFilter _filter = _FeedFilter.all;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final postsAsync = ref.watch(livePostsProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: const SweWordmark(height: 21),
        actions: [
          if (user != null)
            IconButton(
              tooltip: 'My posts',
              icon: const Icon(Icons.inbox_outlined),
              onPressed: () => context.push('/profile/my-posts'),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: SegmentedBar<_FeedFilter>(
              items: const [
                (_FeedFilter.all, 'All'),
                (_FeedFilter.society, 'Society'),
                (_FeedFilter.students, 'Students'),
              ],
              selected: _filter,
              onChanged: (f) => setState(() => _filter = f),
            ),
          ),
          const Divider(),
          Expanded(
            child: postsAsync.when(
              loading: () => const SkeletonList(),
              error: (_, _) => EmptyStateView(
                icon: Icons.wifi_off_outlined,
                title: "Couldn't load feed",
                subtitle: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(livePostsProvider),
              ),
              data: (allPosts) {
                final posts = allPosts.where((p) {
                  return switch (_filter) {
                    _FeedFilter.all => true,
                    _FeedFilter.society => p.asSociety,
                    _FeedFilter.students => !p.asSociety,
                  };
                }).toList();

                if (posts.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.article_outlined,
                    title: 'No posts yet',
                    actionLabel: user != null ? 'Create the first post' : null,
                    onAction: user != null
                        ? () => showCreatePostSheet(context, user)
                        : null,
                  );
                }

                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async => ref.invalidate(livePostsProvider),
                  child: ListView.separated(
                    itemCount: posts.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, idx) => PostRow(
                      post: posts[idx],
                      currentUser: user,
                      onOpenDetail: () =>
                          context.push('/feed/post/${posts[idx].id}'),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: user == null
          ? null
          : Semantics(
              label: 'Create post',
              child: FloatingActionButton(
                onPressed: () => showCreatePostSheet(context, user),
                tooltip: 'Create post',
                child: const Icon(Icons.add),
              ),
            ),
    );
  }
}

class PostRow extends ConsumerWidget {
  final PostItem post;
  final AppUser? currentUser;
  final VoidCallback? onOpenDetail;
  final bool expanded;

  const PostRow({
    super.key,
    required this.post,
    required this.currentUser,
    this.onOpenDetail,
    this.expanded = false,
  });

  Future<void> _reportPost(BuildContext context, WidgetRef ref) async {
    const reasons = ['Off-topic', 'Inappropriate', 'Spam or duplicate', 'Other'];
    String selected = reasons.first;
    final confirmed = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Report post', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              RadioGroup<String>(
                groupValue: selected,
                onChanged: (v) {
                  if (v != null) setState(() => selected = v);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: reasons
                      .map(
                        (r) => RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          title: Text(r),
                          value: r,
                          activeColor: AppColors.primary,
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(selected),
                  child: const Text('Submit report'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != null) {
      await ref.read(repositoryProvider).submitReport(
            targetPath: 'posts/${post.id}',
            targetPreview: post.text.length > 80
                ? '${post.text.substring(0, 80)}…'
                : post.text,
            reason: confirmed,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report sent to moderators')),
        );
      }
    }
  }

  void _showReactionPicker(BuildContext context, WidgetRef ref) {
    final uid = currentUser?.uid;
    if (uid == null) return;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _ReactionChoice(
              icon: Icons.thumb_up_outlined,
              label: 'Like',
              onTap: () {
                Navigator.of(ctx).pop();
                ref
                    .read(repositoryProvider)
                    .toggleReaction(post.id, uid, ReactionType.like);
              },
            ),
            _ReactionChoice(
              icon: Icons.celebration_outlined,
              label: 'Celebrate',
              onTap: () {
                Navigator.of(ctx).pop();
                ref
                    .read(repositoryProvider)
                    .toggleReaction(post.id, uid, ReactionType.celebrate);
              },
            ),
            _ReactionChoice(
              icon: Icons.lightbulb_outline,
              label: 'Insightful',
              onTap: () {
                Navigator.of(ctx).pop();
                ref
                    .read(repositoryProvider)
                    .toggleReaction(post.id, uid, ReactionType.insightful);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final uid = currentUser?.uid;
    final myReaction = uid == null
        ? null
        : ref.watch(myReactionProvider((post.id, uid))).value;

    final reactionLabel = switch (myReaction) {
      ReactionType.like => 'Liked',
      ReactionType.celebrate => 'Celebrated',
      ReactionType.insightful => 'Insightful',
      null => 'React',
    };
    final reactionIcon = switch (myReaction) {
      ReactionType.like => Icons.thumb_up,
      ReactionType.celebrate => Icons.celebration,
      ReactionType.insightful => Icons.lightbulb,
      null => Icons.thumb_up_outlined,
    };

    return InkWell(
      onTap: onOpenDetail,
      child: Container(
        margin: post.pinned && !expanded
            ? const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.md,
              )
            : EdgeInsets.zero,
        decoration: post.pinned && !expanded
            ? BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(AppRadius.md),
              )
            : const BoxDecoration(color: AppColors.surface),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (post.pinned) ...[
              Row(
                children: [
                  const Icon(Icons.push_pin_outlined,
                      size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 4),
                  Text('Pinned', style: text.bodySmall),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppAvatar(
                  name: post.asSociety ? 'SWE' : post.authorName,
                  photoUrl: post.authorPhoto,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(post.authorName, style: text.titleSmall),
                          if (post.asSociety)
                            const Text(
                              'Society',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                        ],
                      ),
                      Text(
                        '${post.authorSession} · ${AppFormatters.relativeTime(post.createdAt)}',
                        style: text.bodySmall?.merge(AppTheme.tabular),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz,
                      size: 20, color: AppColors.textSecondary),
                  onSelected: (v) {
                    if (v == 'report') _reportPost(context, ref);
                    if (v == 'copy') {
                      Clipboard.setData(ClipboardData(text: post.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Post text copied')),
                      );
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'copy', child: Text('Copy text')),
                    PopupMenuItem(value: 'report', child: Text('Report post')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              post.text,
              style: text.bodyMedium,
              maxLines: expanded ? null : 4,
              overflow: expanded ? null : TextOverflow.ellipsis,
            ),
            if (!expanded && post.text.length > 180) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'See more',
                style: text.labelMedium?.copyWith(color: AppColors.primary),
              ),
            ],
            if (post.linkUrl != null && post.linkUrl!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              InkWell(
                onTap: () => LinkLauncher.openUrl(context, post.linkUrl!),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    border: Border.all(color: AppColors.divider),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.open_in_new,
                          size: 16, color: AppColors.primary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          post.linkUrl!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (post.imageUrl != null && post.imageUrl!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Image.network(
                  post.imageUrl!,
                  width: double.infinity,
                  height: 200,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                _ActionChip(
                  icon: reactionIcon,
                  label: '$reactionLabel · ${post.totalReactions}',
                  active: myReaction != null,
                  onTap: uid == null
                      ? null
                      : () => ref.read(repositoryProvider).toggleReaction(
                            post.id,
                            uid,
                            myReaction ?? ReactionType.like,
                          ),
                  onLongPress: () => _showReactionPicker(context, ref),
                ),
                const SizedBox(width: AppSpacing.lg),
                _ActionChip(
                  icon: Icons.chat_bubble_outline,
                  label: 'Comment · ${post.commentCount}',
                  onTap: onOpenDetail,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _ActionChip({
    required this.icon,
    required this.label,
    this.active = false,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ).merge(AppTheme.tabular),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReactionChoice extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ReactionChoice({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: AppColors.ink),
            const SizedBox(height: 6),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
