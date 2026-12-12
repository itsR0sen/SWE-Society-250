import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sust_swe_society/app.dart';
import 'package:sust_swe_society/core/data/demo_repository.dart';
import 'package:sust_swe_society/core/models/models.dart';
import 'package:sust_swe_society/core/providers/app_providers.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Welcome signs into 5-tab shell and renders pinned feed', (tester) async {
    final repo = DemoRepository(startSignedIn: false);
    await tester.pumpWidget(ProviderScope(overrides: [repositoryProvider.overrideWithValue(repo)], child: const SustSweSocietyApp()));
    await tester.pumpAndSettle();

    expect(find.text('Your department, in one place'), findsOneWidget);
    await tester.tap(find.text('Continue with SUST email'));
    await tester.pumpAndSettle();

    for (final tab in ['Feed', 'People', 'Events', 'Wall', 'Profile']) {
      expect(find.text(tab), findsOneWidget);
    }
    expect(find.text('Pinned'), findsOneWidget);
  });

  testWidgets('Navigate across People, Events, Wall, Profile, and Member ID', (tester) async {
    final repo = DemoRepository(startSignedIn: true);
    await tester.pumpWidget(ProviderScope(overrides: [repositoryProvider.overrideWithValue(repo)], child: const SustSweSocietyApp()));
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

  test('Anonymous complaint stores no identity and isolates advisor-only route', () async {
    final repo = DemoRepository(startSignedIn: true);
    final code = await repo.submitAnonymousComplaint(
      route: ComplaintRoute.advisor,
      category: 'Society management',
      text: 'Confidential advisor-only report',
    );
    expect(code.startsWith('SWE-'), isTrue);
    expect((await repo.trackComplaint(code))?.route, ComplaintRoute.advisor);

    final gsInbox = await repo.watchComplaintsForHandler(repo.currentUser!.copyWith(role: UserRole.gs)).first;
    expect(gsInbox.any((c) => c.trackingCode == code), isFalse);

    final advInbox = await repo.watchComplaintsForHandler(repo.currentUser!.copyWith(role: UserRole.advisor)).first;
    expect(advInbox.any((c) => c.trackingCode == code), isTrue);
  });

  test('Post moderation & bKash membership payment verification', () async {
    final repo = DemoRepository(startSignedIn: true);
    final member = repo.currentUser!.copyWith(role: UserRole.user, isMember: true);
    await repo.createPost(author: member, text: 'Moderation test post', asSociety: false);

    final pending = await repo.watchPendingPosts().first;
    final p = pending.firstWhere((e) => e.text == 'Moderation test post');
    expect(p.status, PostStatus.pending);

    await repo.updatePostStatus(p.id, PostStatus.live);
    expect((await repo.watchLivePosts().first).any((e) => e.id == p.id), isTrue);

    final pay = MembershipPayment(
      trxId: 'TRX999888',
      uid: 'user_unpaid',
      userName: 'Rafiul Karim',
      regNo: '2023831055',
      method: 'bKash',
      senderNumber: '01700000001',
      createdAt: DateTime.now(),
    );
    await repo.submitMembershipPayment(pay);
    await repo.verifyMembershipPayment(pay, true);
    final updated = (await repo.watchAllUsers().first).firstWhere((u) => u.uid == 'user_unpaid');
    expect(updated.isMember, isTrue);
    expect(updated.memberId, isNotNull);
  });
}
