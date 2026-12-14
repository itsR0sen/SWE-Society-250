import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import 'create_post_sheet.dart';

class MyPostsScreen extends ConsumerStatefulWidget {
  const MyPostsScreen({super.key});

  @override
  ConsumerState<MyPostsScreen> createState() => _MyPostsScreenState();
}

class _MyPostsScreenState extends ConsumerState<MyPostsScreen> {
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
    ref.invalidate(myPostsProvider);
    await ref.read(myPostsProvider.future);
  }

  Future<void> _loadMore(CursorPage<PostItem> page) async {
    if (_loadingMore) return;
    final cursor = _hasLoadedExtra ? _extraCursor : page.nextCursor;
    final hasMore = _hasLoadedExtra ? _extraHasMore : page.hasMore;
    if (!hasMore || cursor == null) return;

    setState(() => _loadingMore = true);
    try {
      final next =
          await ref.read(appRepositoryProvider).listMyPosts(cursor: cursor);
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

  Future<void> _deletePost(PostItem post) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete post',
      message: 'Remove this post permanently?',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    try {
      await ref.read(appRepositoryProvider).deletePost(post.id);
      _resetPagination();
      ref.invalidate(myPostsProvider);
      ref.invalidate(livePostsProvider('all'));
      ref.invalidate(pendingPostsProvider);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appResumedProvider, (prev, next) {
      if (prev == false && next == true) {
        _resetPagination();
        ref.invalidate(myPostsProvider);
      }
    });

    final user = ref.watch(authProvider).value;
    if (user == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final postsAsync = ref.watch(myPostsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My posts')),
      body: postsAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load your posts',
          subtitle: err is ApiException ? err.message : null,
          onRetry: _refresh,
        ),
        data: (page) {
          final posts = [...page.items, ..._extraPosts];
          final hasMore = _hasLoadedExtra ? _extraHasMore : page.hasMore;

          if (posts.isEmpty) {
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.6,
                    child: EmptyStateView(
                      icon: Icons.article_outlined,
                      title: 'No posts yet',
                      subtitle:
                          'Posts you submit appear here with their review status.',
                      actionLabel: user.canPost ? 'Create post' : null,
                      onAction: user.canPost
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
                          ? const CircularProgressIndicator(strokeWidth: 2)
                          : OutlinedButton(
                              onPressed: () => _loadMore(page),
                              child: const Text('Load more'),
                            ),
                    ),
                  );
                }

                final post = posts[idx];
                final canEdit = post.status == PostStatus.pending ||
                    post.status == PostStatus.needsEdit;

                return InkWell(
                  onTap: post.status == PostStatus.live
                      ? () => context.push('/feed/post/${post.id}')
                      : canEdit
                          ? () => showCreatePostSheet(
                                context,
                                ref,
                                user,
                                editingPost: post,
                              )
                          : null,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            PostStatusChip(status: post.status),
                            const Spacer(),
                            Text(
                              AppFormatters.relativeTime(post.createdAt),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.merge(AppTheme.tabular),
                            ),
                            PopupMenuButton<String>(
                              icon: const Icon(
                                Icons.more_horiz,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                              onSelected: (v) {
                                if (v == 'edit') {
                                  showCreatePostSheet(
                                    context,
                                    ref,
                                    user,
                                    editingPost: post,
                                  );
                                }
                                if (v == 'delete') _deletePost(post);
                              },
                              itemBuilder: (_) => [
                                if (canEdit)
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit & resubmit'),
                                  ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          post.text,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (post.rejectReason != null &&
                            post.rejectReason!.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Moderator note: ${post.rejectReason}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
