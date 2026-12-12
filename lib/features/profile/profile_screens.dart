import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_utils.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/swe_wordmark.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    final user = ref.watch(currentUserProvider).value;
    if (user == null) return const Scaffold(body: SizedBox.shrink());

    final myPosts = ref.watch(myPostsProvider(user.uid)).value ?? const [];
    final pendingPosts = myPosts.where((p) => p.status == PostStatus.pending).length;
    final conns = (ref.watch(myConnectionsProvider(user.uid)).value ?? const []).where((c) => c.status == 'accepted').length;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(tooltip: 'Notifications', icon: const Icon(Icons.notifications_outlined), onPressed: () => context.push('/notifications')),
        ],
      ),
      body: ListView(
        children: [
          // White header section matching desgin.zip profile/code.html
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppAvatar(name: user.name, photoUrl: user.photoUrl, size: 64),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name, style: text.headlineMedium),
                          const SizedBox(height: 2),
                          Text(user.subtitle, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary).merge(AppTheme.tabular)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(width: double.infinity, child: OutlinedButton(onPressed: () => context.push('/profile/edit'), child: const Text('Edit profile'))),
                if (!user.isMember && user.type == UserType.student) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("You're not a member yet — ৳1,000", style: text.titleSmall?.merge(AppTheme.tabular)),
                        const SizedBox(height: 4),
                        Text('Pay the membership fee to unlock posting and your digital Member ID.', style: text.bodySmall),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(width: double.infinity, child: FilledButton(onPressed: () => context.push('/profile/become-member'), child: const Text('Become a member'))),
                      ],
                    ),
                  ),
                ] else if (user.completionSteps < 6) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Text('Profile ${user.completionSteps} of 6 complete', style: text.bodySmall?.merge(AppTheme.tabular)),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => context.push('/profile/edit'),
                        child: Text('Add skills', style: text.labelMedium?.copyWith(color: AppColors.primary)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    child: LinearProgressIndicator(
                      value: user.completionSteps / 6,
                      minHeight: 6,
                      backgroundColor: AppColors.surfaceSubtle,
                      valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(),

          // iOS Inset Grouped Lists from desgin.zip
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InsetGroup(
                  children: [
                    if (user.isMember || user.memberId != null)
                      InsetRow(title: 'Member ID card', trailingText: user.memberId, onTap: () => context.push('/profile/id-card')),
                    InsetRow(title: 'Connections', trailingText: '$conns', onTap: () => context.push('/people/connections')),
                    InsetRow(title: 'My posts', trailingText: pendingPosts > 0 ? '$pendingPosts pending' : null, onTap: () => context.push('/profile/my-posts')),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                InsetGroup(
                  children: [
                    InsetRow(title: 'Raise a concern', subtitle: 'Anonymous grievance submission', onTap: () => context.push('/complaints/raise')),
                    InsetRow(title: 'Track a concern', onTap: () => context.push('/complaints/track')),
                  ],
                ),
                if (user.isCommitteeOrAbove) ...[
                  const SizedBox(height: AppSpacing.lg),
                  InsetGroup(
                    children: [
                      InsetRow(title: 'Admin console', subtitle: 'Role: ${user.role.name.toUpperCase()}', onTap: () => context.push('/admin')),
                    ],
                  ),
                ],
                if (repo.isDemoMode) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text('Preview mode: switch role', style: text.bodySmall),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(label: const Text('GS'), selected: user.role == UserRole.gs, onSelected: (_) => repo.switchDemoRole(UserRole.gs, isMember: true)),
                      ChoiceChip(label: const Text('Advisor'), selected: user.role == UserRole.advisor, onSelected: (_) => repo.switchDemoRole(UserRole.advisor, isMember: true)),
                      ChoiceChip(label: const Text('Paid Member'), selected: user.role == UserRole.user && user.isMember, onSelected: (_) => repo.switchDemoRole(UserRole.user, isMember: true)),
                      ChoiceChip(label: const Text('Unpaid Student'), selected: user.role == UserRole.user && !user.isMember, onSelected: (_) => repo.switchDemoRole(UserRole.user, isMember: false)),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                InsetGroup(
                  children: [
                    InsetRow(
                      title: 'Log out',
                      chevron: false,
                      onTap: () async {
                        final ok = await showConfirmDialog(context, title: 'Log out', message: 'You can sign back in with your Google account anytime.', confirmLabel: 'Log out');
                        if (ok) await repo.signOut();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BecomeMemberScreen extends ConsumerStatefulWidget {
  const BecomeMemberScreen({super.key});
  @override
  ConsumerState<BecomeMemberScreen> createState() => _BecomeMemberScreenState();
}

class _BecomeMemberScreenState extends ConsumerState<BecomeMemberScreen> {
  String _method = 'bKash';
  final _sender = TextEditingController(), _trx = TextEditingController();
  bool _busy = false, _submitted = false;

  @override
  void dispose() {
    _sender.dispose();
    _trx.dispose();
    super.dispose();
  }

  Future<void> _submit(AppUser u) async {
    if (_sender.text.trim().isEmpty || _trx.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter sender number and Transaction ID.')));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).submitMembershipPayment(MembershipPayment(
            trxId: _trx.text.trim().toUpperCase(),
            uid: u.uid,
            userName: u.name,
            regNo: u.regNo,
            method: _method,
            senderNumber: _sender.text.trim(),
            createdAt: DateTime.now(),
          ));
      if (mounted) setState(() => _submitted = true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final text = Theme.of(context).textTheme;
    if (user == null) return const Scaffold(body: SizedBox.shrink());

    return Scaffold(
      appBar: AppBar(title: const Text('Become a member')),
      body: _submitted
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.schedule, size: 48),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Payment submitted', style: text.headlineMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text('The treasurer checks your Transaction ID against the statement, usually within 24 hours.', style: text.bodySmall, textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: () => context.pop(), child: const Text('Done'))),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Row(
                  children: [
                    Text('Membership fee', style: text.titleMedium),
                    const Spacer(),
                    Text('৳1,000', style: text.headlineLarge?.merge(AppTheme.tabular)),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Send Money to Society Treasurer', style: text.titleSmall),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text('01700-000000 (bKash / Nagad)', style: AppTheme.mono(14)),
                          const Spacer(),
                          TextButton(
                            onPressed: () {
                              Clipboard.setData(const ClipboardData(text: '01700000000'));
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Number copied')));
                            },
                            child: const Text('Copy'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SegmentedBar<String>(
                  items: const [('bKash', 'bKash'), ('Nagad', 'Nagad')],
                  selected: _method,
                  onChanged: (v) => setState(() => _method = v),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(controller: _sender, keyboardType: TextInputType.phone, style: AppTheme.tabular, decoration: const InputDecoration(labelText: 'Sender number')),
                const SizedBox(height: AppSpacing.md),
                TextField(controller: _trx, textCapitalization: TextCapitalization.characters, style: AppTheme.mono(), decoration: const InputDecoration(labelText: 'Transaction ID (TrxID)')),
                const SizedBox(height: AppSpacing.xl),
                SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : () => _submit(user), child: const Text('Submit for verification'))),
              ],
            ),
    );
  }
}

class MemberIdScreen extends ConsumerWidget {
  const MemberIdScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    if (user == null) return const Scaffold(body: SizedBox.shrink());
    final id = user.memberId ?? 'PENDING';
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Member ID card')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          // Exact desgin.zip member_id_card/code.html layout
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SweWordmark(height: 17),
                    Text('SUST SWE Society', style: text.bodySmall),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                AppAvatar(name: user.name, photoUrl: user.photoUrl, size: 88),
                const SizedBox(height: AppSpacing.md),
                Text(user.name, style: text.headlineMedium),
                const SizedBox(height: AppSpacing.lg),
                const Divider(),
                _metaRow('Reg. number', user.regNo, false),
                const Divider(),
                _metaRow('Session', user.session, false),
                const Divider(),
                _metaRow('Member ID', id, true),
                const Divider(),
                _metaRow('Valid till', 'Jun 2027', false),
                const Divider(),
                const SizedBox(height: AppSpacing.lg),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    border: Border.all(color: AppColors.divider),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: QrImageView(data: id, size: 132),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: id));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Member ID copied')));
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copy Member ID'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaRow(String label, String val, bool mono) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            Text(val, style: mono ? AppTheme.mono(15) : const TextStyle(fontSize: 15, fontWeight: FontWeight.w600).merge(AppTheme.tabular)),
          ],
        ),
      );
}

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});
  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _name = TextEditingController(), _bio = TextEditingController(), _skills = TextEditingController();
  final _comp = TextEditingController(), _role = TextEditingController(), _loc = TextEditingController();
  final _li = TextEditingController(), _gh = TextEditingController(), _fb = TextEditingController(), _ig = TextEditingController(), _cf = TextEditingController(), _web = TextEditingController();
  bool _mentor = false, _saving = false;

  @override
  void initState() {
    super.initState();
    final u = ref.read(repositoryProvider).currentUser;
    if (u != null) {
      _name.text = u.name;
      _bio.text = u.bio;
      _skills.text = u.skills.join(', ');
      _comp.text = u.company;
      _role.text = u.jobRole;
      _loc.text = u.location;
      _mentor = u.openToMentor;
      _li.text = u.links.linkedin;
      _gh.text = u.links.github;
      _fb.text = u.links.facebook;
      _ig.text = u.links.instagram;
      _cf.text = u.links.codeforces;
      _web.text = u.links.portfolio;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _bio, _skills, _comp, _role, _loc, _li, _gh, _fb, _ig, _cf, _web]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final u = ref.read(repositoryProvider).currentUser;
    if (u == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).updateMyProfile(u.copyWith(
            name: _name.text.trim(),
            bio: _bio.text.trim(),
            skills: _skills.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).take(5).toList(),
            company: _comp.text.trim(),
            jobRole: _role.text.trim(),
            location: _loc.text.trim(),
            openToMentor: _mentor,
            links: SocialLinks(linkedin: _li.text, github: _gh.text, facebook: _fb.text, instagram: _ig.text, codeforces: _cf.text, portfolio: _web.text),
          ));
      if (mounted) context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAlumni = ref.watch(currentUserProvider).value?.type == UserType.alumni;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        actions: [TextButton(onPressed: _saving ? null : _save, style: TextButton.styleFrom(foregroundColor: AppColors.primary), child: const Text('Save'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          for (final (ctrl, label, maxLines) in [
            (_name, 'Full name', 1),
            (_bio, 'One-line bio (Bangla or English)', 3),
            (_skills, 'Skills (comma separated, max 5)', 1),
            if (isAlumni) ...[(_comp, 'Company', 1), (_role, 'Role', 1), (_loc, 'Location', 1)],
            (_li, 'LinkedIn', 1),
            (_gh, 'GitHub', 1),
            (_fb, 'Facebook', 1),
            (_ig, 'Instagram', 1),
            (_cf, 'Codeforces', 1),
            (_web, 'Portfolio URL', 1),
          ]) ...[
            TextField(controller: ctrl, maxLines: maxLines, decoration: InputDecoration(labelText: label)),
            const SizedBox(height: AppSpacing.md),
          ],
          if (isAlumni)
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Open to mentoring'), value: _mentor, activeTrackColor: AppColors.primary, onChanged: (v) => setState(() => _mentor = v)),
        ],
      ),
    );
  }
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    if (user == null) return const Scaffold(body: SizedBox.shrink());
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () => ref.read(repositoryProvider).markAllNotificationsRead(user.uid),
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: ref.watch(notificationsProvider(user.uid)).when(
            loading: () => const SkeletonList(count: 3),
            error: (_, _) => const EmptyStateView(icon: Icons.error_outline, title: 'Could not load notifications'),
            data: (items) {
              if (items.isEmpty) return const EmptyStateView(icon: Icons.notifications_none, title: "You're all caught up");
              return ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, i) {
                  final n = items[i];
                  return Container(
                    color: n.read ? AppColors.surface : AppColors.surfaceSubtle,
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!n.read)
                          Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 6, right: 10), decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
                        Expanded(child: Text(n.text, style: text.bodyMedium)),
                        const SizedBox(width: AppSpacing.sm),
                        Text(AppUtils.relativeTime(n.createdAt), style: text.bodySmall?.merge(AppTheme.tabular)),
                      ],
                    ),
                  );
                },
              );
            },
          ),
    );
  }
}
