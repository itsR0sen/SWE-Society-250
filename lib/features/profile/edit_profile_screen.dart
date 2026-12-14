import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/utils/link_launcher.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _designationCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();
  final _photoCtrl = TextEditingController();
  final _companyCtrl = TextEditingController();
  final _jobRoleCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _linkedinCtrl = TextEditingController();
  final _githubCtrl = TextEditingController();
  final _codeforcesCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();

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
    final u = ref.read(authProvider).value;
    if (u != null) {
      _nameCtrl.text = u.fullName;
      _designationCtrl.text = u.designation;
      _bioCtrl.text = u.bio;
      _skillsCtrl.text = u.skills.join(', ');
      _photoCtrl.text = u.photoUrl;
      _companyCtrl.text = u.company;
      _jobRoleCtrl.text = u.jobRole;
      _locationCtrl.text = u.location;
      if (_domains.contains(u.domain)) {
        _domain = u.domain;
      }
      _openToMentor = u.openToMentor;
      _linkedinCtrl.text = u.links.linkedin;
      _githubCtrl.text = u.links.github;
      _codeforcesCtrl.text = u.links.codeforces;
      _websiteCtrl.text = u.links.website;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _designationCtrl.dispose();
    _bioCtrl.dispose();
    _skillsCtrl.dispose();
    _photoCtrl.dispose();
    _companyCtrl.dispose();
    _jobRoleCtrl.dispose();
    _locationCtrl.dispose();
    _linkedinCtrl.dispose();
    _githubCtrl.dispose();
    _codeforcesCtrl.dispose();
    _websiteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final u = ref.read(authProvider).value;
    if (u == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final skills = _skillsCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .take(5)
          .toList();

      final links = SocialLinks(
        linkedin: LinkLauncher.socialUrl('linkedin', _linkedinCtrl.text),
        github: LinkLauncher.socialUrl('github', _githubCtrl.text),
        codeforces: LinkLauncher.socialUrl('codeforces', _codeforcesCtrl.text),
        website: LinkLauncher.socialUrl('website', _websiteCtrl.text),
      ).toJson();

      final photo = _photoCtrl.text.trim();
      final payload = <String, dynamic>{
        'fullName': _nameCtrl.text.trim(),
        'bio': _bioCtrl.text.trim(),
        'skills': skills,
        'links': links,
        'photoUrl': photo,
      };

      if (u.kind == PersonKind.faculty) {
        payload['designation'] = _designationCtrl.text.trim();
      } else if (u.kind == PersonKind.alumni) {
        payload['company'] = _companyCtrl.text.trim();
        payload['jobRole'] = _jobRoleCtrl.text.trim();
        payload['location'] = _locationCtrl.text.trim();
        payload['domain'] = _domain;
        payload['openToMentor'] = _openToMentor;
      }

      await ref.read(authProvider.notifier).updateMyProfile(payload);
      if (mounted) context.pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save profile. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(authProvider).value;
    if (u == null) {
      return const Scaffold(body: SizedBox.shrink());
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Account type: ${u.kind.label}',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600),
                  ),
                  if (u.regNo != null && u.regNo!.isNotEmpty)
                    Text(
                      'Reg. No: ${u.regNo}${u.session != null ? ' · ${u.session}' : ''}',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.merge(AppTheme.tabular),
                    ),
                  if (u.kind == PersonKind.faculty &&
                      u.deptCode != null &&
                      u.deptCode!.isNotEmpty)
                    Text(
                      'Department: ${u.deptCode!.toUpperCase()}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextFormField(
              controller: _nameCtrl,
              validator: AuthValidators.validateName,
              decoration: const InputDecoration(labelText: 'Full name *'),
            ),
            if (u.kind == PersonKind.faculty) ...[
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _designationCtrl,
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Enter your academic designation.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Designation *',
                  hintText: 'e.g. Associate Professor, Lecturer',
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _bioCtrl,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Bio (Bangla or English)',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _skillsCtrl,
              decoration: const InputDecoration(
                labelText: 'Skills (comma separated, max 5)',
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
            if (u.kind == PersonKind.alumni) ...[
              const SizedBox(height: AppSpacing.lg),
              const Divider(),
              const SizedBox(height: AppSpacing.lg),
              TextFormField(
                controller: _companyCtrl,
                decoration: const InputDecoration(labelText: 'Company'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _jobRoleCtrl,
                decoration: const InputDecoration(labelText: 'Job role'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _locationCtrl,
                decoration: const InputDecoration(labelText: 'Location'),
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
                value: _openToMentor,
                activeTrackColor: AppColors.primary,
                onChanged: (v) => setState(() => _openToMentor = v),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Text('Social links', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _linkedinCtrl,
              decoration: const InputDecoration(labelText: 'LinkedIn'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _githubCtrl,
              decoration: const InputDecoration(labelText: 'GitHub'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _codeforcesCtrl,
              decoration: const InputDecoration(labelText: 'Codeforces'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _websiteCtrl,
              decoration: const InputDecoration(labelText: 'Portfolio / Website'),
            ),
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
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.pendingText),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }
}
