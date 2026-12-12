import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/swe_wordmark.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _signIn({required bool asAlumni}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(repositoryProvider).signInWithGoogle(asAlumni: asAlumni);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Sign-in could not be completed. Try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showGuidelines() {
    showModalBottomSheet(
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
    final repo = ref.watch(repositoryProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSpacing.xl),
              const SweWordmark(height: 36),
              const SizedBox(height: AppSpacing.sm),
              Text('SUST SWE Society', style: text.bodySmall),
              const Spacer(),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Department of Software Engineering',
                      style: text.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Shahjalal University of Science and Technology, Sylhet',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Text('Your department, in one place', style: text.headlineMedium),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Feed, people, events, academic calendar, and alumni — verified for SUST SWE.',
                style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
              if (repo.isDemoMode) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    'Local preview mode: Firebase is not configured yet. Sign in to explore with sample data.',
                    style: text.bodySmall,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    const Icon(Icons.warning_amber_outlined,
                        size: 18, color: AppColors.ink),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(_error!, style: text.bodySmall)),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _loading ? null : () => _signIn(asAlumni: false),
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Continue with SUST email'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: _loading ? null : () => _signIn(asAlumni: true),
                  child: const Text("I'm an alumnus"),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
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
      ),
    );
  }
}
