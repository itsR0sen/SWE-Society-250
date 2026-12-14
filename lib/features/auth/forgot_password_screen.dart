import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';

/// Handles password reset via email OTP (`POST /auth/forgot-password` +
/// `POST /auth/reset-password` with `{ email, otp, newPassword }`).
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
  final _otpCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  bool _sending = false;
  bool _resetting = false;
  bool _emailSent = false;
  bool _showOtpForm = false;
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
    _otpCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendResetCode() async {
    if (!(_requestFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref
          .read(appRepositoryProvider)
          .forgotPassword(_emailCtrl.text.trim());
      if (mounted) {
        setState(() {
          _emailSent = true;
          _showOtpForm = true;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not send reset code. Try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmReset() async {
    if (!(_requestFormKey.currentState?.validate() ?? false)) return;
    if (!(_confirmFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _resetting = true;
      _error = null;
    });
    try {
      await ref.read(appRepositoryProvider).resetPassword(
            email: _emailCtrl.text.trim(),
            otp: _otpCtrl.text.trim(),
            newPassword: _newPassCtrl.text,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Password reset complete. Sign in with your new password.',
            ),
          ),
        );
        context.go('/auth');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not reset password. Check your code and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _resetting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
              'Enter your registered email address and we will send you a 6-digit code to reset your password.',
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
                    validator: (v) => AuthValidators.validateEmail(v),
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
                      onPressed: _sending ? null : _sendResetCode,
                      child: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Send reset code'),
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
                    Text('Reset code sent', style: text.titleSmall),
                    const SizedBox(height: 4),
                    Text(
                      'If an account exists for ${_emailCtrl.text.trim()}, a 6-digit password reset code has been sent. Check your inbox and spam folder.',
                      style: text.bodySmall,
                    ),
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
              onPressed: () => setState(() => _showOtpForm = !_showOtpForm),
              child: Text(
                _showOtpForm
                    ? 'Hide reset code form'
                    : 'Already have a reset code? Enter it here',
              ),
            ),
            if (_showOtpForm) ...[
              const SizedBox(height: AppSpacing.md),
              Form(
                key: _confirmFormKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _otpCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: AppTheme.mono(),
                      validator: AuthValidators.validateOtp,
                      decoration: const InputDecoration(
                        labelText: '6-digit reset code',
                        prefixIcon: Icon(Icons.key_outlined),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _newPassCtrl,
                      obscureText: _obscureNew,
                      validator: (v) => AuthValidators.validateNewPassword(
                        v,
                        email: _emailCtrl.text,
                      ),
                      decoration: InputDecoration(
                        labelText: 'New password',
                        helperText:
                            '10–128 characters with mixed character types.',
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
