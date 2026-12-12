import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_utils.dart';
import '../../core/widgets/common_widgets.dart';

class RaiseConcernScreen extends ConsumerStatefulWidget {
  const RaiseConcernScreen({super.key});
  @override
  ConsumerState<RaiseConcernScreen> createState() => _RaiseConcernScreenState();
}

class _RaiseConcernScreenState extends ConsumerState<RaiseConcernScreen> {
  int _step = 0;
  var _route = ComplaintRoute.society;
  var _category = 'Academic';
  final _text = TextEditingController();
  bool _busy = false;
  String? _code;

  static const _cats = ['Academic', 'Harassment', 'Facilities', 'Society management', 'Other'];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_text.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please write at least 10 characters.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final code = await ref.read(repositoryProvider).submitAnonymousComplaint(route: _route, category: _category, text: _text.text);
      if (mounted) setState(() { _code = code; _step = 3; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Raise a concern'),
        leading: _step == 3 ? null : IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => _step > 0 ? setState(() => _step--) : context.pop()),
      ),
      body: SafeArea(
        child: switch (_step) {
          0 => Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: AppSpacing.lg),
                  Text('Raise a concern', style: text.headlineLarge),
                  const SizedBox(height: AppSpacing.md),
                  Text('Your identity is never stored with this report. Only the grievance handler can read it.', style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: AppSpacing.xl),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Row(
                      children: [
                        const Icon(Icons.shield_outlined),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Anonymous by design', style: text.titleSmall),
                              Text('You receive a private tracking code to check status and replies.', style: text.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: () => setState(() => _step = 1), child: const Text('Start'))),
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => context.push('/complaints/track'),
                      style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                      child: const Text('Track an existing concern'),
                    ),
                  ),
                ],
              ),
            ),
          1 => Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Who should see this?', style: text.headlineMedium),
                  const SizedBox(height: AppSpacing.lg),
                  RadioGroup<ComplaintRoute>(
                    groupValue: _route,
                    onChanged: (v) => setState(() => _route = v ?? _route),
                    child: const Column(
                      children: [
                        RadioListTile(
                          contentPadding: EdgeInsets.zero,
                          value: ComplaintRoute.society,
                          activeColor: AppColors.primary,
                          title: Text('Society grievance'),
                          subtitle: Text('Read by the General Secretary and the Faculty Advisor.'),
                        ),
                        Divider(),
                        RadioListTile(
                          contentPadding: EdgeInsets.zero,
                          value: ComplaintRoute.advisor,
                          activeColor: AppColors.primary,
                          title: Text('Faculty Advisor only'),
                          subtitle: Text('Use this if the concern involves the committee or GS.'),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: () => setState(() => _step = 2), child: const Text('Continue'))),
                ],
              ),
            ),
          2 => Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      Text('Category', style: text.titleMedium),
                      RadioGroup<String>(
                        groupValue: _category,
                        onChanged: (v) => setState(() => _category = v ?? _category),
                        child: Column(children: [for (final c in _cats) RadioListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text(c), value: c, activeColor: AppColors.primary)]),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text('Details', style: text.titleMedium),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _text,
                        maxLines: 6,
                        maxLength: 1000,
                        decoration: const InputDecoration(hintText: 'Describe the concern clearly (Bangla or English)…'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _submit, child: const Text('Submit anonymously'))),
                ),
              ],
            ),
          _ => Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.check_circle_outline, size: 56),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Concern submitted', style: text.headlineMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text("Save this code to check status. We can't recover it for you.", style: text.bodySmall, textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.xl),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Row(
                      children: [
                        Expanded(child: SelectableText(_code ?? '', style: AppTheme.mono(20, FontWeight.w700))),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _code ?? ''));
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tracking code copied')));
                          },
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Copy'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: () => context.pop(), child: const Text('Done'))),
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(onPressed: () => context.pushReplacement('/complaints/track', extra: _code), child: const Text('Check status now')),
                  ),
                ],
              ),
            ),
        },
      ),
    );
  }
}

class TrackConcernScreen extends ConsumerStatefulWidget {
  final String? initialCode;
  const TrackConcernScreen({super.key, this.initialCode});
  @override
  ConsumerState<TrackConcernScreen> createState() => _TrackConcernScreenState();
}

class _TrackConcernScreenState extends ConsumerState<TrackConcernScreen> {
  final _ctrl = TextEditingController();
  ComplaintItem? _res;
  bool _loading = false, _searched = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null && widget.initialCode!.isNotEmpty) {
      _ctrl.text = widget.initialCode!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (_ctrl.text.trim().isEmpty) return;
    setState(() { _loading = true; _searched = true; });
    try {
      final item = await ref.read(repositoryProvider).trackComplaint(_ctrl.text);
      if (mounted) setState(() => _res = item);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _idx(ComplaintStatus s) => switch (s) {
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
            controller: _ctrl,
            textCapitalization: TextCapitalization.characters,
            style: AppTheme.mono(),
            decoration: const InputDecoration(labelText: 'Tracking code', hintText: 'SWE-7K4P-92QX'),
            onSubmitted: (_) => _lookup(),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _loading ? null : _lookup, child: const Text('Check status'))),
          const SizedBox(height: AppSpacing.xl),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_searched && _res == null)
            const EmptyStateView(icon: Icons.search_off, title: 'No concern found', subtitle: 'Check the code and try again.')
          else if (_res != null) ...[
            Row(
              children: [
                Text(_res!.trackingCode, style: AppTheme.mono(16, FontWeight.w700)),
                const Spacer(),
                StatusChip(label: _res!.status.label, pending: _res!.status == ComplaintStatus.submitted || _res!.status == ComplaintStatus.underReview, dark: _res!.status == ComplaintStatus.escalated),
              ],
            ),
            Text('${_res!.category} · ${_res!.route == ComplaintRoute.advisor ? 'Faculty Advisor only' : 'Society grievance'} · ${AppUtils.fullDate(_res!.createdAt)}', style: text.bodySmall?.merge(AppTheme.tabular)),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Status timeline', style: text.titleMedium),
            const SizedBox(height: AppSpacing.md),
            for (final (i, label) in [
              (0, 'Submitted'),
              (1, 'Under review'),
              (2, _res!.status == ComplaintStatus.forwarded ? 'Forwarded to department' : 'Escalated to Faculty Advisor'),
              (3, _res!.status == ComplaintStatus.dismissed ? 'Dismissed' : 'Resolved'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Icon(
                      i < _idx(_res!.status) ? Icons.check_circle : i == _idx(_res!.status) ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                      size: 20,
                      color: i == _idx(_res!.status) ? AppColors.primary : i < _idx(_res!.status) ? AppColors.ink : AppColors.textSecondary,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text(label, style: TextStyle(fontSize: 15, fontWeight: i == _idx(_res!.status) ? FontWeight.w600 : FontWeight.w400)),
                  ],
                ),
              ),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Response from handler', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Text(_res!.response.isEmpty ? 'No response posted yet.' : _res!.response),
            ),
          ],
        ],
      ),
    );
  }
}
