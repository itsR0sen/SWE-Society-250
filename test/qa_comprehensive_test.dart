import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sust_swe_society/app.dart';
import 'package:sust_swe_society/core/providers/app_providers.dart';
import 'package:sust_swe_society/core/router/app_router.dart';
import 'helpers/mock_api_client.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('QA: Error-with-Retry & Empty States', () {
    testWidgets('Feed displays ErrorRetryView on failure and recovers on retry',
        (tester) async {
      final server = MockApiServer();
      await server.signInAs('p_gs');
      server.failNextGet = true;

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: server.providerOverrides(),
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Couldn't load feed"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(
        find.text('Welcome to the SUST SWE Society v3 portal!'),
        findsOneWidget,
      );
    });

    testWidgets('Deep-linking unknown event and committee IDs does not crash',
        (tester) async {
      final server = MockApiServer();
      await server.signInAs('p_gs');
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

      container.read(appRouterProvider).go('/events/detail/nonexistent');
      await tester.pumpAndSettle();
      expect(find.text('Event not found'), findsOneWidget);

      container.read(appRouterProvider).go('/people/committee/nonexistent');
      await tester.pumpAndSettle();
      expect(find.text('Committee member not found'), findsOneWidget);
    });
  });

  group('QA: Permissions & Role Boundaries', () {
    testWidgets('Unpaid student sees membership notice when trying to post',
        (tester) async {
      final server = MockApiServer();
      await server.signInAs('p_student');

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: server.providerOverrides(),
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Posting is for members'), findsOneWidget);
    });

    testWidgets('Faculty Advisor sees Advisor console without student mod queues',
        (tester) async {
      final server = MockApiServer();
      await server.signInAs('p_advisor');

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: server.providerOverrides(),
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

      expect(find.text('Advisor console'), findsOneWidget);
      expect(find.text('Reports queue'), findsOneWidget);
      expect(find.text('Concerns inbox'), findsOneWidget);
      expect(find.text('Add event'), findsOneWidget);
      expect(find.text('Add academic calendar entry'), findsOneWidget);

      expect(find.text('Post approval queue'), findsNothing);
      expect(find.text('Alumni verification'), findsNothing);
      expect(find.text('Paid memberships'), findsNothing);
      expect(find.text('Persons directory & CSV import'), findsNothing);
    });
  });

  group('QA: Admin Persons CSV, Committees & GS Handover', () {
    testWidgets('GS can run CSV dry-run import preview in AdminPersonsScreen',
        (tester) async {
      final server = MockApiServer();
      await server.signInAs('p_gs');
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

      container.read(appRouterProvider).go('/admin/persons');
      await tester.pumpAndSettle();

      expect(find.text('Persons directory'), findsOneWidget);
      await tester.tap(find.byTooltip('Import CSV'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Paste CSV content'),
        'full_name,kind,email,reg_no,session,dept_code,designation\nRafiqul Islam,student,2022831050@student.sust.edu,2022831050,2022-23,,',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Preview (Dry run)'));
      await tester.pumpAndSettle();
      expect(find.text('Dry-run summary'), findsOneWidget);

      await tester.tap(find.text('Confirm import'));
      await tester.pumpAndSettle();
      expect(find.text('Rafiqul Islam'), findsOneWidget);
    });

    testWidgets(
        'GS handover handles 422 gs_needs_account and succeeds with step-up when active',
        (tester) async {
      final server = MockApiServer();
      server.persons['p_no_acct'] = {
        'id': 'p_no_acct',
        'fullName': 'Unregistered Candidate',
        'kind': 'student',
        'regNo': '2022831077',
        'session': '2022-23',
        'roles': <String>[],
        'links': <String, dynamic>{},
        'skills': <String>[],
        'hasAccount': false,
        'createdAt': '2025-01-01T00:00:00Z',
      };
      server.terms['term_draft_1'] = {
        'id': 'term_draft_1',
        'name': 'Executive Committee 2026–27',
        'session': '2026-27',
        'status': 'draft',
        'memberCount': 1,
      };
      server.termMembers['term_draft_1'] = [
        {
          'id': 'cm_draft_gs',
          'termId': 'term_draft_1',
          'personId': 'p_no_acct',
          'positionId': 'pos_gs',
          'positionSlug': 'general_secretary',
          'positionTitle': 'General Secretary',
          'roleTitleOverride': null,
          'groupName': 'Leadership',
          'isGs': true,
          'responsibilities': <String>[],
          'sortOrder': 1,
          'personName': 'Unregistered Candidate',
          'personPhotoUrl': null,
          'personSession': '2022-23',
          'personKind': 'student',
        },
      ];

      await server.signInAs('p_gs');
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

      container.read(appRouterProvider).go('/admin/committees');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Executive Committee 2026–27'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Activate term & handover GS'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      // Step-up dialog
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Current password'),
        'Password123!',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Verify'));
      await tester.pumpAndSettle();

      expect(find.text('Incoming GS needs an account'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Now assign an active account holder (p_student) and complete handover
      server.termMembers['term_draft_1'] = [
        {
          'id': 'cm_draft_gs2',
          'termId': 'term_draft_1',
          'personId': 'p_student',
          'positionId': 'pos_gs',
          'positionSlug': 'general_secretary',
          'positionTitle': 'General Secretary',
          'roleTitleOverride': null,
          'groupName': 'Leadership',
          'isGs': true,
          'responsibilities': <String>[],
          'sortOrder': 1,
          'personName': 'Nadia Islam',
          'personPhotoUrl': null,
          'personSession': '2023-24',
          'personKind': 'student',
        },
      ];
      container.invalidate(committeeTermProvider('term_draft_1'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Activate term & handover GS'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Current password'),
        'Password123!',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Verify'));
      await tester.pumpAndSettle();

      expect(server.primaryAdminPersonId, 'p_student');
      expect(
        (server.persons['p_gs']!['roles'] as List).contains('admin'),
        isFalse,
      );
    });
  });

  group('QA: Reactions, Moderator Memberships, & Password Change', () {
    testWidgets('Tapping active reaction clears it via null type', (tester) async {
      final server = MockApiServer();
      await server.signInAs('p_student');

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: server.providerOverrides(),
          child: const SustSweSocietyApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Initially p_student has no reaction on post_1
      expect(find.textContaining('React · '), findsAtLeastNWidgets(1));

      await tester.tap(find.textContaining('React · ').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Liked · '), findsAtLeastNWidgets(1));

      // Tapping Liked again clears the reaction
      await tester.tap(find.textContaining('Liked · ').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Liked · '), findsNothing);
      expect(find.textContaining('React · '), findsAtLeastNWidgets(1));
    });

    testWidgets(
        'Non-admin moderator finds member in Paid memberships without 403',
        (tester) async {
      final server = MockApiServer();
      await server.signInAs('p_mod');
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

      container.read(appRouterProvider).go('/admin');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Paid memberships'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Record payment'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Find person (name / reg no / email)'),
        'Nadia',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Find'));
      await tester.pumpAndSettle();

      expect(find.text('Nadia Islam'), findsAtLeastNWidgets(1));
    });

    testWidgets(
        'Changing password signs out locally and returns to AuthScreen',
        (tester) async {
      final server = MockApiServer();
      await server.signInAs('p_student');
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

      container.read(appRouterProvider).go('/profile/security');
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Current password'),
        'Password123!',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'New password'),
        'BetterPass456!',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm new password'),
        'BetterPass456!',
      );

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Update password'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Update password'));
      await tester.pumpAndSettle();

      expect(
        find.text('Password updated. Please sign in with your new password.'),
        findsOneWidget,
      );
      expect(container.read(authProvider).value, isNull);
    });
  });
}
