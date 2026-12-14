import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _loadingMore = false;
  bool _markingAll = false;

  Future<void> _refresh() async {
    await ref.read(notificationsProvider.notifier).refresh();
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      await ref.read(notificationsProvider.notifier).loadMore();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _markAllRead() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await ref.read(notificationsProvider.notifier).markAllRead();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _onTapItem(NotificationItem item) async {
    if (!item.isRead) {
      try {
        await ref.read(notificationsProvider.notifier).markRead(item.id);
      } catch (_) {}
    }
    if (!mounted) return;
    final entityType = item.entityType;
    final entityId = item.entityId;
    if (entityType == 'post' && entityId != null && entityId.isNotEmpty) {
      context.push('/feed/post/$entityId');
    } else if (entityType == 'event' &&
        entityId != null &&
        entityId.isNotEmpty) {
      context.push('/events/detail/$entityId');
    } else if (entityType == 'connection') {
      context.push('/people/connections');
    } else if (entityType == 'person' &&
        entityId != null &&
        entityId.isNotEmpty) {
      context.push('/people/user/$entityId');
    } else if (entityType == 'membership') {
      context.push('/profile/id-card');
    } else if (entityType == 'committee_term') {
      context.go('/people');
    }
  }

  IconData _iconForType(String type) {
    if (type.contains('post')) return Icons.article_outlined;
    if (type.contains('comment')) return Icons.chat_bubble_outline;
    if (type.contains('connection')) return Icons.people_outline;
    if (type.contains('achievement')) return Icons.emoji_events_outlined;
    if (type.contains('membership')) return Icons.badge_outlined;
    if (type.contains('committee') || type.contains('handover')) {
      return Icons.groups_outlined;
    }
    if (type.contains('concern')) return Icons.shield_outlined;
    return Icons.notifications_outlined;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appResumedProvider, (prev, next) {
      if (prev == false && next == true) {
        _refresh();
      }
    });

    final notifAsync = ref.watch(notificationsProvider);
    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unreadCount > 0)
            TextButton(
              onPressed: _markingAll ? null : _markAllRead,
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: notifAsync.when(
        loading: () => const SkeletonList(count: 4),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load notifications',
          subtitle: err is ApiException ? err.message : null,
          onRetry: _refresh,
        ),
        data: (page) {
          if (page.items.isEmpty) {
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.6,
                    child: const EmptyStateView(
                      icon: Icons.notifications_none_outlined,
                      title: 'No notifications yet',
                      subtitle:
                          'Updates on posts, connections, memberships, and society notices appear here.',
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
              itemCount: page.items.length + (page.hasMore ? 1 : 0),
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (_, idx) {
                if (idx >= page.items.length) {
                  return Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Center(
                      child: _loadingMore
                          ? const CircularProgressIndicator(strokeWidth: 2)
                          : OutlinedButton(
                              onPressed: _loadMore,
                              child: const Text('Load more'),
                            ),
                    ),
                  );
                }

                final item = page.items[idx];
                return InkWell(
                  onTap: () => _onTapItem(item),
                  child: Container(
                    color: item.isRead
                        ? AppColors.surface
                        : AppColors.surface2,
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: item.isRead
                                ? AppColors.surface2
                                : AppColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.divider),
                          ),
                          child: Icon(
                            _iconForType(item.type),
                            size: 20,
                            color: item.isRead
                                ? AppColors.textSecondary
                                : AppColors.ink,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      style: text.titleSmall?.copyWith(
                                        fontWeight: item.isRead
                                            ? FontWeight.w500
                                            : FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (!item.isRead)
                                    Container(
                                      width: 8,
                                      height: 8,
                                      margin: const EdgeInsets.only(left: 8),
                                      decoration: const BoxDecoration(
                                        color: AppColors.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              if (item.body.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(item.body, style: text.bodySmall),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                AppFormatters.relativeTime(item.createdAt),
                                style: text.bodySmall?.merge(AppTheme.tabular),
                              ),
                            ],
                          ),
                        ),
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
