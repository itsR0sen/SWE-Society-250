import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';

class PendingApprovalScreen extends ConsumerStatefulWidget {
  const PendingApprovalScreen({super.key});

  @override
  ConsumerState<PendingApprovalScreen> createState() =>
      _PendingApprovalScreenState();
}

class _PendingApprovalScreenState extends ConsumerState<PendingApprovalScreen> {
  bool _refreshing = false;
  String? _statusMessage;

  Future<void> _refreshStatus() async {
    setState(() {
      _refreshing = true;
      _statusMessage = null;
    });
    try {
      final user = await ref.read(authProvider.notifier).refreshUser();
      if (mounted && user != null && user.isPendingApproval) {
        setState(() {
          _statusMessage =
              'Your account is still awaiting moderator approval.';
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _statusMessage = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not check status. Try again.');
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).value;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.schedule, size: 48, color: AppColors.ink),
              const SizedBox(height: AppSpacing.lg),
              Text(
                "We're verifying your account",
                style: text.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'A society moderator or admin verifies alumni accounts using your registration number (${user?.regNo ?? '—'}) and batch (${user?.session ?? '—'}). Usually done within 24 hours.',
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
                  onPressed: _refreshing ? null : _refreshStatus,
                  child: _refreshing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Refresh status'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _refreshing
                      ? null
                      : () => ref.read(authProvider.notifier).logout(),
                  child: const Text('Sign out'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
