import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/auth_validators.dart';
import '../../core/widgets/common_widgets.dart';

/// Full-height bottom sheet for creating or editing a post.
/// Supports Bangla/English text, optional HTTPS link & image URL, and Posting as Me / Society.
Future<bool> showCreatePostSheet(
  BuildContext context,
  WidgetRef ref,
  AppUser user, {
  PostItem? editingPost,
}) async {
  if (!user.canPost) {
    await showModalBottomSheet<void>(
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
              'Pay the membership fee to the society treasurer to unlock posting on the feed and your digital member ID.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.go('/people');
                },
                child: const Text('View committee contacts'),
              ),
            ),
          ],
        ),
      ),
    );
    return false;
  }

  final created = await showModalBottomSheet<PostItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CreatePostSheetBody(
      user: user,
      editingPost: editingPost,
    ),
  );

  if (created != null && context.mounted) {
    ref.invalidate(livePostsProvider('all'));
    ref.invalidate(livePostsProvider('society'));
    ref.invalidate(livePostsProvider('students'));
    ref.invalidate(myPostsProvider);
    ref.invalidate(pendingPostsProvider);
    if (editingPost != null) {
      ref.invalidate(postByIdProvider(editingPost.id));
    }

    final isLive = created.status == PostStatus.live;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isLive ? Icons.check_circle_outline : Icons.schedule,
              size: 40,
              color: AppColors.ink,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              isLive
                  ? 'Post published'
                  : (editingPost != null ? 'Post resubmitted' : 'Sent for review'),
              style: Theme.of(ctx).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isLive
                  ? 'Your post is now live on the feed.'
                  : 'A moderator will review your post before it appears on the feed.',
              style: Theme.of(ctx).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  if (!isLive) {
                    context.push('/profile/my-posts');
                  }
                },
                child: Text(isLive ? 'Done' : 'View my posts'),
              ),
            ),
          ],
        ),
      ),
    );
    return true;
  }
  return false;
}

class _CreatePostSheetBody extends ConsumerStatefulWidget {
  final AppUser user;
  final PostItem? editingPost;

  const _CreatePostSheetBody({
    required this.user,
    this.editingPost,
  });

  @override
  ConsumerState<_CreatePostSheetBody> createState() =>
      _CreatePostSheetBodyState();
}

class _CreatePostSheetBodyState extends ConsumerState<_CreatePostSheetBody> {
  final _formKey = GlobalKey<FormState>();
  final _textCtrl = TextEditingController();
  final _linkCtrl = TextEditingController();
  final _imageCtrl = TextEditingController();
  bool _asSociety = false;
  bool _showLink = false;
  bool _showImage = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final editing = widget.editingPost;
    if (editing != null) {
      _textCtrl.text = editing.text;
      _asSociety = editing.asSociety && widget.user.canPostAsSociety;
      if (editing.linkUrl != null && editing.linkUrl!.isNotEmpty) {
        _showLink = true;
        _linkCtrl.text = editing.linkUrl!;
      }
      if (editing.imageUrl != null && editing.imageUrl!.isNotEmpty) {
        _showImage = true;
        _imageCtrl.text = editing.imageUrl!;
      }
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _linkCtrl.dispose();
    _imageCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_textCtrl.text.trim().isEmpty) return;
    setState(() => _submitting = true);
    try {
      final repo = ref.read(appRepositoryProvider);
      final link = _showLink ? _linkCtrl.text.trim() : null;
      final image = _showImage ? _imageCtrl.text.trim() : null;
      final PostItem result;
      if (widget.editingPost != null) {
        result = await repo.updatePost(
          widget.editingPost!.id,
          text: _textCtrl.text.trim(),
          asSociety: widget.user.canPostAsSociety ? _asSociety : null,
          linkUrl: (link == null || link.isEmpty) ? null : link,
          imageUrl: (image == null || image.isEmpty) ? null : image,
        );
      } else {
        result = await repo.createPost(
          text: _textCtrl.text.trim(),
          asSociety: widget.user.canPostAsSociety ? _asSociety : false,
          linkUrl: link?.isEmpty == true ? null : link,
          imageUrl: image?.isEmpty == true ? null : image,
        );
      }
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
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
    final isEditing = widget.editingPost != null;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Form(
          key: _formKey,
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
                      onPressed: () => Navigator.of(context).pop(null),
                      child: const Text('Cancel'),
                    ),
                    Expanded(
                      child: Text(
                        isEditing ? 'Edit post' : 'New post',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: canSubmit ? _submit : null,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        disabledForegroundColor: AppColors.textSecondary,
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(isEditing ? 'Save' : 'Submit'),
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
                          name: _asSociety ? 'SWE' : widget.user.fullName,
                          photoUrl: _asSociety ? '' : widget.user.photoUrl,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _asSociety
                                    ? 'SUST SWE Society'
                                    : widget.user.fullName,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              if (widget.user.canPostAsSociety)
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
                                    if (v != null) {
                                      setState(() => _asSociety = v);
                                    }
                                  },
                                )
                              else
                                Text(
                                  widget.user.subtitle,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TextFormField(
                      controller: _textCtrl,
                      autofocus: true,
                      maxLines: null,
                      minLines: 5,
                      onChanged: (_) => setState(() {}),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Write something to post.'
                          : null,
                      decoration: const InputDecoration(
                        hintText:
                            'What do you want to share? (Bangla or English)',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    if (_showLink) ...[
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _linkCtrl,
                        keyboardType: TextInputType.url,
                        validator: AuthValidators.validateOptionalHttpsUrl,
                        decoration: const InputDecoration(
                          labelText: 'Link URL (https://)',
                          hintText: 'https://forms.gle/...',
                          prefixIcon: Icon(Icons.link),
                        ),
                      ),
                    ],
                    if (_showImage) ...[
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _imageCtrl,
                        keyboardType: TextInputType.url,
                        validator: AuthValidators.validateOptionalHttpsUrl,
                        decoration: const InputDecoration(
                          labelText: 'Image URL (optional, https://)',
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
                      onPressed: () =>
                          setState(() => _showImage = !_showImage),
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
                            : (widget.user.kind == PersonKind.faculty
                                ? 'Faculty posts publish immediately.'
                                : 'A moderator reviews posts before they go live.'),
                        style: Theme.of(context).textTheme.bodySmall,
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
