import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';

/// Session overview, password change (with re-authentication), and sign out.
class AccountSecurityScreen extends ConsumerStatefulWidget {
  const AccountSecurityScreen({super.key});

  @override
  ConsumerState<AccountSecurityScreen> createState() =>
      _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends ConsumerState<AccountSecurityScreen> {
  final _passFormKey = GlobalKey<FormState>();
  final _currentPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _changingPass = false;
  bool _refreshing = false;
  String? _passError;

  @override
  void dispose() {
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (!(_passFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _changingPass = true;
      _passError = null;
    });
    try {
      await ref.read(repositoryProvider).changePassword(
            currentPassword: _currentPassCtrl.text,
            newPassword: _newPassCtrl.text,
          );
      _currentPassCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password updated successfully.')),
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _passError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _passError = 'Could not update password. Try again.');
      }
    } finally {
      if (mounted) setState(() => _changingPass = false);
    }
  }

  Future<void> _refreshSession() async {
    setState(() => _refreshing = true);
    try {
      await ref.read(repositoryProvider).refreshSession();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Session refreshed.')),
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final repo = ref.watch(repositoryProvider);
    final text = Theme.of(context).textTheme;

    if (user == null) {
      return const Scaffold(body: SizedBox.shrink());
    }

    final isPasswordAccount = user.authProvider == 'password';

    return Scaffold(
      appBar: AppBar(title: const Text('Account & security')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Session details', style: text.titleMedium),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              children: [
                _InfoRow(label: 'Email', value: user.email),
                const Divider(),
                _InfoRow(
                  label: 'Verification',
                  value: user.emailVerified ? 'Verified' : 'Not verified',
                ),
                const Divider(),
                _InfoRow(
                  label: 'Sign-in method',
                  value: isPasswordAccount ? 'Email & Password' : 'Google',
                ),
                const Divider(),
                _InfoRow(
                  label: 'Access role',
                  value: user.role.name.toUpperCase(),
                ),
                if (user.lastSignInAt != null) ...[
                  const Divider(),
                  _InfoRow(
                    label: 'Last sign-in',
                    value: AppFormatters.fullDate(user.lastSignInAt!),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _refreshing ? null : _refreshSession,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(_refreshing ? 'Refreshing…' : 'Refresh session token'),
            ),
          ),
          if (isPasswordAccount) ...[
            const SizedBox(height: AppSpacing.xl),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Change password', style: text.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Enter your current password to verify your identity before setting a new password.',
              style: text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Form(
              key: _passFormKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _currentPassCtrl,
                    obscureText: _obscureCurrent,
                    validator: AuthValidators.validateLoginPassword,
                    decoration: InputDecoration(
                      labelText: 'Current password',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureCurrent
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _obscureCurrent = !_obscureCurrent),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _newPassCtrl,
                    obscureText: _obscureNew,
                    validator: AuthValidators.validateNewPassword,
                    decoration: InputDecoration(
                      labelText: 'New password',
                      helperText:
                          'Min 8 characters with uppercase, lowercase, and a number.',
                      prefixIcon: const Icon(Icons.lock_reset_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureNew
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _obscureNew = !_obscureNew),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _confirmPassCtrl,
                    obscureText: _obscureNew,
                    validator: (v) => AuthValidators.validateConfirmPassword(
                      v,
                      _newPassCtrl.text,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Confirm new password',
                      prefixIcon: Icon(Icons.lock_reset_outlined),
                    ),
                  ),
                  if (_passError != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.pendingBg,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        _passError!,
                        style: text.bodySmall
                            ?.copyWith(color: AppColors.pendingText),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _changingPass ? null : _changePassword,
                      child: _changingPass
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Update password'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          const Divider(),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                final ok = await showConfirmDialog(
                  context,
                  title: 'Sign out',
                  message: 'Sign out from this device?',
                  confirmLabel: 'Sign out',
                );
                if (ok) await repo.signOut();
              },
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Sign out'),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 116,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.merge(AppTheme.tabular),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
