import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import 'feed_screen.dart';

class PostDetailScreen extends ConsumerStatefulWidget {
  final String postId;
  const PostDetailScreen({super.key, required this.postId});

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final _commentCtrl = TextEditingController();
  final List<CommentItem> _extraComments = [];
  String? _extraCursor;
  bool _extraHasMore = false;
  bool _hasLoadedExtra = false;
  bool _loadingMore = false;
  String? _replyToId;
  String? _replyToName;
  bool _sending = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  void _resetCommentsPagination() {
    _extraComments.clear();
    _extraCursor = null;
    _extraHasMore = false;
    _hasLoadedExtra = false;
  }

  Future<void> _refresh() async {
    _resetCommentsPagination();
    ref.invalidate(postByIdProvider(widget.postId));
    ref.invalidate(postCommentsProvider(widget.postId));
    await Future.wait([
      ref.read(postByIdProvider(widget.postId).future),
      ref.read(postCommentsProvider(widget.postId).future),
    ]);
  }

  Future<void> _loadMoreComments(CursorPage<CommentItem> initialPage) async {
    if (_loadingMore) return;
    final cursor = _hasLoadedExtra ? _extraCursor : initialPage.nextCursor;
    final hasMore = _hasLoadedExtra ? _extraHasMore : initialPage.hasMore;
    if (!hasMore || cursor == null) return;

    setState(() => _loadingMore = true);
    try {
      final next = await ref
          .read(appRepositoryProvider)
          .listComments(widget.postId, cursor: cursor);
      if (!mounted) return;
      setState(() {
        _extraComments.addAll(next.items);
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

  Future<void> _send() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(appRepositoryProvider).addComment(
            widget.postId,
            text: text,
            parentId: _replyToId,
          );
      _commentCtrl.clear();
      _resetCommentsPagination();
      ref.invalidate(postCommentsProvider(widget.postId));
      ref.invalidate(postByIdProvider(widget.postId));
      if (mounted) {
        setState(() {
          _replyToId = null;
          _replyToName = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not post comment. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _deleteComment(String commentId) async {
    try {
      await ref
          .read(appRepositoryProvider)
          .deleteComment(widget.postId, commentId);
      _resetCommentsPagination();
      ref.invalidate(postCommentsProvider(widget.postId));
      ref.invalidate(postByIdProvider(widget.postId));
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _reportComment(CommentItem comment) async {
    try {
      await ref.read(appRepositoryProvider).submitReport(
            targetType: ReportTargetType.comment,
            targetId: comment.id,
            reason: 'Reported comment',
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Comment reported')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).value;
    final postAsync = ref.watch(postByIdProvider(widget.postId));
    final commentsAsync = ref.watch(postCommentsProvider(widget.postId));

    return Scaffold(
      appBar: AppBar(title: const Text('Post')),
      body: postAsync.when(
        loading: () => const SkeletonList(count: 2),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load post',
          subtitle: err is ApiException
              ? err.message
              : 'Check your connection and try again.',
          onRetry: _refresh,
        ),
        data: (post) {
          return Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      PostRow(
                        post: post,
                        currentUser: user,
                        expanded: true,
                        onChanged: () {
                          ref.invalidate(postByIdProvider(widget.postId));
                        },
                      ),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.md,
                        ),
                        child: Row(
                          children: [
                            Text(
                              '${post.totalReactions} reactions',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.merge(AppTheme.tabular),
                            ),
                            const Spacer(),
                            Text(
                              '${post.commentCount} comments',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.merge(AppTheme.tabular),
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      commentsAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(AppSpacing.lg),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (err, _) => ErrorRetryView(
                          title: 'Could not load comments',
                          subtitle: err is ApiException ? err.message : null,
                          onRetry: () {
                            _resetCommentsPagination();
                            ref.invalidate(postCommentsProvider(widget.postId));
                          },
                        ),
                        data: (page) {
                          final comments = [
                            ...page.items,
                            ..._extraComments,
                          ];
                          final hasMore =
                              _hasLoadedExtra ? _extraHasMore : page.hasMore;

                          if (comments.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.all(AppSpacing.xl),
                              child: Center(
                                child: Text(
                                  'No comments yet. Start the discussion.',
                                ),
                              ),
                            );
                          }
                          final topLevel = comments
                              .where((c) => c.parentId == null)
                              .toList();
                          final repliesByParent = <String, List<CommentItem>>{};
                          for (final c
                              in comments.where((c) => c.parentId != null)) {
                            repliesByParent
                                .putIfAbsent(c.parentId!, () => [])
                                .add(c);
                          }

                          return Column(
                            children: [
                              for (final c in topLevel) ...[
                                _CommentTile(
                                  comment: c,
                                  currentUser: user,
                                  onReply: () => setState(() {
                                    _replyToId = c.id;
                                    _replyToName = c.authorName;
                                  }),
                                  onReport: () => _reportComment(c),
                                  onDelete: () => _deleteComment(c.id),
                                ),
                                for (final r
                                    in repliesByParent[c.id] ?? const [])
                                  Padding(
                                    padding: const EdgeInsets.only(left: 40),
                                    child: _CommentTile(
                                      comment: r,
                                      currentUser: user,
                                      onReport: () => _reportComment(r),
                                      onDelete: () => _deleteComment(r.id),
                                    ),
                                  ),
                                const Divider(),
                              ],
                              if (hasMore)
                                Padding(
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  child: _loadingMore
                                      ? const CircularProgressIndicator(
                                          strokeWidth: 2,
                                        )
                                      : OutlinedButton(
                                          onPressed: () =>
                                              _loadMoreComments(page),
                                          child:
                                              const Text('Load more comments'),
                                        ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              if (user != null) ...[
                if (_replyToName != null)
                  Container(
                    color: AppColors.surface2,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Replying to $_replyToName',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() {
                            _replyToId = null;
                            _replyToName = null;
                          }),
                        ),
                      ],
                    ),
                  ),
                const Divider(),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.sm,
                      AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        AppAvatar(
                          name: user.fullName,
                          photoUrl: user.photoUrl,
                          size: 32,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: _commentCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              hintText: 'Write a comment…',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Send comment',
                          onPressed:
                              _sending || _commentCtrl.text.trim().isEmpty
                                  ? null
                                  : _send,
                          icon: Icon(
                            Icons.send,
                            color: _commentCtrl.text.trim().isEmpty
                                ? AppColors.textSecondary
                                : AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  final CommentItem comment;
  final AppUser? currentUser;
  final VoidCallback? onReply;
  final VoidCallback onReport;
  final VoidCallback onDelete;

  const _CommentTile({
    required this.comment,
    required this.currentUser,
    this.onReply,
    required this.onReport,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final canDelete = currentUser != null &&
        (currentUser!.personId == comment.authorPersonId ||
            currentUser!.isModeratorOrAbove);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(
            name: comment.authorName,
            photoUrl: comment.authorPhoto,
            size: 32,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(comment.authorName, style: text.titleSmall),
                    const SizedBox(width: 6),
                    Text(
                      AppFormatters.relativeTime(comment.createdAt),
                      style: text.bodySmall?.merge(AppTheme.tabular),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(comment.text, style: text.bodyMedium),
                if (onReply != null) ...[
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: onReply,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        'Reply',
                        style: text.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_horiz,
              size: 18,
              color: AppColors.textSecondary,
            ),
            onSelected: (v) {
              if (v == 'report') onReport();
              if (v == 'delete') onDelete();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'report', child: Text('Report')),
              if (canDelete)
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}
