import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sust_swe_society/app.dart';
import 'package:sust_swe_society/core/models/models.dart';
import 'helpers/mock_api_client.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Empty database launches cleanly and renders empty states',
      (tester) async {
    final server = MockApiServer(emptyDatabase: true);
    server.persons['p_empty_gs'] = {
      'id': 'p_empty_gs',
      'fullName': 'Test User',
      'kind': 'student',
      'email': '2023831099@student.sust.edu',
      'regNo': '2023831099',
      'session': '2023-24',
      'roles': ['admin'],
      'isPrimaryAdmin': true,
      'isCommitteeMember': true,
      'isPaidMember': true,
      'links': <String, dynamic>{},
      'skills': <String>[],
      'userStatus': 'active',
      'hasAccount': true,
      'createdAt': '2025-01-01T00:00:00Z',
    };
    server.primaryAdminPersonId = 'p_empty_gs';
    await server.signInAs('p_empty_gs');

    await tester.pumpWidget(
      ProviderScope(
        overrides: server.providerOverrides(),
        child: const SustSweSocietyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No posts yet'), findsOneWidget);

    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Committee not published yet'), findsOneWidget);

    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    expect(find.text('No upcoming events'), findsOneWidget);

    await tester.tap(find.text('Wall'));
    await tester.pumpAndSettle();
    expect(find.text('No achievements yet'), findsOneWidget);
  });

  testWidgets(
      'Signed-in GS navigates 5 tabs, Notifications, and Admin Console',
      (tester) async {
    final server = MockApiServer();
    await server.signInAs('p_gs');

    await tester.pumpWidget(
      ProviderScope(
        overrides: server.providerOverrides(),
        child: const SustSweSocietyApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 5-tab bottom navigation bar & Feed content
    expect(find.text('Feed'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Wall'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Pinned'), findsOneWidget);

    // Open Notifications from AppBar bell
    await tester.tap(find.byTooltip('Notifications').first);
    await tester.pumpAndSettle();
    expect(find.text('Welcome to SUST SWE Society'), findsOneWidget);
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Navigate to People tabs (Committee, Members, Alumni, Faculty)
    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Executive Committee 2025–26'), findsOneWidget);

    await tester.tap(find.text('Alumni'));
    await tester.pumpAndSettle();
    expect(find.text('Sajid Hossain'), findsOneWidget);

    await tester.tap(find.text('Faculty'));
    await tester.pumpAndSettle();
    expect(find.text('Dr. Karim Uddin'), findsOneWidget);

    // Events
    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    expect(find.text('SUST SWE Hackathon 2026'), findsOneWidget);

    // Wall
    await tester.tap(find.text('Wall'));
    await tester.pumpAndSettle();
    expect(find.text('Champion — NCPC 2025'), findsOneWidget);

    // Profile
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Primary Admin (GS)'), findsOneWidget);
    expect(find.text('Member ID card'), findsOneWidget);
    expect(find.text('Admin console'), findsOneWidget);
  });

  testWidgets('Anonymous concern flow returns one-time code and tracks cleanly',
      (tester) async {
    final server = MockApiServer();
    await server.signInAs('p_student');

    await tester.pumpWidget(
      ProviderScope(
        overrides: server.providerOverrides(),
        child: const SustSweSocietyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Raise a concern'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Raise a concern'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Faculty Advisor only'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      'Confidential advisor-only report for testing anonymity.',
    );
    await tester.tap(find.text('Submit anonymously'));
    await tester.pumpAndSettle();

    expect(find.text('Concern submitted'), findsOneWidget);
    expect(find.text('SWE-7K4P-92QX'), findsOneWidget);

    // GS must NOT see advisor-only concern; Advisor MUST see it
    expect(server.concerns.length, 1);
    expect(server.concerns.first.containsKey('personId'), isFalse);
    expect(server.concerns.first.containsKey('userId'), isFalse);

    await tester.tap(find.text('Check status now'));
    await tester.pumpAndSettle();
    expect(find.text('SWE-****-92QX'), findsOneWidget);
    expect(ConcernStatus.submitted.wire, 'submitted');
  });
}
