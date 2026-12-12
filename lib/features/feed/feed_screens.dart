import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_utils.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/swe_wordmark.dart';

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
    final unread = user == null
        ? 0
        : (ref.watch(notificationsProvider(user.uid)).value ?? const []).where((n) => !n.read).length;

    return Scaffold(
      appBar: AppBar(
        title: const SweWordmark(height: 21),
        actions: [
          if (user != null)
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => context.push('/notifications'),
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.notifications_outlined),
                  if (unread > 0)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: const BoxDecoration(color: AppColors.ink, shape: BoxShape.rectangle, borderRadius: BorderRadius.all(Radius.circular(10))),
                        child: Text('$unread', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white).merge(AppTheme.tabular)),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
            child: SegmentedBar<_FeedFilter>(
              items: const [(_FeedFilter.all, 'All'), (_FeedFilter.society, 'Society'), (_FeedFilter.students, 'Students')],
              selected: _filter,
              onChanged: (f) => setState(() => _filter = f),
            ),
          ),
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
                final posts = allPosts
                    .where((p) => switch (_filter) {
                          _FeedFilter.all => true,
                          _FeedFilter.society => p.asSociety,
                          _FeedFilter.students => !p.asSociety,
                        })
                    .toList();
                if (posts.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.article_outlined,
                    title: 'No posts yet',
                    actionLabel: user != null ? 'Create the first post' : null,
                    onAction: user != null ? () => showCreatePostSheet(context, user) : null,
                  );
                }
                final pinned = posts.where((p) => p.pinned).toList();
                final regular = posts.where((p) => !p.pinned).toList();

                return RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async => ref.invalidate(livePostsProvider),
                  child: ListView(
                    children: [
                      for (final p in pinned)
                        InkWell(
                          onTap: () => context.push('/feed/post/${p.id}'),
                          child: Container(
                            margin: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.push_pin_outlined, size: 14, color: AppColors.textSecondary),
                                    const SizedBox(width: 4),
                                    Text('Pinned', style: Theme.of(context).textTheme.bodySmall),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(p.text, style: Theme.of(context).textTheme.titleSmall),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  '${p.authorName} · ${AppUtils.relativeTime(p.createdAt)}',
                                  style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const Divider(),
                      for (int i = 0; i < regular.length; i++) ...[
                        PostRow(
                          post: regular[i],
                          currentUser: user,
                          onOpenDetail: () => context.push('/feed/post/${regular[i].id}'),
                        ),
                        if (i < regular.length - 1) const Divider(),
                      ],
                      const SizedBox(height: 80),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: user == null
          ? null
          : FloatingActionButton(
              onPressed: () => showCreatePostSheet(context, user),
              tooltip: 'Create post',
              child: const Icon(Icons.add),
            ),
    );
  }
}

class PostRow extends ConsumerWidget {
  final PostItem post;
  final AppUser? currentUser;
  final VoidCallback? onOpenDetail;
  final bool expanded;
  const PostRow({super.key, required this.post, required this.currentUser, this.onOpenDetail, this.expanded = false});

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    const reasons = ['Off-topic', 'Inappropriate', 'Spam or duplicate', 'Other'];
    var selected = reasons.first;
    final res = await showAppSheet<String>(
      context,
      StatefulBuilder(
        builder: (ctx, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Report post', style: Theme.of(ctx).textTheme.titleMedium),
            RadioGroup<String>(
              groupValue: selected,
              onChanged: (v) => setState(() => selected = v ?? selected),
              child: Column(
                children: [for (final r in reasons) RadioListTile(contentPadding: EdgeInsets.zero, title: Text(r), value: r, activeColor: AppColors.primary)],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.of(ctx).pop(selected), child: const Text('Submit report'))),
          ],
        ),
      ),
    );
    if (res != null) {
      await ref.read(repositoryProvider).submitReport(
            targetPath: 'posts/${post.id}',
            targetPreview: post.text.length > 80 ? '${post.text.substring(0, 80)}…' : post.text,
            reason: res,
          );
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report sent to moderators')));
    }
  }

  void _pickReaction(BuildContext context, WidgetRef ref) {
    final uid = currentUser?.uid;
    if (uid == null) return;
    showAppSheet(
      context,
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final (type, icon, label) in [
            (ReactionType.like, Icons.thumb_up_outlined, 'Like'),
            (ReactionType.celebrate, Icons.celebration_outlined, 'Celebrate'),
            (ReactionType.insightful, Icons.lightbulb_outline, 'Insightful'),
          ])
            InkWell(
              onTap: () {
                Navigator.of(context).pop();
                ref.read(repositoryProvider).toggleReaction(post.id, uid, type);
              },
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 28), const SizedBox(height: 6), Text(label)]),
              ),
            ),
        ],
      ),
      scrollControlled: false,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final uid = currentUser?.uid;
    final react = uid == null ? null : ref.watch(myReactionProvider((post.id, uid))).value;
    final (rIcon, rLabel) = switch (react) {
      ReactionType.like => (Icons.thumb_up, 'Liked'),
      ReactionType.celebrate => (Icons.celebration, 'Celebrated'),
      ReactionType.insightful => (Icons.lightbulb, 'Insightful'),
      null => (Icons.thumb_up_outlined, 'React'),
    };

    return InkWell(
      onTap: onOpenDetail,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppAvatar(name: post.asSociety ? 'SWE' : post.authorName, photoUrl: post.authorPhoto),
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
                            const Text('Society', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary)),
                        ],
                      ),
                      Text('${post.authorSession} · ${AppUtils.relativeTime(post.createdAt)}', style: text.bodySmall?.merge(AppTheme.tabular)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz, size: 20, color: AppColors.textSecondary),
                  onSelected: (v) {
                    if (v == 'report') _report(context, ref);
                    if (v == 'copy') {
                      Clipboard.setData(ClipboardData(text: post.text));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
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
            Text(post.text, style: text.bodyMedium, maxLines: expanded ? null : 4, overflow: expanded ? null : TextOverflow.ellipsis),
            if (post.linkUrl != null && post.linkUrl!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              InkWell(
                onTap: () => AppUtils.openUrl(context, post.linkUrl!),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                  decoration: BoxDecoration(border: Border.all(color: AppColors.divider), borderRadius: BorderRadius.circular(AppRadius.sm)),
                  child: Row(
                    children: [
                      const Icon(Icons.open_in_new, size: 16, color: AppColors.primary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: Text(post.linkUrl!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary))),
                    ],
                  ),
                ),
              ),
            ],
            if (post.imageUrl != null && post.imageUrl!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Image.network(post.imageUrl!, width: double.infinity, height: 200, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                _PostAction(
                  icon: rIcon,
                  label: '$rLabel · ${post.totalReactions}',
                  active: react != null,
                  onTap: uid == null ? null : () => ref.read(repositoryProvider).toggleReaction(post.id, uid, react ?? ReactionType.like),
                  onLongPress: () => _pickReaction(context, ref),
                ),
                const SizedBox(width: AppSpacing.lg),
                _PostAction(icon: Icons.chat_bubble_outline, label: '${post.commentCount}', onTap: onOpenDetail),
                const Spacer(),
                _PostAction(
                  icon: Icons.share_outlined,
                  label: 'Share',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: '${post.authorName}: ${post.text}'));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PostAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap, onLongPress;
  const _PostAction({required this.icon, required this.label, this.active = false, this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final c = active ? AppColors.primary : AppColors.textSecondary;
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
              Icon(icon, size: 18, color: c),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 13, fontWeight: active ? FontWeight.w600 : FontWeight.w400, color: c).merge(AppTheme.tabular)),
            ],
          ),
        ),
      ),
    );
  }
}

class PostDetailScreen extends ConsumerStatefulWidget {
  final String postId;
  const PostDetailScreen({super.key, required this.postId});
  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final _ctrl = TextEditingController();
  String? _replyId, _replyName;
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send(AppUser user) async {
    if (_ctrl.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(repositoryProvider).addComment(postId: widget.postId, author: user, text: _ctrl.text, parentId: _replyId);
      _ctrl.clear();
      setState(() { _replyId = null; _replyName = null; });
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
        error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load post'),
        data: (post) {
          if (post == null) return const EmptyStateView(icon: Icons.article_outlined, title: 'Post not found');
          return Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    PostRow(post: post, currentUser: user, expanded: true),
                    const Divider(),
                    commentsAsync.when(
                      loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                      error: (_, _) => const SizedBox.shrink(),
                      data: (comments) {
                        if (comments.isEmpty) return const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No comments yet.')));
                        final roots = comments.where((c) => c.parentId == null).toList();
                        final replies = <String, List<CommentItem>>{};
                        for (final c in comments.where((c) => c.parentId != null)) {
                          replies.putIfAbsent(c.parentId!, () => []).add(c);
                        }
                        return Column(
                          children: [
                            for (final c in roots) ...[
                              _commentTile(c, user, canReply: true),
                              for (final r in replies[c.id] ?? const []) Padding(padding: const EdgeInsets.only(left: 40), child: _commentTile(r, user)),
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
                if (_replyName != null)
                  Container(
                    color: AppColors.surfaceSubtle,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
                    child: Row(
                      children: [
                        Expanded(child: Text('Replying to $_replyName', style: Theme.of(context).textTheme.bodySmall)),
                        IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() { _replyId = null; _replyName = null; })),
                      ],
                    ),
                  ),
                const Divider(),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Row(
                      children: [
                        AppAvatar(name: user.name, photoUrl: user.photoUrl, size: 32),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(hintText: 'Write a comment…', isDense: true),
                          ),
                        ),
                        IconButton(
                          onPressed: _sending || _ctrl.text.trim().isEmpty ? null : () => _send(user),
                          icon: Icon(Icons.send, color: _ctrl.text.trim().isEmpty ? AppColors.textSecondary : AppColors.primary),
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

  Widget _commentTile(CommentItem c, AppUser? user, {bool canReply = false}) {
    final text = Theme.of(context).textTheme;
    final canDel = user != null && (user.uid == c.authorId || user.isModeratorOrAbove);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.sm, AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(name: c.authorName, photoUrl: c.authorPhoto, size: 32),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(c.authorName, style: text.titleSmall),
                    const SizedBox(width: 6),
                    Text(AppUtils.relativeTime(c.createdAt), style: text.bodySmall?.merge(AppTheme.tabular)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(c.text, style: text.bodyMedium),
                if (canReply)
                  GestureDetector(
                    onTap: () => setState(() { _replyId = c.id; _replyName = c.authorName; }),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('Reply', style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                  ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz, size: 18, color: AppColors.textSecondary),
            onSelected: (v) async {
              if (v == 'report') {
                await ref.read(repositoryProvider).submitReport(targetPath: 'posts/${widget.postId}/comments/${c.id}', targetPreview: c.text, reason: 'Reported comment');
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Comment reported')));
              } else if (v == 'delete') {
                await ref.read(repositoryProvider).deleteComment(widget.postId, c.id);
              }
            },
            itemBuilder: (_) => [const PopupMenuItem(value: 'report', child: Text('Report')), if (canDel) const PopupMenuItem(value: 'delete', child: Text('Delete'))],
          ),
        ],
      ),
    );
  }
}

Future<void> showCreatePostSheet(BuildContext context, AppUser user) async {
  if (!user.canPost) {
    await showAppSheet(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Posting is for members', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text('Become a paid member (৳1,000) to share posts on the feed and unlock your digital member ID.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: AppSpacing.xl),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                context.push('/profile/become-member');
              },
              child: const Text('Become a member'),
            ),
          ),
        ],
      ),
    );
    return;
  }

  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CreatePostSheet(user: user),
  );
  if (ok == true && context.mounted) {
    await showAppSheet(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule, size: 40, color: AppColors.ink),
          const SizedBox(height: AppSpacing.md),
          Text('Sent for review', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.xs),
          Text("We'll notify you when it's approved.", style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: AppSpacing.xl),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                context.push('/profile/my-posts');
              },
              child: const Text('View my posts'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CreatePostSheet extends ConsumerStatefulWidget {
  final AppUser user;
  const _CreatePostSheet({required this.user});
  @override
  ConsumerState<_CreatePostSheet> createState() => _CreatePostSheetState();
}

class _CreatePostSheetState extends ConsumerState<_CreatePostSheet> {
  final _text = TextEditingController(), _link = TextEditingController(), _img = TextEditingController();
  bool _asSociety = false, _showLink = false, _showImg = false, _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _link.dispose();
    _img.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_text.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).createPost(
            author: widget.user,
            text: _text.text,
            asSociety: _asSociety,
            linkUrl: _showLink ? _link.text : null,
            imageUrl: _showImg ? _img.text : null,
          );
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _text.text.trim().isNotEmpty && !_busy;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
                  const Expanded(child: Text('New post', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
                  TextButton(
                    onPressed: canSubmit ? _submit : null,
                    style: TextButton.styleFrom(foregroundColor: AppColors.primary, disabledForegroundColor: AppColors.textSecondary),
                    child: const Text('Submit'),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  Row(
                    children: [
                      AppAvatar(name: _asSociety ? 'SWE' : widget.user.name, photoUrl: _asSociety ? '' : widget.user.photoUrl),
                      const SizedBox(width: AppSpacing.md),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_asSociety ? 'SUST SWE Society' : widget.user.name, style: Theme.of(context).textTheme.titleSmall),
                          if (widget.user.isCommitteeOrAbove)
                            DropdownButton<bool>(
                              value: _asSociety,
                              isDense: true,
                              underline: const SizedBox.shrink(),
                              items: const [
                                DropdownMenuItem(value: false, child: Text('Posting as: Me')),
                                DropdownMenuItem(value: true, child: Text('Posting as: Society')),
                              ],
                              onChanged: (v) => setState(() => _asSociety = v ?? false),
                            )
                          else
                            Text(widget.user.session, style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: _text,
                    autofocus: true,
                    maxLines: null,
                    minLines: 5,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(hintText: 'What do you want to share? (Bangla or English)', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, contentPadding: EdgeInsets.zero),
                  ),
                  if (_showLink) ...[const SizedBox(height: AppSpacing.md), TextField(controller: _link, decoration: const InputDecoration(labelText: 'Link URL', prefixIcon: Icon(Icons.link)))],
                  if (_showImg) ...[const SizedBox(height: AppSpacing.md), TextField(controller: _img, decoration: const InputDecoration(labelText: 'Image URL', prefixIcon: Icon(Icons.image_outlined)))],
                ],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
              child: Row(
                children: [
                  IconButton(onPressed: () => setState(() => _showLink = !_showLink), icon: Icon(Icons.link, color: _showLink ? AppColors.primary : AppColors.ink)),
                  IconButton(onPressed: () => setState(() => _showImg = !_showImg), icon: Icon(Icons.image_outlined, color: _showImg ? AppColors.primary : AppColors.ink)),
                  Expanded(
                    child: Text(
                      _asSociety ? 'Official society posts publish immediately.' : 'A moderator reviews posts before they go live.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MyPostsScreen extends ConsumerWidget {
  const MyPostsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(currentUserProvider).value;
    if (u == null) return const Scaffold(body: SizedBox.shrink());
    return Scaffold(
      appBar: AppBar(title: const Text('My posts')),
      body: ref.watch(myPostsProvider(u.uid)).when(
            loading: () => const SkeletonList(count: 3),
            error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load posts'),
            data: (posts) {
              if (posts.isEmpty) return const EmptyStateView(icon: Icons.article_outlined, title: 'No posts yet');
              return ListView.separated(
                itemCount: posts.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, i) {
                  final p = posts[i];
                  return InkWell(
                    onTap: p.status == PostStatus.live ? () => context.push('/feed/post/${p.id}') : null,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              StatusChip(
                                label: p.status.label,
                                pending: p.status == PostStatus.pending,
                                bordered: p.status == PostStatus.needsEdit,
                                icon: p.status == PostStatus.live ? Icons.check : (p.status == PostStatus.rejected ? Icons.close : null),
                              ),
                              const Spacer(),
                              Text(AppUtils.relativeTime(p.createdAt), style: Theme.of(context).textTheme.bodySmall?.merge(AppTheme.tabular)),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(p.text, maxLines: 3, overflow: TextOverflow.ellipsis),
                          if (p.rejectReason != null && p.rejectReason!.isNotEmpty)
                            Padding(padding: const EdgeInsets.only(top: 4), child: Text('Moderator note: ${p.rejectReason}', style: Theme.of(context).textTheme.bodySmall)),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
    );
  }
}
