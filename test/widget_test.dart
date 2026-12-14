import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sust_swe_society/app.dart';
import 'package:sust_swe_society/core/data/demo_repository.dart';
import 'package:sust_swe_society/core/models/models.dart';
import 'package:sust_swe_society/core/providers/app_providers.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Welcome screen renders and signs into 5-tab app shell', (tester) async {
    final repo = DemoRepository(startSignedIn: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: const SustSweSocietyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your department, in one place'), findsOneWidget);
    expect(find.text('Continue with SUST email'), findsOneWidget);

    await tester.tap(find.text('Continue with SUST email'));
    await tester.pumpAndSettle();

    // 5-tab bottom navigation bar
    expect(find.text('Feed'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Wall'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    // Pinned society post is visible
    expect(find.text('Pinned'), findsOneWidget);
  });

  testWidgets('Navigate across tabs: People, Events, Wall, Profile', (tester) async {
    final repo = DemoRepository(startSignedIn: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: const SustSweSocietyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Executive Committee 2025–26'), findsOneWidget);

    await tester.tap(find.text('Alumni'));
    await tester.pumpAndSettle();
    expect(find.text('Sajid Hossain'), findsOneWidget);

    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    expect(find.text('SUST SWE Hackathon 2026'), findsOneWidget);

    await tester.tap(find.text('Wall'));
    await tester.pumpAndSettle();
    expect(find.text('Champion — NCPC 2025'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Member ID card'), findsOneWidget);
    expect(find.text('Admin console'), findsOneWidget);
  });

  test('Anonymous complaint stores no identity and respects route visibility', () async {
    final repo = DemoRepository(startSignedIn: true);
    final code = await repo.submitAnonymousComplaint(
      route: ComplaintRoute.advisor,
      category: 'Society management',
      text: 'Confidential advisor-only report',
    );
    expect(code.startsWith('SWE-'), isTrue);

    final tracked = await repo.trackComplaint(code);
    expect(tracked, isNotNull);
    expect(tracked!.route, ComplaintRoute.advisor);

    // GS must NOT see advisor-only complaints
    final gsUser = repo.currentUser!.copyWith(role: UserRole.gs);
    final gsInbox = await repo.watchComplaintsForHandler(gsUser).first;
    expect(gsInbox.any((c) => c.trackingCode == code), isFalse);

    // Advisor MUST see advisor-only complaints
    final advisorUser = repo.currentUser!.copyWith(role: UserRole.advisor);
    final advisorInbox = await repo.watchComplaintsForHandler(advisorUser).first;
    expect(advisorInbox.any((c) => c.trackingCode == code), isTrue);
  });

  test('Member post starts pending; moderator approval makes it live', () async {
    final repo = DemoRepository(startSignedIn: true);
    final member = repo.currentUser!.copyWith(role: UserRole.user, isMember: true);

    await repo.createPost(
      author: member,
      text: 'Test study group announcement',
      asSociety: false,
    );

    final pending = await repo.watchPendingPosts().first;
    final created = pending.firstWhere((p) => p.text == 'Test study group announcement');
    expect(created.status, PostStatus.pending);

    await repo.updatePostStatus(created.id, PostStatus.live);
    final live = await repo.watchLivePosts().first;
    expect(live.any((p) => p.id == created.id), isTrue);
  });
}
