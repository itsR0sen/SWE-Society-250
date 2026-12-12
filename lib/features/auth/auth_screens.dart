import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/swe_wordmark.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});
  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _signIn(bool asAlumni) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(repositoryProvider).signInWithGoogle(asAlumni: asAlumni);
    } catch (_) {
      if (mounted) setState(() => _error = 'Sign-in could not be completed. Try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSpacing.xl),
              const SweWordmark(height: 32),
              const SizedBox(height: AppSpacing.sm),
              Text('SUST SWE Society', style: text.bodySmall),
              const Spacer(),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Department of Software Engineering', style: text.titleSmall),
                    const SizedBox(height: AppSpacing.xs),
                    Text('Shahjalal University of Science and Technology, Sylhet', style: text.bodySmall),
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
                    color: AppColors.surfaceSubtle,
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
                    const Icon(Icons.warning_amber_outlined, size: 18, color: AppColors.ink),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(_error!, style: text.bodySmall)),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _loading ? null : () => _signIn(false),
                  child: _loading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Continue with SUST email'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: TextButton(onPressed: _loading ? null : () => _signIn(true), child: const Text("I'm an alumnus")),
              ),
              const SizedBox(height: AppSpacing.md),
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    Text('By continuing you agree to the ', style: text.bodySmall),
                    GestureDetector(
                      onTap: () => showAppSheet(
                        context,
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Community guidelines', style: text.headlineMedium),
                            const SizedBox(height: AppSpacing.md),
                            const Text(
                              '1. Keep posts relevant to SUST SWE academics, events, and careers.\n'
                              '2. Member posts are reviewed by a moderator before going live.\n'
                              '3. Respectful comments only. Report anything off-topic or abusive.\n'
                              '4. Anonymous concerns are confidential and reviewed by the GS and Faculty Advisor.',
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Got it'))),
                          ],
                        ),
                      ),
                      child: Text('community guidelines', style: text.bodySmall?.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600)),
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

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  bool _saving = false;
  late UserType _type;
  String _session = '2022-23', _domain = 'Software';
  bool _mentor = false;
  final _name = TextEditingController(), _reg = TextEditingController(), _bio = TextEditingController();
  final _company = TextEditingController(), _role = TextEditingController(), _loc = TextEditingController();
  final _li = TextEditingController(), _gh = TextEditingController(), _fb = TextEditingController(), _cf = TextEditingController(), _web = TextEditingController();

  static const _sessions = ['2024-25', '2023-24', '2022-23', '2021-22', '2020-21', '2019-20', '2018-19', '2017-18', '2016-17', '2015-16'];
  static const _domains = ['Software', 'ML/AI', 'Product', 'Research', 'Academia', 'Other'];

  @override
  void initState() {
    super.initState();
    final u = ref.read(repositoryProvider).currentUser;
    _type = u?.type ?? UserType.student;
    _name.text = u?.name ?? '';
    _reg.text = u?.regNo ?? '';
    if (u != null && _sessions.contains(u.session)) _session = u.session;
  }

  @override
  void dispose() {
    for (final c in [_name, _reg, _bio, _company, _role, _loc, _li, _gh, _fb, _cf, _web]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _finish() async {
    final u = ref.read(repositoryProvider).currentUser;
    if (u == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).completeOnboarding(u.copyWith(
            name: _name.text.trim(),
            regNo: _reg.text.trim(),
            session: _session,
            type: _type,
            company: _company.text.trim(),
            jobRole: _role.text.trim(),
            location: _loc.text.trim(),
            domain: _type == UserType.alumni ? _domain : '',
            openToMentor: _type == UserType.alumni && _mentor,
            bio: _bio.text.trim(),
            links: SocialLinks(linkedin: _li.text, github: _gh.text, facebook: _fb.text, codeforces: _cf.text, portfolio: _web.text),
            onboardingComplete: true,
          ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Step ${_step + 1} of 3', style: text.titleMedium),
        leading: _step > 0 ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _step--)) : null,
        actions: [if (_step == 2) TextButton(onPressed: _saving ? null : _finish, child: const Text('Skip'))],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: LinearProgressIndicator(
            value: (_step + 1) / 3,
            minHeight: 3,
            backgroundColor: AppColors.surfaceSubtle,
            valueColor: const AlwaysStoppedAnimation(AppColors.primary),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  if (_step == 0) ...[
                    Text('Basic info', style: text.headlineMedium),
                    const SizedBox(height: AppSpacing.lg),
                    SegmentedBar<UserType>(
                      items: const [(UserType.student, 'Current student'), (UserType.alumni, 'Alumnus')],
                      selected: _type,
                      onChanged: (v) => setState(() => _type = v),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TextField(controller: _name, decoration: const InputDecoration(labelText: 'Full name')),
                    const SizedBox(height: AppSpacing.md),
                    TextField(controller: _reg, keyboardType: TextInputType.number, style: AppTheme.tabular, decoration: const InputDecoration(labelText: 'Registration number', hintText: 'e.g. 2022831042')),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      initialValue: _session,
                      decoration: const InputDecoration(labelText: 'Session / Batch'),
                      items: _sessions.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                      onChanged: (v) => setState(() => _session = v ?? _session),
                    ),
                  ] else if (_step == 1) ...[
                    Text(_type == UserType.alumni ? 'Alumni details' : 'About you', style: text.headlineMedium),
                    const SizedBox(height: AppSpacing.lg),
                    if (_type == UserType.alumni) ...[
                      TextField(controller: _company, decoration: const InputDecoration(labelText: 'Current company')),
                      const SizedBox(height: AppSpacing.md),
                      TextField(controller: _role, decoration: const InputDecoration(labelText: 'Role')),
                      const SizedBox(height: AppSpacing.md),
                      TextField(controller: _loc, decoration: const InputDecoration(labelText: 'Location', hintText: 'e.g. Dhaka, Bangladesh')),
                      const SizedBox(height: AppSpacing.md),
                      DropdownButtonFormField<String>(
                        initialValue: _domain,
                        decoration: const InputDecoration(labelText: 'Domain'),
                        items: _domains.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                        onChanged: (v) => setState(() => _domain = v ?? _domain),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Open to mentoring'),
                        value: _mentor,
                        activeTrackColor: AppColors.primary,
                        onChanged: (v) => setState(() => _mentor = v),
                      ),
                    ],
                    TextField(controller: _bio, maxLines: 3, maxLength: 160, decoration: const InputDecoration(labelText: 'One-line bio (Bangla or English)')),
                  ] else ...[
                    Text('Social links', style: text.headlineMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text('Shown to connections in "Connect everywhere". Optional.', style: text.bodySmall),
                    const SizedBox(height: AppSpacing.lg),
                    for (final (ctrl, label, icon) in [
                      (_li, 'LinkedIn', Icons.work_outline),
                      (_gh, 'GitHub', Icons.code),
                      (_fb, 'Facebook', Icons.public),
                      (_cf, 'Codeforces', Icons.terminal),
                      (_web, 'Portfolio URL', Icons.link),
                    ]) ...[
                      TextField(controller: ctrl, decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon))),
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving
                      ? null
                      : () {
                          if (_step == 0 && (_name.text.trim().isEmpty || _reg.text.trim().isEmpty)) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter your name and registration number.')));
                            return;
                          }
                          _step < 2 ? setState(() => _step++) : _finish();
                        },
                  child: Text(_step < 2 ? 'Next' : 'Finish'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PendingApprovalScreen extends ConsumerWidget {
  const PendingApprovalScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(currentUserProvider).value;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.schedule, size: 48, color: AppColors.ink),
              const SizedBox(height: AppSpacing.lg),
              Text("We're verifying your account", style: text.headlineMedium, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'A society admin reviews your reg. number (${u?.regNo ?? ''}) and session (${u?.session ?? ''}) within 24 hours.',
                style: text.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(onPressed: () => ref.read(repositoryProvider).signOut(), child: const Text('Sign out')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
