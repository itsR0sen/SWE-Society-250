import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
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
  String? _replyToId;
  String? _replyToName;
  bool _sending = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _send(AppUser user) async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(repositoryProvider).addComment(
            postId: widget.postId,
            author: user,
            text: text,
            parentId: _replyToId,
          );
      _commentCtrl.clear();
      setState(() {
        _replyToId = null;
        _replyToName = null;
      });
    } on AuthFailure catch (e) {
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

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final postAsync = ref.watch(postByIdProvider(widget.postId));
    final commentsAsync = ref.watch(postCommentsProvider(widget.postId));

    return Scaffold(
      appBar: AppBar(title: const Text('Post')),
      body: postAsync.when(
        loading: () => const SkeletonList(count: 2),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load post',
        ),
        data: (post) {
          if (post == null) {
            return const EmptyStateView(
              icon: Icons.article_outlined,
              title: 'Post not found',
            );
          }

          return Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    PostRow(
                      post: post,
                      currentUser: user,
                      expanded: true,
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
                      error: (_, _) => const SizedBox.shrink(),
                      data: (comments) {
                        if (comments.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.all(AppSpacing.xl),
                            child: Center(
                              child: Text('No comments yet. Start the discussion.'),
                            ),
                          );
                        }
                        final topLevel =
                            comments.where((c) => c.parentId == null).toList();
                        final repliesByParent = <String, List<CommentItem>>{};
                        for (final c in comments.where((c) => c.parentId != null)) {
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
                                onReport: () async {
                                  await ref.read(repositoryProvider).submitReport(
                                        targetPath:
                                            'posts/${widget.postId}/comments/${c.id}',
                                        targetPreview: c.text,
                                        reason: 'Reported comment',
                                      );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text('Comment reported')),
                                    );
                                  }
                                },
                                onDelete: () => ref
                                    .read(repositoryProvider)
                                    .deleteComment(widget.postId, c.id),
                              ),
                              for (final r in repliesByParent[c.id] ?? const [])
                                Padding(
                                  padding: const EdgeInsets.only(left: 40),
                                  child: _CommentTile(
                                    comment: r,
                                    currentUser: user,
                                    onReport: () async {
                                      await ref
                                          .read(repositoryProvider)
                                          .submitReport(
                                            targetPath:
                                                'posts/${widget.postId}/comments/${r.id}',
                                            targetPreview: r.text,
                                            reason: 'Reported reply',
                                          );
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                              content: Text('Comment reported')),
                                        );
                                      }
                                    },
                                    onDelete: () => ref
                                        .read(repositoryProvider)
                                        .deleteComment(widget.postId, r.id),
                                  ),
                                ),
                              const Divider(),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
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
                          name: user.name,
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
                                  : () => _send(user),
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
        (currentUser!.uid == comment.authorId ||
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
            icon: const Icon(Icons.more_horiz,
                size: 18, color: AppColors.textSecondary),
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
