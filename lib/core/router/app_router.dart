import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/admin/admin_committees_screen.dart';
import '../../features/admin/admin_console_screen.dart';
import '../../features/admin/admin_management_screen.dart';
import '../../features/admin/admin_persons_screen.dart';
import '../../features/admin/admin_settings_screen.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/onboarding_screen.dart';
import '../../features/auth/pending_approval_screen.dart';
import '../../features/auth/verify_otp_screen.dart';
import '../../features/complaints/raise_concern_screen.dart';
import '../../features/complaints/track_concern_screen.dart';
import '../../features/events/academic_calendar_screen.dart';
import '../../features/events/event_detail_screen.dart';
import '../../features/events/events_screen.dart';
import '../../features/feed/feed_screen.dart';
import '../../features/feed/my_posts_screen.dart';
import '../../features/feed/post_detail_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/people/committee_detail_screen.dart';
import '../../features/people/connections_screen.dart';
import '../../features/people/people_screen.dart';
import '../../features/people/person_profile_screen.dart';
import '../../features/profile/account_security_screen.dart';
import '../../features/profile/edit_profile_screen.dart';
import '../../features/profile/member_id_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/wall/wall_screen.dart';
import '../models/models.dart';
import '../providers/app_providers.dart';
import '../widgets/app_shell.dart';
import '../widgets/common_widgets.dart';
import '../widgets/swe_wordmark.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

class _RouterNotifier extends ChangeNotifier {
  _RouterNotifier(Ref ref) {
    ref.listen<AsyncValue<AppUser?>>(authProvider, (_, _) {
      notifyListeners();
    });
  }
}

const _publicAuthRoutes = {
  '/auth',
  '/verify-otp',
  '/forgot-password',
};

const _authGateRoutes = {
  '/splash',
  '/auth',
  '/verify-otp',
  '/forgot-password',
  '/onboarding',
  '/pending',
};

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = _RouterNotifier(ref);
  ref.onDispose(notifier.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: notifier,
    redirect: (context, state) {
      final userAsync = ref.read(authProvider);
      final loc = state.matchedLocation;

      if (userAsync.isLoading && !userAsync.hasValue) {
        return loc == '/splash' ? null : '/splash';
      }

      final user = userAsync.value;
      if (user == null) {
        return _publicAuthRoutes.contains(loc) ? null : '/auth';
      }
      if (!user.emailVerified) {
        return loc == '/verify-otp' ? null : '/verify-otp';
      }
      if (!user.onboardingComplete) {
        return loc == '/onboarding' ? null : '/onboarding';
      }
      if (user.status == UserStatus.pendingApproval || !user.isActive) {
        return loc == '/pending' ? null : '/pending';
      }
      if (loc.startsWith('/admin') && !user.isCommitteeOrAbove) {
        return '/feed';
      }
      if ((loc == '/admin/settings' ||
              loc == '/admin/admins' ||
              loc == '/admin/committees') &&
          !user.isPrimaryAdmin) {
        return '/admin';
      }
      if (_authGateRoutes.contains(loc)) {
        return '/feed';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const _AuthSplashScreen(),
      ),
      GoRoute(
        path: '/auth',
        builder: (_, _) => const AuthScreen(),
      ),
      GoRoute(
        path: '/verify-otp',
        builder: (_, state) {
          final extra = state.extra;
          if (extra is VerifyOtpArgs) {
            return VerifyOtpScreen(
              email: extra.email,
              initialCooldown: extra.initialCooldown,
            );
          }
          final qEmail = state.uri.queryParameters['email'];
          return VerifyOtpScreen(
            email: extra is String ? extra : qEmail,
          );
        },
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, state) => ForgotPasswordScreen(
          initialEmail: state.extra as String?,
        ),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/pending',
        builder: (_, _) => const PendingApprovalScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/feed',
                builder: (_, _) => const FeedScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/people',
                builder: (_, _) => const PeopleScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/events',
                builder: (_, _) => const EventsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/wall',
                builder: (_, _) => const WallScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/feed/post/:id',
        builder: (_, state) => PostDetailScreen(
          postId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/people/committee/:id',
        builder: (_, state) {
          final extra = state.extra;
          if (extra is CommitteeMember) {
            return CommitteeDetailScreen(member: extra);
          }
          final id = state.pathParameters['id']!;
          final active = ref.read(activeCommitteeProvider).value;
          final list = active?.members ?? const <CommitteeMember>[];
          for (final m in list) {
            if (m.id == id || m.personId == id) {
              return CommitteeDetailScreen(member: m);
            }
          }
          return Scaffold(
            appBar: AppBar(title: const Text('Committee')),
            body: const EmptyStateView(
              icon: Icons.person_off_outlined,
              title: 'Committee member not found',
            ),
          );
        },
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/people/user/:personId',
        builder: (_, state) => PersonProfileScreen(
          personId: state.pathParameters['personId']!,
          initialPerson: state.extra is PersonSummary
              ? state.extra as PersonSummary
              : null,
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/people/connections',
        builder: (_, _) => const ConnectionsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/events/detail/:id',
        builder: (_, state) {
          final extra = state.extra;
          if (extra is EventItem) {
            return EventDetailScreen(event: extra);
          }
          final id = state.pathParameters['id']!;
          final list =
              ref.read(eventsProvider).value?.items ?? const <EventItem>[];
          for (final e in list) {
            if (e.id == id) return EventDetailScreen(event: e);
          }
          return Scaffold(
            appBar: AppBar(title: const Text('Event')),
            body: const EmptyStateView(
              icon: Icons.event_busy_outlined,
              title: 'Event not found',
            ),
          );
        },
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/events/calendar',
        builder: (_, _) => const AcademicCalendarScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/complaints/raise',
        builder: (_, _) => const RaiseConcernScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/complaints/track',
        builder: (_, state) => TrackConcernScreen(
          initialCode: state.extra as String?,
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/profile/edit',
        builder: (_, _) => const EditProfileScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/profile/id-card',
        builder: (_, _) => const MemberIdScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/profile/my-posts',
        builder: (_, _) => const MyPostsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/profile/security',
        builder: (_, _) => const AccountSecurityScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/admin',
        builder: (_, _) => const AdminConsoleScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/admin/persons',
        builder: (_, _) => const AdminPersonsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/admin/committees',
        builder: (_, _) => const AdminCommitteesScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/admin/admins',
        builder: (_, _) => const AdminManagementScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/admin/settings',
        builder: (_, _) => const AdminSettingsScreen(),
      ),
    ],
  );
});

class _AuthSplashScreen extends StatelessWidget {
  const _AuthSplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SweLogo(height: 84),
            SizedBox(height: 24),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        ),
      ),
    );
  }
}
