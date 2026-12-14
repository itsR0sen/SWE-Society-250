import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();
  final _companyCtrl = TextEditingController();
  final _jobRoleCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _linkedinCtrl = TextEditingController();
  final _githubCtrl = TextEditingController();
  final _facebookCtrl = TextEditingController();
  final _instagramCtrl = TextEditingController();
  final _codeforcesCtrl = TextEditingController();
  final _portfolioCtrl = TextEditingController();
  bool _openToMentor = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final u = ref.read(repositoryProvider).currentUser;
    if (u != null) {
      _nameCtrl.text = u.name;
      _bioCtrl.text = u.bio;
      _skillsCtrl.text = u.skills.join(', ');
      _companyCtrl.text = u.company;
      _jobRoleCtrl.text = u.jobRole;
      _locationCtrl.text = u.location;
      _openToMentor = u.openToMentor;
      _linkedinCtrl.text = u.links.linkedin;
      _githubCtrl.text = u.links.github;
      _facebookCtrl.text = u.links.facebook;
      _instagramCtrl.text = u.links.instagram;
      _codeforcesCtrl.text = u.links.codeforces;
      _portfolioCtrl.text = u.links.portfolio;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    _skillsCtrl.dispose();
    _companyCtrl.dispose();
    _jobRoleCtrl.dispose();
    _locationCtrl.dispose();
    _linkedinCtrl.dispose();
    _githubCtrl.dispose();
    _facebookCtrl.dispose();
    _instagramCtrl.dispose();
    _codeforcesCtrl.dispose();
    _portfolioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final u = ref.read(repositoryProvider).currentUser;
    if (u == null) return;
    if (_nameCtrl.text.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Full name must be at least 2 characters.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final skills = _skillsCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .take(5)
          .toList();

      await ref.read(repositoryProvider).updateMyProfile(
            u.copyWith(
              name: _nameCtrl.text.trim(),
              bio: _bioCtrl.text.trim(),
              skills: skills,
              company: _companyCtrl.text.trim(),
              jobRole: _jobRoleCtrl.text.trim(),
              location: _locationCtrl.text.trim(),
              openToMentor: _openToMentor,
              links: SocialLinks(
                linkedin: _linkedinCtrl.text.trim(),
                github: _githubCtrl.text.trim(),
                facebook: _facebookCtrl.text.trim(),
                instagram: _instagramCtrl.text.trim(),
                codeforces: _codeforcesCtrl.text.trim(),
                portfolio: _portfolioCtrl.text.trim(),
              ),
            ),
          );
      if (mounted) context.pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save profile. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(currentUserProvider).value;
    final isAlumni = u?.type == UserType.alumni;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            child: const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Full name'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _bioCtrl,
            maxLines: 3,
            maxLength: 160,
            decoration: const InputDecoration(
              labelText: 'One-line bio (Bangla or English)',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _skillsCtrl,
            decoration: const InputDecoration(
              labelText: 'Skills (comma separated, max 5)',
              hintText: 'Flutter, C++, Firebase',
            ),
          ),
          if (isAlumni) ...[
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _companyCtrl,
              decoration: const InputDecoration(labelText: 'Company'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _jobRoleCtrl,
              decoration: const InputDecoration(labelText: 'Role'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _locationCtrl,
              decoration: const InputDecoration(labelText: 'Location'),
            ),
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
          TextField(
            controller: _linkedinCtrl,
            decoration: const InputDecoration(labelText: 'LinkedIn'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _githubCtrl,
            decoration: const InputDecoration(labelText: 'GitHub'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _facebookCtrl,
            decoration: const InputDecoration(labelText: 'Facebook'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _instagramCtrl,
            decoration: const InputDecoration(labelText: 'Instagram'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _codeforcesCtrl,
            decoration: const InputDecoration(labelText: 'Codeforces'),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _portfolioCtrl,
            decoration: const InputDecoration(labelText: 'Portfolio URL'),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
