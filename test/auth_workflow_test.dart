import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sust_swe_society/app.dart';
import 'package:sust_swe_society/core/models/models.dart';
import 'package:sust_swe_society/core/router/app_router.dart';
import 'package:sust_swe_society/core/utils/auth_validators.dart';
import 'helpers/mock_api_client.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AuthValidators (Section 3.4 mirror)', () {
    test('classifies student, faculty, and alumni emails strictly', () {
      final student = AuthValidators.classifyEmail('2023831042@student.sust.edu');
      expect(student.isValid, isTrue);
      expect(student.kind, PersonKind.student);
      expect(student.regNo, '2023831042');
      expect(student.session, '2023-24');

      expect(
        AuthValidators.classifyEmail('2023831000@student.sust.edu').isValid,
        isFalse,
      );
      expect(
        AuthValidators.classifyEmail('2023331042@student.sust.edu').isValid,
        isFalse,
      );
      expect(
        AuthValidators.classifyEmail('2023831042+tag@student.sust.edu').isValid,
        isFalse,
      );

      final faculty = AuthValidators.classifyEmail('john.doe-iict@sust.edu');
      expect(faculty.isValid, isTrue);
      expect(faculty.kind, PersonKind.faculty);
      expect(faculty.deptCode, 'iict');

      expect(
        AuthValidators.classifyEmail('bad-phy@sust.edu').isValid,
        isFalse,
      );
      expect(
        AuthValidators.classifyEmail('user@sust.edu').isValid,
        isFalse,
      );

      final alumni = AuthValidators.classifyEmail('farhana.dev@gmail.com');
      expect(alumni.isValid, isTrue);
      expect(alumni.kind, PersonKind.alumni);
    });

    test('enforces 10..128 character password policy', () {
      expect(AuthValidators.validateNewPassword('Short1!'), isNotNull);
      expect(AuthValidators.validateNewPassword('password123'), isNotNull);
      expect(
        AuthValidators.validateNewPassword('ValidPass#2026!',
            email: '2023831042@student.sust.edu', name: 'Nadia Islam'),
        isNull,
      );
    });
  });

  group('Unified AuthScreen, VerifyOtpScreen & Kind-Specific Onboarding', () {
    testWidgets('Student signup -> OTP verification -> StudentOnboarding -> Feed',
        (tester) async {
      final server = MockApiServer();

      await tester.pumpWidget(
        ProviderScope(
          overrides: server.providerOverrides(),
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Unified AuthScreen email step
      expect(find.text('Your department, in one place'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email address'),
        '2023831042@student.sust.edu',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      // Dynamic transition to signup step
      expect(find.text('Create your account'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name'),
        'Tariq Mahmud',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'StrongPass#2026',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'StrongPass#2026',
      );
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      // Gated at VerifyOtpScreen
      expect(find.text('Enter verification code'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, '6-digit code'),
        '123456',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Verify email'));
      await tester.pumpAndSettle();

      // StudentOnboarding
      expect(find.text('Student profile'), findsOneWidget);
      expect(find.textContaining('2023831042'), findsWidgets);
      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Finish setup'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finish setup'));
      await tester.pumpAndSettle();

      // Entered active 5-tab app shell
      expect(find.text('Feed'), findsOneWidget);
    });

    testWidgets('Faculty signup -> OTP -> FacultyOnboarding -> Feed',
        (tester) async {
      final server = MockApiServer();

      await tester.pumpWidget(
        ProviderScope(
          overrides: server.providerOverrides(),
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email address'),
        'amina-iict@sust.edu',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name'),
        'Amina Rahman',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'FacultyPass#2026',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'FacultyPass#2026',
      );
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, '6-digit code'),
        '123456',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Verify email'));
      await tester.pumpAndSettle();

      expect(find.text('Faculty profile'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Designation *'),
        'Lecturer',
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Finish setup'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finish setup'));
      await tester.pumpAndSettle();

      expect(find.text('Feed'), findsOneWidget);
    });

    testWidgets('Existing user login and RBAC /admin redirect for non-committee',
        (tester) async {
      final server = MockApiServer();
      late ProviderContainer container;

      await tester.pumpWidget(
        ProviderScope(
          overrides: server.providerOverrides(),
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const SustSweSocietyApp();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email address'),
        '2023831015@student.sust.edu',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Welcome back'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'Password123!',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Feed'), findsOneWidget);

      container.read(appRouterProvider).go('/admin');
      await tester.pumpAndSettle();
      expect(find.text('Admin console'), findsNothing);
      expect(find.text('Feed'), findsOneWidget);
    });
  });
}
