import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/step_up_dialog.dart';

class AdminManagementScreen extends ConsumerStatefulWidget {
  const AdminManagementScreen({super.key});

  @override
  ConsumerState<AdminManagementScreen> createState() =>
      _AdminManagementScreenState();
}

class _AdminManagementScreenState extends ConsumerState<AdminManagementScreen> {
  bool _loading = true;
  String? _error;
  List<PersonSummary> _admins = const [];
  String? _busyPersonId;

  @override
  void initState() {
    super.initState();
    _loadAdmins();
  }

  Future<void> _loadAdmins({PersonSummary? ensureIncluded}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(appRepositoryProvider);
      final collected = <PersonSummary>[];
      final seenIds = <String>{};
      String? cursor;
      for (var pageIndex = 0; pageIndex < 20; pageIndex++) {
        final page = await repo.listPersons(
          role: PersonRole.admin,
          limit: 50,
          cursor: cursor,
        );
        for (final p in page.items) {
          if ((p.isPrimaryAdmin || p.isAdmin) && seenIds.add(p.personId)) {
            collected.add(p);
          }
        }
        if (!page.hasMore ||
            page.nextCursor == null ||
            page.nextCursor!.isEmpty) {
          break;
        }
        cursor = page.nextCursor;
      }
      if (ensureIncluded != null &&
          (ensureIncluded.isPrimaryAdmin || ensureIncluded.isAdmin) &&
          seenIds.add(ensureIncluded.personId)) {
        collected.add(ensureIncluded);
      }
      collected.sort((a, b) {
        if (a.isPrimaryAdmin != b.isPrimaryAdmin) {
          return a.isPrimaryAdmin ? -1 : 1;
        }
        return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
      });
      if (!mounted) return;
      setState(() {
        _admins = collected;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load admin accounts.';
        _loading = false;
      });
    }
  }

  Future<void> _removeAdmin(PersonSummary target) async {
    if (target.isPrimaryAdmin) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Remove admin',
      message:
          'Remove admin privileges from ${target.fullName}? They will no longer be able to access admin tools.',
      confirmLabel: 'Remove',
    );
    if (!confirmed || !mounted) return;

    final confirmedTwice = await showConfirmDialog(
      context,
      title: 'Are you sure?',
      message: 'Confirm revoking Admin role from ${target.fullName}.',
      confirmLabel: 'Yes',
      cancelLabel: 'No',
    );
    if (!confirmedTwice || !mounted) return;

    final stepUpToken = await showStepUpDialog(
      context,
      ref,
      title: 'Confirm Admin Removal',
      subtitle:
          'Enter your General Secretary password to remove ${target.fullName} from Admins.',
    );
    if (stepUpToken == null || !mounted) return;

    setState(() => _busyPersonId = target.personId);
    try {
      await ref.read(appRepositoryProvider).revokeRole(
            target.personId,
            PersonRole.admin,
            stepUpToken: stepUpToken,
          );
      if (!mounted) return;
      ref.invalidate(adminPersonsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${target.fullName} removed from Admins.'),
        ),
      );
      await _loadAdmins();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busyPersonId = null);
    }
  }

  Future<void> _openAddAdminSheet() async {
    final searchCtrl = TextEditingController();
    List<PersonSummary> results = const [];
    PersonSummary? selected;
    bool searching = false;
    bool saving = false;

    final adminIds = _admins.map((a) => a.personId).toSet();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            MediaQuery.viewInsetsOf(ctx).bottom + AppSpacing.lg,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add Admin',
                  style: Theme.of(ctx).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Search any verified person to grant Admin privileges.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: searchCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Search by name, reg no, or email',
                          isDense: true,
                        ),
                        onSubmitted: (_) async {
                          if (searching) return;
                          setSheetState(() => searching = true);
                          try {
                            final page = await ref
                                .read(appRepositoryProvider)
                                .listPersons(
                                  q: searchCtrl.text.trim(),
                                  limit: 15,
                                );
                            if (ctx.mounted) {
                              setSheetState(() {
                                results = page.items
                                    .where(
                                      (p) =>
                                          !adminIds.contains(p.personId) &&
                                          !p.isAdmin &&
                                          !p.isPrimaryAdmin,
                                    )
                                    .toList();
                                selected = null;
                              });
                            }
                          } finally {
                            if (ctx.mounted) {
                              setSheetState(() => searching = false);
                            }
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      onPressed: searching
                          ? null
                          : () async {
                              setSheetState(() => searching = true);
                              try {
                                final page = await ref
                                    .read(appRepositoryProvider)
                                    .listPersons(
                                      q: searchCtrl.text.trim(),
                                      limit: 15,
                                    );
                                if (ctx.mounted) {
                                  setSheetState(() {
                                    results = page.items
                                        .where(
                                          (p) =>
                                              !adminIds.contains(p.personId) &&
                                              !p.isAdmin &&
                                              !p.isPrimaryAdmin,
                                        )
                                        .toList();
                                    selected = null;
                                  });
                                }
                              } on ApiException catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(e.message)),
                                  );
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setSheetState(() => searching = false);
                                }
                              }
                            },
                      child: searching
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Find'),
                    ),
                  ],
                ),
                if (results.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  RadioGroup<String>(
                    groupValue: selected?.personId,
                    onChanged: (pid) {
                      if (pid == null) return;
                      final match = results
                          .where((e) => e.personId == pid)
                          .firstOrNull;
                      if (match != null) {
                        setSheetState(() => selected = match);
                      }
                    },
                    child: Column(
                      children: [
                        for (final p in results)
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: p.personId,
                            activeColor: AppColors.primary,
                            title: Text(p.fullName),
                            subtitle: Text(
                              '${p.kind.label}${p.regNo != null ? ' · ${p.regNo}' : ''}${p.email != null ? ' · ${p.email}' : ''}',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saving || selected == null
                        ? null
                        : () async {
                            final target = selected!;
                            final stepUpToken = await showStepUpDialog(
                              ctx,
                              ref,
                              title: 'Confirm Grant Admin',
                              subtitle:
                                  'Enter your General Secretary password to make ${target.fullName} an Admin.',
                            );
                            if (stepUpToken == null || !ctx.mounted) return;

                            var popped = false;
                            setSheetState(() => saving = true);
                            try {
                              final updated = await ref
                                  .read(appRepositoryProvider)
                                  .grantRole(
                                    target.personId,
                                    PersonRole.admin,
                                    stepUpToken: stepUpToken,
                                  );
                              if (ctx.mounted) {
                                popped = true;
                                Navigator.of(ctx).pop();
                              }
                              if (mounted) {
                                ref.invalidate(adminPersonsProvider);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      '${target.fullName} is now an Admin.',
                                    ),
                                  ),
                                );
                                await _loadAdmins(ensureIncluded: updated);
                              }
                            } on ApiException catch (e) {
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(e.message)),
                                );
                              }
                            } finally {
                              if (!popped && ctx.mounted) {
                                setSheetState(() => saving = false);
                              }
                            }
                          },
                    child: const Text('Grant Admin role'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 500), () {
      searchCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).value;
    if (me == null || !me.isPrimaryAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin panel management')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'General Secretary only',
          subtitle:
              'Only the current General Secretary (Primary Admin) can add or remove admins.',
        ),
      );
    }

    final coAdminsCount = _admins.where((a) => !a.isPrimaryAdmin).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Admin panel management')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddAdminSheet,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add admin'),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadAdmins,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      EmptyStateView(
                        icon: Icons.error_outline,
                        title: 'Could not load admins',
                        subtitle: _error!,
                        actionLabel: 'Retry',
                        onAction: _loadAdmins,
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      96,
                    ),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.surface2,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(color: AppColors.divider),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.shield_outlined,
                                  color: AppColors.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Text(
                                  'Primary Admin Authority (GS)',
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Only you as the current General Secretary can access this dashboard to add or remove admins. Other admins cannot manage admin roles.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                _CountChip(
                                  label: 'Total Admins',
                                  count: _admins.length,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                _CountChip(
                                  label: 'Delegated Admins',
                                  count: coAdminsCount,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'CURRENT ADMINS',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              letterSpacing: 0.8,
                              color: AppColors.textSecondary,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_admins.isEmpty)
                        const EmptyStateView(
                          icon: Icons.admin_panel_settings_outlined,
                          title: 'No admins found',
                          subtitle: 'Tap Add admin to assign an admin.',
                        )
                      else
                        for (final admin in _admins) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(
                                color: admin.isPrimaryAdmin
                                    ? AppColors.primary
                                    : AppColors.divider,
                              ),
                            ),
                            child: Row(
                              children: [
                                AppAvatar(
                                  name: admin.fullName,
                                  photoUrl: admin.photoUrl,
                                  size: 44,
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            admin.fullName,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium,
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: admin.isPrimaryAdmin
                                                  ? AppColors.primary
                                                  : AppColors.surface2,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              admin.isPrimaryAdmin
                                                  ? 'GS · Ultimate'
                                                  : 'Admin',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: admin.isPrimaryAdmin
                                                        ? Colors.white
                                                        : AppColors.ink,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        admin.email ??
                                            admin.regNo ??
                                            admin.kind.label,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                if (!admin.isPrimaryAdmin)
                                  IconButton(
                                    tooltip: 'Remove admin',
                                    onPressed: _busyPersonId == admin.personId
                                        ? null
                                        : () => _removeAdmin(admin),
                                    icon: _busyPersonId == admin.personId
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.remove_circle_outline,
                                            color: AppColors.primary,
                                          ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                    ],
                  ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  final String label;
  final int count;
  const _CountChip({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$count',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.merge(AppTheme.tabular),
            ),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
