import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

/// Full-height bottom sheet for creating a post.
/// Supports Bangla/English text, optional link & image URL, and Posting as Me / Society.
Future<void> showCreatePostSheet(BuildContext context, AppUser user) async {
  if (!user.canPost) {
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Posting is for members',
              style: Theme.of(ctx).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Pay the ৳1,000 membership fee to the society treasurer to unlock posting on the feed and your digital member ID.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.push('/people');
                },
                child: const Text('View committee contacts'),
              ),
            ),
          ],
        ),
      ),
    );
    return;
  }

  final submitted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CreatePostSheetBody(user: user),
  );

  if (submitted == true && context.mounted) {
    final directLive = user.isCommitteeOrAbove;
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.schedule, size: 40, color: AppColors.ink),
            const SizedBox(height: AppSpacing.md),
            Text(
              directLive ? 'Post submitted' : 'Sent for review',
              style: Theme.of(ctx).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'You can check approval status anytime in My posts.',
              style: Theme.of(ctx).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.push('/profile/my-posts');
                },
                child: const Text('View my posts'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreatePostSheetBody extends ConsumerStatefulWidget {
  final AppUser user;
  const _CreatePostSheetBody({required this.user});

  @override
  ConsumerState<_CreatePostSheetBody> createState() =>
      _CreatePostSheetBodyState();
}

class _CreatePostSheetBodyState extends ConsumerState<_CreatePostSheetBody> {
  final _textCtrl = TextEditingController();
  final _linkCtrl = TextEditingController();
  final _imageCtrl = TextEditingController();
  bool _asSociety = false;
  bool _showLink = false;
  bool _showImage = false;
  bool _submitting = false;

  @override
  void dispose() {
    _textCtrl.dispose();
    _linkCtrl.dispose();
    _imageCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_textCtrl.text.trim().isEmpty) return;
    setState(() => _submitting = true);
    try {
      await ref.read(repositoryProvider).createPost(
            author: widget.user,
            text: _textCtrl.text,
            asSociety: _asSociety,
            linkUrl: _showLink ? _linkCtrl.text : null,
            imageUrl: _showImage ? _imageCtrl.text : null,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on AuthFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not submit post. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _textCtrl.text.trim().isNotEmpty && !_submitting;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  const Expanded(
                    child: Text(
                      'New post',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: canSubmit ? _submit : null,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      disabledForegroundColor: AppColors.textSecondary,
                    ),
                    child: const Text('Submit'),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  Row(
                    children: [
                      AppAvatar(
                        name: _asSociety ? 'SWE' : widget.user.name,
                        photoUrl: _asSociety ? '' : widget.user.photoUrl,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _asSociety ? 'SUST SWE Society' : widget.user.name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            if (widget.user.isCommitteeOrAbove)
                              DropdownButton<bool>(
                                value: _asSociety,
                                isDense: true,
                                underline: const SizedBox.shrink(),
                                items: const [
                                  DropdownMenuItem(
                                    value: false,
                                    child: Text('Posting as: Me'),
                                  ),
                                  DropdownMenuItem(
                                    value: true,
                                    child: Text('Posting as: Society'),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _asSociety = v);
                                },
                              )
                            else
                              Text(
                                widget.user.session,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: _textCtrl,
                    autofocus: true,
                    maxLines: null,
                    minLines: 5,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'What do you want to share? (Bangla or English)',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  if (_showLink) ...[
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _linkCtrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Link URL',
                        hintText: 'https://forms.gle/...',
                        prefixIcon: Icon(Icons.link),
                      ),
                    ),
                  ],
                  if (_showImage) ...[
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _imageCtrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Image URL (optional)',
                        hintText: 'https://...',
                        prefixIcon: Icon(Icons.image_outlined),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Add link',
                    onPressed: () => setState(() => _showLink = !_showLink),
                    icon: Icon(
                      Icons.link,
                      color: _showLink ? AppColors.primary : AppColors.ink,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Add image URL',
                    onPressed: () => setState(() => _showImage = !_showImage),
                    icon: Icon(
                      Icons.image_outlined,
                      color: _showImage ? AppColors.primary : AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      _asSociety
                          ? 'Official society posts publish immediately.'
                          : 'A moderator reviews posts before they go live.',
                      style: Theme.of(context).textTheme.bodySmall,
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
}
