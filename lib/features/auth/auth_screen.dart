import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/widgets/swe_wordmark.dart';
import 'verify_otp_screen.dart';

/// Unified email-first authentication screen (`POST /api/v1/auth/identify` ->
/// dynamically transitions to Login, Signup, or Verify OTP).
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _emailFormKey = GlobalKey<FormState>();
  final _loginFormKey = GlobalKey<FormState>();
  final _signupFormKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  AuthIdentifyResult? _identified;
  bool _loading = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _resetToEmailStep() {
    setState(() {
      _identified = null;
      _error = null;
      _passwordCtrl.clear();
      _confirmCtrl.clear();
      _nameCtrl.clear();
    });
  }

  Future<void> _identify() async {
    if (!(_emailFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(authProvider.notifier)
          .identifyEmail(_emailCtrl.text.trim());
      if (!mounted) return;

      if (result.action == AuthIdentifyAction.resendOtp) {
        ref
            .read(pendingVerificationEmailProvider.notifier)
            .setEmail(result.email);
        context.go(
          '/verify-otp',
          extra: VerifyOtpArgs(
            email: result.email,
            initialCooldown: result.cooldownSecRemaining,
          ),
        );
        return;
      }

      setState(() {
        _identified = result;
        _emailCtrl.text = result.email;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not verify email. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitLogin() async {
    final identified = _identified;
    if (identified == null) return;
    if (!(_loginFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await ref.read(authProvider.notifier).login(
            email: identified.email,
            password: _passwordCtrl.text,
          );
      if (!mounted) return;
      if (!user.emailVerified) {
        context.go(
          '/verify-otp',
          extra: VerifyOtpArgs(email: user.email, initialCooldown: 60),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not sign in. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitSignup() async {
    final identified = _identified;
    if (identified == null) return;
    if (!(_signupFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await ref.read(authProvider.notifier).signUp(
            email: identified.email,
            password: _passwordCtrl.text,
            fullName: _nameCtrl.text.trim(),
          );
      if (!mounted) return;
      if (user == null || !user.emailVerified) {
        context.go(
          '/verify-otp',
          extra: VerifyOtpArgs(email: identified.email, initialCooldown: 60),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not create account. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showGuidelines() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Community guidelines',
              style: Theme.of(ctx).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            const Text(
              '1. Keep posts relevant to SUST SWE academics, events, careers, and community.\n'
              '2. Member posts are reviewed by a society moderator before going live.\n'
              '3. Respectful comments only. Report anything abusive or off-topic.\n'
              '4. Anonymous concerns are strictly confidential and reviewed by the GS and Faculty Advisor.',
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Got it'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(publicSettingsProvider).value ?? const PublicSettings.defaults();
    final text = Theme.of(context).textTheme;
    final identified = _identified;

    return PopScope(
      canPop: identified == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && identified != null && !_loading) {
          _resetToEmailStep();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: identified != null
            ? AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _loading ? null : _resetToEmailStep,
                ),
                title: Text(
                  identified.action == AuthIdentifyAction.login
                      ? 'Sign in'
                      : 'Create account',
                ),
              )
            : null,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (identified == null)
                        Container(
                          width: double.infinity,
                          color: AppColors.background,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xl,
                            vertical: AppSpacing.xxl,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SweLogo(height: 84),
                              const SizedBox(height: AppSpacing.lg),
                              Text(
                                'Department of Software Engineering',
                                style: text.titleSmall,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Shahjalal University of Science and Technology, Sylhet',
                                style: text.bodySmall,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      if (identified == null) const Divider(),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: identified == null
                              ? _buildEmailStep(text, settings)
                              : identified.action == AuthIdentifyAction.login
                                  ? _buildLoginStep(text, identified)
                                  : _buildSignupStep(text, identified),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmailStep(TextTheme text, PublicSettings settings) {
    return Form(
      key: _emailFormKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your department, in one place', style: text.headlineMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Enter your email to sign in or create your SUST SWE Society account.',
              style: text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xl),
            TextFormField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              validator: (v) => AuthValidators.validateEmail(v, settings),
              onFieldSubmitted: (_) => _loading ? null : _identify(),
              decoration: InputDecoration(
                labelText: 'Email address',
                hintText: '2023${settings.studentDeptCode}042@${settings.studentEmailDomain}',
                prefixIcon: const Icon(Icons.email_outlined),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppColors.divider),
              ),
              child: Text(
                '• Students: YYYY${settings.studentDeptCode}RRR@${settings.studentEmailDomain}\n'
                '• Faculty: name-dept@${settings.facultyEmailDomain}\n'
                '• Alumni: personal or work email (verified by moderators)',
                style: text.bodySmall,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              _ErrorBanner(message: _error!),
            ],
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: _loading ? null : _identify,
              child: _loading
                  ? const _ButtonSpinner()
                  : const Text('Continue'),
            ),
            const SizedBox(height: AppSpacing.xl),
            Center(
              child: Wrap(
                alignment: WrapAlignment.center,
                children: [
                  Text(
                    'By continuing you agree to the ',
                    style: text.bodySmall,
                  ),
                  GestureDetector(
                    onTap: _showGuidelines,
                    child: Text(
                      'community guidelines',
                      style: text.bodySmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginStep(TextTheme text, AuthIdentifyResult identified) {
    return Form(
      key: _loginFormKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _IdentifiedEmailChip(
              email: identified.email,
              kind: identified.kind,
              onChange: _loading ? null : _resetToEmailStep,
            ),
            const SizedBox(height: AppSpacing.xl),
            Text('Welcome back', style: text.headlineLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Enter your password to sign in.',
              style: text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            TextFormField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              autofocus: true,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              validator: AuthValidators.validateLoginPassword,
              onFieldSubmitted: (_) => _loading ? null : _submitLogin(),
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _loading
                    ? null
                    : () => context.push(
                          '/forgot-password',
                          extra: identified.email,
                        ),
                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                child: const Text('Forgot password?'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              _ErrorBanner(message: _error!),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: _loading ? null : _submitLogin,
              child: _loading ? const _ButtonSpinner() : const Text('Sign in'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSignupStep(TextTheme text, AuthIdentifyResult identified) {
    final strength = AuthValidators.passwordStrengthFeedback(
      _passwordCtrl.text,
      email: identified.email,
      name: _nameCtrl.text,
    );

    return Form(
      key: _signupFormKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _IdentifiedEmailChip(
              email: identified.email,
              kind: identified.kind,
              onChange: _loading ? null : _resetToEmailStep,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Create your account', style: text.headlineLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'We will send a 6-digit verification code to your email.',
              style: text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            if (identified.kind == PersonKind.student &&
                identified.derivedRegNo != null)
              _InfoNote(
                text:
                    'Student Reg No: ${identified.derivedRegNo} · Batch ${identified.derivedSession ?? ''}',
              )
            else if (identified.kind == PersonKind.faculty &&
                identified.derivedDeptCode != null)
              _InfoNote(
                text:
                    'Faculty Department: ${identified.derivedDeptCode!.toUpperCase()} · Instant activation after email verification',
              )
            else
              const _InfoNote(
                text:
                    'Alumni accounts require moderator verification after email confirmation and onboarding.',
              ),
            const SizedBox(height: AppSpacing.lg),
            TextFormField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: AuthValidators.validateName,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Full name',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              onChanged: (_) => setState(() {}),
              validator: (v) => AuthValidators.validateNewPassword(
                v,
                email: identified.email,
                name: _nameCtrl.text,
              ),
              decoration: InputDecoration(
                labelText: 'Password',
                helperText: '10–128 characters. Avoid common words or your name.',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            if (_passwordCtrl.text.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              _PasswordStrengthBar(strength: strength),
            ],
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _confirmCtrl,
              obscureText: _obscureConfirm,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) =>
                  AuthValidators.validateConfirmPassword(v, _passwordCtrl.text),
              onFieldSubmitted: (_) => _loading ? null : _submitSignup(),
              decoration: InputDecoration(
                labelText: 'Confirm password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscureConfirm ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              _ErrorBanner(message: _error!),
            ],
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: _loading ? null : _submitSignup,
              child: _loading
                  ? const _ButtonSpinner()
                  : const Text('Create account'),
            ),
          ],
        ),
      ),
    );
  }
}

class _IdentifiedEmailChip extends StatelessWidget {
  final String email;
  final PersonKind kind;
  final VoidCallback? onChange;

  const _IdentifiedEmailChip({
    required this.email,
    required this.kind,
    this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              kind.label,
              style: text.labelMedium,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              email,
              style: text.bodyMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: onChange,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              minimumSize: const Size(44, 36),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  final String text;
  const _InfoNote({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w500,
            ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.pendingBg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_outlined,
            size: 18,
            color: AppColors.pendingText,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.pendingText),
            ),
          ),
        ],
      ),
    );
  }
}

class _PasswordStrengthBar extends StatelessWidget {
  final PasswordStrength strength;
  const _PasswordStrengthBar({required this.strength});

  @override
  Widget build(BuildContext context) {
    final color = switch (strength.level) {
      PasswordStrengthLevel.weak => AppColors.pendingText,
      PasswordStrengthLevel.fair => AppColors.textSecondary,
      PasswordStrengthLevel.good ||
      PasswordStrengthLevel.strong =>
        AppColors.ink,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.full),
                child: LinearProgressIndicator(
                  value: strength.progress,
                  minHeight: 4,
                  backgroundColor: AppColors.surface2,
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              strength.label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        if (strength.hint != null) ...[
          const SizedBox(height: 4),
          Text(strength.hint!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: Colors.white,
      ),
    );
  }
}
