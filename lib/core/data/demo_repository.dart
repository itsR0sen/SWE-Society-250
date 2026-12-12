import 'dart:async';
import '../models/models.dart';
import '../utils/formatters.dart';
import 'app_repository.dart';
import 'seed_data.dart';

/// Full in-memory reactive repository used when Firebase is not yet configured
/// (or in widget tests). Every mutation immediately updates all active streams.
class DemoRepository implements AppRepository {
  @override
  bool get isDemoMode => true;

  AppUser? _currentUser;
  final List<AppUser> _users = [];
  final List<PostItem> _posts = [];
  final Map<String, Map<String, ReactionType>> _reactions = {}; // postId -> {uid: type}
  final Map<String, List<CommentItem>> _comments = {};
  final List<ConnectionRecord> _connections = [];
  final List<CommitteeMember> _committee = [];
  final List<EventItem> _events = [];
  final List<CalendarEntry> _calendar = [];
  final List<AchievementItem> _achievements = [];
  final List<ComplaintItem> _complaints = [];
  final List<ReportItem> _reports = [];
  int _memberSeq = 100;

  final _tick = StreamController<int>.broadcast();
  int _version = 0;

  DemoRepository({bool startSignedIn = false}) {
    _users.addAll(SeedData.sampleUsers());
    _posts.addAll(SeedData.posts());
    _comments.addAll(SeedData.comments());
    _committee.addAll(SeedData.committee());
    _events.addAll(SeedData.events());
    _calendar.addAll(SeedData.calendar());
    _achievements.addAll(SeedData.achievements());
    _complaints.addAll(SeedData.complaints());
    _connections.addAll([
      ConnectionRecord(
        id: ConnectionRecord.pairId('demo_me', 'alumni_1'),
        from: 'demo_me',
        to: 'alumni_1',
        status: 'accepted',
      ),
      ConnectionRecord(
        id: ConnectionRecord.pairId('demo_me', 'user_student_22'),
        from: 'user_student_22',
        to: 'demo_me',
        status: 'pending',
      ),
    ]);
    if (startSignedIn) {
      _currentUser = _users.first;
    }
  }

  void _notify() {
    _version++;
    if (!_tick.isClosed) _tick.add(_version);
  }

  Stream<T> _reactive<T>(T Function() compute) async* {
    yield compute();
    await for (final _ in _tick.stream) {
      yield compute();
    }
  }

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Stream<AppUser?> watchCurrentUser() => _reactive(() => _currentUser);

  @override
  Future<AppUser?> signInWithGoogle({bool asAlumni = false}) async {
    if (asAlumni) {
      _currentUser = _users.firstWhere((u) => u.uid == 'alumni_1');
    } else {
      _currentUser = _users.firstWhere((u) => u.uid == 'demo_me');
    }
    _notify();
    return _currentUser;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _notify();
  }

  @override
  Future<void> completeOnboarding(AppUser updatedUser) async {
    final idx = _users.indexWhere((u) => u.uid == updatedUser.uid);
    final saved = updatedUser.copyWith(onboardingComplete: true);
    if (idx >= 0) {
      _users[idx] = saved;
    } else {
      _users.add(saved);
    }
    _currentUser = saved;
    _notify();
  }

  @override
  Future<void> updateMyProfile(AppUser updatedUser) async {
    final idx = _users.indexWhere((u) => u.uid == updatedUser.uid);
    if (idx >= 0) _users[idx] = updatedUser;
    if (_currentUser?.uid == updatedUser.uid) _currentUser = updatedUser;
    _notify();
  }

  @override
  Future<void> switchDemoRole(
    UserRole role, {
    bool? isMember,
    UserType? type,
  }) async {
    final cur = _currentUser;
    if (cur == null) return;
    final updated = cur.copyWith(
      role: role,
      isMember: isMember ?? cur.isMember,
      type: type ?? cur.type,
    );
    await updateMyProfile(updated);
  }

  @override
  Stream<List<AppUser>> watchAllUsers() =>
      _reactive(() => List<AppUser>.unmodifiable(_users));

  @override
  Future<AppUser?> getUserById(String uid) async {
    try {
      return _users.firstWhere((u) => u.uid == uid);
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<List<PostItem>> watchLivePosts({int limit = 20}) => _reactive(() {
        final list = _posts.where((p) => p.status == PostStatus.live).toList()
          ..sort((a, b) {
            if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
            return b.createdAt.compareTo(a.createdAt);
          });
        return list.take(limit).toList();
      });

  @override
  Stream<List<PostItem>> watchMyPosts(String uid) => _reactive(() {
        final list = _posts.where((p) => p.authorId == uid).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      });

  @override
  Stream<List<PostItem>> watchPendingPosts() => _reactive(() {
        final list = _posts.where((p) => p.status == PostStatus.pending).toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        return list;
      });

  @override
  Stream<PostItem?> watchPost(String postId) => _reactive(() {
        try {
          return _posts.firstWhere((p) => p.id == postId);
        } catch (_) {
          return null;
        }
      });

  @override
  Future<void> createPost({
    required AppUser author,
    required String text,
    required bool asSociety,
    String? linkUrl,
    String? imageUrl,
  }) async {
    final directLive = asSociety && author.isCommitteeOrAbove;
    final post = PostItem(
      id: 'post_${DateTime.now().microsecondsSinceEpoch}',
      authorId: author.uid,
      authorName: asSociety ? 'SUST SWE Society' : author.name,
      authorPhoto: asSociety ? '' : author.photoUrl,
      authorSession: asSociety ? 'Official' : author.session,
      asSociety: asSociety,
      text: text.trim(),
      linkUrl: (linkUrl?.trim().isEmpty ?? true) ? null : linkUrl!.trim(),
      imageUrl: (imageUrl?.trim().isEmpty ?? true) ? null : imageUrl!.trim(),
      status: directLive ? PostStatus.live : PostStatus.pending,
      createdAt: DateTime.now(),
    );
    _posts.insert(0, post);
    _notify();
  }

  @override
  Future<void> updatePostStatus(
    String postId,
    PostStatus status, {
    String? rejectReason,
    bool? pinned,
  }) async {
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx < 0) return;
    _posts[idx] = _posts[idx].copyWith(
      status: status,
      rejectReason: rejectReason,
      pinned: pinned,
    );
    _notify();
  }

  @override
  Future<void> deletePost(String postId) async {
    _posts.removeWhere((p) => p.id == postId);
    _comments.remove(postId);
    _reactions.remove(postId);
    _notify();
  }

  @override
  Stream<ReactionType?> watchMyReaction(String postId, String uid) =>
      _reactive(() => _reactions[postId]?[uid]);

  @override
  Future<void> toggleReaction(
    String postId,
    String uid,
    ReactionType type,
  ) async {
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx < 0) return;
    final post = _posts[idx];
    final map = _reactions.putIfAbsent(postId, () => {});
    final prev = map[uid];
    final counts = Map<ReactionType, int>.from(post.reactionCounts);

    if (prev == type) {
      map.remove(uid);
      counts[type] = ((counts[type] ?? 1) - 1).clamp(0, 999999);
    } else {
      if (prev != null) {
        counts[prev] = ((counts[prev] ?? 1) - 1).clamp(0, 999999);
      }
      map[uid] = type;
      counts[type] = (counts[type] ?? 0) + 1;
    }

    _posts[idx] = post.copyWith(reactionCounts: counts);
    _notify();
  }

  @override
  Stream<List<CommentItem>> watchComments(String postId) => _reactive(() {
        final list = List<CommentItem>.from(_comments[postId] ?? const []);
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        return list;
      });

  @override
  Future<void> addComment({
    required String postId,
    required AppUser author,
    required String text,
    String? parentId,
  }) async {
    final list = _comments.putIfAbsent(postId, () => []);
    list.add(
      CommentItem(
        id: 'c_${DateTime.now().microsecondsSinceEpoch}',
        authorId: author.uid,
        authorName: author.name,
        authorPhoto: author.photoUrl,
        text: text.trim(),
        parentId: parentId,
        createdAt: DateTime.now(),
      ),
    );
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx >= 0) {
      _posts[idx] = _posts[idx].copyWith(commentCount: list.length);
    }
    _notify();
  }

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    final list = _comments[postId];
    if (list == null) return;
    list.removeWhere((c) => c.id == commentId || c.parentId == commentId);
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx >= 0) {
      _posts[idx] = _posts[idx].copyWith(commentCount: list.length);
    }
    _notify();
  }

  @override
  Stream<List<ConnectionRecord>> watchMyConnections(String uid) => _reactive(
        () => _connections.where((c) => c.from == uid || c.to == uid).toList(),
      );

  @override
  Future<void> sendConnectionRequest(String fromUid, String toUid) async {
    final id = ConnectionRecord.pairId(fromUid, toUid);
    if (_connections.any((c) => c.id == id)) return;
    _connections.add(
      ConnectionRecord(id: id, from: fromUid, to: toUid, status: 'pending'),
    );
    _notify();
  }

  @override
  Future<void> acceptConnectionRequest(String pairId) async {
    final idx = _connections.indexWhere((c) => c.id == pairId);
    if (idx < 0) return;
    final old = _connections[idx];
    _connections[idx] = ConnectionRecord(
      id: old.id,
      from: old.from,
      to: old.to,
      status: 'accepted',
    );
    _notify();
  }

  @override
  Future<void> removeConnection(String pairId) async {
    _connections.removeWhere((c) => c.id == pairId);
    _notify();
  }

  @override
  Stream<List<CommitteeMember>> watchCommittee() => _reactive(() {
        final list = List<CommitteeMember>.from(_committee)
          ..sort((a, b) => a.order.compareTo(b.order));
        return list;
      });

  @override
  Future<void> saveCommitteeMember(CommitteeMember member) async {
    final idx = _committee.indexWhere((m) => m.id == member.id);
    if (idx >= 0) {
      _committee[idx] = member;
    } else {
      _committee.add(member);
    }
    _notify();
  }

  @override
  Future<void> deleteCommitteeMember(String id) async {
    _committee.removeWhere((m) => m.id == id);
    _notify();
  }

  @override
  Stream<List<EventItem>> watchEvents() => _reactive(() {
        final list = List<EventItem>.from(_events)
          ..sort((a, b) => a.startAt.compareTo(b.startAt));
        return list;
      });

  @override
  Future<void> createEvent(EventItem event) async {
    _events.add(event);
    _notify();
  }

  @override
  Future<void> deleteEvent(String id) async {
    _events.removeWhere((e) => e.id == id);
    _notify();
  }

  @override
  Stream<List<CalendarEntry>> watchCalendar() => _reactive(() {
        final list = List<CalendarEntry>.from(_calendar)
          ..sort((a, b) => a.date.compareTo(b.date));
        return list;
      });

  @override
  Future<void> createCalendarEntry(CalendarEntry entry) async {
    _calendar.add(entry);
    _notify();
  }

  @override
  Future<void> deleteCalendarEntry(String id) async {
    _calendar.removeWhere((c) => c.id == id);
    _notify();
  }

  @override
  Stream<List<AchievementItem>> watchLiveAchievements() => _reactive(() {
        final list = _achievements
            .where((a) => a.status == PostStatus.live)
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        return list;
      });

  @override
  Stream<List<AchievementItem>> watchPendingAchievements() => _reactive(() {
        return _achievements
            .where((a) => a.status == PostStatus.pending)
            .toList();
      });

  @override
  Future<void> submitAchievement(AchievementItem item) async {
    _achievements.insert(0, item);
    _notify();
  }

  @override
  Future<void> updateAchievementStatus(
    String id,
    PostStatus status, {
    bool? featured,
  }) async {
    final idx = _achievements.indexWhere((a) => a.id == id);
    if (idx < 0) return;
    if (featured == true) {
      for (int i = 0; i < _achievements.length; i++) {
        _achievements[i] = _achievements[i].copyWith(featured: false);
      }
    }
    _achievements[idx] = _achievements[idx].copyWith(
      status: status,
      featured: featured,
    );
    _notify();
  }

  @override
  Future<String> submitAnonymousComplaint({
    required ComplaintRoute route,
    required String category,
    required String text,
  }) async {
    final code = AppFormatters.generateTrackingCode();
    final now = DateTime.now();
    _complaints.insert(
      0,
      ComplaintItem(
        trackingCode: code,
        route: route,
        category: category,
        text: text.trim(),
        status: ComplaintStatus.submitted,
        createdAt: now,
        updatedAt: now,
      ),
    );
    _notify();
    return code;
  }

  @override
  Future<ComplaintItem?> trackComplaint(String trackingCode) async {
    final normalized = trackingCode.trim().toUpperCase();
    try {
      return _complaints.firstWhere((c) => c.trackingCode == normalized);
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<List<ComplaintItem>> watchComplaintsForHandler(AppUser handler) =>
      _reactive(() {
        final visible = _complaints.where((c) {
          if (handler.isAdvisor) return true;
          if (handler.isGs) return c.route == ComplaintRoute.society;
          return false;
        }).toList()
          ..sort((a, b) {
            if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
            return b.createdAt.compareTo(a.createdAt);
          });
        return visible;
      });

  @override
  Future<void> updateComplaint({
    required String trackingCode,
    required ComplaintStatus status,
    ComplaintRoute? route,
    required String response,
  }) async {
    final idx = _complaints.indexWhere((c) => c.trackingCode == trackingCode);
    if (idx < 0) return;
    _complaints[idx] = _complaints[idx].copyWith(
      status: status,
      route: route,
      response: response.trim(),
      updatedAt: DateTime.now(),
    );
    _notify();
  }

  @override
  Stream<List<ReportItem>> watchReports() => _reactive(() {
        final list = List<ReportItem>.from(_reports)
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      });

  @override
  Future<void> submitReport({
    required String targetPath,
    required String targetPreview,
    required String reason,
  }) async {
    _reports.insert(
      0,
      ReportItem(
        id: 'rep_${DateTime.now().microsecondsSinceEpoch}',
        targetPath: targetPath,
        targetPreview: targetPreview,
        reason: reason,
        createdAt: DateTime.now(),
      ),
    );
    _notify();
  }

  @override
  Future<void> dismissReport(String reportId) async {
    _reports.removeWhere((r) => r.id == reportId);
    _notify();
  }

  @override
  Future<void> approveAlumni(String uid, bool approved) async {
    final idx = _users.indexWhere((u) => u.uid == uid);
    if (idx < 0) return;
    _users[idx] = _users[idx].copyWith(approved: approved);
    _notify();
  }

  @override
  Future<void> toggleMembership(String uid, bool isMember) async {
    final idx = _users.indexWhere((u) => u.uid == uid);
    if (idx < 0) return;
    final existing = _users[idx];
    String? memberId = existing.memberId;
    if (isMember && (memberId == null || memberId.isEmpty)) {
      _memberSeq++;
      memberId = AppFormatters.generateMemberId(_memberSeq);
    }
    _users[idx] = existing.copyWith(isMember: isMember, memberId: memberId);
    if (_currentUser?.uid == uid) _currentUser = _users[idx];
    _notify();
  }

  @override
  Future<void> updateUserRole(String uid, UserRole role) async {
    final idx = _users.indexWhere((u) => u.uid == uid);
    if (idx < 0) return;
    _users[idx] = _users[idx].copyWith(role: role);
    if (_currentUser?.uid == uid) _currentUser = _users[idx];
    _notify();
  }

  @override
  Future<void> seedInitialData() async {
    // Already seeded in constructor.
  }
}
