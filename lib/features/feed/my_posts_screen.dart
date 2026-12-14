import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class MyPostsScreen extends ConsumerWidget {
  const MyPostsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    if (user == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final postsAsync = ref.watch(myPostsProvider(user.uid));

    return Scaffold(
      appBar: AppBar(title: const Text('My posts')),
      body: postsAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Could not load your posts',
        ),
        data: (posts) {
          if (posts.isEmpty) {
            return const EmptyStateView(
              icon: Icons.article_outlined,
              title: 'No posts yet',
              subtitle: 'Posts you submit appear here with their review status.',
            );
          }

          return ListView.separated(
            itemCount: posts.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (_, idx) {
              final post = posts[idx];
              return InkWell(
                onTap: post.status == PostStatus.live
                    ? () => context.push('/feed/post/${post.id}')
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
          );
        },
      ),
    );
  }
}
