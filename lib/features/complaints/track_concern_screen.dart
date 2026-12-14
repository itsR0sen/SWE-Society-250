import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

class TrackConcernScreen extends ConsumerStatefulWidget {
  final String? initialCode;
  const TrackConcernScreen({super.key, this.initialCode});

  @override
  ConsumerState<TrackConcernScreen> createState() => _TrackConcernScreenState();
}

class _TrackConcernScreenState extends ConsumerState<TrackConcernScreen> {
  final _codeCtrl = TextEditingController();
  ConcernItem? _result;
  bool _loading = false;
  bool _searched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null && widget.initialCode!.isNotEmpty) {
      _codeCtrl.text = widget.initialCode!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) return;
    setState(() {
      _loading = true;
      _searched = true;
      _error = null;
    });
    try {
      final item = await ref.read(appRepositoryProvider).trackConcern(code);
      if (mounted) {
        setState(() {
          _result = item;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _result = null;
          _error = e.isNotFound ? null : e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _result = null;
          _error = 'Could not look up concern. Try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _stepIndex(ConcernStatus s) => switch (s) {
        ConcernStatus.submitted => 0,
        ConcernStatus.underReview => 1,
        ConcernStatus.escalated || ConcernStatus.forwarded => 2,
        ConcernStatus.resolved || ConcernStatus.dismissed => 3,
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Track a concern')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          TextField(
            controller: _codeCtrl,
            textCapitalization: TextCapitalization.characters,
            style: AppTheme.mono(fontSize: 15),
            decoration: const InputDecoration(
              labelText: 'Tracking code',
              hintText: 'SWE-7K4P-92QX',
            ),
            onSubmitted: (_) => _lookup(),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _loading ? null : _lookup,
              child: const Text('Check status'),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            ErrorRetryView(
              title: 'Lookup failed',
              subtitle: _error,
              onRetry: _lookup,
            )
          else if (_searched && _result == null)
            const EmptyStateView(
              icon: Icons.search_off,
              title: 'No concern found',
              subtitle: 'Check the tracking code and try again.',
            )
          else if (_result != null) ...[
            Row(
              children: [
                Text(
                  _result!.trackingHint.isNotEmpty
                      ? _result!.trackingHint
                      : _codeCtrl.text.trim().toUpperCase(),
                  style: AppTheme.mono(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                if (_result!.isOverdue)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.ink),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'Overdue',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const Spacer(),
                ConcernStatusChip(status: _result!.status),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${_result!.category} · ${_result!.route == ConcernRoute.advisor ? 'Faculty Advisor only' : 'Society grievance'} · ${AppFormatters.fullDate(_result!.createdAt)}',
              style: text.bodySmall?.merge(AppTheme.tabular),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Status timeline', style: text.titleMedium),
            const SizedBox(height: AppSpacing.md),
            _buildTimeline(_result!),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Replies from handlers', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            if (_result!.replies.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Text('No reply posted yet.', style: text.bodyMedium),
              )
            else
              for (final reply in _result!.replies) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            reply.handlerRoleLabel,
                            style: text.titleSmall,
                          ),
                          const Spacer(),
                          Text(
                            AppFormatters.fullDate(reply.createdAt),
                            style: text.bodySmall?.merge(AppTheme.tabular),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(reply.message, style: text.bodyMedium),
                    ],
                  ),
                ),
              ],
          ],
        ],
      ),
    );
  }

  Widget _buildTimeline(ConcernItem item) {
    final current = _stepIndex(item.status);
    final steps = [
      'Submitted',
      'Under review',
      item.status == ConcernStatus.forwarded
          ? 'Forwarded to department'
          : 'Escalated to Faculty Advisor',
      item.status == ConcernStatus.dismissed ? 'Dismissed' : 'Resolved',
    ];

    return Column(
      children: [
        for (int i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Icon(
                  i < current
                      ? Icons.check_circle
                      : i == current
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                  size: 20,
                  color: i == current
                      ? AppColors.primary
                      : i < current
                          ? AppColors.ink
                          : AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.md),
                Text(
                  steps[i],
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: i == current ? FontWeight.w600 : FontWeight.w400,
                    color:
                        i <= current ? AppColors.ink : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
