import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/api_repository.dart';
import '../data/app_repository.dart';
import '../models/models.dart';
import '../network/api_client.dart';
import '../network/token_store.dart';

// ==================== CORE INFRASTRUCTURE ====================

final apiBaseUrlProvider = Provider<String>((ref) {
  return const String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:4000',
  );
});

final tokenStoreProvider = Provider<TokenStore>((ref) {
  return const SecureTokenStore();
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  final tokenStore = ref.watch(tokenStoreProvider);
  return ApiClient(
    baseUrl: baseUrl,
    tokenStore: tokenStore,
    onSessionExpired: () {
      ref.read(authProvider.notifier).handleSessionExpired();
    },
  );
});

final appRepositoryProvider = Provider<AppRepository>((ref) {
  return ApiRepository(
    apiClient: ref.watch(apiClientProvider),
    tokenStore: ref.watch(tokenStoreProvider),
  );
});

// ==================== LIFECYCLE & AUTH FLOW STATE ====================

class AppResumedNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void setResumed(bool resumed) {
    state = resumed;
  }
}

final appResumedProvider =
    NotifierProvider<AppResumedNotifier, bool>(AppResumedNotifier.new);

class PendingEmailNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setEmail(String? email) {
    state = email;
  }
}

final pendingVerificationEmailProvider =
    NotifierProvider<PendingEmailNotifier, String?>(PendingEmailNotifier.new);

// ==================== PUBLIC SETTINGS ====================

class PublicSettingsNotifier extends AsyncNotifier<PublicSettings> {
  @override
  Future<PublicSettings> build() async {
    try {
      return await ref.watch(appRepositoryProvider).getPublicSettings();
    } catch (_) {
      return const PublicSettings.defaults();
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(appRepositoryProvider).getPublicSettings(),
    );
  }

  Future<PublicSettings> updateIdentitySettings({
    String? studentEmailDomain,
    String? studentDeptCode,
    int? minSessionYear,
    int? rollMin,
    int? rollMax,
    String? facultyEmailDomain,
    List<String>? facultyDeptCodes,
    int? membershipFeeBdt,
    int? concernOverdueDays,
    required String stepUpToken,
  }) async {
    final updated =
        await ref.read(appRepositoryProvider).updateIdentitySettings(
              studentEmailDomain: studentEmailDomain,
              studentDeptCode: studentDeptCode,
              minSessionYear: minSessionYear,
              rollMin: rollMin,
              rollMax: rollMax,
              facultyEmailDomain: facultyEmailDomain,
              facultyDeptCodes: facultyDeptCodes,
              membershipFeeBdt: membershipFeeBdt,
              concernOverdueDays: concernOverdueDays,
              stepUpToken: stepUpToken,
            );
    if (ref.mounted) {
      state = AsyncData(updated);
    }
    return updated;
  }
}

final publicSettingsProvider =
    AsyncNotifierProvider<PublicSettingsNotifier, PublicSettings>(
  PublicSettingsNotifier.new,
);

// ==================== AUTH NOTIFIER ====================

class AuthNotifier extends AsyncNotifier<AppUser?> {
  @override
  Future<AppUser?> build() async {
    return ref.watch(appRepositoryProvider).restoreSession();
  }

  Future<AuthIdentifyResult> identifyEmail(String email) {
    return ref.read(appRepositoryProvider).identifyEmail(email);
  }

  Future<AppUser?> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final user = await ref.read(appRepositoryProvider).signUp(
          email: email,
          password: password,
          fullName: fullName,
        );
    if (!ref.mounted) return user;
    ref.read(pendingVerificationEmailProvider.notifier).setEmail(email.trim().toLowerCase());
    if (user != null) {
      state = AsyncData(user);
    }
    return user;
  }

  Future<AppUser> verifyOtp({
    required String email,
    required String otp,
  }) async {
    final user = await ref.read(appRepositoryProvider).verifyOtp(
          email: email,
          otp: otp,
        );
    if (!ref.mounted) return user;
    ref.read(pendingVerificationEmailProvider.notifier).setEmail(null);
    state = AsyncData(user);
    return user;
  }

  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    final user = await ref.read(appRepositoryProvider).login(
          email: email,
          password: password,
        );
    if (!ref.mounted) return user;
    if (!user.emailVerified) {
      ref.read(pendingVerificationEmailProvider.notifier).setEmail(user.email);
    } else {
      ref.read(pendingVerificationEmailProvider.notifier).setEmail(null);
    }
    state = AsyncData(user);
    return user;
  }

  Future<AppUser> completeOnboarding(Map<String, dynamic> payload) async {
    final user =
        await ref.read(appRepositoryProvider).completeOnboarding(payload);
    if (ref.mounted) {
      state = AsyncData(user);
    }
    return user;
  }

  Future<AppUser> updateMyProfile(Map<String, dynamic> payload) async {
    final user = await ref.read(appRepositoryProvider).updateMyProfile(payload);
    if (ref.mounted) {
      state = AsyncData(user);
    }
    return user;
  }

  Future<AppUser?> refreshUser() async {
    try {
      final user = await ref.read(appRepositoryProvider).getMe();
      if (ref.mounted) {
        state = AsyncData(user);
      }
      return user;
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await ref.read(tokenStoreProvider).clear();
        if (ref.mounted) {
          state = const AsyncData(null);
        }
        return null;
      }
      rethrow;
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await ref.read(appRepositoryProvider).changePassword(
          currentPassword: currentPassword,
          newPassword: newPassword,
        );
    if (ref.mounted) {
      ref.read(pendingVerificationEmailProvider.notifier).setEmail(null);
      state = const AsyncData(null);
    }
  }

  Future<void> logout() async {
    await ref.read(appRepositoryProvider).logout();
    if (ref.mounted) {
      ref.read(pendingVerificationEmailProvider.notifier).setEmail(null);
      state = const AsyncData(null);
    }
  }

  void handleSessionExpired() {
    if (!ref.mounted) return;
    ref.read(pendingVerificationEmailProvider.notifier).setEmail(null);
    if (state.value != null) {
      state = const AsyncData(null);
    }
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AppUser?>(
  AuthNotifier.new,
);

// ==================== NOTIFICATIONS (60s FOREGROUND POLLING) ====================

class NotificationsNotifier extends AsyncNotifier<NotificationsPage> {
  Timer? _pollTimer;

  @override
  Future<NotificationsPage> build() async {
    final user = ref.watch(authProvider).value;
    _pollTimer?.cancel();
    _pollTimer = null;

    if (user == null || !user.isActive) {
      return NotificationsPage.empty();
    }

    _pollTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!ref.mounted) return;
      final isResumed = ref.read(appResumedProvider);
      final currentUser = ref.read(authProvider).value;
      if (isResumed && currentUser != null && currentUser.isActive) {
        refresh();
      }
    });

    ref.listen<bool>(appResumedProvider, (prev, next) {
      if (prev == false && next == true) {
        final currentUser = ref.read(authProvider).value;
        if (currentUser != null && currentUser.isActive) {
          refresh();
        }
      }
    });

    ref.onDispose(() {
      _pollTimer?.cancel();
      _pollTimer = null;
    });

    return ref.read(appRepositoryProvider).listNotifications(limit: 20);
  }

  Future<void> refresh() async {
    final user = ref.read(authProvider).value;
    if (user == null || !user.isActive) return;
    try {
      final page =
          await ref.read(appRepositoryProvider).listNotifications(limit: 20);
      if (ref.mounted) {
        state = AsyncData(page);
      }
    } catch (e, st) {
      if (ref.mounted && !state.hasValue) {
        state = AsyncError(e, st);
      }
    }
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.nextCursor == null) {
      return;
    }
    final nextPage = await ref.read(appRepositoryProvider).listNotifications(
          cursor: current.nextCursor,
          limit: 20,
        );
    if (!ref.mounted) return;
    state = AsyncData(
      NotificationsPage(
        items: [...current.items, ...nextPage.items],
        nextCursor: nextPage.nextCursor,
        hasMore: nextPage.hasMore,
        unreadCount: nextPage.unreadCount,
      ),
    );
  }

  Future<void> markRead(String id) async {
    await ref.read(appRepositoryProvider).markNotificationRead(id);
    if (!ref.mounted) return;
    final current = state.value;
    if (current != null) {
      var decremented = 0;
      final updatedItems = current.items.map((n) {
        if (n.id == id && !n.isRead) {
          decremented = 1;
          return n.copyWith(readAt: DateTime.now());
        }
        return n;
      }).toList();
      final nextUnread = (current.unreadCount - decremented).clamp(0, 99999);
      state = AsyncData(
        NotificationsPage(
          items: updatedItems,
          nextCursor: current.nextCursor,
          hasMore: current.hasMore,
          unreadCount: nextUnread,
        ),
      );
    }
  }

  Future<void> markAllRead() async {
    await ref.read(appRepositoryProvider).markAllNotificationsRead();
    if (!ref.mounted) return;
    final current = state.value;
    if (current != null) {
      final now = DateTime.now();
      state = AsyncData(
        NotificationsPage(
          items: current.items
              .map((n) => n.isRead ? n : n.copyWith(readAt: now))
              .toList(),
          nextCursor: current.nextCursor,
          hasMore: current.hasMore,
          unreadCount: 0,
        ),
      );
    }
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, NotificationsPage>(
  NotificationsNotifier.new,
);

final unreadNotificationCountProvider = Provider<int>((ref) {
  return ref.watch(notificationsProvider).value?.unreadCount ?? 0;
});

// ==================== FEATURE PROVIDERS (FUTURE-BASED) ====================

final livePostsProvider =
    FutureProvider.family<CursorPage<PostItem>, String>((ref, filter) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listPosts(filter: filter);
});

final myPostsProvider = FutureProvider<CursorPage<PostItem>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listMyPosts();
});

final pendingPostsProvider = FutureProvider<CursorPage<PostItem>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.canModerateContent) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listPendingPosts();
});

final postByIdProvider =
    FutureProvider.family<PostItem, String>((ref, postId) async {
  return ref.watch(appRepositoryProvider).getPost(postId);
});

final postCommentsProvider =
    FutureProvider.family<CursorPage<CommentItem>, String>((ref, postId) async {
  return ref.watch(appRepositoryProvider).listComments(postId);
});

final directoryMembersProvider = FutureProvider.family<CursorPage<PersonSummary>,
    ({String? q, String? session})>((ref, args) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return CursorPage.empty();
  return ref
      .watch(appRepositoryProvider)
      .listMembers(q: args.q, session: args.session);
});

final directoryAlumniProvider = FutureProvider.family<CursorPage<PersonSummary>,
    ({String? q, String? session, String? domain, bool? openToMentor})>(
    (ref, args) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listAlumni(
        q: args.q,
        session: args.session,
        domain: args.domain,
        openToMentor: args.openToMentor,
      );
});

final directoryFacultyProvider = FutureProvider.family<CursorPage<PersonSummary>,
    ({String? q, String? deptCode})>((ref, args) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return CursorPage.empty();
  return ref
      .watch(appRepositoryProvider)
      .listFaculty(q: args.q, deptCode: args.deptCode);
});

final directoryPersonProvider =
    FutureProvider.family<PersonSummary, String>((ref, personId) async {
  return ref.watch(appRepositoryProvider).getDirectoryPerson(personId);
});

final adminPersonsProvider = FutureProvider.family<
    CursorPage<PersonSummary>,
    ({
      String? q,
      PersonKind? kind,
      UserStatus? status,
      bool? pendingApproval,
    })>((ref, args) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isModeratorOrAbove) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listPersons(
        q: args.q,
        kind: args.kind,
        status: args.status,
        pendingApproval: args.pendingApproval,
      );
});

final committeePositionsProvider =
    FutureProvider<List<CommitteePosition>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return const [];
  return ref.watch(appRepositoryProvider).listCommitteePositions();
});

final activeCommitteeProvider =
    FutureProvider<({CommitteeTerm? term, List<CommitteeMember> members})>(
        (ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) {
    return (term: null, members: const <CommitteeMember>[]);
  }
  return ref.watch(appRepositoryProvider).getActiveCommittee();
});

final committeeTermsProvider = FutureProvider<List<CommitteeTerm>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return const [];
  return ref.watch(appRepositoryProvider).listCommitteeTerms();
});

final committeeTermProvider = FutureProvider.family<
    ({CommitteeTerm term, List<CommitteeMember> members}),
    String>((ref, termId) async {
  return ref.watch(appRepositoryProvider).getCommitteeTerm(termId);
});

final myMembershipProvider = FutureProvider<MyMembershipSummary>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) {
    return const MyMembershipSummary(isPaidMember: false, source: 'none');
  }
  return ref.watch(appRepositoryProvider).getMyMembership();
});

final pendingMembershipRequestsProvider =
    FutureProvider<List<MembershipRequestItem>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isPrimaryAdmin) {
    return const [];
  }
  return ref
      .watch(appRepositoryProvider)
      .listMembershipRequests(status: 'pending');
});

final membershipsProvider = FutureProvider.family<CursorPage<MembershipInfo>,
    ({String? q, MembershipStatus? status})>((ref, args) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isModeratorOrAbove) return CursorPage.empty();
  return ref
      .watch(appRepositoryProvider)
      .listMemberships(q: args.q, status: args.status);
});

final connectionsProvider = FutureProvider<List<ConnectionItem>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return const [];
  return ref.watch(appRepositoryProvider).listConnections();
});

final eventsProvider = FutureProvider<CursorPage<EventItem>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listEvents();
});

final eventByIdProvider =
    FutureProvider.family<EventItem, String>((ref, id) async {
  return ref.watch(appRepositoryProvider).getEvent(id);
});

final calendarProvider = FutureProvider<List<CalendarEntry>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return const [];
  return ref.watch(appRepositoryProvider).listCalendar();
});

final achievementsProvider = FutureProvider.family<CursorPage<AchievementItem>,
    AchievementCategory?>((ref, category) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.isActive) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listAchievements(category: category);
});

final pendingAchievementsProvider =
    FutureProvider<CursorPage<AchievementItem>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.canModerateContent) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listPendingAchievements();
});

final reportsProvider = FutureProvider<CursorPage<ReportItem>>((ref) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.canManageReports) return CursorPage.empty();
  return ref.watch(appRepositoryProvider).listReports();
});

final concernsProvider = FutureProvider.family<CursorPage<ConcernItem>,
    ({ConcernStatus? status, ConcernRoute? route})>((ref, args) async {
  final user = ref.watch(authProvider).value;
  if (user == null || !user.canHandleConcerns) return CursorPage.empty();
  return ref
      .watch(appRepositoryProvider)
      .listConcerns(status: args.status, route: args.route);
});
