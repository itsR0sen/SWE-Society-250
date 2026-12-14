import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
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
  final List<PostItem> _extraPosts = [];
  String? _extraCursor;
  bool _extraHasMore = false;
  bool _hasLoadedExtra = false;
  bool _loadingMore = false;

  void _resetPagination() {
    _extraPosts.clear();
    _extraCursor = null;
    _extraHasMore = false;
    _hasLoadedExtra = false;
  }

  Future<void> _refresh() async {
    _resetPagination();
    ref.invalidate(livePostsProvider(_filter.name));
    await ref.read(livePostsProvider(_filter.name).future);
  }

  Future<void> _loadMore(CursorPage<PostItem> initialPage) async {
    if (_loadingMore) return;
    final cursor = _hasLoadedExtra ? _extraCursor : initialPage.nextCursor;
    final hasMore = _hasLoadedExtra ? _extraHasMore : initialPage.hasMore;
    if (!hasMore || cursor == null) return;

    setState(() => _loadingMore = true);
    try {
      final next = await ref.read(appRepositoryProvider).listPosts(
            filter: _filter.name,
            cursor: cursor,
          );
      if (!mounted) return;
      setState(() {
        _extraPosts.addAll(next.items);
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
        ref.invalidate(livePostsProvider(_filter.name));
      }
    });

    final user = ref.watch(authProvider).value;
    final postsAsync = ref.watch(livePostsProvider(_filter.name));

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: const SweWordmark(height: 21),
        actions: [
          if (user != null) const NotificationBellButton(),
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
              onChanged: (f) {
                setState(() {
                  _filter = f;
                  _resetPagination();
                });
              },
            ),
          ),
          const Divider(),
          Expanded(
            child: postsAsync.when(
              loading: () => const SkeletonList(),
              error: (err, _) => ErrorRetryView(
                title: "Couldn't load feed",
                subtitle: err is ApiException
                    ? err.message
                    : 'Check your connection and try again.',
                onRetry: () {
                  _resetPagination();
                  ref.invalidate(livePostsProvider(_filter.name));
                },
              ),
              data: (page) {
                final posts = [
                  ...page.items,
                  ..._extraPosts,
                ];
                final hasMore =
                    _hasLoadedExtra ? _extraHasMore : page.hasMore;

                if (posts.isEmpty) {
                  return RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: _refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.55,
                          child: EmptyStateView(
                            icon: Icons.article_outlined,
                            title: 'No posts yet',
                            subtitle: _filter == _FeedFilter.all
                                ? 'Society announcements and member updates will appear here.'
                                : 'Nothing in this filter yet.',
                            actionLabel: user != null && user.canPost
                                ? 'Create post'
                                : null,
                            onAction: user != null && user.canPost
                                ? () => showCreatePostSheet(context, ref, user)
                                : null,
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
                    itemCount: posts.length + (hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, idx) {
                      if (idx >= posts.length) {
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Center(
                            child: _loadingMore
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : OutlinedButton(
                                    onPressed: () => _loadMore(page),
                                    child: const Text('Load more'),
                                  ),
                          ),
                        );
                      }
                      final post = posts[idx];
                      return PostRow(
                        post: post,
                        currentUser: user,
                        onOpenDetail: () =>
                            context.push('/feed/post/${post.id}'),
                        onChanged: () {
                          _resetPagination();
                          ref.invalidate(livePostsProvider(_filter.name));
                        },
                      );
                    },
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
                onPressed: () => showCreatePostSheet(context, ref, user),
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
  final VoidCallback? onChanged;
  final bool expanded;

  const PostRow({
    super.key,
    required this.post,
    required this.currentUser,
    this.onOpenDetail,
    this.onChanged,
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
    if (confirmed == null) return;
    try {
      await ref.read(appRepositoryProvider).submitReport(
            targetType: ReportTargetType.post,
            targetId: post.id,
            reason: confirmed,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report sent to moderators')),
        );
      }
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _react(
    BuildContext context,
    WidgetRef ref,
    ReactionType? type,
  ) async {
    try {
      await ref.read(appRepositoryProvider).toggleReaction(post.id, type);
      ref.invalidate(postByIdProvider(post.id));
      onChanged?.call();
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _deletePost(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete post',
      message: 'Remove this post permanently?',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    try {
      await ref.read(appRepositoryProvider).deletePost(post.id);
      ref.invalidate(myPostsProvider);
      ref.invalidate(pendingPostsProvider);
      onChanged?.call();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Post deleted')),
        );
      }
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  void _showReactionPicker(BuildContext context, WidgetRef ref) {
    if (currentUser == null) return;
    final current = post.myReaction;
    showModalBottomSheet<void>(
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
                _react(
                  context,
                  ref,
                  current == ReactionType.like ? null : ReactionType.like,
                );
              },
            ),
            _ReactionChoice(
              icon: Icons.celebration_outlined,
              label: 'Celebrate',
              onTap: () {
                Navigator.of(ctx).pop();
                _react(
                  context,
                  ref,
                  current == ReactionType.celebrate
                      ? null
                      : ReactionType.celebrate,
                );
              },
            ),
            _ReactionChoice(
              icon: Icons.lightbulb_outline,
              label: 'Insightful',
              onTap: () {
                Navigator.of(ctx).pop();
                _react(
                  context,
                  ref,
                  current == ReactionType.insightful
                      ? null
                      : ReactionType.insightful,
                );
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
    final myReaction = post.myReaction;
    final canDelete = currentUser != null &&
        (currentUser!.personId == post.authorPersonId ||
            currentUser!.canModerateContent);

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

    final metaSubtitle = post.authorSession.isNotEmpty
        ? '${post.authorSession} · ${AppFormatters.relativeTime(post.createdAt)}'
        : AppFormatters.relativeTime(post.createdAt);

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
                  const Icon(
                    Icons.push_pin_outlined,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text('Pinned', style: text.bodySmall),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: post.authorPersonId.isNotEmpty
                      ? () => context.push('/people/user/${post.authorPersonId}')
                      : null,
                  child: AppAvatar(
                    name: post.asSociety ? 'SWE' : post.authorName,
                    photoUrl: post.asSociety ? '' : post.authorPhoto,
                  ),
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
                          Text(
                            post.asSociety ? 'SUST SWE Society' : post.authorName,
                            style: text.titleSmall,
                          ),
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
                        metaSubtitle,
                        style: text.bodySmall?.merge(AppTheme.tabular),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_horiz,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  onSelected: (v) {
                    if (v == 'report') _reportPost(context, ref);
                    if (v == 'delete') _deletePost(context, ref);
                    if (v == 'copy') {
                      Clipboard.setData(ClipboardData(text: post.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Post text copied')),
                      );
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'copy', child: Text('Copy text')),
                    const PopupMenuItem(
                      value: 'report',
                      child: Text('Report post'),
                    ),
                    if (canDelete)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete post'),
                      ),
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
                      const Icon(
                        Icons.open_in_new,
                        size: 16,
                        color: AppColors.primary,
                      ),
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
                  onTap: currentUser == null
                      ? null
                      : () => _react(
                            context,
                            ref,
                            myReaction != null ? null : ReactionType.like,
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
