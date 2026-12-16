import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class AdminMembershipRequestsScreen extends ConsumerStatefulWidget {
  const AdminMembershipRequestsScreen({super.key});

  @override
  ConsumerState<AdminMembershipRequestsScreen> createState() =>
      _AdminMembershipRequestsScreenState();
}

class _AdminMembershipRequestsScreenState
    extends ConsumerState<AdminMembershipRequestsScreen> {
  String? _busyId;

  Future<void> _approve(MembershipRequestItem item) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Approve membership',
      message:
          'Approve society membership for ${item.personName}${item.personRegNo != null ? ' (${item.personRegNo})' : ''}? This will activate their paid membership and generate their Member ID.',
      confirmLabel: 'Approve',
    );
    if (!ok || !mounted) return;

    setState(() => _busyId = item.id);
    try {
      await ref
          .read(appRepositoryProvider)
          .reviewMembershipRequest(item.id, approved: true);
      ref.invalidate(pendingMembershipRequestsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${item.personName} is now a paid member.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reject(MembershipRequestItem item) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject membership request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reject membership request from ${item.personName}?'),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                hintText: 'e.g. Bank deposit not found yet',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    final reasonText = reasonCtrl.text.trim();
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      reasonCtrl.dispose();
    });
    if (confirmed != true || !mounted) return;

    setState(() => _busyId = item.id);
    try {
      await ref.read(appRepositoryProvider).reviewMembershipRequest(
            item.id,
            approved: false,
            rejectReason: reasonText.isEmpty ? null : reasonText,
          );
      ref.invalidate(pendingMembershipRequestsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Rejected membership request from ${item.personName}.'),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).value;
    if (me == null || !me.isPrimaryAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Membership requests')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'General Secretary only',
          subtitle:
              'Only the current General Secretary (Primary Admin) can review membership requests.',
        ),
      );
    }

    final reqsAsync = ref.watch(pendingMembershipRequestsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Membership requests')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(pendingMembershipRequestsProvider);
          await ref.read(pendingMembershipRequestsProvider.future);
        },
        child: reqsAsync.when(
          loading: () => const SkeletonList(count: 3),
          error: (err, _) => ErrorRetryView(
            title: 'Could not load membership requests',
            subtitle: err is ApiException ? err.message : null,
            onRetry: () => ref.invalidate(pendingMembershipRequestsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.55,
                    child: const EmptyStateView(
                      icon: Icons.badge_outlined,
                      title: 'No pending membership requests',
                      subtitle:
                          'Student requests after offline bank payment will appear here for your approval.',
                    ),
                  ),
                ],
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
              itemBuilder: (context, index) {
                final item = items[index];
                final busy = _busyId == item.id;
                return Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppAvatar(
                            name: item.personName,
                            photoUrl: item.personPhotoUrl,
                            size: 44,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.personName,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  [
                                    if (item.personRegNo != null)
                                      item.personRegNo!,
                                    if (item.personSession != null)
                                      item.personSession!,
                                  ].join(' · '),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (item.personEmail != null)
                                  Text(
                                    item.personEmail!,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Requested ${AppFormatters.relativeTime(item.createdAt)} · Offline bank payment',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (item.bankReference.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface2,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Text(
                            'Bank slip / ref: ${item.bankReference}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: busy ? null : () => _reject(item),
                              child: const Text('Reject'),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: FilledButton(
                              onPressed: busy ? null : () => _approve(item),
                              child: busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Approve'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
