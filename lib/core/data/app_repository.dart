import '../models/models.dart';

/// Pure Future-based `/api/v1` repository contract for the SUST SWE Society v3 app.
abstract interface class AppRepository {
  // ==================== PLATFORM ====================
  Future<PublicSettings> getPublicSettings();
  Future<PublicSettings> updateIdentitySettings({
    String? studentEmailDomain,
    String? studentDeptCode,
    int? minSessionYear,
    int? rollMin,
    int? rollMax,
    String? facultyEmailDomain,
    List<String>? facultyDeptCodes,
    int? membershipFeeBdt,
    int? concernOverdueDays,
    required String stepUpToken,
  });

  // ==================== AUTH & PROFILE ====================
  Future<AuthIdentifyResult> identifyEmail(String email);
  Future<AppUser?> signUp({
    required String email,
    required String password,
    required String fullName,
  });
  Future<AppUser> verifyOtp({
    required String email,
    required String otp,
  });
  Future<int> resendOtp({
    required String email,
    required String purpose,
  });
  Future<AppUser> login({
    required String email,
    required String password,
  });
  Future<AppUser?> restoreSession();
  Future<AppUser> getMe();
  Future<void> logout();
  Future<void> forgotPassword(String email);
  Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  });
  Future<String> stepUp(String password);
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<AppUser> completeOnboarding(Map<String, dynamic> payload);
  Future<AppUser> updateMyProfile(Map<String, dynamic> payload);

  // ==================== DIRECTORY & PERSONS ====================
  Future<CursorPage<PersonSummary>> listMembers({
    String? q,
    String? session,
    String? cursor,
    int limit = 20,
  });
  Future<CursorPage<PersonSummary>> listAlumni({
    String? q,
    String? session,
    String? domain,
    bool? openToMentor,
    String? cursor,
    int limit = 20,
  });
  Future<CursorPage<PersonSummary>> listFaculty({
    String? q,
    String? deptCode,
    String? cursor,
    int limit = 20,
  });
  Future<PersonSummary> getDirectoryPerson(String personId);
  Future<CursorPage<PersonSummary>> listPersons({
    String? q,
    PersonKind? kind,
    UserStatus? status,
    bool? pendingApproval,
    PersonRole? role,
    String? cursor,
    int limit = 20,
  });
  Future<PersonSummary> createPerson(Map<String, dynamic> payload);
  Future<PersonSummary> updatePerson(
    String personId,
    Map<String, dynamic> payload,
  );
  Future<void> approveAlumni(String personId, {required bool approved});
  Future<CsvImportResult> importPersonsCsv({
    required String csv,
    required bool dryRun,
    PersonKind? kind,
  });
  Future<PersonSummary> grantRole(
    String personId,
    PersonRole role, {
    String? stepUpToken,
  });
  Future<void> revokeRole(
    String personId,
    PersonRole role, {
    String? stepUpToken,
  });

  // ==================== COMMITTEE & GS HANDOVER ====================
  Future<List<CommitteePosition>> listCommitteePositions();
  Future<({CommitteeTerm? term, List<CommitteeMember> members})>
      getActiveCommittee();
  Future<List<CommitteeTerm>> listCommitteeTerms();
  Future<({CommitteeTerm term, List<CommitteeMember> members})> getCommitteeTerm(
    String termId,
  );
  Future<CommitteeTerm> createCommitteeTerm({
    required String name,
    required String session,
    required TermStatus status,
    DateTime? startsAt,
    DateTime? endsAt,
  });
  Future<CommitteeTerm> updateCommitteeTerm(
    String termId, {
    String? name,
    String? session,
    DateTime? startsAt,
    DateTime? endsAt,
  });
  Future<List<CommitteeMember>> replaceCommitteeMembers(
    String termId,
    List<Map<String, dynamic>> members,
  );
  Future<void> activateCommitteeTerm(
    String termId, {
    required String gsPersonId,
    bool keepOutgoingAsAdmin = false,
    required String stepUpToken,
  });

  // ==================== MEMBERSHIPS ====================
  Future<MyMembershipSummary> getMyMembership();
  Future<MembershipRequestItem> requestMembership({String? bankReference});
  Future<List<MembershipRequestItem>> listMembershipRequests({
    String status = 'pending',
  });
  Future<MembershipRequestItem> reviewMembershipRequest(
    String requestId, {
    required bool approved,
    String? rejectReason,
  });
  Future<CursorPage<MembershipInfo>> listMemberships({
    String? q,
    MembershipStatus? status,
    String? cursor,
    int limit = 20,
  });
  Future<MembershipInfo> recordMembershipPayment({
    required String personId,
    int? amountBdt,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String reference = '',
    DateTime? paidUntil,
  });
  Future<MembershipInfo> updateMembership(
    String membershipId, {
    MembershipStatus? status,
    DateTime? paidUntil,
  });

  // ==================== FEED, COMMENTS & REPORTS ====================
  Future<CursorPage<PostItem>> listPosts({
    String filter = 'all',
    String? cursor,
    int limit = 20,
  });
  Future<CursorPage<PostItem>> listMyPosts({
    String? cursor,
    int limit = 20,
  });
  Future<CursorPage<PostItem>> listPendingPosts({
    String? cursor,
    int limit = 20,
  });
  Future<PostItem> getPost(String postId);
  Future<PostItem> createPost({
    required String text,
    bool asSociety = false,
    String? linkUrl,
    String? imageUrl,
  });
  Future<PostItem> updatePost(
    String postId, {
    String? text,
    bool? asSociety,
    String? linkUrl,
    String? imageUrl,
    PostStatus? status,
    String? rejectReason,
    bool? pinned,
  });
  Future<void> deletePost(String postId);
  Future<PostItem> toggleReaction(String postId, ReactionType? type);
  Future<CursorPage<CommentItem>> listComments(
    String postId, {
    String? cursor,
    int limit = 50,
  });
  Future<CommentItem> addComment(
    String postId, {
    required String text,
    String? parentId,
  });
  Future<void> deleteComment(String postId, String commentId);
  Future<ReportItem> submitReport({
    required ReportTargetType targetType,
    required String targetId,
    required String reason,
  });
  Future<CursorPage<ReportItem>> listReports({
    ReportStatus? status,
    String? cursor,
    int limit = 20,
  });
  Future<ReportItem> resolveReport(
    String reportId, {
    required ReportStatus status,
  });

  // ==================== CONNECTIONS & NOTIFICATIONS ====================
  Future<List<ConnectionItem>> listConnections();
  Future<ConnectionItem> sendConnectionRequest(String toPersonId);
  Future<ConnectionItem> acceptConnection(String pairId);
  Future<void> removeConnection(String pairId);

  Future<NotificationsPage> listNotifications({
    String? cursor,
    int limit = 20,
  });
  Future<void> markNotificationRead(String id);
  Future<void> markAllNotificationsRead();

  // ==================== EVENTS, CALENDAR & ACHIEVEMENTS ====================
  Future<CursorPage<EventItem>> listEvents({
    String? cursor,
    int limit = 20,
  });
  Future<EventItem> getEvent(String id);
  Future<EventItem> createEvent(Map<String, dynamic> payload);
  Future<EventItem> updateEvent(String id, Map<String, dynamic> payload);
  Future<void> deleteEvent(String id);

  Future<List<CalendarEntry>> listCalendar();
  Future<CalendarEntry> createCalendarEntry(Map<String, dynamic> payload);
  Future<CalendarEntry> updateCalendarEntry(
    String id,
    Map<String, dynamic> payload,
  );
  Future<void> deleteCalendarEntry(String id);

  Future<CursorPage<AchievementItem>> listAchievements({
    AchievementCategory? category,
    String? cursor,
    int limit = 20,
  });
  Future<CursorPage<AchievementItem>> listPendingAchievements({
    String? cursor,
    int limit = 20,
  });
  Future<AchievementItem> createAchievement(Map<String, dynamic> payload);
  Future<AchievementItem> updateAchievement(
    String id, {
    PostStatus? status,
    bool? featured,
  });
  Future<void> deleteAchievement(String id);

  // ==================== ANONYMOUS CONCERNS (OVIJOG) ====================
  Future<ConcernItem> submitConcern({
    required ConcernRoute route,
    required String category,
    required String text,
  });
  Future<ConcernItem> trackConcern(String code);
  Future<CursorPage<ConcernItem>> listConcerns({
    ConcernStatus? status,
    ConcernRoute? route,
    String? cursor,
    int limit = 20,
  });
  Future<ConcernItem> updateConcern(
    String id, {
    ConcernStatus? status,
    ConcernRoute? route,
    String? replyMessage,
  });
}
