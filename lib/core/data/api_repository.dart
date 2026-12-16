import '../models/models.dart';
import '../network/api_client.dart';
import '../network/token_store.dart';
import 'app_repository.dart';

class ApiRepository implements AppRepository {
  final ApiClient apiClient;
  final TokenStore tokenStore;

  const ApiRepository({
    required this.apiClient,
    required this.tokenStore,
  });

  static Map<String, dynamic> _asMap(dynamic v) {
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return v.map((k, val) => MapEntry(k.toString(), val));
    return const {};
  }

  static Map<String, dynamic> _unwrap(
    Map<String, dynamic> data,
    String key,
  ) {
    final nested = data[key];
    if (nested is Map) return _asMap(nested);
    return data;
  }

  static List<dynamic> _unwrapList(
    Map<String, dynamic> data,
    List<String> candidateKeys,
  ) {
    for (final k in candidateKeys) {
      final v = data[k];
      if (v is List) return v;
    }
    return const [];
  }

  static String _formatDateOnly(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  Future<void> _saveTokensFromResponse(Map<String, dynamic> data) async {
    final access = data['accessToken'];
    final refresh = data['refreshToken'];
    if (access is String &&
        access.isNotEmpty &&
        refresh is String &&
        refresh.isNotEmpty) {
      await tokenStore.saveTokens(
        accessToken: access,
        refreshToken: refresh,
      );
    }
  }

  // ==================== PLATFORM ====================

  @override
  Future<PublicSettings> getPublicSettings() async {
    final data = await apiClient.getJson('/api/v1/settings/public', auth: false);
    return PublicSettings.fromJson(_unwrap(data, 'settings'));
  }

  @override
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
  }) async {
    final data = await apiClient.putJson(
      '/api/v1/settings/identity',
      stepUpToken: stepUpToken,
      body: {
        'studentEmailDomain': ?studentEmailDomain,
        'studentDeptCode': ?studentDeptCode,
        'minSessionYear': ?minSessionYear,
        'rollMin': ?rollMin,
        'rollMax': ?rollMax,
        'facultyEmailDomain': ?facultyEmailDomain,
        'facultyDeptCodes': ?facultyDeptCodes,
        'membershipFeeBdt': ?membershipFeeBdt,
        'concernOverdueDays': ?concernOverdueDays,
      },
    );
    return PublicSettings.fromJson(_unwrap(data, 'settings'));
  }

  // ==================== AUTH & PROFILE ====================

  @override
  Future<AuthIdentifyResult> identifyEmail(String email) async {
    final data = await apiClient.postJson(
      '/api/v1/auth/identify',
      auth: false,
      body: {'email': email.trim()},
    );
    return AuthIdentifyResult.fromJson(data);
  }

  @override
  Future<AppUser?> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/auth/signup',
      auth: false,
      body: {
        'email': email.trim(),
        'password': password,
        'fullName': fullName.trim(),
      },
    );
    await _saveTokensFromResponse(data);
    if (data['user'] is Map) {
      return AppUser.fromJson(_asMap(data['user']));
    }
    if (data.containsKey('personId')) {
      return AppUser.fromJson(data);
    }
    return null;
  }

  @override
  Future<AppUser> verifyOtp({
    required String email,
    required String otp,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/auth/verify-otp',
      auth: false,
      body: {
        'email': email.trim(),
        'otp': otp.trim(),
      },
    );
    await _saveTokensFromResponse(data);
    return AppUser.fromJson(_unwrap(data, 'user'));
  }

  @override
  Future<int> resendOtp({
    required String email,
    required String purpose,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/auth/resend-otp',
      auth: false,
      body: {
        'email': email.trim(),
        'purpose': purpose,
      },
    );
    final raw = data['cooldownSec'] ?? data['cooldownSecRemaining'];
    return raw is num ? raw.toInt() : 60;
  }

  @override
  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/auth/login',
      auth: false,
      body: {
        'email': email.trim(),
        'password': password,
      },
    );
    await _saveTokensFromResponse(data);
    return AppUser.fromJson(_unwrap(data, 'user'));
  }

  @override
  Future<AppUser?> restoreSession() async {
    final access = await tokenStore.getAccessToken();
    final refresh = await tokenStore.getRefreshToken();
    if ((access == null || access.isEmpty) &&
        (refresh == null || refresh.isEmpty)) {
      return null;
    }
    try {
      return await getMe();
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await tokenStore.clear();
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<AppUser> getMe() async {
    final data = await apiClient.getJson('/api/v1/auth/me');
    return AppUser.fromJson(_unwrap(data, 'user'));
  }

  @override
  Future<void> logout() async {
    final refreshToken = await tokenStore.getRefreshToken();
    try {
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await apiClient.postJson(
          '/api/v1/auth/logout',
          body: {'refreshToken': refreshToken},
        );
      }
    } catch (_) {
      // Always clear local session even if server logout fails.
    } finally {
      await tokenStore.clear();
    }
  }

  @override
  Future<void> forgotPassword(String email) async {
    await apiClient.postJson(
      '/api/v1/auth/forgot-password',
      auth: false,
      body: {'email': email.trim()},
    );
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    await apiClient.postJson(
      '/api/v1/auth/reset-password',
      auth: false,
      body: {
        'email': email.trim(),
        'otp': otp.trim(),
        'newPassword': newPassword,
      },
    );
  }

  @override
  Future<String> stepUp(String password) async {
    final data = await apiClient.postJson(
      '/api/v1/auth/step-up',
      body: {'password': password},
    );
    final token = data['stepUpToken'] as String?;
    if (token == null || token.isEmpty) {
      throw const ApiException(
        code: 'missing_step_up_token',
        message: 'Server did not return a step-up token.',
      );
    }
    return token;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await apiClient.postJson(
      '/api/v1/auth/change-password',
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
    await tokenStore.clear();
  }

  @override
  Future<AppUser> completeOnboarding(Map<String, dynamic> payload) async {
    final data = await apiClient.putJson(
      '/api/v1/auth/onboarding',
      body: payload,
    );
    return AppUser.fromJson(_unwrap(data, 'user'));
  }

  @override
  Future<AppUser> updateMyProfile(Map<String, dynamic> payload) async {
    final data = await apiClient.patchJson(
      '/api/v1/auth/me',
      body: payload,
    );
    return AppUser.fromJson(_unwrap(data, 'user'));
  }

  // ==================== DIRECTORY & PERSONS ====================

  @override
  Future<CursorPage<PersonSummary>> listMembers({
    String? q,
    String? session,
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/directory/members',
      queryParameters: {
        'q': ?q,
        'session': ?session,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, PersonSummary.fromJson);
  }

  @override
  Future<CursorPage<PersonSummary>> listAlumni({
    String? q,
    String? session,
    String? domain,
    bool? openToMentor,
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/directory/alumni',
      queryParameters: {
        'q': ?q,
        'session': ?session,
        'domain': ?domain,
        if (openToMentor != null) 'openToMentor': openToMentor,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, PersonSummary.fromJson);
  }

  @override
  Future<CursorPage<PersonSummary>> listFaculty({
    String? q,
    String? deptCode,
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/directory/faculty',
      queryParameters: {
        'q': ?q,
        'deptCode': ?deptCode,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, PersonSummary.fromJson);
  }

  @override
  Future<PersonSummary> getDirectoryPerson(String personId) async {
    final data = await apiClient.getJson('/api/v1/directory/people/$personId');
    return PersonSummary.fromJson(_unwrap(data, 'person'));
  }

  @override
  Future<CursorPage<PersonSummary>> listPersons({
    String? q,
    PersonKind? kind,
    UserStatus? status,
    bool? pendingApproval,
    PersonRole? role,
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/persons',
      queryParameters: {
        'q': ?q,
        if (kind != null) 'kind': kind.wire,
        if (status != null) 'status': status.wire,
        if (pendingApproval != null) 'pendingApproval': pendingApproval,
        'role': ?role?.wire,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, PersonSummary.fromJson);
  }

  @override
  Future<PersonSummary> createPerson(Map<String, dynamic> payload) async {
    final data = await apiClient.postJson('/api/v1/persons', body: payload);
    return PersonSummary.fromJson(_unwrap(data, 'person'));
  }

  @override
  Future<PersonSummary> updatePerson(
    String personId,
    Map<String, dynamic> payload,
  ) async {
    final data = await apiClient.patchJson(
      '/api/v1/persons/$personId',
      body: payload,
    );
    return PersonSummary.fromJson(_unwrap(data, 'person'));
  }

  @override
  Future<void> approveAlumni(String personId, {required bool approved}) async {
    await apiClient.postJson(
      '/api/v1/persons/$personId/approve',
      body: {'approved': approved},
    );
  }

  @override
  Future<CsvImportResult> importPersonsCsv({
    required String csv,
    required bool dryRun,
    PersonKind? kind,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/persons/import',
      queryParameters: {
        'dryRun': dryRun,
        if (kind != null) 'kind': kind.wire,
      },
      body: {'csv': csv},
    );
    return CsvImportResult.fromJson(data);
  }

  @override
  Future<PersonSummary> grantRole(
    String personId,
    PersonRole role, {
    String? stepUpToken,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/persons/$personId/roles',
      stepUpToken: stepUpToken,
      body: {'role': role.wire},
    );
    return PersonSummary.fromJson(_unwrap(data, 'person'));
  }

  @override
  Future<void> revokeRole(
    String personId,
    PersonRole role, {
    String? stepUpToken,
  }) async {
    await apiClient.deleteJson(
      '/api/v1/persons/$personId/roles/${role.wire}',
      stepUpToken: stepUpToken,
    );
  }

  // ==================== COMMITTEE & GS HANDOVER ====================

  @override
  Future<List<CommitteePosition>> listCommitteePositions() async {
    final data = await apiClient.getJson('/api/v1/committee/positions');
    return _unwrapList(data, const ['items', 'positions', 'data'])
        .map((e) => CommitteePosition.fromJson(_asMap(e)))
        .toList();
  }

  @override
  Future<({CommitteeTerm? term, List<CommitteeMember> members})>
      getActiveCommittee() async {
    final data = await apiClient.getJson('/api/v1/committee/active');
    if (data.isEmpty || (data['id'] == null && data['term'] == null)) {
      return (term: null, members: const <CommitteeMember>[]);
    }
    if (data['term'] is Map) {
      final membersRaw = _unwrapList(data, const ['members', 'items']);
      return (
        term: CommitteeTerm.fromJson(_asMap(data['term'])),
        members: membersRaw
            .map((e) => CommitteeMember.fromJson(_asMap(e)))
            .toList(),
      );
    }
    final membersRaw = _unwrapList(data, const ['members', 'items']);
    return (
      term: CommitteeTerm.fromJson(data),
      members: membersRaw
          .map((e) => CommitteeMember.fromJson(_asMap(e)))
          .toList(),
    );
  }

  @override
  Future<List<CommitteeTerm>> listCommitteeTerms() async {
    final data = await apiClient.getJson('/api/v1/committee/terms');
    return _unwrapList(data, const ['items', 'terms', 'data'])
        .map((e) => CommitteeTerm.fromJson(_asMap(e)))
        .toList();
  }

  @override
  Future<({CommitteeTerm term, List<CommitteeMember> members})>
      getCommitteeTerm(String termId) async {
    final data = await apiClient.getJson('/api/v1/committee/terms/$termId');
    final termRaw = data['term'] is Map ? _asMap(data['term']) : data;
    final membersRaw = _unwrapList(data, const ['members', 'items']);
    return (
      term: CommitteeTerm.fromJson(termRaw),
      members: membersRaw
          .map((e) => CommitteeMember.fromJson(_asMap(e)))
          .toList(),
    );
  }

  @override
  Future<CommitteeTerm> createCommitteeTerm({
    required String name,
    required String session,
    required TermStatus status,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/committee/terms',
      body: {
        'name': name.trim(),
        'session': session.trim(),
        'status': status.wire,
        if (startsAt != null) 'startsAt': _formatDateOnly(startsAt),
        if (endsAt != null) 'endsAt': _formatDateOnly(endsAt),
      },
    );
    return CommitteeTerm.fromJson(_unwrap(data, 'term'));
  }

  @override
  Future<CommitteeTerm> updateCommitteeTerm(
    String termId, {
    String? name,
    String? session,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    final data = await apiClient.patchJson(
      '/api/v1/committee/terms/$termId',
      body: {
        if (name != null) 'name': name.trim(),
        if (session != null) 'session': session.trim(),
        if (startsAt != null) 'startsAt': _formatDateOnly(startsAt),
        if (endsAt != null) 'endsAt': _formatDateOnly(endsAt),
      },
    );
    return CommitteeTerm.fromJson(_unwrap(data, 'term'));
  }

  @override
  Future<List<CommitteeMember>> replaceCommitteeMembers(
    String termId,
    List<Map<String, dynamic>> members,
  ) async {
    final data = await apiClient.putJson(
      '/api/v1/committee/terms/$termId/members',
      body: {'members': members},
    );
    return _unwrapList(data, const ['members', 'items'])
        .map((e) => CommitteeMember.fromJson(_asMap(e)))
        .toList();
  }

  @override
  Future<void> activateCommitteeTerm(
    String termId, {
    required String gsPersonId,
    bool keepOutgoingAsAdmin = false,
    required String stepUpToken,
  }) async {
    await apiClient.postJson(
      '/api/v1/committee/terms/$termId/activate',
      stepUpToken: stepUpToken,
      body: {
        'gsPersonId': gsPersonId,
        'keepOutgoingAsAdmin': keepOutgoingAsAdmin,
      },
    );
  }

  // ==================== MEMBERSHIPS ====================

  @override
  Future<MyMembershipSummary> getMyMembership() async {
    final data = await apiClient.getJson('/api/v1/memberships/me');
    return MyMembershipSummary.fromJson(data);
  }

  @override
  Future<MembershipRequestItem> requestMembership({
    String? bankReference,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/memberships/requests',
      body: {
        if (bankReference != null && bankReference.trim().isNotEmpty)
          'bankReference': bankReference.trim(),
      },
    );
    return MembershipRequestItem.fromJson(data);
  }

  @override
  Future<List<MembershipRequestItem>> listMembershipRequests({
    String status = 'pending',
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/memberships/requests',
      queryParameters: {'status': status},
    );
    final items = (data['items'] as List?) ?? const [];
    return items
        .whereType<Map>()
        .map((e) => MembershipRequestItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<MembershipRequestItem> reviewMembershipRequest(
    String requestId, {
    required bool approved,
    String? rejectReason,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/memberships/requests/$requestId/review',
      body: {
        'approved': approved,
        if (rejectReason != null && rejectReason.trim().isNotEmpty)
          'rejectReason': rejectReason.trim(),
      },
    );
    return MembershipRequestItem.fromJson(data);
  }

  @override
  Future<CursorPage<MembershipInfo>> listMemberships({
    String? q,
    MembershipStatus? status,
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/memberships',
      queryParameters: {
        'q': ?q,
        if (status != null) 'status': status.wire,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, MembershipInfo.fromJson);
  }

  @override
  Future<MembershipInfo> recordMembershipPayment({
    required String personId,
    int? amountBdt,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String reference = '',
    DateTime? paidUntil,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/memberships',
      body: {
        'personId': personId,
        'amountBdt': ?amountBdt,
        'paymentMethod': paymentMethod.wire,
        if (reference.trim().isNotEmpty) 'reference': reference.trim(),
        if (paidUntil != null) 'paidUntil': _formatDateOnly(paidUntil),
      },
    );
    return MembershipInfo.fromJson(_unwrap(data, 'membership'));
  }

  @override
  Future<MembershipInfo> updateMembership(
    String membershipId, {
    MembershipStatus? status,
    DateTime? paidUntil,
  }) async {
    final data = await apiClient.patchJson(
      '/api/v1/memberships/$membershipId',
      body: {
        if (status != null) 'status': status.wire,
        if (paidUntil != null) 'paidUntil': _formatDateOnly(paidUntil),
      },
    );
    return MembershipInfo.fromJson(_unwrap(data, 'membership'));
  }

  // ==================== FEED, COMMENTS & REPORTS ====================

  @override
  Future<CursorPage<PostItem>> listPosts({
    String filter = 'all',
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/posts',
      queryParameters: {
        'filter': filter,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, PostItem.fromJson);
  }

  @override
  Future<CursorPage<PostItem>> listMyPosts({
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/posts/mine',
      queryParameters: {'cursor': ?cursor, 'limit': limit},
    );
    return CursorPage.fromJson(data, PostItem.fromJson);
  }

  @override
  Future<CursorPage<PostItem>> listPendingPosts({
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/posts/pending',
      queryParameters: {'cursor': ?cursor, 'limit': limit},
    );
    return CursorPage.fromJson(data, PostItem.fromJson);
  }

  @override
  Future<PostItem> getPost(String postId) async {
    final data = await apiClient.getJson('/api/v1/posts/$postId');
    return PostItem.fromJson(_unwrap(data, 'post'));
  }

  @override
  Future<PostItem> createPost({
    required String text,
    bool asSociety = false,
    String? linkUrl,
    String? imageUrl,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/posts',
      body: {
        'text': text.trim(),
        'asSociety': asSociety,
        if (linkUrl != null && linkUrl.trim().isNotEmpty)
          'linkUrl': linkUrl.trim(),
        if (imageUrl != null && imageUrl.trim().isNotEmpty)
          'imageUrl': imageUrl.trim(),
      },
    );
    return PostItem.fromJson(_unwrap(data, 'post'));
  }

  @override
  Future<PostItem> updatePost(
    String postId, {
    String? text,
    bool? asSociety,
    String? linkUrl,
    String? imageUrl,
    PostStatus? status,
    String? rejectReason,
    bool? pinned,
  }) async {
    final data = await apiClient.patchJson(
      '/api/v1/posts/$postId',
      body: {
        if (text != null) 'text': text.trim(),
        'asSociety': ?asSociety,
        'linkUrl': ?linkUrl,
        'imageUrl': ?imageUrl,
        if (status != null) 'status': status.wire,
        'rejectReason': ?rejectReason,
        'pinned': ?pinned,
      },
    );
    return PostItem.fromJson(_unwrap(data, 'post'));
  }

  @override
  Future<void> deletePost(String postId) async {
    await apiClient.deleteJson('/api/v1/posts/$postId');
  }

  @override
  Future<PostItem> toggleReaction(String postId, ReactionType? type) async {
    final data = await apiClient.putJson(
      '/api/v1/posts/$postId/reactions',
      body: {'type': type?.wire},
    );
    return PostItem.fromJson(_unwrap(data, 'post'));
  }

  @override
  Future<CursorPage<CommentItem>> listComments(
    String postId, {
    String? cursor,
    int limit = 50,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/posts/$postId/comments',
      queryParameters: {'cursor': ?cursor, 'limit': limit},
    );
    return CursorPage.fromJson(data, CommentItem.fromJson);
  }

  @override
  Future<CommentItem> addComment(
    String postId, {
    required String text,
    String? parentId,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/posts/$postId/comments',
      body: {
        'text': text.trim(),
        'parentId': ?parentId,
      },
    );
    return CommentItem.fromJson(_unwrap(data, 'comment'));
  }

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    await apiClient.deleteJson('/api/v1/posts/$postId/comments/$commentId');
  }

  @override
  Future<ReportItem> submitReport({
    required ReportTargetType targetType,
    required String targetId,
    required String reason,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/reports',
      body: {
        'targetType': targetType.wire,
        'targetId': targetId,
        'reason': reason.trim(),
      },
    );
    return ReportItem.fromJson(_unwrap(data, 'report'));
  }

  @override
  Future<CursorPage<ReportItem>> listReports({
    ReportStatus? status,
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/reports',
      queryParameters: {
        if (status != null) 'status': status.wire,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, ReportItem.fromJson);
  }

  @override
  Future<ReportItem> resolveReport(
    String reportId, {
    required ReportStatus status,
  }) async {
    final data = await apiClient.patchJson(
      '/api/v1/reports/$reportId',
      body: {'status': status.wire},
    );
    return ReportItem.fromJson(_unwrap(data, 'report'));
  }

  // ==================== CONNECTIONS & NOTIFICATIONS ====================

  @override
  Future<List<ConnectionItem>> listConnections() async {
    final data = await apiClient.getJson('/api/v1/connections');
    return _unwrapList(data, const ['items', 'connections', 'data'])
        .map((e) => ConnectionItem.fromJson(_asMap(e)))
        .toList();
  }

  @override
  Future<ConnectionItem> sendConnectionRequest(String toPersonId) async {
    final data = await apiClient.postJson(
      '/api/v1/connections',
      body: {'toPersonId': toPersonId},
    );
    return ConnectionItem.fromJson(_unwrap(data, 'connection'));
  }

  @override
  Future<ConnectionItem> acceptConnection(String pairId) async {
    final data = await apiClient.patchJson(
      '/api/v1/connections/$pairId/accept',
    );
    return ConnectionItem.fromJson(_unwrap(data, 'connection'));
  }

  @override
  Future<void> removeConnection(String pairId) async {
    await apiClient.deleteJson('/api/v1/connections/$pairId');
  }

  @override
  Future<NotificationsPage> listNotifications({
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/notifications',
      queryParameters: {'cursor': ?cursor, 'limit': limit},
    );
    return NotificationsPage.fromJson(data);
  }

  @override
  Future<void> markNotificationRead(String id) async {
    await apiClient.patchJson('/api/v1/notifications/$id/read');
  }

  @override
  Future<void> markAllNotificationsRead() async {
    await apiClient.postJson('/api/v1/notifications/read-all');
  }

  // ==================== EVENTS, CALENDAR & ACHIEVEMENTS ====================

  @override
  Future<CursorPage<EventItem>> listEvents({
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/events',
      queryParameters: {'cursor': ?cursor, 'limit': limit},
    );
    return CursorPage.fromJson(data, EventItem.fromJson);
  }

  @override
  Future<EventItem> getEvent(String id) async {
    final data = await apiClient.getJson('/api/v1/events/$id');
    return EventItem.fromJson(_unwrap(data, 'event'));
  }

  @override
  Future<EventItem> createEvent(Map<String, dynamic> payload) async {
    final data = await apiClient.postJson('/api/v1/events', body: payload);
    return EventItem.fromJson(_unwrap(data, 'event'));
  }

  @override
  Future<EventItem> updateEvent(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final data = await apiClient.patchJson('/api/v1/events/$id', body: payload);
    return EventItem.fromJson(_unwrap(data, 'event'));
  }

  @override
  Future<void> deleteEvent(String id) async {
    await apiClient.deleteJson('/api/v1/events/$id');
  }

  @override
  Future<List<CalendarEntry>> listCalendar() async {
    final data = await apiClient.getJson('/api/v1/calendar');
    return _unwrapList(data, const ['items', 'entries'])
        .map((e) => CalendarEntry.fromJson(_asMap(e)))
        .toList();
  }

  @override
  Future<CalendarEntry> createCalendarEntry(
    Map<String, dynamic> payload,
  ) async {
    final data = await apiClient.postJson('/api/v1/calendar', body: payload);
    return CalendarEntry.fromJson(_unwrap(data, 'entry'));
  }

  @override
  Future<CalendarEntry> updateCalendarEntry(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final data = await apiClient.patchJson(
      '/api/v1/calendar/$id',
      body: payload,
    );
    return CalendarEntry.fromJson(_unwrap(data, 'entry'));
  }

  @override
  Future<void> deleteCalendarEntry(String id) async {
    await apiClient.deleteJson('/api/v1/calendar/$id');
  }

  @override
  Future<CursorPage<AchievementItem>> listAchievements({
    AchievementCategory? category,
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/achievements',
      queryParameters: {
        if (category != null) 'category': category.wire,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, AchievementItem.fromJson);
  }

  @override
  Future<CursorPage<AchievementItem>> listPendingAchievements({
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/achievements/pending',
      queryParameters: {'cursor': ?cursor, 'limit': limit},
    );
    return CursorPage.fromJson(data, AchievementItem.fromJson);
  }

  @override
  Future<AchievementItem> createAchievement(
    Map<String, dynamic> payload,
  ) async {
    final data = await apiClient.postJson(
      '/api/v1/achievements',
      body: payload,
    );
    return AchievementItem.fromJson(_unwrap(data, 'achievement'));
  }

  @override
  Future<AchievementItem> updateAchievement(
    String id, {
    PostStatus? status,
    bool? featured,
  }) async {
    final data = await apiClient.patchJson(
      '/api/v1/achievements/$id',
      body: {
        if (status != null) 'status': status.wire,
        'featured': ?featured,
      },
    );
    return AchievementItem.fromJson(_unwrap(data, 'achievement'));
  }

  @override
  Future<void> deleteAchievement(String id) async {
    await apiClient.deleteJson('/api/v1/achievements/$id');
  }

  // ==================== ANONYMOUS CONCERNS (OVIJOG) ====================

  @override
  Future<ConcernItem> submitConcern({
    required ConcernRoute route,
    required String category,
    required String text,
  }) async {
    final data = await apiClient.postJson(
      '/api/v1/concerns',
      body: {
        'route': route.wire,
        'category': category.trim(),
        'text': text.trim(),
      },
    );
    return ConcernItem.fromJson(_unwrap(data, 'concern'));
  }

  @override
  Future<ConcernItem> trackConcern(String code) async {
    final encoded = Uri.encodeComponent(code.trim().toUpperCase());
    final data = await apiClient.getJson('/api/v1/concerns/track/$encoded');
    return ConcernItem.fromJson(_unwrap(data, 'concern'));
  }

  @override
  Future<CursorPage<ConcernItem>> listConcerns({
    ConcernStatus? status,
    ConcernRoute? route,
    String? cursor,
    int limit = 20,
  }) async {
    final data = await apiClient.getJson(
      '/api/v1/concerns',
      queryParameters: {
        if (status != null) 'status': status.wire,
        if (route != null) 'route': route.wire,
        'cursor': ?cursor,
        'limit': limit,
      },
    );
    return CursorPage.fromJson(data, ConcernItem.fromJson);
  }

  @override
  Future<ConcernItem> updateConcern(
    String id, {
    ConcernStatus? status,
    ConcernRoute? route,
    String? replyMessage,
  }) async {
    final data = await apiClient.patchJson(
      '/api/v1/concerns/$id',
      body: {
        if (status != null) 'status': status.wire,
        if (route != null) 'route': route.wire,
        if (replyMessage != null && replyMessage.trim().isNotEmpty)
          'replyMessage': replyMessage.trim(),
      },
    );
    return ConcernItem.fromJson(_unwrap(data, 'concern'));
  }
}
