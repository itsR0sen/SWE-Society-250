import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';

class VerifyOtpArgs {
  final String email;
  final int initialCooldown;

  const VerifyOtpArgs({
    required this.email,
    this.initialCooldown = 0,
  });
}

/// Verifies the user's email with a 6-digit OTP (`POST /api/v1/auth/verify-otp`)
/// and supports resending with a 60-second cooldown (`POST /api/v1/auth/resend-otp`).
class VerifyOtpScreen extends ConsumerStatefulWidget {
  final String? email;
  final int initialCooldown;

  const VerifyOtpScreen({
    super.key,
    this.email,
    this.initialCooldown = 0,
  });

  @override
  ConsumerState<VerifyOtpScreen> createState() => _VerifyOtpScreenState();
}

class _VerifyOtpScreenState extends ConsumerState<VerifyOtpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpCtrl = TextEditingController();

  bool _verifying = false;
  bool _resending = false;
  int _cooldownSeconds = 0;
  Timer? _timer;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCooldown > 0) {
      _startCooldown(widget.initialCooldown);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpCtrl.dispose();
    super.dispose();
  }

  String get _resolvedEmail {
    final direct = widget.email?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    final pending = ref.read(pendingVerificationEmailProvider) ?? '';
    if (pending.isNotEmpty) return pending;
    return ref.read(authProvider).value?.email ?? '';
  }

  void _startCooldown([int seconds = 60]) {
    _timer?.cancel();
    if (seconds <= 0) {
      setState(() => _cooldownSeconds = 0);
      return;
    }
    setState(() => _cooldownSeconds = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        t.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _verify() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _resolvedEmail;
    if (email.isEmpty) {
      context.go('/auth');
      return;
    }
    setState(() {
      _verifying = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await ref.read(authProvider.notifier).verifyOtp(
            email: email,
            otp: _otpCtrl.text.trim(),
          );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = e.message;
          _isError = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Could not verify code. Please try again.';
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _resend() async {
    if (_cooldownSeconds > 0 || _resending) return;
    final email = _resolvedEmail;
    if (email.isEmpty) return;

    setState(() {
      _resending = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final cooldown = await ref.read(appRepositoryProvider).resendOtp(
            email: email,
            purpose: 'signup_verify',
          );
      _startCooldown(cooldown > 0 ? cooldown : 60);
      if (mounted) {
        setState(() {
          _statusMessage = 'A new 6-digit verification code was sent to $email.';
          _isError = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = e.message;
          _isError = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Could not resend verification code.';
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _useAnotherEmail() async {
    ref.read(pendingVerificationEmailProvider.notifier).setEmail(null);
    if (ref.read(authProvider).value != null) {
      await ref.read(authProvider.notifier).logout();
    }
    if (mounted) {
      context.go('/auth');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingEmail = ref.watch(pendingVerificationEmailProvider);
    final authEmail = ref.watch(authProvider).value?.email;
    final email = widget.email ?? pendingEmail ?? authEmail ?? '';
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Verify your email')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            const SizedBox(height: AppSpacing.lg),
            const Icon(
              Icons.mark_email_unread_outlined,
              size: 56,
              color: AppColors.ink,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Enter verification code',
              style: text.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              email.isNotEmpty
                  ? 'We sent a 6-digit code to $email. It expires in 10 minutes.'
                  : 'Enter the 6-digit verification code sent to your email.',
              style: text.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            Form(
              key: _formKey,
              child: TextFormField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                autofocus: true,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTheme.mono(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                ),
                validator: AuthValidators.validateOtp,
                onFieldSubmitted: (_) => _verifying ? null : _verify(),
                decoration: const InputDecoration(
                  labelText: '6-digit code',
                  hintText: '000000',
                  counterText: '',
                ),
              ),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: _isError ? AppColors.pendingBg : AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  _statusMessage!,
                  style: text.bodySmall?.copyWith(
                    color: _isError ? AppColors.pendingText : AppColors.ink,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _verifying ? null : _verify,
                child: _verifying
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Verify email'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed:
                    _resending || _cooldownSeconds > 0 ? null : _resend,
                child: Text(
                  _cooldownSeconds > 0
                      ? 'Resend code in ${_cooldownSeconds}s'
                      : 'Resend verification code',
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextButton(
              onPressed: _verifying ? null : _useAnotherEmail,
              child: const Text('Use a different email'),
            ),
          ],
        ),
      ),
    );
  }
}
