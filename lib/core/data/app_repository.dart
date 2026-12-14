import '../models/models.dart';

abstract class AppRepository {
  bool get isDemoMode;

  // Auth & User
  Stream<AppUser?> watchCurrentUser();
  AppUser? get currentUser;
  Future<AppUser?> signInWithGoogle({bool asAlumni = false});
  Future<AppUser?> registerWithEmailPassword({
    required String name,
    required String email,
    required String password,
    required UserType type,
  });
  Future<AppUser?> signInWithEmailPassword({
    required String email,
    required String password,
  });
  Future<void> sendEmailVerification();
  Future<bool> reloadAndCheckEmailVerified();
  Future<void> sendPasswordResetEmail(String email);
  Future<void> confirmPasswordReset({
    required String code,
    required String newPassword,
  });
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<void> refreshSession();
  Future<void> signOut();
  Future<void> completeOnboarding(AppUser updatedUser);
  Future<void> updateMyProfile(AppUser updatedUser);

  /// Only available in demo mode to test different roles immediately.
  Future<void> switchDemoRole(UserRole role, {bool? isMember, UserType? type}) async {}

  // Users directory
  Stream<List<AppUser>> watchAllUsers();
  Future<AppUser?> getUserById(String uid);

  // Feed
  Stream<List<PostItem>> watchLivePosts({int limit = 20});
  Stream<List<PostItem>> watchMyPosts(String uid);
  Stream<List<PostItem>> watchPendingPosts();
  Stream<PostItem?> watchPost(String postId);
  Future<void> createPost({
    required AppUser author,
    required String text,
    required bool asSociety,
    String? linkUrl,
    String? imageUrl,
  });
  Future<void> updatePostStatus(
    String postId,
    PostStatus status, {
    String? rejectReason,
    bool? pinned,
  });
  Future<void> deletePost(String postId);

  // Reactions
  Stream<ReactionType?> watchMyReaction(String postId, String uid);
  Future<void> toggleReaction(String postId, String uid, ReactionType type);

  // Comments
  Stream<List<CommentItem>> watchComments(String postId);
  Future<void> addComment({
    required String postId,
    required AppUser author,
    required String text,
    String? parentId,
  });
  Future<void> deleteComment(String postId, String commentId);

  // Connections
  Stream<List<ConnectionRecord>> watchMyConnections(String uid);
  Future<void> sendConnectionRequest(String fromUid, String toUid);
  Future<void> acceptConnectionRequest(String pairId);
  Future<void> removeConnection(String pairId);

  // Committee
  Stream<List<CommitteeMember>> watchCommittee();
  Future<void> saveCommitteeMember(CommitteeMember member);
  Future<void> deleteCommitteeMember(String id);

  // Events
  Stream<List<EventItem>> watchEvents();
  Future<void> createEvent(EventItem event);
  Future<void> deleteEvent(String id);

  // Academic Calendar
  Stream<List<CalendarEntry>> watchCalendar();
  Future<void> createCalendarEntry(CalendarEntry entry);
  Future<void> deleteCalendarEntry(String id);

  // Achievement Wall
  Stream<List<AchievementItem>> watchLiveAchievements();
  Stream<List<AchievementItem>> watchPendingAchievements();
  Future<void> submitAchievement(AchievementItem item);
  Future<void> updateAchievementStatus(
    String id,
    PostStatus status, {
    bool? featured,
  });

  // Anonymous Complaints (Ovijog)
  Future<String> submitAnonymousComplaint({
    required ComplaintRoute route,
    required String category,
    required String text,
  });
  Future<ComplaintItem?> trackComplaint(String trackingCode);
  Stream<List<ComplaintItem>> watchComplaintsForHandler(AppUser handler);
  Future<void> updateComplaint({
    required String trackingCode,
    required ComplaintStatus status,
    ComplaintRoute? route,
    required String response,
  });

  // Reports
  Stream<List<ReportItem>> watchReports();
  Future<void> submitReport({
    required String targetPath,
    required String targetPreview,
    required String reason,
  });
  Future<void> dismissReport(String reportId);

  // Admin member management
  Future<void> approveAlumni(String uid, bool approved);
  Future<void> toggleMembership(String uid, bool isMember);
  Future<void> updateUserRole(String uid, UserRole role);

  // Seed helper (writes initial committee, events, calendar, achievements to Firestore)
  Future<void> seedInitialData();
}
