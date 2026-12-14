import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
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
  ComplaintItem? _result;
  bool _loading = false;
  bool _searched = false;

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
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _loading = true;
      _searched = true;
    });
    try {
      final item = await ref.read(repositoryProvider).trackComplaint(code);
      if (mounted) setState(() => _result = item);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _stepIndex(ComplaintStatus s) => switch (s) {
        ComplaintStatus.submitted => 0,
        ComplaintStatus.underReview => 1,
        ComplaintStatus.escalated || ComplaintStatus.forwarded => 2,
        ComplaintStatus.resolved || ComplaintStatus.dismissed => 3,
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
            style: const TextStyle(fontFamily: 'monospace'),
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
                  _result!.trackingCode,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                ComplaintStatusChip(status: _result!.status),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${_result!.category} · ${_result!.route == ComplaintRoute.advisor ? 'Faculty Advisor only' : 'Society grievance'} · ${AppFormatters.fullDate(_result!.createdAt)}',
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
            Text('Response from handler', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(
                _result!.response.isEmpty
                    ? 'No response posted yet.'
                    : _result!.response,
                style: text.bodyMedium,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeline(ComplaintItem item) {
    final current = _stepIndex(item.status);
    final steps = [
      'Submitted',
      'Under review',
      item.status == ComplaintStatus.forwarded
          ? 'Forwarded to department'
          : 'Escalated to Faculty Advisor',
      item.status == ComplaintStatus.dismissed ? 'Dismissed' : 'Resolved',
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
                    color: i <= current ? AppColors.ink : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
