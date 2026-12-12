import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/models.dart';
import '../utils/app_utils.dart';
import 'app_repository.dart';
import 'seed_data.dart';

/// Live Firebase Auth + Cloud Firestore implementation (Spark free plan).
class FirestoreRepository implements AppRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  bool _googleInit = false;
  AppUser? _cached;

  FirestoreRepository({FirebaseAuth? auth, FirebaseFirestore? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance {
    _db.settings = const Settings(persistenceEnabled: true);
  }

  @override
  bool get isDemoMode => false;
  @override
  AppUser? get currentUser => _cached;

  Stream<List<T>> _list<T>(Query<Map<String, dynamic>> q, T Function(String, Map<String, dynamic>) parse) =>
      q.snapshots().map((s) => s.docs.map((d) => parse(d.id, d.data())).toList());

  Future<void> _notify(String uid, String text) => _db.collection('notifications').add({
        'uid': uid,
        'text': text,
        'read': false,
        'createdAt': Timestamp.now(),
      });

  @override
  Stream<AppUser?> watchCurrentUser() => _auth.authStateChanges().asyncExpand((fb) {
        if (fb == null) {
          _cached = null;
          return Stream.value(null);
        }
        return _db.collection('users').doc(fb.uid).snapshots().map((doc) {
          if (!doc.exists || doc.data() == null) {
            final email = fb.email ?? '';
            final isSust = email.toLowerCase().endsWith('@student.sust.edu');
            return _cached = AppUser(
              uid: fb.uid,
              name: fb.displayName ?? '',
              email: email,
              photoUrl: fb.photoURL ?? '',
              type: isSust ? UserType.student : UserType.alumni,
              approved: isSust,
            );
          }
          return _cached = AppUser.fromMap(doc.data()!);
        });
      });

  @override
  Future<AppUser?> signInWithGoogle({bool asAlumni = false}) async {
    final g = GoogleSignIn.instance;
    if (!_googleInit) {
      await g.initialize();
      _googleInit = true;
    }
    final acct = await g.authenticate();
    final idToken = acct.authentication.idToken;
    if (idToken == null) throw Exception('Missing Google ID token.');
    final fb = (await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken))).user;
    if (fb == null) return null;
    final doc = await _db.collection('users').doc(fb.uid).get();
    if (doc.exists && doc.data() != null) return _cached = AppUser.fromMap(doc.data()!);
    final email = fb.email ?? '';
    final isSust = email.toLowerCase().endsWith('@student.sust.edu');
    return _cached = AppUser(
      uid: fb.uid,
      name: fb.displayName ?? '',
      email: email,
      photoUrl: fb.photoURL ?? '',
      type: asAlumni ? UserType.alumni : (isSust ? UserType.student : UserType.alumni),
      approved: !asAlumni && isSust,
    );
  }

  @override
  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await _auth.signOut();
    _cached = null;
  }

  @override
  Future<void> completeOnboarding(AppUser user) async {
    final isSust = user.email.toLowerCase().endsWith('@student.sust.edu');
    final saved = user.copyWith(approved: user.type == UserType.student && isSust, onboardingComplete: true);
    await _db.collection('users').doc(saved.uid).set(saved.toMap());
    _cached = saved;
  }

  @override
  Future<void> updateMyProfile(AppUser u) async {
    await _db.collection('users').doc(u.uid).update({
      'name': u.name,
      'regNo': u.regNo,
      'session': u.session,
      'company': u.company,
      'jobRole': u.jobRole,
      'location': u.location,
      'domain': u.domain,
      'openToMentor': u.openToMentor,
      'bio': u.bio,
      'skills': u.skills.take(5).toList(),
      'links': u.links.toMap(),
    });
    _cached = u;
  }

  @override
  Future<void> switchDemoRole(UserRole role, {bool? isMember}) async {}

  @override
  Stream<List<AppUser>> watchAllUsers() => _list(_db.collection('users'), (_, m) => AppUser.fromMap(m));

  @override
  Stream<List<PostItem>> watchLivePosts({int limit = 25}) => _list(
        _db.collection('posts').where('status', isEqualTo: 'live').orderBy('pinned', descending: true).orderBy('createdAt', descending: true).limit(limit),
        PostItem.fromMap,
      );

  @override
  Stream<List<PostItem>> watchMyPosts(String uid) => _list(
        _db.collection('posts').where('authorId', isEqualTo: uid).orderBy('createdAt', descending: true),
        PostItem.fromMap,
      );

  @override
  Stream<List<PostItem>> watchPendingPosts() => _list(
        _db.collection('posts').where('status', isEqualTo: 'pending'),
        PostItem.fromMap,
      ).map((l) => l..sort((a, b) => a.createdAt.compareTo(b.createdAt)));

  @override
  Stream<PostItem?> watchPost(String postId) => _db
      .collection('posts')
      .doc(postId)
      .snapshots()
      .map((d) => d.exists && d.data() != null ? PostItem.fromMap(d.id, d.data()!) : null);

  @override
  Future<void> createPost({required AppUser author, required String text, required bool asSociety, String? linkUrl, String? imageUrl}) {
    final ref = _db.collection('posts').doc();
    return ref.set(PostItem(
      id: ref.id,
      authorId: author.uid,
      authorName: asSociety ? 'SUST SWE Society' : author.name,
      authorPhoto: asSociety ? '' : author.photoUrl,
      authorSession: asSociety ? 'Official' : author.session,
      asSociety: asSociety,
      text: text.trim(),
      linkUrl: (linkUrl?.trim().isEmpty ?? true) ? null : linkUrl!.trim(),
      imageUrl: (imageUrl?.trim().isEmpty ?? true) ? null : imageUrl!.trim(),
      status: asSociety && author.isCommitteeOrAbove ? PostStatus.live : PostStatus.pending,
      createdAt: DateTime.now(),
    ).toMap());
  }

  @override
  Future<void> updatePostStatus(String postId, PostStatus status, {String? rejectReason, bool? pinned}) async {
    final ref = _db.collection('posts').doc(postId);
    final snap = await ref.get();
    await ref.update({'status': status.key, 'rejectReason': ?rejectReason, 'pinned': ?pinned});
    final authorId = snap.data()?['authorId'] as String?;
    if (authorId != null) await _notify(authorId, 'Your post status changed to ${status.label}');
  }

  @override
  Stream<ReactionType?> watchMyReaction(String postId, String uid) => _db
      .collection('posts')
      .doc(postId)
      .collection('reactions')
      .doc(uid)
      .snapshots()
      .map((d) => ReactionType.values.where((r) => r.name == d.data()?['type']).firstOrNull);

  @override
  Future<void> toggleReaction(String postId, String uid, ReactionType type) {
    final pRef = _db.collection('posts').doc(postId);
    final rRef = pRef.collection('reactions').doc(uid);
    return _db.runTransaction((tx) async {
      final p = await tx.get(pRef);
      if (!p.exists) return;
      final prev = (await tx.get(rRef)).data()?['type'] as String?;
      final c = Map<String, dynamic>.from((p.data()?['reactionCounts'] as Map?) ?? {'like': 0, 'celebrate': 0, 'insightful': 0});
      if (prev == type.name) {
        tx.delete(rRef);
        c[type.name] = ((c[type.name] ?? 1) as int) - 1;
      } else {
        if (prev != null) c[prev] = ((c[prev] ?? 1) as int) - 1;
        tx.set(rRef, {'type': type.name});
        c[type.name] = ((c[type.name] ?? 0) as int) + 1;
      }
      c.updateAll((_, v) => (v as int) < 0 ? 0 : v);
      tx.update(pRef, {'reactionCounts': c});
    });
  }

  @override
  Stream<List<CommentItem>> watchComments(String postId) => _list(
        _db.collection('posts').doc(postId).collection('comments').orderBy('createdAt'),
        CommentItem.fromMap,
      );

  @override
  Future<void> addComment({required String postId, required AppUser author, required String text, String? parentId}) {
    final pRef = _db.collection('posts').doc(postId);
    final b = _db.batch();
    b.set(pRef.collection('comments').doc(), {
      'authorId': author.uid,
      'authorName': author.name,
      'authorPhoto': author.photoUrl,
      'text': text.trim(),
      'parentId': parentId,
      'createdAt': Timestamp.now(),
    });
    b.update(pRef, {'commentCount': FieldValue.increment(1)});
    return b.commit();
  }

  @override
  Future<void> deleteComment(String postId, String commentId) {
    final pRef = _db.collection('posts').doc(postId);
    final b = _db.batch();
    b.delete(pRef.collection('comments').doc(commentId));
    b.update(pRef, {'commentCount': FieldValue.increment(-1)});
    return b.commit();
  }

  @override
  Stream<List<ConnectionRecord>> watchMyConnections(String uid) {
    final ctrl = StreamController<List<ConnectionRecord>>();
    var a = <ConnectionRecord>[], b = <ConnectionRecord>[];
    void emit() {
      if (!ctrl.isClosed) ctrl.add({for (final c in [...a, ...b]) c.id: c}.values.toList());
    }
    final s1 = _list(_db.collection('connections').where('from', isEqualTo: uid), ConnectionRecord.fromMap).listen((v) { a = v; emit(); });
    final s2 = _list(_db.collection('connections').where('to', isEqualTo: uid), ConnectionRecord.fromMap).listen((v) { b = v; emit(); });
    ctrl.onCancel = () { s1.cancel(); s2.cancel(); };
    return ctrl.stream;
  }

  @override
  Future<void> sendConnectionRequest(String fromUid, String toUid) async {
    await _db.collection('connections').doc(ConnectionRecord.pairId(fromUid, toUid)).set({'from': fromUid, 'to': toUid, 'status': 'pending'});
    await _notify(toUid, 'You received a new connection request');
  }

  @override
  Future<void> acceptConnectionRequest(String pairId) => _db.collection('connections').doc(pairId).update({'status': 'accepted'});
  @override
  Future<void> removeConnection(String pairId) => _db.collection('connections').doc(pairId).delete();

  @override
  Stream<List<CommitteeMember>> watchCommittee() => _list(_db.collection('committee').orderBy('order'), CommitteeMember.fromMap);
  @override
  Future<void> saveCommitteeMember(CommitteeMember m) => _db.collection('committee').doc(m.id).set(m.toMap());

  @override
  Stream<List<EventItem>> watchEvents() => _list(_db.collection('events').orderBy('startAt'), EventItem.fromMap);
  @override
  Future<void> createEvent(EventItem e) => _db.collection('events').doc(e.id.isEmpty ? null : e.id).set(e.toMap());

  @override
  Stream<List<CalendarEntry>> watchCalendar() => _list(_db.collection('calendar').orderBy('date'), CalendarEntry.fromMap);
  @override
  Future<void> createCalendarEntry(CalendarEntry e) => _db.collection('calendar').doc(e.id.isEmpty ? null : e.id).set(e.toMap());

  @override
  Stream<List<AchievementItem>> watchLiveAchievements() => _list(
        _db.collection('achievements').where('status', isEqualTo: 'live').orderBy('date', descending: true),
        AchievementItem.fromMap,
      );
  @override
  Stream<List<AchievementItem>> watchPendingAchievements() => _list(_db.collection('achievements').where('status', isEqualTo: 'pending'), AchievementItem.fromMap);
  @override
  Future<void> submitAchievement(AchievementItem item) => _db.collection('achievements').add(item.toMap());
  @override
  Future<void> updateAchievementStatus(String id, PostStatus status, {bool? featured}) =>
      _db.collection('achievements').doc(id).update({'status': status.key, 'featured': ?featured});

  @override
  Future<String> submitAnonymousComplaint({required ComplaintRoute route, required String category, required String text}) async {
    final code = AppUtils.generateTrackingCode();
    final now = Timestamp.now();
    await _db.collection('complaints').doc(code).set({
      'route': route.name,
      'category': category,
      'text': text.trim(),
      'status': 'submitted',
      'response': '',
      'createdAt': now,
      'updatedAt': now,
    });
    return code;
  }

  @override
  Future<ComplaintItem?> trackComplaint(String code) async {
    final norm = code.trim().toUpperCase();
    if (norm.isEmpty) return null;
    final d = await _db.collection('complaints').doc(norm).get();
    return d.exists && d.data() != null ? ComplaintItem.fromMap(d.id, d.data()!) : null;
  }

  @override
  Stream<List<ComplaintItem>> watchComplaintsForHandler(AppUser handler) {
    Query<Map<String, dynamic>> q = _db.collection('complaints');
    if (handler.isGs && !handler.isAdvisor) q = q.where('route', isEqualTo: 'society');
    return _list(q.orderBy('createdAt', descending: true), ComplaintItem.fromMap).map(
      (l) => l..sort((a, b) => a.isOverdue != b.isOverdue ? (a.isOverdue ? -1 : 1) : b.createdAt.compareTo(a.createdAt)),
    );
  }

  @override
  Future<void> updateComplaint({required String trackingCode, required ComplaintStatus status, required String response}) =>
      _db.collection('complaints').doc(trackingCode).update({
        'status': status.key,
        'response': response.trim(),
        'updatedAt': Timestamp.now(),
      });

  @override
  Stream<List<ReportItem>> watchReports() => _list(_db.collection('reports').orderBy('createdAt', descending: true), ReportItem.fromMap);
  @override
  Future<void> submitReport({required String targetPath, required String targetPreview, required String reason}) =>
      _db.collection('reports').add({'targetPath': targetPath, 'targetPreview': targetPreview, 'reason': reason, 'createdAt': Timestamp.now()});
  @override
  Future<void> dismissReport(String reportId) => _db.collection('reports').doc(reportId).delete();

  @override
  Stream<List<MembershipPayment>> watchPendingPayments() =>
      _list(_db.collection('memberships').where('status', isEqualTo: 'pending'), MembershipPayment.fromMap);

  @override
  Future<void> submitMembershipPayment(MembershipPayment p) => _db.collection('memberships').doc(p.trxId).set(p.toMap());

  @override
  Future<void> verifyMembershipPayment(MembershipPayment p, bool approve) async {
    await _db.collection('memberships').doc(p.trxId).update({'status': approve ? 'verified' : 'rejected'});
    if (approve) {
      await toggleMembership(p.uid, true);
      await _notify(p.uid, 'Your membership payment (${p.trxId}) is verified');
    } else {
      await _notify(p.uid, 'Membership payment ${p.trxId} was rejected');
    }
  }

  @override
  Stream<List<NotificationItem>> watchNotifications(String uid) => _list(
        _db.collection('notifications').where('uid', isEqualTo: uid),
        NotificationItem.fromMap,
      ).map((l) => l..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  @override
  Future<void> markAllNotificationsRead(String uid) async {
    final snap = await _db.collection('notifications').where('uid', isEqualTo: uid).where('read', isEqualTo: false).get();
    final b = _db.batch();
    for (final d in snap.docs) {
      b.update(d.reference, {'read': true});
    }
    await b.commit();
  }

  @override
  Future<void> approveAlumni(String uid, bool approved) => _db.collection('users').doc(uid).update({'approved': approved});

  @override
  Future<void> toggleMembership(String uid, bool isMember) async {
    final doc = await _db.collection('users').doc(uid).get();
    var id = doc.data()?['memberId'] as String?;
    if (isMember && (id == null || id.isEmpty)) {
      id = AppUtils.generateMemberId(DateTime.now().millisecondsSinceEpoch % 9000 + 1000);
    }
    await _db.collection('users').doc(uid).update({'isMember': isMember, 'memberId': ?id});
  }

  @override
  Future<void> updateUserRole(String uid, UserRole role) => _db.collection('users').doc(uid).update({'role': role.name});

  @override
  Future<void> seedInitialData() {
    final b = _db.batch();
    for (final c in SeedData.committee()) {
      b.set(_db.collection('committee').doc(c.id), c.toMap());
    }
    for (final e in SeedData.events()) {
      b.set(_db.collection('events').doc(e.id), e.toMap());
    }
    for (final c in SeedData.calendar()) {
      b.set(_db.collection('calendar').doc(c.id), c.toMap());
    }
    for (final a in SeedData.achievements()) {
      b.set(_db.collection('achievements').doc(a.id), a.toMap());
    }
    return b.commit();
  }
}
