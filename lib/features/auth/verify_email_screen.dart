import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/data/demo_repository.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';

/// Blocks access to the app until the user verifies their email address.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  bool _checking = false;
  bool _resending = false;
  int _cooldownSeconds = 0;
  Timer? _timer;
  String? _statusMessage;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldownSeconds = 60);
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

  Future<void> _checkVerified() async {
    setState(() {
      _checking = true;
      _statusMessage = null;
    });
    try {
      final verified =
          await ref.read(repositoryProvider).reloadAndCheckEmailVerified();
      if (mounted && !verified) {
        setState(() {
          _statusMessage =
              'Email not verified yet. Open the link in your inbox (check spam) and try again.';
        });
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _statusMessage = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _resend() async {
    if (_cooldownSeconds > 0) return;
    setState(() {
      _resending = true;
      _statusMessage = null;
    });
    try {
      await ref.read(repositoryProvider).sendEmailVerification();
      _startCooldown();
      if (mounted) {
        setState(() => _statusMessage = 'Verification email sent.');
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _statusMessage = e.message);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final user = ref.watch(currentUserProvider).value;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Verify your email')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.mark_email_unread_outlined,
                  size: 56, color: AppColors.ink),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Check your inbox',
                style: text.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'We sent a verification link to ${user?.email ?? 'your email'}. Open the link to verify your account before continuing.',
                style: text.bodySmall,
                textAlign: TextAlign.center,
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: AppSpacing.lg),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    _statusMessage!,
                    style: text.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _checking ? null : _checkVerified,
                  child: _checking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text("I've verified my email"),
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
                        ? 'Resend in ${_cooldownSeconds}s'
                        : 'Resend verification email',
                  ),
                ),
              ),
              if (repo is DemoRepository && user != null) ...[
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => repo.markDemoEmailVerified(user.email),
                    style:
                        TextButton.styleFrom(foregroundColor: AppColors.primary),
                    child: const Text('Preview mode: simulate email verified'),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              TextButton(
                onPressed: () => repo.signOut(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
