import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sust_swe_society/app.dart';
import 'package:sust_swe_society/core/data/demo_repository.dart';
import 'package:sust_swe_society/core/models/models.dart';
import 'package:sust_swe_society/core/providers/app_providers.dart';
import 'package:sust_swe_society/core/router/app_router.dart';
import 'package:sust_swe_society/core/utils/auth_validators.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AuthValidators', () {
    test('enforces email format and strong password policy', () {
      expect(AuthValidators.validateEmail(''), isNotNull);
      expect(AuthValidators.validateEmail('not-an-email'), isNotNull);
      expect(AuthValidators.validateEmail('student@student.sust.edu'), isNull);

      expect(AuthValidators.validateNewPassword('short1A'), isNotNull);
      expect(AuthValidators.validateNewPassword('alllowercase1'), isNotNull);
      expect(AuthValidators.validateNewPassword('ALLUPPERCASE1'), isNotNull);
      expect(AuthValidators.validateNewPassword('NoNumbersHere'), isNotNull);
      expect(AuthValidators.validateNewPassword('StrongPass1'), isNull);
    });
  });

  group('Authentication workflows (repository)', () {
    test('registration -> email verification -> onboarding -> login -> logout',
        () async {
      final repo = DemoRepository(startSignedIn: false);

      // 1. Register new student
      final created = await repo.registerWithEmailPassword(
        name: 'Tasnim Akter',
        email: 'tasnim@student.sust.edu',
        password: 'Password123',
        type: UserType.student,
      );
      expect(created, isNotNull);
      expect(created!.emailVerified, isFalse);
      expect(created.onboardingComplete, isFalse);
      expect(created.approved, isTrue);

      // Duplicate registration rejected
      expect(
        () => repo.registerWithEmailPassword(
          name: 'Tasnim Duplicate',
          email: 'tasnim@student.sust.edu',
          password: 'Password123',
          type: UserType.student,
        ),
        throwsA(isA<AuthFailure>()),
      );

      // 2. Unverified check returns false
      expect(await repo.reloadAndCheckEmailVerified(), isFalse);

      // Simulate user clicking verification link
      repo.markDemoEmailVerified('tasnim@student.sust.edu');
      expect(await repo.reloadAndCheckEmailVerified(), isTrue);
      expect(repo.currentUser!.emailVerified, isTrue);

      // 3. Complete onboarding
      await repo.completeOnboarding(
        repo.currentUser!.copyWith(regNo: '2022831099', session: '2022-23'),
      );
      expect(repo.currentUser!.onboardingComplete, isTrue);

      // 4. Logout clears session
      await repo.signOut();
      expect(repo.currentUser, isNull);

      // 5. Wrong password rejected
      expect(
        () => repo.signInWithEmailPassword(
          email: 'tasnim@student.sust.edu',
          password: 'WrongPassword1',
        ),
        throwsA(isA<AuthFailure>()),
      );

      // 6. Valid login succeeds
      final loggedIn = await repo.signInWithEmailPassword(
        email: 'tasnim@student.sust.edu',
        password: 'Password123',
      );
      expect(loggedIn, isNotNull);
      expect(loggedIn!.email, 'tasnim@student.sust.edu');
      expect(loggedIn.emailVerified, isTrue);
    });

    test('forgot password, password reset, and in-app change password',
        () async {
      final repo = DemoRepository(startSignedIn: false);
      await repo.registerWithEmailPassword(
        name: 'Reset Tester',
        email: 'reset@student.sust.edu',
        password: 'OldPassword1',
        type: UserType.student,
      );
      repo.markDemoEmailVerified('reset@student.sust.edu');
      await repo.signOut();

      // Send reset email
      await repo.sendPasswordResetEmail('reset@student.sust.edu');
      final code = repo.lastDemoResetCode;
      expect(code, isNotNull);

      // Invalid code rejected
      expect(
        () => repo.confirmPasswordReset(
          code: 'INVALID-CODE',
          newPassword: 'NewPassword2',
        ),
        throwsA(isA<AuthFailure>()),
      );

      // Valid code resets password
      await repo.confirmPasswordReset(
        code: code!,
        newPassword: 'NewPassword2',
      );

      // Old password fails; new password succeeds
      expect(
        () => repo.signInWithEmailPassword(
          email: 'reset@student.sust.edu',
          password: 'OldPassword1',
        ),
        throwsA(isA<AuthFailure>()),
      );
      final signedIn = await repo.signInWithEmailPassword(
        email: 'reset@student.sust.edu',
        password: 'NewPassword2',
      );
      expect(signedIn, isNotNull);

      // Change password requires correct current password
      expect(
        () => repo.changePassword(
          currentPassword: 'WrongCurrent1',
          newPassword: 'UpdatedPass3',
        ),
        throwsA(isA<AuthFailure>()),
      );
      await repo.changePassword(
        currentPassword: 'NewPassword2',
        newPassword: 'UpdatedPass3',
      );

      await repo.signOut();
      final reSignedIn = await repo.signInWithEmailPassword(
        email: 'reset@student.sust.edu',
        password: 'UpdatedPass3',
      );
      expect(reSignedIn, isNotNull);
    });
  });

  group('Protected screens & RBAC routing', () {
    testWidgets('unverified user is gated at VerifyEmailScreen until verified',
        (tester) async {
      final repo = DemoRepository(startSignedIn: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Open registration screen
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      // Fill registration form
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Full name'), 'Nihal Test');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Email address'),
          'nihal@student.sust.edu');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'), 'SecurePass1');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Confirm password'), 'SecurePass1');

      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      // Gated at VerifyEmailScreen
      expect(find.text('Check your inbox'), findsOneWidget);
      expect(find.text("I've verified my email"), findsOneWidget);

      // Simulate email verification -> advances to Onboarding
      await tester.tap(find.text('Preview mode: simulate email verified'));
      await tester.pumpAndSettle();
      expect(find.text('Basic info'), findsOneWidget);
    });

    testWidgets('regular student cannot access /admin route (RBAC redirect)',
        (tester) async {
      final repo = DemoRepository(startSignedIn: true);
      await repo.switchDemoRole(UserRole.user, isMember: true);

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

      // Attempt to navigate directly to /admin
      container.read(appRouterProvider).go('/admin');
      await tester.pumpAndSettle();

      // Redirected back to Feed (Admin console not accessible)
      expect(find.text('Admin console'), findsNothing);
      expect(find.text('Feed'), findsOneWidget);
    });
  });
}
