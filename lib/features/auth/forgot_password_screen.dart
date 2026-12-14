import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/data/api_repository.dart';
import '../../core/data/demo_repository.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';

/// Handles both sending a password reset email and confirming a reset code in-app.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  final String? initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _requestFormKey = GlobalKey<FormState>();
  final _confirmFormKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  bool _sending = false;
  bool _resetting = false;
  bool _emailSent = false;
  bool _showCodeForm = false;
  bool _obscureNew = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      _emailCtrl.text = widget.initialEmail!;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendResetEmail() async {
    if (!(_requestFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .sendPasswordResetEmail(_emailCtrl.text.trim());
      if (mounted) {
        setState(() => _emailSent = true);
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not send reset email. Try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmReset() async {
    if (!(_confirmFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _resetting = true;
      _error = null;
    });
    try {
      await ref.read(repositoryProvider).confirmPasswordReset(
            code: _codeCtrl.text.trim(),
            newPassword: _newPassCtrl.text,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password reset complete. Sign in with your new password.'),
          ),
        );
        context.go('/login');
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not reset password. Check your code.');
      }
    } finally {
      if (mounted) setState(() => _resetting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Text('Forgot your password?', style: text.headlineLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Enter your registered email address and we will send you a link to reset your password.',
              style: text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xl),
            Form(
              key: _requestFormKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    validator: AuthValidators.validateEmail,
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      hintText: 'you@student.sust.edu',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _sending ? null : _sendResetEmail,
                      child: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Send reset link'),
                    ),
                  ),
                ],
              ),
            ),
            if (_emailSent) ...[
              const SizedBox(height: AppSpacing.lg),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reset link sent', style: text.titleSmall),
                    const SizedBox(height: 4),
                    Text(
                      'If an account exists for ${_emailCtrl.text.trim()}, a password reset email is on its way. Check your inbox and spam folder.',
                      style: text.bodySmall,
                    ),
                    if ((repo is DemoRepository &&
                            repo.lastDemoResetCode != null) ||
                        (repo is ApiRepository &&
                            repo.lastDemoResetCode != null)) ...[
                      const SizedBox(height: AppSpacing.sm),
                      SelectableText(
                        'Demo reset code (no SMTP): ${repo is DemoRepository ? repo.lastDemoResetCode : (repo as ApiRepository).lastDemoResetCode}',
                        style: text.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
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
                  style: text.bodySmall?.copyWith(color: AppColors.pendingText),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => setState(() => _showCodeForm = !_showCodeForm),
              child: Text(
                _showCodeForm
                    ? 'Hide reset code form'
                    : 'Already have a reset code? Enter it here',
              ),
            ),
            if (_showCodeForm) ...[
              const SizedBox(height: AppSpacing.md),
              Form(
                key: _confirmFormKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _codeCtrl,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter the reset code from your email.'
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Reset code',
                        prefixIcon: Icon(Icons.key_outlined),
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
                        prefixIcon: const Icon(Icons.lock_outline),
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
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _resetting ? null : _confirmReset,
                        child: _resetting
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
          ],
        ),
      ),
    );
  }
}
