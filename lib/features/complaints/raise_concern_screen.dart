import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';

/// 4-step Anonymous Concern (Ovijog) flow:
/// 0: Intro -> 1: Route (Society vs Advisor only) -> 2: Details -> 3: One-time tracking code
class RaiseConcernScreen extends ConsumerStatefulWidget {
  const RaiseConcernScreen({super.key});

  @override
  ConsumerState<RaiseConcernScreen> createState() => _RaiseConcernScreenState();
}

class _RaiseConcernScreenState extends ConsumerState<RaiseConcernScreen> {
  int _step = 0;
  ConcernRoute _route = ConcernRoute.society;
  String _category = 'Academic';
  final _textCtrl = TextEditingController();
  bool _submitting = false;
  String? _trackingCode;

  static const _categories = [
    'Academic',
    'Harassment',
    'Facilities',
    'Society management',
    'Other',
  ];

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_textCtrl.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please write at least 10 characters.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final created = await ref.read(appRepositoryProvider).submitConcern(
            route: _route,
            category: _category,
            text: _textCtrl.text.trim(),
          );
      if (mounted) {
        setState(() {
          _trackingCode = created.trackingCode ?? '';
          _step = 3;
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
          const SnackBar(
            content: Text('Could not submit concern. Check your connection.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Raise a concern'),
        leading: _step == 3
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  if (_step > 0) {
                    setState(() => _step--);
                  } else {
                    context.pop();
                  }
                },
              ),
      ),
      body: SafeArea(
        child: switch (_step) {
          0 => _buildIntro(text),
          1 => _buildRouteStep(text),
          2 => _buildDetailsStep(text),
          _ => _buildConfirmation(text),
        },
      ),
    );
  }

  Widget _buildIntro(TextTheme text) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.lg),
          Text('Raise a concern', style: text.headlineLarge),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Your identity is never stored with this report. No user ID, email, or IP metadata is saved.',
            style: text.bodyLarge?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xl),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield_outlined, color: AppColors.ink),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Anonymous by design', style: text.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        'You receive a one-time tracking code to check status and read replies.',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => setState(() => _step = 1),
              child: const Text('Start'),
            ),
          ),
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
    );
  }

  Widget _buildRouteStep(TextTheme text) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Who should see this?', style: text.headlineMedium),
          const SizedBox(height: AppSpacing.lg),
          RadioGroup<ConcernRoute>(
            groupValue: _route,
            onChanged: (v) {
              if (v != null) setState(() => _route = v);
            },
            child: const Column(
              children: [
                RadioListTile<ConcernRoute>(
                  contentPadding: EdgeInsets.zero,
                  value: ConcernRoute.society,
                  activeColor: AppColors.primary,
                  title: Text('Society grievance'),
                  subtitle: Text(
                    'Read by the General Secretary and the Faculty Advisor.',
                  ),
                ),
                Divider(),
                RadioListTile<ConcernRoute>(
                  contentPadding: EdgeInsets.zero,
                  value: ConcernRoute.advisor,
                  activeColor: AppColors.primary,
                  title: Text('Faculty Advisor only'),
                  subtitle: Text(
                    'Use this if the concern involves the committee or GS.',
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => setState(() => _step = 2),
              child: const Text('Continue'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsStep(TextTheme text) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text('Category', style: text.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              RadioGroup<String>(
                groupValue: _category,
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
                child: Column(
                  children: _categories
                      .map(
                        (c) => RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(c),
                          value: c,
                          activeColor: AppColors.primary,
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('Details', style: text.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _textCtrl,
                maxLines: 6,
                maxLength: 2000,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText:
                      'Describe the concern clearly (at least 10 characters, Bangla or English)…',
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Submit anonymously'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConfirmation(TextTheme text) {
    final code = _trackingCode ?? '';
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.check_circle_outline,
            size: 56,
            color: AppColors.ink,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Concern submitted', style: text.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.pendingBg,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              'Save this tracking code now. Because your concern is strictly anonymous and only a cryptographic hash is stored, this code is shown once and cannot be recovered.',
              style: text.bodySmall?.copyWith(color: AppColors.pendingText),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    code,
                    style: AppTheme.mono(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Tracking code copied')),
                    );
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => context.pop(),
              child: const Text('Done'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                context.pushReplacement('/complaints/track', extra: code);
              },
              child: const Text('Check status now'),
            ),
          ),
        ],
      ),
    );
  }
}
