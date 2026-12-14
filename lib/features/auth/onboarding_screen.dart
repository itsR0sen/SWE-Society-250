import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

/// 3-step onboarding (Goal-gradient progress bar at top).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0; // 0: Role & Info, 1: Alumni/Bio, 2: Social links
  bool _saving = false;

  late UserType _type;
  final _nameCtrl = TextEditingController();
  final _regCtrl = TextEditingController();
  String _session = '2022-23';
  final _companyCtrl = TextEditingController();
  final _jobRoleCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  String _domain = 'Software';
  bool _openToMentor = false;
  final _bioCtrl = TextEditingController();

  final _linkedinCtrl = TextEditingController();
  final _githubCtrl = TextEditingController();
  final _facebookCtrl = TextEditingController();
  final _codeforcesCtrl = TextEditingController();
  final _portfolioCtrl = TextEditingController();

  static const _sessions = [
    '2024-25',
    '2023-24',
    '2022-23',
    '2021-22',
    '2020-21',
    '2019-20',
    '2018-19',
    '2017-18',
    '2016-17',
    '2015-16',
  ];

  static const _domains = [
    'Software',
    'ML/AI',
    'Product',
    'Research',
    'Academia',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    final user = ref.read(repositoryProvider).currentUser;
    _type = user?.type ?? UserType.student;
    _nameCtrl.text = user?.name ?? '';
    _regCtrl.text = user?.regNo ?? '';
    if (user != null && _sessions.contains(user.session)) {
      _session = user.session;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _regCtrl.dispose();
    _companyCtrl.dispose();
    _jobRoleCtrl.dispose();
    _locationCtrl.dispose();
    _bioCtrl.dispose();
    _linkedinCtrl.dispose();
    _githubCtrl.dispose();
    _facebookCtrl.dispose();
    _codeforcesCtrl.dispose();
    _portfolioCtrl.dispose();
    super.dispose();
  }

  bool get _step0Valid {
    if (_nameCtrl.text.trim().isEmpty) return false;
    if (_type == UserType.faculty) return true;
    return _regCtrl.text.trim().isNotEmpty;
  }

  Future<void> _finish() async {
    final user = ref.read(repositoryProvider).currentUser;
    if (user == null) return;
    setState(() => _saving = true);
    try {
      final updated = user.copyWith(
        name: _nameCtrl.text.trim(),
        regNo: _regCtrl.text.trim(),
        session: _type == UserType.faculty ? 'Faculty' : _session,
        type: _type,
        company: _companyCtrl.text.trim(),
        jobRole: _jobRoleCtrl.text.trim(),
        location: _locationCtrl.text.trim(),
        domain: _type == UserType.alumni ? _domain : '',
        openToMentor: _type == UserType.alumni && _openToMentor,
        bio: _bioCtrl.text.trim(),
        links: SocialLinks(
          linkedin: _linkedinCtrl.text.trim(),
          github: _githubCtrl.text.trim(),
          facebook: _facebookCtrl.text.trim(),
          codeforces: _codeforcesCtrl.text.trim(),
          portfolio: _portfolioCtrl.text.trim(),
        ),
        onboardingComplete: true,
      );
      await ref.read(repositoryProvider).completeOnboarding(updated);
    } on AuthFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save onboarding info. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final progress = (_step + 1) / 3;

    return Scaffold(
      appBar: AppBar(
        title: Text('Step ${_step + 1} of 3', style: text.titleMedium),
        leading: _step > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _step--),
              )
            : null,
        actions: [
          if (_step == 2)
            TextButton(
              onPressed: _saving ? null : _finish,
              child: const Text('Skip'),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 3,
            backgroundColor: AppColors.surface2,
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
                  if (_step == 0) ..._buildStep0(text),
                  if (_step == 1) ..._buildStep1(text),
                  if (_step == 2) ..._buildStep2(text),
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
                          if (_step == 0) {
                            if (!_step0Valid) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Enter your name and registration number.'),
                                ),
                              );
                              return;
                            }
                            setState(() => _step = 1);
                          } else if (_step == 1) {
                            setState(() => _step = 2);
                          } else {
                            _finish();
                          }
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

  List<Widget> _buildStep0(TextTheme text) => [
        Text('Basic info', style: text.headlineMedium),
        const SizedBox(height: AppSpacing.lg),
        SegmentedBar<UserType>(
          items: const [
            (UserType.student, 'Student'),
            (UserType.alumni, 'Alumnus'),
            (UserType.faculty, 'Faculty'),
          ],
          selected: _type,
          onChanged: (v) => setState(() => _type = v),
        ),
        const SizedBox(height: AppSpacing.lg),
        TextField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Full name'),
        ),
        if (_type != UserType.faculty) ...[
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _regCtrl,
            keyboardType: TextInputType.number,
            style: AppTheme.tabular,
            decoration: const InputDecoration(
              labelText: 'Registration number',
              hintText: 'e.g. 2022831042',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String>(
            initialValue: _session,
            decoration: const InputDecoration(labelText: 'Session / Batch'),
            items: _sessions
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _session = v);
            },
          ),
        ] else ...[
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _jobRoleCtrl,
            decoration: const InputDecoration(
              labelText: 'Designation',
              hintText: 'e.g. Associate Professor, Lecturer',
            ),
          ),
        ],
      ];

  List<Widget> _buildStep1(TextTheme text) => [
        Text(
          _type == UserType.alumni ? 'Alumni details' : 'About you',
          style: text.headlineMedium,
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_type == UserType.alumni) ...[
          TextField(
            controller: _companyCtrl,
            decoration: const InputDecoration(
              labelText: 'Current company / organization',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _jobRoleCtrl,
            decoration: const InputDecoration(labelText: 'Role'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _locationCtrl,
            decoration: const InputDecoration(
              labelText: 'Location',
              hintText: 'e.g. Dhaka, Bangladesh',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String>(
            initialValue: _domain,
            decoration: const InputDecoration(labelText: 'Domain'),
            items: _domains
                .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _domain = v);
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Open to mentoring'),
            subtitle: const Text('Let students know they can reach out'),
            value: _openToMentor,
            activeTrackColor: AppColors.primary,
            onChanged: (v) => setState(() => _openToMentor = v),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              'A society admin verifies alumni accounts using your registration number and session.',
              style: text.bodySmall,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        TextField(
          controller: _bioCtrl,
          maxLines: 3,
          maxLength: 160,
          decoration: const InputDecoration(
            labelText: 'One-line bio (optional)',
            hintText: 'Bangla or English',
          ),
        ),
      ];

  List<Widget> _buildStep2(TextTheme text) => [
        Text('Social links', style: text.headlineMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Shown to connections in "Connect everywhere". All optional.',
          style: text.bodySmall,
        ),
        const SizedBox(height: AppSpacing.lg),
        TextField(
          controller: _linkedinCtrl,
          decoration: const InputDecoration(
            labelText: 'LinkedIn username or URL',
            prefixIcon: Icon(Icons.work_outline),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _githubCtrl,
          decoration: const InputDecoration(
            labelText: 'GitHub username or URL',
            prefixIcon: Icon(Icons.code),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _facebookCtrl,
          decoration: const InputDecoration(
            labelText: 'Facebook username or URL',
            prefixIcon: Icon(Icons.public),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _codeforcesCtrl,
          decoration: const InputDecoration(
            labelText: 'Codeforces handle',
            prefixIcon: Icon(Icons.terminal),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _portfolioCtrl,
          decoration: const InputDecoration(
            labelText: 'Portfolio website',
            prefixIcon: Icon(Icons.link),
          ),
        ),
      ];
}
