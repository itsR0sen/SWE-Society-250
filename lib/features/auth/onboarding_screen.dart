import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/utils/link_launcher.dart';

/// Kind-specific onboarding flow (`StudentOnboarding`, `FacultyOnboarding`,
/// `AlumniOnboarding`). Sends strictly allowed fields per kind to `PUT /api/v1/auth/onboarding`.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final settings =
        ref.watch(publicSettingsProvider).value ?? const PublicSettings.defaults();

    if (user == null) {
      return const Scaffold(body: SizedBox.shrink());
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Complete your profile'),
        actions: [
          TextButton(
            onPressed: () => ref.read(authProvider.notifier).logout(),
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: SafeArea(
        child: switch (user.kind) {
          PersonKind.student => StudentOnboarding(user: user),
          PersonKind.faculty => FacultyOnboarding(user: user),
          PersonKind.alumni => AlumniOnboarding(user: user, settings: settings),
        },
      ),
    );
  }
}

Map<String, dynamic> _normalizedLinksMap({
  required String github,
  required String linkedin,
  required String website,
  required String codeforces,
}) {
  final links = SocialLinks(
    github: LinkLauncher.socialUrl('github', github),
    linkedin: LinkLauncher.socialUrl('linkedin', linkedin),
    website: LinkLauncher.socialUrl('website', website),
    codeforces: LinkLauncher.socialUrl('codeforces', codeforces),
  );
  return links.toJson();
}

List<String> _parseSkills(String raw) {
  return raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .take(5)
      .toList();
}

class StudentOnboarding extends ConsumerStatefulWidget {
  final AppUser user;
  const StudentOnboarding({super.key, required this.user});

  @override
  ConsumerState<StudentOnboarding> createState() => _StudentOnboardingState();
}

class _StudentOnboardingState extends ConsumerState<StudentOnboarding> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  final _bioCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();
  final _photoCtrl = TextEditingController();
  final _linkedinCtrl = TextEditingController();
  final _githubCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();
  final _codeforcesCtrl = TextEditingController();

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.user.fullName);
    _bioCtrl.text = widget.user.bio;
    _skillsCtrl.text = widget.user.skills.join(', ');
    _photoCtrl.text = widget.user.photoUrl;
    _linkedinCtrl.text = widget.user.links.linkedin;
    _githubCtrl.text = widget.user.links.github;
    _websiteCtrl.text = widget.user.links.website;
    _codeforcesCtrl.text = widget.user.links.codeforces;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    _skillsCtrl.dispose();
    _photoCtrl.dispose();
    _linkedinCtrl.dispose();
    _githubCtrl.dispose();
    _websiteCtrl.dispose();
    _codeforcesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final links = _normalizedLinksMap(
        github: _githubCtrl.text,
        linkedin: _linkedinCtrl.text,
        website: _websiteCtrl.text,
        codeforces: _codeforcesCtrl.text,
      );
      final photo = _photoCtrl.text.trim();
      await ref.read(authProvider.notifier).completeOnboarding({
        'fullName': _nameCtrl.text.trim(),
        'bio': _bioCtrl.text.trim(),
        'skills': _parseSkills(_skillsCtrl.text),
        'links': links,
        if (photo.isNotEmpty) 'photoUrl': photo,
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save onboarding info.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Student profile', style: text.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          _ReadOnlyIdentityCard(
            lines: [
              'Registration No: ${widget.user.regNo ?? '—'}',
              'Session: ${widget.user.session ?? '—'}',
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            validator: AuthValidators.validateName,
            decoration: const InputDecoration(labelText: 'Full name *'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _bioCtrl,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Bio (optional)',
              hintText: 'Tell peers about your interests (Bangla or English)',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _skillsCtrl,
            decoration: const InputDecoration(
              labelText: 'Skills (up to 5, comma-separated)',
              hintText: 'Flutter, C++, PostgreSQL',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _photoCtrl,
            validator: AuthValidators.validateOptionalHttpsUrl,
            decoration: const InputDecoration(
              labelText: 'Profile photo URL (optional, https://)',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SocialLinksSection(
            linkedinCtrl: _linkedinCtrl,
            githubCtrl: _githubCtrl,
            websiteCtrl: _websiteCtrl,
            codeforcesCtrl: _codeforcesCtrl,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            _OnboardingError(message: _error!),
          ],
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: _saving ? const _SavingSpinner() : const Text('Finish setup'),
          ),
        ],
      ),
    );
  }
}

class FacultyOnboarding extends ConsumerStatefulWidget {
  final AppUser user;
  const FacultyOnboarding({super.key, required this.user});

  @override
  ConsumerState<FacultyOnboarding> createState() => _FacultyOnboardingState();
}

class _FacultyOnboardingState extends ConsumerState<FacultyOnboarding> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  final _designationCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();
  final _photoCtrl = TextEditingController();
  final _linkedinCtrl = TextEditingController();
  final _githubCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();
  final _codeforcesCtrl = TextEditingController();

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.user.fullName);
    _designationCtrl.text = widget.user.designation;
    _bioCtrl.text = widget.user.bio;
    _skillsCtrl.text = widget.user.skills.join(', ');
    _photoCtrl.text = widget.user.photoUrl;
    _linkedinCtrl.text = widget.user.links.linkedin;
    _githubCtrl.text = widget.user.links.github;
    _websiteCtrl.text = widget.user.links.website;
    _codeforcesCtrl.text = widget.user.links.codeforces;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _designationCtrl.dispose();
    _bioCtrl.dispose();
    _skillsCtrl.dispose();
    _photoCtrl.dispose();
    _linkedinCtrl.dispose();
    _githubCtrl.dispose();
    _websiteCtrl.dispose();
    _codeforcesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final links = _normalizedLinksMap(
        github: _githubCtrl.text,
        linkedin: _linkedinCtrl.text,
        website: _websiteCtrl.text,
        codeforces: _codeforcesCtrl.text,
      );
      final photo = _photoCtrl.text.trim();
      await ref.read(authProvider.notifier).completeOnboarding({
        'fullName': _nameCtrl.text.trim(),
        'designation': _designationCtrl.text.trim(),
        'bio': _bioCtrl.text.trim(),
        'skills': _parseSkills(_skillsCtrl.text),
        'links': links,
        if (photo.isNotEmpty) 'photoUrl': photo,
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save onboarding info.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Faculty profile', style: text.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          _ReadOnlyIdentityCard(
            lines: [
              'Department: ${(widget.user.deptCode ?? 'swe').toUpperCase()}',
              'Email: ${widget.user.email}',
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            validator: AuthValidators.validateName,
            decoration: const InputDecoration(labelText: 'Full name *'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _designationCtrl,
            textCapitalization: TextCapitalization.words,
            validator: (v) => (v == null || v.trim().length < 2)
                ? 'Enter your academic designation.'
                : null,
            decoration: const InputDecoration(
              labelText: 'Designation *',
              hintText: 'e.g. Associate Professor, Lecturer',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _bioCtrl,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Research & teaching interests (optional)',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _skillsCtrl,
            decoration: const InputDecoration(
              labelText: 'Focus areas (up to 5, comma-separated)',
              hintText: 'Software Engineering, Distributed Systems, AI',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _photoCtrl,
            validator: AuthValidators.validateOptionalHttpsUrl,
            decoration: const InputDecoration(
              labelText: 'Profile photo URL (optional, https://)',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SocialLinksSection(
            linkedinCtrl: _linkedinCtrl,
            githubCtrl: _githubCtrl,
            websiteCtrl: _websiteCtrl,
            codeforcesCtrl: _codeforcesCtrl,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            _OnboardingError(message: _error!),
          ],
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: _saving ? const _SavingSpinner() : const Text('Finish setup'),
          ),
        ],
      ),
    );
  }
}

class AlumniOnboarding extends ConsumerStatefulWidget {
  final AppUser user;
  final PublicSettings settings;

  const AlumniOnboarding({
    super.key,
    required this.user,
    required this.settings,
  });

  @override
  ConsumerState<AlumniOnboarding> createState() => _AlumniOnboardingState();
}

class _AlumniOnboardingState extends ConsumerState<AlumniOnboarding> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _regCtrl;
  final _companyCtrl = TextEditingController();
  final _jobRoleCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();
  final _photoCtrl = TextEditingController();
  final _linkedinCtrl = TextEditingController();
  final _githubCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();
  final _codeforcesCtrl = TextEditingController();

  String _domain = 'Software';
  bool _openToMentor = false;
  bool _saving = false;
  String? _error;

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
    _nameCtrl = TextEditingController(text: widget.user.fullName);
    _regCtrl = TextEditingController(text: widget.user.regNo ?? '');
    _companyCtrl.text = widget.user.company;
    _jobRoleCtrl.text = widget.user.jobRole;
    _locationCtrl.text = widget.user.location;
    if (_domains.contains(widget.user.domain)) {
      _domain = widget.user.domain;
    }
    _openToMentor = widget.user.openToMentor;
    _bioCtrl.text = widget.user.bio;
    _skillsCtrl.text = widget.user.skills.join(', ');
    _photoCtrl.text = widget.user.photoUrl;
    _linkedinCtrl.text = widget.user.links.linkedin;
    _githubCtrl.text = widget.user.links.github;
    _websiteCtrl.text = widget.user.links.website;
    _codeforcesCtrl.text = widget.user.links.codeforces;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _regCtrl.dispose();
    _companyCtrl.dispose();
    _jobRoleCtrl.dispose();
    _locationCtrl.dispose();
    _bioCtrl.dispose();
    _skillsCtrl.dispose();
    _photoCtrl.dispose();
    _linkedinCtrl.dispose();
    _githubCtrl.dispose();
    _websiteCtrl.dispose();
    _codeforcesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final regNo = _regCtrl.text.trim();
      final derivedSession = AuthValidators.deriveSessionFromRegNo(regNo);
      final links = _normalizedLinksMap(
        github: _githubCtrl.text,
        linkedin: _linkedinCtrl.text,
        website: _websiteCtrl.text,
        codeforces: _codeforcesCtrl.text,
      );
      final photo = _photoCtrl.text.trim();

      await ref.read(authProvider.notifier).completeOnboarding({
        'fullName': _nameCtrl.text.trim(),
        'regNo': regNo,
        if (derivedSession != null) 'session': derivedSession,
        'company': _companyCtrl.text.trim(),
        'jobRole': _jobRoleCtrl.text.trim(),
        'location': _locationCtrl.text.trim(),
        'domain': _domain,
        'openToMentor': _openToMentor,
        'bio': _bioCtrl.text.trim(),
        'skills': _parseSkills(_skillsCtrl.text),
        'links': links,
        if (photo.isNotEmpty) 'photoUrl': photo,
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save onboarding info.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final derivedSession = AuthValidators.deriveSessionFromRegNo(_regCtrl.text);

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Alumni profile', style: text.headlineMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Society moderators verify alumni accounts using your SWE registration number.',
            style: text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            validator: AuthValidators.validateName,
            decoration: const InputDecoration(labelText: 'Full name *'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _regCtrl,
            keyboardType: TextInputType.number,
            style: AppTheme.tabular,
            onChanged: (_) => setState(() {}),
            validator: (v) => AuthValidators.validateRegNo(v, widget.settings),
            decoration: InputDecoration(
              labelText: 'SWE Registration number *',
              hintText: 'e.g. 2018${widget.settings.studentDeptCode}042',
              helperText: derivedSession != null
                  ? 'Derived batch: $derivedSession'
                  : '10-digit SUST SWE registration number',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _companyCtrl,
            decoration: const InputDecoration(
              labelText: 'Current company / organization',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _jobRoleCtrl,
            decoration: const InputDecoration(labelText: 'Job role'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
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
          TextFormField(
            controller: _bioCtrl,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'Bio (optional)'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _skillsCtrl,
            decoration: const InputDecoration(
              labelText: 'Skills (up to 5, comma-separated)',
              hintText: 'Go, Kubernetes, PostgreSQL',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _photoCtrl,
            validator: AuthValidators.validateOptionalHttpsUrl,
            decoration: const InputDecoration(
              labelText: 'Profile photo URL (optional, https://)',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SocialLinksSection(
            linkedinCtrl: _linkedinCtrl,
            githubCtrl: _githubCtrl,
            websiteCtrl: _websiteCtrl,
            codeforcesCtrl: _codeforcesCtrl,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            _OnboardingError(message: _error!),
          ],
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: _saving
                ? const _SavingSpinner()
                : const Text('Submit for approval'),
          ),
        ],
      ),
    );
  }
}

class _ReadOnlyIdentityCard extends StatelessWidget {
  final List<String> lines;
  const _ReadOnlyIdentityCard({required this.lines});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: lines
            .map(
              (line) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  line,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600)
                      .merge(AppTheme.tabular),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _SocialLinksSection extends StatelessWidget {
  final TextEditingController linkedinCtrl;
  final TextEditingController githubCtrl;
  final TextEditingController websiteCtrl;
  final TextEditingController codeforcesCtrl;

  const _SocialLinksSection({
    required this.linkedinCtrl,
    required this.githubCtrl,
    required this.websiteCtrl,
    required this.codeforcesCtrl,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Social links (optional)', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Shown to connections. Enter a handle or full https:// URL.',
          style: text.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: linkedinCtrl,
          decoration: const InputDecoration(
            labelText: 'LinkedIn',
            prefixIcon: Icon(Icons.work_outline),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: githubCtrl,
          decoration: const InputDecoration(
            labelText: 'GitHub',
            prefixIcon: Icon(Icons.code),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: codeforcesCtrl,
          decoration: const InputDecoration(
            labelText: 'Codeforces handle',
            prefixIcon: Icon(Icons.terminal),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: websiteCtrl,
          decoration: const InputDecoration(
            labelText: 'Portfolio / Website',
            prefixIcon: Icon(Icons.link),
          ),
        ),
      ],
    );
  }
}

class _OnboardingError extends StatelessWidget {
  final String message;
  const _OnboardingError({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.pendingBg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        message,
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(color: AppColors.pendingText),
      ),
    );
  }
}

class _SavingSpinner extends StatelessWidget {
  const _SavingSpinner();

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
