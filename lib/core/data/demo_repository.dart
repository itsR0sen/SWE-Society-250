import 'dart:async';
import '../models/models.dart';
import '../utils/app_utils.dart';
import 'app_repository.dart';
import 'seed_data.dart';

class DemoRepository implements AppRepository {
  @override
  bool get isDemoMode => true;

  AppUser? _me;
  final _users = SeedData.users().toList();
  final _posts = SeedData.posts().toList();
  final _reactions = <String, Map<String, ReactionType>>{};
  final _comments = SeedData.comments();
  final _connections = <ConnectionRecord>[
    ConnectionRecord(id: ConnectionRecord.pairId('demo_me', 'alumni_1'), from: 'demo_me', to: 'alumni_1', status: 'accepted'),
    ConnectionRecord(id: ConnectionRecord.pairId('demo_me', 'user_student_22'), from: 'user_student_22', to: 'demo_me', status: 'pending'),
  ];
  final _committee = SeedData.committee().toList();
  final _events = SeedData.events().toList();
  final _calendar = SeedData.calendar().toList();
  final _achievements = SeedData.achievements().toList();
  final _complaints = SeedData.complaints().toList();
  final _reports = <ReportItem>[];
  final _payments = SeedData.payments().toList();
  final _notifications = SeedData.notifications().toList();
  int _memberSeq = 100;

  final _tick = StreamController<int>.broadcast();
  int _v = 0;

  DemoRepository({bool startSignedIn = false}) {
    if (startSignedIn) _me = _users.first;
  }

  void _emit() {
    if (!_tick.isClosed) _tick.add(++_v);
  }

  Stream<T> _watch<T>(T Function() fn) async* {
    yield fn();
    await for (final _ in _tick.stream) {
      yield fn();
    }
  }

  void _pushNotif(String uid, String text) {
    _notifications.insert(
      0,
      NotificationItem(id: 'n_${DateTime.now().microsecondsSinceEpoch}', uid: uid, text: text, createdAt: DateTime.now()),
    );
  }

  @override
  AppUser? get currentUser => _me;
  @override
  Stream<AppUser?> watchCurrentUser() => _watch(() => _me);

  @override
  Future<AppUser?> signInWithGoogle({bool asAlumni = false}) async {
    _me = _users.firstWhere((u) => u.uid == (asAlumni ? 'alumni_1' : 'demo_me'));
    _emit();
    return _me;
  }

  @override
  Future<void> signOut() async {
    _me = null;
    _emit();
  }

  @override
  Future<void> completeOnboarding(AppUser user) async {
    final saved = user.copyWith(onboardingComplete: true);
    final i = _users.indexWhere((u) => u.uid == saved.uid);
    i >= 0 ? _users[i] = saved : _users.add(saved);
    _me = saved;
    _emit();
  }

  @override
  Future<void> updateMyProfile(AppUser user) async {
    final i = _users.indexWhere((u) => u.uid == user.uid);
    if (i >= 0) _users[i] = user;
    if (_me?.uid == user.uid) _me = user;
    _emit();
  }

  @override
  Future<void> switchDemoRole(UserRole role, {bool? isMember}) async {
    if (_me == null) return;
    await updateMyProfile(_me!.copyWith(role: role, isMember: isMember ?? _me!.isMember));
  }

  @override
  Stream<List<AppUser>> watchAllUsers() => _watch(() => List.unmodifiable(_users));

  @override
  Stream<List<PostItem>> watchLivePosts({int limit = 25}) => _watch(() {
        final list = _posts.where((p) => p.status == PostStatus.live).toList()
          ..sort((a, b) => a.pinned != b.pinned ? (a.pinned ? -1 : 1) : b.createdAt.compareTo(a.createdAt));
        return list.take(limit).toList();
      });

  @override
  Stream<List<PostItem>> watchMyPosts(String uid) => _watch(
        () => (_posts.where((p) => p.authorId == uid).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt))),
      );

  @override
  Stream<List<PostItem>> watchPendingPosts() => _watch(
        () => (_posts.where((p) => p.status == PostStatus.pending).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt))),
      );

  @override
  Stream<PostItem?> watchPost(String postId) => _watch(() => _posts.where((p) => p.id == postId).firstOrNull);

  @override
  Future<void> createPost({required AppUser author, required String text, required bool asSociety, String? linkUrl, String? imageUrl}) async {
    final live = asSociety && author.isCommitteeOrAbove;
    _posts.insert(
      0,
      PostItem(
        id: 'post_${DateTime.now().microsecondsSinceEpoch}',
        authorId: author.uid,
        authorName: asSociety ? 'SUST SWE Society' : author.name,
        authorPhoto: asSociety ? '' : author.photoUrl,
        authorSession: asSociety ? 'Official' : author.session,
        asSociety: asSociety,
        text: text.trim(),
        linkUrl: (linkUrl?.trim().isEmpty ?? true) ? null : linkUrl!.trim(),
        imageUrl: (imageUrl?.trim().isEmpty ?? true) ? null : imageUrl!.trim(),
        status: live ? PostStatus.live : PostStatus.pending,
        createdAt: DateTime.now(),
      ),
    );
    _emit();
  }

  @override
  Future<void> updatePostStatus(String postId, PostStatus status, {String? rejectReason, bool? pinned}) async {
    final i = _posts.indexWhere((p) => p.id == postId);
    if (i < 0) return;
    _posts[i] = _posts[i].copyWith(status: status, rejectReason: rejectReason, pinned: pinned);
    _pushNotif(_posts[i].authorId, 'Your post status changed to ${status.label}');
    _emit();
  }

  @override
  Stream<ReactionType?> watchMyReaction(String postId, String uid) => _watch(() => _reactions[postId]?[uid]);

  @override
  Future<void> toggleReaction(String postId, String uid, ReactionType type) async {
    final i = _posts.indexWhere((p) => p.id == postId);
    if (i < 0) return;
    final map = _reactions.putIfAbsent(postId, () => {});
    final prev = map[uid];
    final counts = Map<ReactionType, int>.from(_posts[i].reactionCounts);
    if (prev == type) {
      map.remove(uid);
      counts[type] = ((counts[type] ?? 1) - 1).clamp(0, 999999);
    } else {
      if (prev != null) counts[prev] = ((counts[prev] ?? 1) - 1).clamp(0, 999999);
      map[uid] = type;
      counts[type] = (counts[type] ?? 0) + 1;
    }
    _posts[i] = _posts[i].copyWith(reactionCounts: counts);
    _emit();
  }

  @override
  Stream<List<CommentItem>> watchComments(String postId) => _watch(
        () => List<CommentItem>.from(_comments[postId] ?? const [])..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
      );

  @override
  Future<void> addComment({required String postId, required AppUser author, required String text, String? parentId}) async {
    final list = _comments.putIfAbsent(postId, () => []);
    list.add(CommentItem(
      id: 'c_${DateTime.now().microsecondsSinceEpoch}',
      authorId: author.uid,
      authorName: author.name,
      authorPhoto: author.photoUrl,
      text: text.trim(),
      parentId: parentId,
      createdAt: DateTime.now(),
    ));
    final i = _posts.indexWhere((p) => p.id == postId);
    if (i >= 0) _posts[i] = _posts[i].copyWith(commentCount: list.length);
    _emit();
  }

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    final list = _comments[postId];
    if (list == null) return;
    list.removeWhere((c) => c.id == commentId || c.parentId == commentId);
    final i = _posts.indexWhere((p) => p.id == postId);
    if (i >= 0) _posts[i] = _posts[i].copyWith(commentCount: list.length);
    _emit();
  }

  @override
  Stream<List<ConnectionRecord>> watchMyConnections(String uid) =>
      _watch(() => _connections.where((c) => c.from == uid || c.to == uid).toList());

  @override
  Future<void> sendConnectionRequest(String fromUid, String toUid) async {
    final id = ConnectionRecord.pairId(fromUid, toUid);
    if (_connections.any((c) => c.id == id)) return;
    _connections.add(ConnectionRecord(id: id, from: fromUid, to: toUid, status: 'pending'));
    _pushNotif(toUid, 'You received a new connection request');
    _emit();
  }

  @override
  Future<void> acceptConnectionRequest(String pairId) async {
    final i = _connections.indexWhere((c) => c.id == pairId);
    if (i < 0) return;
    final old = _connections[i];
    _connections[i] = ConnectionRecord(id: old.id, from: old.from, to: old.to, status: 'accepted');
    _emit();
  }

  @override
  Future<void> removeConnection(String pairId) async {
    _connections.removeWhere((c) => c.id == pairId);
    _emit();
  }

  @override
  Stream<List<CommitteeMember>> watchCommittee() =>
      _watch(() => List<CommitteeMember>.from(_committee)..sort((a, b) => a.order.compareTo(b.order)));

  @override
  Future<void> saveCommitteeMember(CommitteeMember m) async {
    final i = _committee.indexWhere((x) => x.id == m.id);
    i >= 0 ? _committee[i] = m : _committee.add(m);
    _emit();
  }

  @override
  Stream<List<EventItem>> watchEvents() =>
      _watch(() => List<EventItem>.from(_events)..sort((a, b) => a.startAt.compareTo(b.startAt)));

  @override
  Future<void> createEvent(EventItem e) async {
    _events.add(e);
    _emit();
  }

  @override
  Stream<List<CalendarEntry>> watchCalendar() =>
      _watch(() => List<CalendarEntry>.from(_calendar)..sort((a, b) => a.date.compareTo(b.date)));

  @override
  Future<void> createCalendarEntry(CalendarEntry e) async {
    _calendar.add(e);
    _emit();
  }

  @override
  Stream<List<AchievementItem>> watchLiveAchievements() => _watch(
        () => (_achievements.where((a) => a.status == PostStatus.live).toList()..sort((a, b) => b.date.compareTo(a.date))),
      );

  @override
  Stream<List<AchievementItem>> watchPendingAchievements() =>
      _watch(() => _achievements.where((a) => a.status == PostStatus.pending).toList());

  @override
  Future<void> submitAchievement(AchievementItem item) async {
    _achievements.insert(0, item);
    _emit();
  }

  @override
  Future<void> updateAchievementStatus(String id, PostStatus status, {bool? featured}) async {
    final i = _achievements.indexWhere((a) => a.id == id);
    if (i < 0) return;
    if (featured == true) {
      for (int k = 0; k < _achievements.length; k++) {
        _achievements[k] = _achievements[k].copyWith(featured: false);
      }
    }
    _achievements[i] = _achievements[i].copyWith(status: status, featured: featured);
    _emit();
  }

  @override
  Future<String> submitAnonymousComplaint({required ComplaintRoute route, required String category, required String text}) async {
    final code = AppUtils.generateTrackingCode();
    final now = DateTime.now();
    _complaints.insert(
      0,
      ComplaintItem(trackingCode: code, route: route, category: category, text: text.trim(), createdAt: now, updatedAt: now),
    );
    _emit();
    return code;
  }

  @override
  Future<ComplaintItem?> trackComplaint(String trackingCode) async {
    final norm = trackingCode.trim().toUpperCase();
    return _complaints.where((c) => c.trackingCode == norm).firstOrNull;
  }

  @override
  Stream<List<ComplaintItem>> watchComplaintsForHandler(AppUser handler) => _watch(() {
        final list = _complaints
            .where((c) => handler.isAdvisor || (handler.isGs && c.route == ComplaintRoute.society))
            .toList()
          ..sort((a, b) => a.isOverdue != b.isOverdue ? (a.isOverdue ? -1 : 1) : b.createdAt.compareTo(a.createdAt));
        return list;
      });

  @override
  Future<void> updateComplaint({required String trackingCode, required ComplaintStatus status, required String response}) async {
    final i = _complaints.indexWhere((c) => c.trackingCode == trackingCode);
    if (i < 0) return;
    _complaints[i] = _complaints[i].copyWith(status: status, response: response.trim(), updatedAt: DateTime.now());
    _emit();
  }

  @override
  Stream<List<ReportItem>> watchReports() => _watch(() => List.unmodifiable(_reports));

  @override
  Future<void> submitReport({required String targetPath, required String targetPreview, required String reason}) async {
    _reports.insert(0, ReportItem(id: 'r_${DateTime.now().microsecondsSinceEpoch}', targetPath: targetPath, targetPreview: targetPreview, reason: reason, createdAt: DateTime.now()));
    _emit();
  }

  @override
  Future<void> dismissReport(String reportId) async {
    _reports.removeWhere((r) => r.id == reportId);
    _emit();
  }

  @override
  Stream<List<MembershipPayment>> watchPendingPayments() =>
      _watch(() => _payments.where((p) => p.status == 'pending').toList());

  @override
  Future<void> submitMembershipPayment(MembershipPayment payment) async {
    if (_payments.any((p) => p.trxId == payment.trxId)) {
      throw Exception('This Transaction ID was already submitted.');
    }
    _payments.insert(0, payment);
    _emit();
  }

  @override
  Future<void> verifyMembershipPayment(MembershipPayment payment, bool approve) async {
    _payments.removeWhere((p) => p.trxId == payment.trxId);
    if (approve) {
      await toggleMembership(payment.uid, true);
      _pushNotif(payment.uid, 'Your membership payment (${payment.trxId}) is verified');
    } else {
      _pushNotif(payment.uid, 'Membership payment ${payment.trxId} was rejected');
    }
    _emit();
  }

  @override
  Stream<List<NotificationItem>> watchNotifications(String uid) =>
      _watch(() => _notifications.where((n) => n.uid == uid).toList());

  @override
  Future<void> markAllNotificationsRead(String uid) async {
    for (int i = 0; i < _notifications.length; i++) {
      if (_notifications[i].uid == uid) _notifications[i] = _notifications[i].copyWith(read: true);
    }
    _emit();
  }

  @override
  Future<void> approveAlumni(String uid, bool approved) async {
    final i = _users.indexWhere((u) => u.uid == uid);
    if (i >= 0) _users[i] = _users[i].copyWith(approved: approved);
    _emit();
  }

  @override
  Future<void> toggleMembership(String uid, bool isMember) async {
    final i = _users.indexWhere((u) => u.uid == uid);
    if (i < 0) return;
    final u = _users[i];
    final id = (isMember && (u.memberId == null || u.memberId!.isEmpty))
        ? AppUtils.generateMemberId(++_memberSeq)
        : u.memberId;
    _users[i] = u.copyWith(isMember: isMember, memberId: id);
    if (_me?.uid == uid) _me = _users[i];
    _emit();
  }

  @override
  Future<void> updateUserRole(String uid, UserRole role) async {
    final i = _users.indexWhere((u) => u.uid == uid);
    if (i < 0) return;
    _users[i] = _users[i].copyWith(role: role);
    if (_me?.uid == uid) _me = _users[i];
    _emit();
  }

  @override
  Future<void> seedInitialData() async {}
}
