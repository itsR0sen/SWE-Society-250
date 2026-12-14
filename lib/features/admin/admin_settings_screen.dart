import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/step_up_dialog.dart';

class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  ConsumerState<AdminSettingsScreen> createState() =>
      _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _studentDomainCtrl = TextEditingController();
  final _studentDeptCtrl = TextEditingController();
  final _minYearCtrl = TextEditingController();
  final _rollMinCtrl = TextEditingController();
  final _rollMaxCtrl = TextEditingController();
  final _facultyDomainCtrl = TextEditingController();
  final _facultyDeptsCtrl = TextEditingController();
  final _feeCtrl = TextEditingController();
  final _overdueDaysCtrl = TextEditingController();

  bool _initialized = false;
  bool _saving = false;
  String? _error;

  void _populate(PublicSettings s) {
    if (_initialized) return;
    _initialized = true;
    _studentDomainCtrl.text = s.studentEmailDomain;
    _studentDeptCtrl.text = s.studentDeptCode;
    _minYearCtrl.text = '${s.minSessionYear}';
    _rollMinCtrl.text = '${s.rollMin}';
    _rollMaxCtrl.text = '${s.rollMax}';
    _facultyDomainCtrl.text = s.facultyEmailDomain;
    _facultyDeptsCtrl.text = s.facultyDeptCodes.join(', ');
    _feeCtrl.text = '${s.membershipFeeBdt}';
    _overdueDaysCtrl.text = '${s.concernOverdueDays}';
  }

  @override
  void dispose() {
    _studentDomainCtrl.dispose();
    _studentDeptCtrl.dispose();
    _minYearCtrl.dispose();
    _rollMinCtrl.dispose();
    _rollMaxCtrl.dispose();
    _facultyDomainCtrl.dispose();
    _facultyDeptsCtrl.dispose();
    _feeCtrl.dispose();
    _overdueDaysCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final stepUpToken = await showStepUpDialog(
      context,
      ref,
      title: 'Authorize settings update',
      subtitle:
          'Enter your password to update institutional identity and society rules.',
    );
    if (stepUpToken == null || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final facultyDepts = _facultyDeptsCtrl.text
          .split(',')
          .map((e) => e.trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toList();

      await ref.read(publicSettingsProvider.notifier).updateIdentitySettings(
            studentEmailDomain: _studentDomainCtrl.text.trim(),
            studentDeptCode: _studentDeptCtrl.text.trim(),
            minSessionYear: int.parse(_minYearCtrl.text.trim()),
            rollMin: int.parse(_rollMinCtrl.text.trim()),
            rollMax: int.parse(_rollMaxCtrl.text.trim()),
            facultyEmailDomain: _facultyDomainCtrl.text.trim(),
            facultyDeptCodes: facultyDepts,
            membershipFeeBdt: int.parse(_feeCtrl.text.trim()),
            concernOverdueDays: int.parse(_overdueDaysCtrl.text.trim()),
            stepUpToken: stepUpToken,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Identity & society settings updated.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not update settings. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _intValidator(String? v, {int min = 1, int? max}) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null || n < min || (max != null && n > max)) {
      return max != null
          ? 'Enter an integer between $min and $max.'
          : 'Enter an integer >= $min.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).value;
    if (me == null || !me.isPrimaryAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Identity settings')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'Primary Admin (GS) access required',
        ),
      );
    }

    final settingsAsync = ref.watch(publicSettingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Identity & society settings')),
      body: settingsAsync.when(
        loading: () => const SkeletonList(count: 3),
        error: (err, _) => ErrorRetryView(
          title: 'Could not load settings',
          subtitle: err is ApiException ? err.message : null,
          onRetry: () => ref.read(publicSettingsProvider.notifier).refresh(),
        ),
        data: (settings) {
          _populate(settings);
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Text(
                  'Student email & roll rules',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _studentDomainCtrl,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: const InputDecoration(
                    labelText: 'Student email domain',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _studentDeptCtrl,
                  validator: (v) => (v == null || v.trim().length != 3)
                      ? 'Enter 3-digit department code'
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Student department code',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _minYearCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) => _intValidator(v, min: 2000),
                  decoration: const InputDecoration(
                    labelText: 'Minimum session year',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _rollMinCtrl,
                        keyboardType: TextInputType.number,
                        validator: (v) => _intValidator(v, min: 1, max: 999),
                        decoration: const InputDecoration(labelText: 'Roll min'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: TextFormField(
                        controller: _rollMaxCtrl,
                        keyboardType: TextInputType.number,
                        validator: (v) => _intValidator(v, min: 1, max: 999),
                        decoration: const InputDecoration(labelText: 'Roll max'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                const Divider(),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Faculty & society settings',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _facultyDomainCtrl,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: const InputDecoration(
                    labelText: 'Faculty email domain',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _facultyDeptsCtrl,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: const InputDecoration(
                    labelText: 'Allowed faculty dept codes (comma-separated)',
                    hintText: 'swe, iict, cse',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _feeCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) => _intValidator(v, min: 1),
                  decoration: const InputDecoration(
                    labelText: 'Membership fee (BDT)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _overdueDaysCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) => _intValidator(v, min: 1),
                  decoration: const InputDecoration(
                    labelText: 'Concern overdue threshold (days)',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.pendingBg,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      _error!,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.pendingText),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Save settings'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
