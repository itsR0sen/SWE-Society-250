import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/admin/admin_screen.dart';
import '../../features/auth/auth_screens.dart';
import '../../features/complaints/complaints_screens.dart';
import '../../features/events/events_screens.dart';
import '../../features/feed/feed_screens.dart';
import '../../features/people/people_screens.dart';
import '../../features/profile/profile_screens.dart';
import '../../features/wall/wall_screen.dart';
import '../models/models.dart';
import '../providers/app_providers.dart';
import '../widgets/app_shell.dart';

final _rootKey = GlobalKey<NavigatorState>();

class _RouterNotifier extends ChangeNotifier {
  _RouterNotifier(Ref ref) {
    ref.listen<AsyncValue<AppUser?>>(currentUserProvider, (_, _) => notifyListeners());
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = _RouterNotifier(ref);
  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/welcome',
    refreshListenable: notifier,
    redirect: (_, state) {
      final userAsync = ref.read(currentUserProvider);
      if (userAsync.isLoading) return null;
      final user = userAsync.value;
      final loc = state.matchedLocation;
      if (user == null) return loc == '/welcome' ? null : '/welcome';
      if (!user.onboardingComplete) return loc == '/onboarding' ? null : '/onboarding';
      if (!user.approved) return loc == '/pending' ? null : '/pending';
      if (loc == '/welcome' || loc == '/onboarding' || loc == '/pending') return '/feed';
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/pending', builder: (_, _) => const PendingApprovalScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/feed', builder: (_, _) => const FeedScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/people', builder: (_, _) => const PeopleScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/events', builder: (_, _) => const EventsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/wall', builder: (_, _) => const WallScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen())]),
        ],
      ),
      GoRoute(parentNavigatorKey: _rootKey, path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/feed/post/:id', builder: (_, s) => PostDetailScreen(postId: s.pathParameters['id']!)),
      GoRoute(parentNavigatorKey: _rootKey, path: '/people/committee/:id', builder: (_, s) => CommitteeDetailScreen(member: s.extra as CommitteeMember)),
      GoRoute(parentNavigatorKey: _rootKey, path: '/people/user/:uid', builder: (_, s) => PersonProfileScreen(uid: s.pathParameters['uid']!, initialUser: s.extra as AppUser?)),
      GoRoute(parentNavigatorKey: _rootKey, path: '/people/connections', builder: (_, _) => const ConnectionsScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/events/detail/:id', builder: (_, s) => EventDetailScreen(event: s.extra as EventItem)),
      GoRoute(parentNavigatorKey: _rootKey, path: '/events/calendar', builder: (_, _) => const AcademicCalendarScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/complaints/raise', builder: (_, _) => const RaiseConcernScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/complaints/track', builder: (_, s) => TrackConcernScreen(initialCode: s.extra as String?)),
      GoRoute(parentNavigatorKey: _rootKey, path: '/profile/edit', builder: (_, _) => const EditProfileScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/profile/id-card', builder: (_, _) => const MemberIdScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/profile/my-posts', builder: (_, _) => const MyPostsScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/profile/become-member', builder: (_, _) => const BecomeMemberScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/admin', builder: (_, _) => const AdminConsoleScreen()),
    ],
  );
});
