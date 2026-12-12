import '../models/models.dart';

abstract class AppRepository {
  bool get isDemoMode;
  AppUser? get currentUser;
  Stream<AppUser?> watchCurrentUser();
  Future<AppUser?> signInWithGoogle({bool asAlumni = false});
  Future<void> signOut();
  Future<void> completeOnboarding(AppUser user);
  Future<void> updateMyProfile(AppUser user);
  Future<void> switchDemoRole(UserRole role, {bool? isMember}) async {}

  Stream<List<AppUser>> watchAllUsers();
  Stream<List<PostItem>> watchLivePosts({int limit = 25});
  Stream<List<PostItem>> watchMyPosts(String uid);
  Stream<List<PostItem>> watchPendingPosts();
  Stream<PostItem?> watchPost(String postId);
  Future<void> createPost({required AppUser author, required String text, required bool asSociety, String? linkUrl, String? imageUrl});
  Future<void> updatePostStatus(String postId, PostStatus status, {String? rejectReason, bool? pinned});

  Stream<ReactionType?> watchMyReaction(String postId, String uid);
  Future<void> toggleReaction(String postId, String uid, ReactionType type);

  Stream<List<CommentItem>> watchComments(String postId);
  Future<void> addComment({required String postId, required AppUser author, required String text, String? parentId});
  Future<void> deleteComment(String postId, String commentId);

  Stream<List<ConnectionRecord>> watchMyConnections(String uid);
  Future<void> sendConnectionRequest(String fromUid, String toUid);
  Future<void> acceptConnectionRequest(String pairId);
  Future<void> removeConnection(String pairId);

  Stream<List<CommitteeMember>> watchCommittee();
  Future<void> saveCommitteeMember(CommitteeMember member);

  Stream<List<EventItem>> watchEvents();
  Future<void> createEvent(EventItem event);

  Stream<List<CalendarEntry>> watchCalendar();
  Future<void> createCalendarEntry(CalendarEntry entry);

  Stream<List<AchievementItem>> watchLiveAchievements();
  Stream<List<AchievementItem>> watchPendingAchievements();
  Future<void> submitAchievement(AchievementItem item);
  Future<void> updateAchievementStatus(String id, PostStatus status, {bool? featured});

  Future<String> submitAnonymousComplaint({required ComplaintRoute route, required String category, required String text});
  Future<ComplaintItem?> trackComplaint(String trackingCode);
  Stream<List<ComplaintItem>> watchComplaintsForHandler(AppUser handler);
  Future<void> updateComplaint({required String trackingCode, required ComplaintStatus status, required String response});

  Stream<List<ReportItem>> watchReports();
  Future<void> submitReport({required String targetPath, required String targetPreview, required String reason});
  Future<void> dismissReport(String reportId);

  Stream<List<MembershipPayment>> watchPendingPayments();
  Future<void> submitMembershipPayment(MembershipPayment payment);
  Future<void> verifyMembershipPayment(MembershipPayment payment, bool approve);

  Stream<List<NotificationItem>> watchNotifications(String uid);
  Future<void> markAllNotificationsRead(String uid);

  Future<void> approveAlumni(String uid, bool approved);
  Future<void> toggleMembership(String uid, bool isMember);
  Future<void> updateUserRole(String uid, UserRole role);
  Future<void> seedInitialData();
}
