import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sust_swe_society/app.dart';
import 'package:sust_swe_society/core/data/demo_repository.dart';
import 'package:sust_swe_society/core/models/models.dart';
import 'package:sust_swe_society/core/providers/app_providers.dart';
import 'package:sust_swe_society/core/router/app_router.dart';

/// Simulates network outages on mutations to test graceful error handling.
class NetworkFailureDemoRepository extends DemoRepository {
  bool failNextMutation = false;

  NetworkFailureDemoRepository({super.startSignedIn});

  void _maybeFail() {
    if (failNextMutation) {
      failNextMutation = false;
      throw const AuthFailure(
        'network-error',
        'Cannot reach server. Check your internet connection.',
      );
    }
  }

  @override
  Future<AppUser?> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    _maybeFail();
    return super.signInWithEmailPassword(email: email, password: password);
  }

  @override
  Future<void> completeOnboarding(AppUser updatedUser) async {
    _maybeFail();
    return super.completeOnboarding(updatedUser);
  }

  @override
  Future<void> createPost({
    required AppUser author,
    required String text,
    required bool asSociety,
    String? linkUrl,
    String? imageUrl,
  }) async {
    _maybeFail();
    return super.createPost(
      author: author,
      text: text,
      asSociety: asSociety,
      linkUrl: linkUrl,
      imageUrl: imageUrl,
    );
  }

  @override
  Future<String> submitAnonymousComplaint({
    required ComplaintRoute route,
    required String category,
    required String text,
  }) async {
    _maybeFail();
    return super.submitAnonymousComplaint(
      route: route,
      category: category,
      text: text,
    );
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('QA: Forms & Validation', () {
    testWidgets('Registration form blocks invalid inputs with inline errors',
        (tester) async {
      final repo = DemoRepository(startSignedIn: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      // Submit empty form
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your full name.'), findsOneWidget);
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Password must be at least 8 characters.'), findsOneWidget);

      // Mismatched confirm password
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Full name'), 'QA User');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Email address'),
          'qa@student.sust.edu');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'), 'StrongPass1');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Confirm password'), 'Different1');
      final submitBtn = find.widgetWithText(FilledButton, 'Create account');
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match.'), findsOneWidget);
    });
  });

  group('QA: User Permissions & Protected Screens', () {
    testWidgets('Unpaid student is blocked from posting with membership notice',
        (tester) async {
      final repo = DemoRepository(startSignedIn: true);
      await repo.switchDemoRole(UserRole.user, isMember: false);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Posting is for members'), findsOneWidget);
    });

    testWidgets('GS can access Admin Console and see moderation queues',
        (tester) async {
      final repo = DemoRepository(startSignedIn: true);
      await repo.switchDemoRole(UserRole.gs, isMember: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Admin console'));
      await tester.pumpAndSettle();

      expect(find.text('Post approval queue'), findsOneWidget);
      expect(find.text('Alumni verification'), findsOneWidget);
      expect(find.text('Concerns inbox'), findsOneWidget);
    });

    testWidgets(
        'Faculty Advisor sees only Reports queue, Concerns inbox, Add event, and Add calendar',
        (tester) async {
      final repo = DemoRepository(startSignedIn: true);
      await repo.switchDemoRole(UserRole.advisor, isMember: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Admin console'));
      await tester.pumpAndSettle();

      expect(find.text('Reports queue'), findsOneWidget);
      expect(find.text('Concerns inbox'), findsOneWidget);
      expect(find.text('Add event'), findsOneWidget);
      expect(find.text('Add academic calendar entry'), findsOneWidget);

      expect(find.text('Post approval queue'), findsNothing);
      expect(find.text('Achievement queue'), findsNothing);
      expect(find.text('Alumni verification'), findsNothing);
      expect(find.text('Members & roles'), findsNothing);
      expect(find.text('Add committee member'), findsNothing);
    });
  });

  group('QA: Network Failures & Error Handling', () {
    testWidgets('Login shows friendly error on network failure', (tester) async {
      final repo = NetworkFailureDemoRepository(startSignedIn: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sign in with email'));
      await tester.pumpAndSettle();

      repo.failNextMutation = true;
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Email address'),
          'shahin@student.sust.edu');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'), 'Password123');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(
        find.text('Cannot reach server. Check your internet connection.'),
        findsOneWidget,
      );
    });

    testWidgets('RaiseConcernScreen handles network failure without crashing',
        (tester) async {
      final repo = NetworkFailureDemoRepository(startSignedIn: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Raise a concern'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField),
        'Testing network outage during anonymous concern submission.',
      );
      repo.failNextMutation = true;
      await tester.tap(find.text('Submit anonymously'));
      await tester.pumpAndSettle();

      expect(
        find.text('Cannot reach server. Check your internet connection.'),
        findsOneWidget,
      );
    });
  });

  group('QA: Navigation & Deep-Link Null Safety', () {
    testWidgets('Deep linking /events/detail/:id without extra does not crash',
        (tester) async {
      final repo = DemoRepository(startSignedIn: true);
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const SustSweSocietyApp();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go('/events/detail/nonexistent');
      await tester.pumpAndSettle();

      expect(find.text('Event not found'), findsOneWidget);
    });

    testWidgets('Deep linking /people/committee/:id without extra does not crash',
        (tester) async {
      final repo = DemoRepository(startSignedIn: true);
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const SustSweSocietyApp();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go('/people/committee/nonexistent');
      await tester.pumpAndSettle();

      expect(find.text('Committee member not found'), findsOneWidget);
    });
  });
}
