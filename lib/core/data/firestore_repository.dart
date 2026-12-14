import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/models.dart';
import '../utils/formatters.dart';
import 'app_repository.dart';
import 'seed_data.dart';

/// Live Firebase Auth + Cloud Firestore implementation (Spark free plan).
/// Offline persistence enabled, no Cloud Functions, no Firebase Storage.
class FirestoreRepository implements AppRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  bool _googleInitialized = false;
  AppUser? _cachedUser;

  FirestoreRepository({FirebaseAuth? auth, FirebaseFirestore? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance {
    _db.settings = const Settings(persistenceEnabled: true);
  }

  @override
  bool get isDemoMode => false;

  @override
  AppUser? get currentUser => _cachedUser;

  String _resolveProvider(User fbUser) {
    for (final p in fbUser.providerData) {
      if (p.providerId == 'google.com') return 'google';
      if (p.providerId == 'password') return 'password';
    }
    return 'password';
  }

  AppUser _skeletonFromFirebaseUser(User fbUser, {UserType? preferredType}) {
    final email = fbUser.email ?? '';
    final isSust = email.toLowerCase().endsWith('@student.sust.edu');
    final type = preferredType ?? (isSust ? UserType.student : UserType.alumni);
    return AppUser(
      uid: fbUser.uid,
      name: fbUser.displayName ?? '',
      email: email,
      photoUrl: fbUser.photoURL ?? '',
      type: type,
      approved: type == UserType.student && isSust,
      onboardingComplete: false,
      emailVerified: fbUser.emailVerified,
      authProvider: _resolveProvider(fbUser),
      lastSignInAt: fbUser.metadata.lastSignInTime,
    );
  }

  AuthFailure _mapAuthException(FirebaseAuthException e) {
    final msg = switch (e.code) {
      'email-already-in-use' =>
        'An account already exists with this email. Sign in instead.',
      'invalid-email' => 'Please enter a valid email address.',
      'weak-password' =>
        'Password is too weak. Use at least 8 characters with letters and numbers.',
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        'Invalid email or password.',
      'user-disabled' =>
        'This account has been disabled. Contact the society admin.',
      'too-many-requests' =>
        'Too many attempts. Please wait a few minutes and try again.',
      'network-request-failed' =>
        'Network error. Check your internet connection and try again.',
      'requires-recent-login' =>
        'For your security, please sign out and sign back in before changing your password.',
      'expired-action-code' || 'invalid-action-code' =>
        'This reset code is invalid or has expired. Request a new password reset email.',
      _ => e.message ?? 'Authentication failed. Please try again.',
    };
    return AuthFailure(e.code, msg);
  }

  @override
  Stream<AppUser?> watchCurrentUser() {
    // userChanges() emits on sign-in, sign-out, token refresh, and reload()
    // so emailVerified and session updates propagate immediately.
    return _auth.userChanges().asyncExpand((fbUser) {
      if (fbUser == null) {
        _cachedUser = null;
        return Stream.value(null);
      }
      final provider = _resolveProvider(fbUser);
      final lastSignIn = fbUser.metadata.lastSignInTime;
      return _db.collection('users').doc(fbUser.uid).snapshots().map((doc) {
        if (!doc.exists || doc.data() == null) {
          final skeleton = _skeletonFromFirebaseUser(fbUser);
          _cachedUser = skeleton;
          return skeleton;
        }
        final user = AppUser.fromMap(
          doc.data()!,
          emailVerified: fbUser.emailVerified,
          authProvider: provider,
          lastSignInAt: lastSignIn,
        );
        _cachedUser = user;
        return user;
      });
    });
  }

  @override
  Future<AppUser?> signInWithGoogle({bool asAlumni = false}) async {
    try {
      final google = GoogleSignIn.instance;
      if (!_googleInitialized) {
        await google.initialize();
        _googleInitialized = true;
      }
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthFailure(
          'missing-id-token',
          'Google sign-in did not return an ID token.',
        );
      }
      final cred = GoogleAuthProvider.credential(idToken: idToken);
      final result = await _auth.signInWithCredential(cred);
      final fbUser = result.user;
      if (fbUser == null) return null;

      final doc = await _db.collection('users').doc(fbUser.uid).get();
      if (doc.exists && doc.data() != null) {
        _cachedUser = AppUser.fromMap(
          doc.data()!,
          emailVerified: fbUser.emailVerified,
          authProvider: _resolveProvider(fbUser),
          lastSignInAt: fbUser.metadata.lastSignInTime,
        );
        return _cachedUser;
      }

      final initial = _skeletonFromFirebaseUser(
        fbUser,
        preferredType: asAlumni ? UserType.alumni : null,
      );
      _cachedUser = initial;
      return initial;
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthFailure(
        'google-sign-in-failed',
        'Google sign-in could not be completed. Please try again.',
      );
    }
  }

  @override
  Future<AppUser?> registerWithEmailPassword({
    required String name,
    required String email,
    required String password,
    required UserType type,
  }) async {
    try {
      final result = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final fbUser = result.user;
      if (fbUser == null) {
        throw const AuthFailure('registration-failed', 'Could not create account.');
      }
      await fbUser.updateDisplayName(name.trim());
      await fbUser.sendEmailVerification();
      await fbUser.reload();
      final refreshed = _auth.currentUser ?? fbUser;
      final initial = _skeletonFromFirebaseUser(refreshed, preferredType: type)
          .copyWith(name: name.trim());
      _cachedUser = initial;
      return initial;
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  @override
  Future<AppUser?> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final fbUser = result.user;
      if (fbUser == null) return null;

      final doc = await _db.collection('users').doc(fbUser.uid).get();
      if (doc.exists && doc.data() != null) {
        _cachedUser = AppUser.fromMap(
          doc.data()!,
          emailVerified: fbUser.emailVerified,
          authProvider: _resolveProvider(fbUser),
          lastSignInAt: fbUser.metadata.lastSignInTime,
        );
        return _cachedUser;
      }
      final skeleton = _skeletonFromFirebaseUser(fbUser);
      _cachedUser = skeleton;
      return skeleton;
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  @override
  Future<void> sendEmailVerification() async {
    final fbUser = _auth.currentUser;
    if (fbUser == null) {
      throw const AuthFailure('not-signed-in', 'Please sign in first.');
    }
    try {
      await fbUser.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  @override
  Future<bool> reloadAndCheckEmailVerified() async {
    final fbUser = _auth.currentUser;
    if (fbUser == null) return false;
    try {
      await fbUser.reload();
      final refreshed = _auth.currentUser;
      if (refreshed == null) return false;
      if (refreshed.emailVerified) {
        // Force ID token refresh so Firestore rules see email_verified == true immediately.
        await refreshed.getIdToken(true);
      }
      if (_cachedUser != null) {
        _cachedUser = _cachedUser!.copyWith(emailVerified: refreshed.emailVerified);
      }
      return refreshed.emailVerified;
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      // Do not leak whether an email is registered on user-not-found.
      if (e.code == 'user-not-found') return;
      throw _mapAuthException(e);
    }
  }

  @override
  Future<void> confirmPasswordReset({
    required String code,
    required String newPassword,
  }) async {
    try {
      await _auth.confirmPasswordReset(
        code: code.trim(),
        newPassword: newPassword,
      );
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final fbUser = _auth.currentUser;
    final email = fbUser?.email;
    if (fbUser == null || email == null) {
      throw const AuthFailure('not-signed-in', 'Please sign in first.');
    }
    try {
      final cred = EmailAuthProvider.credential(
        email: email,
        password: currentPassword,
      );
      await fbUser.reauthenticateWithCredential(cred);
      await fbUser.updatePassword(newPassword);
      await fbUser.getIdToken(true);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  @override
  Future<void> refreshSession() async {
    final fbUser = _auth.currentUser;
    if (fbUser == null) return;
    try {
      await fbUser.reload();
      await fbUser.getIdToken(true);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthException(e);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await _auth.signOut();
    _cachedUser = null;
  }

  @override
  Future<void> completeOnboarding(AppUser updatedUser) async {
    final fbUser = _auth.currentUser;
    if (fbUser != null && fbUser.emailVerified) {
      await fbUser.getIdToken(true);
    }
    final isSust = updatedUser.email.toLowerCase().endsWith('@student.sust.edu');
    final approved = updatedUser.type == UserType.student && isSust;
    final saved = updatedUser.copyWith(
      approved: approved,
      onboardingComplete: true,
    );
    await _db.collection('users').doc(saved.uid).set(saved.toMap());
    if (fbUser != null && saved.name.isNotEmpty) {
      await fbUser.updateDisplayName(saved.name);
    }
    _cachedUser = saved;
  }

  @override
  Future<void> updateMyProfile(AppUser updatedUser) async {
    await _db.collection('users').doc(updatedUser.uid).update({
      'name': updatedUser.name,
      'regNo': updatedUser.regNo,
      'session': updatedUser.session,
      'company': updatedUser.company,
      'jobRole': updatedUser.jobRole,
      'location': updatedUser.location,
      'domain': updatedUser.domain,
      'openToMentor': updatedUser.openToMentor,
      'bio': updatedUser.bio,
      'skills': updatedUser.skills.take(5).toList(),
      'links': updatedUser.links.toMap(),
    });
    final fbUser = _auth.currentUser;
    if (fbUser != null && updatedUser.name.isNotEmpty) {
      await fbUser.updateDisplayName(updatedUser.name);
    }
    _cachedUser = updatedUser;
  }

  @override
  Future<void> switchDemoRole(UserRole role, {bool? isMember, UserType? type}) async {}

  @override
  Stream<List<AppUser>> watchAllUsers() {
    return _db.collection('users').snapshots().map(
          (snap) => snap.docs.map((d) => AppUser.fromMap(d.data())).toList(),
        );
  }

  @override
  Future<AppUser?> getUserById(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return AppUser.fromMap(doc.data()!);
  }

  @override
  Stream<List<PostItem>> watchLivePosts({int limit = 20}) {
    return _db
        .collection('posts')
        .where('status', isEqualTo: 'live')
        .orderBy('pinned', descending: true)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map((d) => PostItem.fromMap(d.id, d.data())).toList());
  }

  @override
  Stream<List<PostItem>> watchMyPosts(String uid) {
    return _db
        .collection('posts')
        .where('authorId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => PostItem.fromMap(d.id, d.data())).toList());
  }

  @override
  Stream<List<PostItem>> watchPendingPosts() {
    return _db
        .collection('posts')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((s) {
          final list = s.docs.map((d) => PostItem.fromMap(d.id, d.data())).toList();
          list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          return list;
        });
  }

  @override
  Stream<PostItem?> watchPost(String postId) {
    return _db.collection('posts').doc(postId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return PostItem.fromMap(doc.id, doc.data()!);
    });
  }

  @override
  Future<void> createPost({
    required AppUser author,
    required String text,
    required bool asSociety,
    String? linkUrl,
    String? imageUrl,
  }) async {
    final directLive = asSociety && author.isCommitteeOrAbove;
    final ref = _db.collection('posts').doc();
    final post = PostItem(
      id: ref.id,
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
    await ref.set(post.toMap());
  }

  @override
  Future<void> updatePostStatus(
    String postId,
    PostStatus status, {
    String? rejectReason,
    bool? pinned,
  }) async {
    final statusStr = switch (status) {
      PostStatus.live => 'live',
      PostStatus.rejected => 'rejected',
      PostStatus.needsEdit => 'needs_edit',
      PostStatus.pending => 'pending',
    };
    final data = <String, dynamic>{
      'status': statusStr,
      'rejectReason': ?rejectReason,
      'pinned': ?pinned,
    };
    await _db.collection('posts').doc(postId).update(data);
  }

  @override
  Future<void> deletePost(String postId) async {
    await _db.collection('posts').doc(postId).delete();
  }

  @override
  Stream<ReactionType?> watchMyReaction(String postId, String uid) {
    return _db
        .collection('posts')
        .doc(postId)
        .collection('reactions')
        .doc(uid)
        .snapshots()
        .map((doc) {
      final t = doc.data()?['type'] as String?;
      return switch (t) {
        'like' => ReactionType.like,
        'celebrate' => ReactionType.celebrate,
        'insightful' => ReactionType.insightful,
        _ => null,
      };
    });
  }

  @override
  Future<void> toggleReaction(
    String postId,
    String uid,
    ReactionType type,
  ) async {
    final postRef = _db.collection('posts').doc(postId);
    final reactRef = postRef.collection('reactions').doc(uid);

    await _db.runTransaction((tx) async {
      final postSnap = await tx.get(postRef);
      if (!postSnap.exists) return;
      final reactSnap = await tx.get(reactRef);
      final prev = reactSnap.data()?['type'] as String?;
      final counts = Map<String, dynamic>.from(
        (postSnap.data()?['reactionCounts'] as Map<String, dynamic>?) ??
            {'like': 0, 'celebrate': 0, 'insightful': 0},
      );

      if (prev == type.name) {
        tx.delete(reactRef);
        counts[type.name] = ((counts[type.name] ?? 1) as int) - 1;
        if ((counts[type.name] as int) < 0) counts[type.name] = 0;
      } else {
        if (prev != null) {
          counts[prev] = ((counts[prev] ?? 1) as int) - 1;
          if ((counts[prev] as int) < 0) counts[prev] = 0;
        }
        tx.set(reactRef, {'type': type.name});
        counts[type.name] = ((counts[type.name] ?? 0) as int) + 1;
      }
      tx.update(postRef, {'reactionCounts': counts});
    });
  }

  @override
  Stream<List<CommentItem>> watchComments(String postId) {
    return _db
        .collection('posts')
        .doc(postId)
        .collection('comments')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((s) => s.docs.map((d) => CommentItem.fromMap(d.id, d.data())).toList());
  }

  @override
  Future<void> addComment({
    required String postId,
    required AppUser author,
    required String text,
    String? parentId,
  }) async {
    final postRef = _db.collection('posts').doc(postId);
    final commentRef = postRef.collection('comments').doc();
    final batch = _db.batch();
    batch.set(commentRef, {
      'authorId': author.uid,
      'authorName': author.name,
      'authorPhoto': author.photoUrl,
      'text': text.trim(),
      'parentId': parentId,
      'createdAt': Timestamp.now(),
    });
    batch.update(postRef, {'commentCount': FieldValue.increment(1)});
    await batch.commit();
  }

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    final postRef = _db.collection('posts').doc(postId);
    final batch = _db.batch();
    batch.delete(postRef.collection('comments').doc(commentId));
    batch.update(postRef, {'commentCount': FieldValue.increment(-1)});
    await batch.commit();
  }

  @override
  Stream<List<ConnectionRecord>> watchMyConnections(String uid) {
    final fromStream = _db
        .collection('connections')
        .where('from', isEqualTo: uid)
        .snapshots();
    final toStream = _db
        .collection('connections')
        .where('to', isEqualTo: uid)
        .snapshots();

    final controller = StreamController<List<ConnectionRecord>>();
    List<ConnectionRecord> fromList = [];
    List<ConnectionRecord> toList = [];

    void emit() {
      final map = <String, ConnectionRecord>{};
      for (final c in fromList) {
        map[c.id] = c;
      }
      for (final c in toList) {
        map[c.id] = c;
      }
      if (!controller.isClosed) controller.add(map.values.toList());
    }

    final s1 = fromStream.listen((snap) {
      fromList = snap.docs
          .map((d) => ConnectionRecord.fromMap(d.id, d.data()))
          .toList();
      emit();
    });
    final s2 = toStream.listen((snap) {
      toList = snap.docs
          .map((d) => ConnectionRecord.fromMap(d.id, d.data()))
          .toList();
      emit();
    });

    controller.onCancel = () {
      s1.cancel();
      s2.cancel();
    };
    return controller.stream;
  }

  @override
  Future<void> sendConnectionRequest(String fromUid, String toUid) async {
    final id = ConnectionRecord.pairId(fromUid, toUid);
    await _db.collection('connections').doc(id).set({
      'from': fromUid,
      'to': toUid,
      'status': 'pending',
    });
  }

  @override
  Future<void> acceptConnectionRequest(String pairId) async {
    await _db.collection('connections').doc(pairId).update({'status': 'accepted'});
  }

  @override
  Future<void> removeConnection(String pairId) async {
    await _db.collection('connections').doc(pairId).delete();
  }

  @override
  Stream<List<CommitteeMember>> watchCommittee() {
    return _db
        .collection('committee')
        .orderBy('order')
        .snapshots()
        .map((s) =>
            s.docs.map((d) => CommitteeMember.fromMap(d.id, d.data())).toList());
  }

  @override
  Future<void> saveCommitteeMember(CommitteeMember member) async {
    await _db.collection('committee').doc(member.id).set(member.toMap());
  }

  @override
  Future<void> deleteCommitteeMember(String id) async {
    await _db.collection('committee').doc(id).delete();
  }

  @override
  Stream<List<EventItem>> watchEvents() {
    return _db
        .collection('events')
        .orderBy('startAt')
        .snapshots()
        .map((s) => s.docs.map((d) => EventItem.fromMap(d.id, d.data())).toList());
  }

  @override
  Future<void> createEvent(EventItem event) async {
    final ref = event.id.isEmpty
        ? _db.collection('events').doc()
        : _db.collection('events').doc(event.id);
    await ref.set(event.toMap());
  }

  @override
  Future<void> deleteEvent(String id) async {
    await _db.collection('events').doc(id).delete();
  }

  @override
  Stream<List<CalendarEntry>> watchCalendar() {
    return _db
        .collection('calendar')
        .orderBy('date')
        .snapshots()
        .map((s) =>
            s.docs.map((d) => CalendarEntry.fromMap(d.id, d.data())).toList());
  }

  @override
  Future<void> createCalendarEntry(CalendarEntry entry) async {
    final ref = entry.id.isEmpty
        ? _db.collection('calendar').doc()
        : _db.collection('calendar').doc(entry.id);
    await ref.set(entry.toMap());
  }

  @override
  Future<void> deleteCalendarEntry(String id) async {
    await _db.collection('calendar').doc(id).delete();
  }

  @override
  Stream<List<AchievementItem>> watchLiveAchievements() {
    return _db
        .collection('achievements')
        .where('status', isEqualTo: 'live')
        .orderBy('date', descending: true)
        .snapshots()
        .map((s) =>
            s.docs.map((d) => AchievementItem.fromMap(d.id, d.data())).toList());
  }

  @override
  Stream<List<AchievementItem>> watchPendingAchievements() {
    return _db
        .collection('achievements')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((s) =>
            s.docs.map((d) => AchievementItem.fromMap(d.id, d.data())).toList());
  }

  @override
  Future<void> submitAchievement(AchievementItem item) async {
    await _db.collection('achievements').add(item.toMap());
  }

  @override
  Future<void> updateAchievementStatus(
    String id,
    PostStatus status, {
    bool? featured,
  }) async {
    final statusStr = switch (status) {
      PostStatus.live => 'live',
      PostStatus.rejected => 'rejected',
      PostStatus.needsEdit => 'needs_edit',
      PostStatus.pending => 'pending',
    };
    await _db.collection('achievements').doc(id).update({
      'status': statusStr,
      'featured': ?featured,
    });
  }

  @override
  Future<String> submitAnonymousComplaint({
    required ComplaintRoute route,
    required String category,
    required String text,
  }) async {
    final code = AppFormatters.generateTrackingCode();
    final now = Timestamp.now();
    // Strictly NO uid, email, or name stored anywhere in this document.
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
  Future<ComplaintItem?> trackComplaint(String trackingCode) async {
    final normalized = trackingCode.trim().toUpperCase();
    if (normalized.isEmpty) return null;
    final doc = await _db.collection('complaints').doc(normalized).get();
    if (!doc.exists || doc.data() == null) return null;
    return ComplaintItem.fromMap(doc.id, doc.data()!);
  }

  @override
  Stream<List<ComplaintItem>> watchComplaintsForHandler(AppUser handler) {
    Query<Map<String, dynamic>> query = _db.collection('complaints');
    if (handler.isGs && !handler.isAdvisor) {
      query = query.where('route', isEqualTo: 'society');
    }
    return query.orderBy('createdAt', descending: true).snapshots().map((s) {
      final list = s.docs.map((d) => ComplaintItem.fromMap(d.id, d.data())).toList();
      list.sort((a, b) {
        if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });
      return list;
    });
  }

  @override
  Future<void> updateComplaint({
    required String trackingCode,
    required ComplaintStatus status,
    ComplaintRoute? route,
    required String response,
  }) async {
    final statusStr = switch (status) {
      ComplaintStatus.submitted => 'submitted',
      ComplaintStatus.underReview => 'under_review',
      ComplaintStatus.escalated => 'escalated',
      ComplaintStatus.resolved => 'resolved',
      ComplaintStatus.dismissed => 'dismissed',
      ComplaintStatus.forwarded => 'forwarded',
    };
    await _db.collection('complaints').doc(trackingCode).update({
      'status': statusStr,
      if (route != null) 'route': route.name,
      'response': response.trim(),
      'updatedAt': Timestamp.now(),
    });
  }

  @override
  Stream<List<ReportItem>> watchReports() {
    return _db
        .collection('reports')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => ReportItem.fromMap(d.id, d.data())).toList());
  }

  @override
  Future<void> submitReport({
    required String targetPath,
    required String targetPreview,
    required String reason,
  }) async {
    await _db.collection('reports').add({
      'targetPath': targetPath,
      'targetPreview': targetPreview,
      'reason': reason,
      'createdAt': Timestamp.now(),
    });
  }

  @override
  Future<void> dismissReport(String reportId) async {
    await _db.collection('reports').doc(reportId).delete();
  }

  @override
  Future<void> approveAlumni(String uid, bool approved) async {
    await _db.collection('users').doc(uid).update({'approved': approved});
  }

  @override
  Future<void> toggleMembership(String uid, bool isMember) async {
    final doc = await _db.collection('users').doc(uid).get();
    String? existingId = doc.data()?['memberId'] as String?;
    if (isMember && (existingId == null || existingId.isEmpty)) {
      final seq = DateTime.now().millisecondsSinceEpoch % 9000 + 1000;
      existingId = AppFormatters.generateMemberId(seq);
    }
    await _db.collection('users').doc(uid).update({
      'isMember': isMember,
      'memberId': ?existingId,
    });
  }

  @override
  Future<void> updateUserRole(String uid, UserRole role) async {
    await _db.collection('users').doc(uid).update({'role': role.name});
  }

  @override
  Future<void> seedInitialData() async {
    final batch = _db.batch();
    for (final c in SeedData.committee()) {
      batch.set(_db.collection('committee').doc(c.id), c.toMap());
    }
    for (final e in SeedData.events()) {
      batch.set(_db.collection('events').doc(e.id), e.toMap());
    }
    for (final cal in SeedData.calendar()) {
      batch.set(_db.collection('calendar').doc(cal.id), cal.toMap());
    }
    for (final a in SeedData.achievements()) {
      batch.set(_db.collection('achievements').doc(a.id), a.toMap());
    }
    await batch.commit();
  }
}
