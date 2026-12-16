DateTime _parseDate(dynamic v) {
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
  return DateTime.now();
}

DateTime? _parseNullableDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  return null;
}

Map<String, dynamic> _asMap(dynamic v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.map((k, val) => MapEntry(k.toString(), val));
  return const {};
}

List<String> _asStringList(dynamic v) {
  if (v is List) {
    return v.map((e) => e.toString()).toList();
  }
  return const [];
}

int _asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

// ==================== ENUMS ====================

enum PersonKind {
  student,
  faculty,
  alumni;

  String get wire => name;

  String get label => switch (this) {
        PersonKind.student => 'Student',
        PersonKind.faculty => 'Faculty',
        PersonKind.alumni => 'Alumni',
      };

  static PersonKind parse(String? s) => switch (s) {
        'faculty' => PersonKind.faculty,
        'alumni' => PersonKind.alumni,
        _ => PersonKind.student,
      };
}

enum UserStatus {
  unverified,
  pendingApproval,
  active,
  suspended;

  String get wire => switch (this) {
        UserStatus.unverified => 'unverified',
        UserStatus.pendingApproval => 'pending_approval',
        UserStatus.active => 'active',
        UserStatus.suspended => 'suspended',
      };

  String get label => switch (this) {
        UserStatus.unverified => 'Unverified',
        UserStatus.pendingApproval => 'Pending approval',
        UserStatus.active => 'Active',
        UserStatus.suspended => 'Suspended',
      };

  static UserStatus parse(String? s) => switch (s) {
        'pending_approval' => UserStatus.pendingApproval,
        'active' => UserStatus.active,
        'suspended' => UserStatus.suspended,
        _ => UserStatus.unverified,
      };
}

enum PersonRole {
  admin,
  moderator,
  advisor;

  String get wire => name;

  String get label => switch (this) {
        PersonRole.admin => 'Admin',
        PersonRole.moderator => 'Moderator',
        PersonRole.advisor => 'Advisor',
      };

  static PersonRole? tryParse(String? s) => switch (s) {
        'admin' => PersonRole.admin,
        'moderator' => PersonRole.moderator,
        'advisor' => PersonRole.advisor,
        _ => null,
      };
}

enum TermStatus {
  draft,
  active,
  archived;

  String get wire => name;

  static TermStatus parse(String? s) => switch (s) {
        'active' => TermStatus.active,
        'archived' => TermStatus.archived,
        _ => TermStatus.draft,
      };
}

enum MembershipStatus {
  active,
  expired,
  revoked;

  String get wire => name;

  static MembershipStatus parse(String? s) => switch (s) {
        'expired' => MembershipStatus.expired,
        'revoked' => MembershipStatus.revoked,
        _ => MembershipStatus.active,
      };
}

enum PaymentMethod {
  cash,
  bkash,
  nagad,
  bank,
  other;

  String get wire => name;

  String get label => switch (this) {
        PaymentMethod.cash => 'Cash',
        PaymentMethod.bkash => 'bKash',
        PaymentMethod.nagad => 'Nagad',
        PaymentMethod.bank => 'Bank',
        PaymentMethod.other => 'Other',
      };

  static PaymentMethod parse(String? s) => switch (s) {
        'bkash' => PaymentMethod.bkash,
        'nagad' => PaymentMethod.nagad,
        'bank' => PaymentMethod.bank,
        'other' => PaymentMethod.other,
        _ => PaymentMethod.cash,
      };
}

enum PostStatus {
  pending,
  live,
  rejected,
  needsEdit;

  String get wire => switch (this) {
        PostStatus.pending => 'pending',
        PostStatus.live => 'live',
        PostStatus.rejected => 'rejected',
        PostStatus.needsEdit => 'needs_edit',
      };

  static PostStatus parse(String? s) => switch (s) {
        'live' => PostStatus.live,
        'rejected' => PostStatus.rejected,
        'needs_edit' => PostStatus.needsEdit,
        _ => PostStatus.pending,
      };
}

enum ReactionType {
  like,
  celebrate,
  insightful;

  String get wire => name;

  static ReactionType? tryParse(String? s) => switch (s) {
        'like' => ReactionType.like,
        'celebrate' => ReactionType.celebrate,
        'insightful' => ReactionType.insightful,
        _ => null,
      };
}

enum ConnectionStatus { none, pendingOutgoing, pendingIncoming, accepted }

enum CalendarCategory {
  exam,
  holiday,
  deadline,
  society;

  String get wire => name;

  static CalendarCategory parse(String? s) => switch (s) {
        'exam' => CalendarCategory.exam,
        'holiday' => CalendarCategory.holiday,
        'deadline' => CalendarCategory.deadline,
        _ => CalendarCategory.society,
      };
}

enum AchievementCategory {
  contest,
  research,
  job,
  hackathon,
  scholarship;

  String get wire => name;

  static AchievementCategory parse(String? s) => switch (s) {
        'contest' => AchievementCategory.contest,
        'research' => AchievementCategory.research,
        'job' => AchievementCategory.job,
        'hackathon' => AchievementCategory.hackathon,
        _ => AchievementCategory.scholarship,
      };
}

enum ConcernRoute {
  society,
  advisor;

  String get wire => name;

  static ConcernRoute parse(String? s) =>
      s == 'advisor' ? ConcernRoute.advisor : ConcernRoute.society;
}

enum ConcernStatus {
  submitted,
  underReview,
  escalated,
  resolved,
  dismissed,
  forwarded;

  String get wire => switch (this) {
        ConcernStatus.submitted => 'submitted',
        ConcernStatus.underReview => 'under_review',
        ConcernStatus.escalated => 'escalated',
        ConcernStatus.resolved => 'resolved',
        ConcernStatus.dismissed => 'dismissed',
        ConcernStatus.forwarded => 'forwarded',
      };

  static ConcernStatus parse(String? s) => switch (s) {
        'under_review' => ConcernStatus.underReview,
        'escalated' => ConcernStatus.escalated,
        'resolved' => ConcernStatus.resolved,
        'dismissed' => ConcernStatus.dismissed,
        'forwarded' => ConcernStatus.forwarded,
        _ => ConcernStatus.submitted,
      };
}

enum ReportTargetType {
  post,
  comment,
  person;

  String get wire => name;

  static ReportTargetType parse(String? s) => switch (s) {
        'comment' => ReportTargetType.comment,
        'person' => ReportTargetType.person,
        _ => ReportTargetType.post,
      };
}

enum ReportStatus {
  open,
  resolved,
  dismissed;

  String get wire => name;

  static ReportStatus parse(String? s) => switch (s) {
        'resolved' => ReportStatus.resolved,
        'dismissed' => ReportStatus.dismissed,
        _ => ReportStatus.open,
      };
}

enum AuthIdentifyAction {
  login,
  signup,
  resendOtp;

  static AuthIdentifyAction parse(String? s) => switch (s) {
        'login' => AuthIdentifyAction.login,
        'resend_otp' => AuthIdentifyAction.resendOtp,
        _ => AuthIdentifyAction.signup,
      };
}

// ==================== SHARED VALUE OBJECTS ====================

class CursorPage<T> {
  final List<T> items;
  final String? nextCursor;
  final bool hasMore;

  const CursorPage({
    required this.items,
    this.nextCursor,
    required this.hasMore,
  });

  factory CursorPage.empty() => const CursorPage(
        items: [],
        nextCursor: null,
        hasMore: false,
      );

  factory CursorPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) itemParser, {
    String itemsKey = 'items',
  }) {
    final rawList = (json[itemsKey] as List?) ?? const [];
    return CursorPage<T>(
      items: rawList.map((e) => itemParser(_asMap(e))).toList(),
      nextCursor: json['nextCursor'] as String?,
      hasMore: (json['hasMore'] as bool?) ?? false,
    );
  }
}

class SocialLinks {
  final String github;
  final String linkedin;
  final String website;
  final String codeforces;

  const SocialLinks({
    this.github = '',
    this.linkedin = '',
    this.website = '',
    this.codeforces = '',
  });

  factory SocialLinks.fromJson(Map<String, dynamic>? map) {
    if (map == null || map.isEmpty) return const SocialLinks();
    return SocialLinks(
      github: (map['github'] ?? '') as String,
      linkedin: (map['linkedin'] ?? '') as String,
      website: (map['website'] ?? '') as String,
      codeforces: (map['codeforces'] ?? '') as String,
    );
  }

  Map<String, dynamic> toJson() => {
        if (github.trim().isNotEmpty) 'github': github.trim(),
        if (linkedin.trim().isNotEmpty) 'linkedin': linkedin.trim(),
        if (website.trim().isNotEmpty) 'website': website.trim(),
        if (codeforces.trim().isNotEmpty) 'codeforces': codeforces.trim(),
      };

  bool get hasAny =>
      github.isNotEmpty ||
      linkedin.isNotEmpty ||
      website.isNotEmpty ||
      codeforces.isNotEmpty;

  SocialLinks copyWith({
    String? github,
    String? linkedin,
    String? website,
    String? codeforces,
  }) =>
      SocialLinks(
        github: github ?? this.github,
        linkedin: linkedin ?? this.linkedin,
        website: website ?? this.website,
        codeforces: codeforces ?? this.codeforces,
      );
}

// ==================== PLATFORM & AUTH MODELS ====================

class PublicSettings {
  final String studentEmailDomain;
  final String studentDeptCode;
  final int minSessionYear;
  final int rollMin;
  final int rollMax;
  final String facultyEmailDomain;
  final List<String> facultyDeptCodes;
  final int membershipFeeBdt;
  final int concernOverdueDays;
  final DateTime? updatedAt;

  const PublicSettings({
    required this.studentEmailDomain,
    required this.studentDeptCode,
    required this.minSessionYear,
    required this.rollMin,
    required this.rollMax,
    required this.facultyEmailDomain,
    required this.facultyDeptCodes,
    required this.membershipFeeBdt,
    required this.concernOverdueDays,
    this.updatedAt,
  });

  const PublicSettings.defaults()
      : studentEmailDomain = 'student.sust.edu',
        studentDeptCode = '831',
        minSessionYear = 2016,
        rollMin = 1,
        rollMax = 999,
        facultyEmailDomain = 'sust.edu',
        facultyDeptCodes = const ['swe', 'iict', 'cse'],
        membershipFeeBdt = 1000,
        concernOverdueDays = 7,
        updatedAt = null;

  factory PublicSettings.fromJson(Map<String, dynamic> json) {
    final deptCodes = _asStringList(json['facultyDeptCodes']);
    return PublicSettings(
      studentEmailDomain:
          (json['studentEmailDomain'] as String?) ?? 'student.sust.edu',
      studentDeptCode: (json['studentDeptCode'] as String?) ?? '831',
      minSessionYear: _asInt(json['minSessionYear'], 2016),
      rollMin: _asInt(json['rollMin'], 1),
      rollMax: _asInt(json['rollMax'], 999),
      facultyEmailDomain:
          (json['facultyEmailDomain'] as String?) ?? 'sust.edu',
      facultyDeptCodes:
          deptCodes.isEmpty ? const ['swe', 'iict', 'cse'] : deptCodes,
      membershipFeeBdt: _asInt(json['membershipFeeBdt'], 1000),
      concernOverdueDays: _asInt(json['concernOverdueDays'], 7),
      updatedAt: _parseNullableDate(json['updatedAt']),
    );
  }
}

class AuthIdentifyResult {
  final AuthIdentifyAction action;
  final PersonKind kind;
  final String email;
  final String? derivedRegNo;
  final String? derivedSession;
  final String? derivedDeptCode;
  final int cooldownSecRemaining;

  const AuthIdentifyResult({
    required this.action,
    required this.kind,
    required this.email,
    this.derivedRegNo,
    this.derivedSession,
    this.derivedDeptCode,
    this.cooldownSecRemaining = 0,
  });

  factory AuthIdentifyResult.fromJson(Map<String, dynamic> json) {
    final derived = _asMap(json['derived']);
    return AuthIdentifyResult(
      action: AuthIdentifyAction.parse(json['action'] as String?),
      kind: PersonKind.parse(json['kind'] as String?),
      email: (json['email'] as String?) ?? '',
      derivedRegNo: derived['regNo'] as String?,
      derivedSession: derived['session'] as String?,
      derivedDeptCode: derived['deptCode'] as String?,
      cooldownSecRemaining: _asInt(json['cooldownSecRemaining'], 0),
    );
  }
}

class AppUser {
  final String userId;
  final String personId;
  final String fullName;
  final String email;
  final PersonKind kind;
  final UserStatus status;
  final bool emailVerified;
  final bool onboardingComplete;
  final List<PersonRole> roles;
  final bool isPrimaryAdmin;
  final bool isCommitteeMember;
  final bool isPaidMember;
  final String? memberCode;
  final String? regNo;
  final String? session;
  final String? deptCode;
  final String designation;
  final String company;
  final String jobRole;
  final String location;
  final String domain;
  final bool openToMentor;
  final String bio;
  final List<String> skills;
  final SocialLinks links;
  final String photoUrl;
  final DateTime? lastSignInAt;

  const AppUser({
    required this.userId,
    required this.personId,
    required this.fullName,
    required this.email,
    required this.kind,
    required this.status,
    required this.emailVerified,
    required this.onboardingComplete,
    this.roles = const [],
    this.isPrimaryAdmin = false,
    this.isCommitteeMember = false,
    this.isPaidMember = false,
    this.memberCode,
    this.regNo,
    this.session,
    this.deptCode,
    this.designation = '',
    this.company = '',
    this.jobRole = '',
    this.location = '',
    this.domain = '',
    this.openToMentor = false,
    this.bio = '',
    this.skills = const [],
    this.links = const SocialLinks(),
    this.photoUrl = '',
    this.lastSignInAt,
  });

  bool get isActive => status == UserStatus.active;
  bool get isPendingApproval => status == UserStatus.pendingApproval;
  bool get isSuspended => status == UserStatus.suspended;

  bool get isAdmin => isPrimaryAdmin || roles.contains(PersonRole.admin);
  bool get isModerator => roles.contains(PersonRole.moderator);
  bool get isAdvisor => roles.contains(PersonRole.advisor);

  bool get isModeratorOrAbove => isModerator || isAdmin;
  bool get isCommitteeOrAbove =>
      isCommitteeMember || isModerator || isAdmin || isAdvisor;
  bool get canPost =>
      isActive &&
      (kind == PersonKind.faculty || isPaidMember || isCommitteeOrAbove);
  bool get canSubmitAchievement => isActive;
  bool get canPostAsSociety => isActive && isCommitteeOrAbove;
  bool get canHandleConcerns => isActive && (isPrimaryAdmin || isAdvisor);
  bool get canModerateContent => isActive && (isModerator || isAdmin);
  bool get canManageReports => isActive && (isModerator || isAdmin || isAdvisor);

  int get profileCompletionSteps {
    int count = 0;
    if (fullName.trim().isNotEmpty) count++;
    if (kind == PersonKind.faculty
        ? designation.trim().isNotEmpty
        : ((regNo ?? '').trim().isNotEmpty &&
            (session ?? '').trim().isNotEmpty)) {
      count++;
    }
    if (bio.trim().isNotEmpty) count++;
    if (skills.isNotEmpty) count++;
    if (links.hasAny) count++;
    if (isPaidMember || kind != PersonKind.student) count++;
    return count;
  }

  String get subtitle {
    if (kind == PersonKind.faculty) {
      final dept = (deptCode ?? 'SWE').toUpperCase();
      return designation.isNotEmpty
          ? '$designation · $dept Faculty'
          : 'Faculty · $dept';
    }
    if (kind == PersonKind.alumni) {
      final parts = [
        if (jobRole.isNotEmpty && company.isNotEmpty)
          '$jobRole at $company'
        else if (company.isNotEmpty)
          company
        else if (jobRole.isNotEmpty)
          jobRole,
        if (location.isNotEmpty) location,
      ];
      final ses = session ?? '';
      return parts.isEmpty
          ? (ses.isNotEmpty ? 'Alumni · $ses' : 'Alumni')
          : parts.join(' · ');
    }
    final ses = session ?? '';
    return ses.isEmpty ? 'Student' : 'Student · $ses';
  }

  String get primaryRoleLabel {
    if (isPrimaryAdmin) return 'GS';
    if (isAdmin) return 'Admin';
    if (isAdvisor) return 'Advisor';
    if (isModerator) return 'Moderator';
    if (isCommitteeMember) return 'Committee';
    if (isPaidMember) return 'Member';
    return kind.label;
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final rawRoles = _asStringList(json['roles']);
    final parsedRoles = rawRoles
        .map(PersonRole.tryParse)
        .whereType<PersonRole>()
        .toList();

    return AppUser(
      userId: (json['userId'] ?? json['id'] ?? '') as String,
      personId: (json['personId'] ?? '') as String,
      fullName: (json['fullName'] ?? json['name'] ?? '') as String,
      email: (json['email'] ?? '') as String,
      kind: PersonKind.parse(json['kind'] as String?),
      status: UserStatus.parse(json['status'] as String?),
      emailVerified: (json['emailVerified'] as bool?) ?? false,
      onboardingComplete: (json['onboardingComplete'] as bool?) ?? false,
      roles: parsedRoles,
      isPrimaryAdmin: (json['isPrimaryAdmin'] as bool?) ?? false,
      isCommitteeMember: (json['isCommitteeMember'] as bool?) ?? false,
      isPaidMember: (json['isPaidMember'] as bool?) ?? false,
      memberCode: json['memberCode'] as String?,
      regNo: json['regNo'] as String?,
      session: json['session'] as String?,
      deptCode: json['deptCode'] as String?,
      designation: (json['designation'] as String?) ?? '',
      company: (json['company'] as String?) ?? '',
      jobRole: (json['jobRole'] as String?) ?? '',
      location: (json['location'] as String?) ?? '',
      domain: (json['domain'] as String?) ?? '',
      openToMentor: (json['openToMentor'] as bool?) ?? false,
      bio: (json['bio'] as String?) ?? '',
      skills: _asStringList(json['skills']),
      links: SocialLinks.fromJson(
        json['links'] is Map ? _asMap(json['links']) : null,
      ),
      photoUrl: (json['photoUrl'] as String?) ?? '',
      lastSignInAt: _parseNullableDate(json['lastSignInAt']),
    );
  }

  AppUser copyWith({
    String? fullName,
    UserStatus? status,
    bool? emailVerified,
    bool? onboardingComplete,
    List<PersonRole>? roles,
    bool? isPrimaryAdmin,
    bool? isCommitteeMember,
    bool? isPaidMember,
    String? memberCode,
    String? regNo,
    String? session,
    String? deptCode,
    String? designation,
    String? company,
    String? jobRole,
    String? location,
    String? domain,
    bool? openToMentor,
    String? bio,
    List<String>? skills,
    SocialLinks? links,
    String? photoUrl,
    DateTime? lastSignInAt,
  }) =>
      AppUser(
        userId: userId,
        personId: personId,
        fullName: fullName ?? this.fullName,
        email: email,
        kind: kind,
        status: status ?? this.status,
        emailVerified: emailVerified ?? this.emailVerified,
        onboardingComplete: onboardingComplete ?? this.onboardingComplete,
        roles: roles ?? this.roles,
        isPrimaryAdmin: isPrimaryAdmin ?? this.isPrimaryAdmin,
        isCommitteeMember: isCommitteeMember ?? this.isCommitteeMember,
        isPaidMember: isPaidMember ?? this.isPaidMember,
        memberCode: memberCode ?? this.memberCode,
        regNo: regNo ?? this.regNo,
        session: session ?? this.session,
        deptCode: deptCode ?? this.deptCode,
        designation: designation ?? this.designation,
        company: company ?? this.company,
        jobRole: jobRole ?? this.jobRole,
        location: location ?? this.location,
        domain: domain ?? this.domain,
        openToMentor: openToMentor ?? this.openToMentor,
        bio: bio ?? this.bio,
        skills: skills ?? this.skills,
        links: links ?? this.links,
        photoUrl: photoUrl ?? this.photoUrl,
        lastSignInAt: lastSignInAt ?? this.lastSignInAt,
      );
}

// ==================== PERSONS & DIRECTORY ====================

class PersonSummary {
  final String personId;
  final String fullName;
  final PersonKind kind;
  final String? email;
  final String? regNo;
  final String? session;
  final String? deptCode;
  final String designation;
  final String company;
  final String jobRole;
  final String location;
  final String domain;
  final bool openToMentor;
  final String bio;
  final List<String> skills;
  final SocialLinks links;
  final String photoUrl;
  final List<PersonRole> roles;
  final UserStatus? userStatus;
  final bool hasAccount;
  final bool isPrimaryAdmin;
  final bool isCommitteeMember;
  final bool isPaidMember;
  final String? memberCode;
  final DateTime? createdAt;

  const PersonSummary({
    required this.personId,
    required this.fullName,
    required this.kind,
    this.email,
    this.regNo,
    this.session,
    this.deptCode,
    this.designation = '',
    this.company = '',
    this.jobRole = '',
    this.location = '',
    this.domain = '',
    this.openToMentor = false,
    this.bio = '',
    this.skills = const [],
    this.links = const SocialLinks(),
    this.photoUrl = '',
    this.roles = const [],
    this.userStatus,
    this.hasAccount = false,
    this.isPrimaryAdmin = false,
    this.isCommitteeMember = false,
    this.isPaidMember = false,
    this.memberCode,
    this.createdAt,
  });

  bool get isAdmin => isPrimaryAdmin || roles.contains(PersonRole.admin);
  bool get isModerator => roles.contains(PersonRole.moderator);
  bool get isAdvisor => roles.contains(PersonRole.advisor);

  String get subtitle {
    if (kind == PersonKind.faculty) {
      final dept = (deptCode ?? 'SWE').toUpperCase();
      return designation.isNotEmpty
          ? '$designation · $dept Faculty'
          : 'Faculty · $dept';
    }
    if (kind == PersonKind.alumni) {
      final parts = [
        if (jobRole.isNotEmpty && company.isNotEmpty)
          '$jobRole at $company'
        else if (company.isNotEmpty)
          company
        else if (jobRole.isNotEmpty)
          jobRole,
        if (location.isNotEmpty) location,
      ];
      final ses = session ?? '';
      return parts.isEmpty
          ? (ses.isNotEmpty ? 'Alumni · $ses' : 'Alumni')
          : parts.join(' · ');
    }
    final ses = session ?? '';
    return ses.isEmpty ? 'Student' : 'Student · $ses';
  }

  factory PersonSummary.fromJson(Map<String, dynamic> json) {
    final rawRoles = _asStringList(json['roles']);
    final statusRaw = json['userStatus'] as String? ?? json['status'] as String?;
    return PersonSummary(
      personId: (json['personId'] ?? json['id'] ?? '') as String,
      fullName: (json['fullName'] ?? json['name'] ?? '') as String,
      kind: PersonKind.parse(json['kind'] as String?),
      email: json['email'] as String?,
      regNo: json['regNo'] as String?,
      session: json['session'] as String?,
      deptCode: json['deptCode'] as String?,
      designation: (json['designation'] as String?) ?? '',
      company: (json['company'] as String?) ?? '',
      jobRole: (json['jobRole'] as String?) ?? '',
      location: (json['location'] as String?) ?? '',
      domain: (json['domain'] as String?) ?? '',
      openToMentor: (json['openToMentor'] as bool?) ?? false,
      bio: (json['bio'] as String?) ?? '',
      skills: _asStringList(json['skills']),
      links: SocialLinks.fromJson(
        json['links'] is Map ? _asMap(json['links']) : null,
      ),
      photoUrl: (json['photoUrl'] as String?) ?? '',
      roles: rawRoles
          .map(PersonRole.tryParse)
          .whereType<PersonRole>()
          .toList(),
      userStatus: statusRaw != null ? UserStatus.parse(statusRaw) : null,
      hasAccount: (json['hasAccount'] as bool?) ?? (statusRaw != null),
      isPrimaryAdmin: (json['isPrimaryAdmin'] as bool?) ?? false,
      isCommitteeMember: (json['isCommitteeMember'] as bool?) ?? false,
      isPaidMember: (json['isPaidMember'] as bool?) ?? false,
      memberCode: json['memberCode'] as String?,
      createdAt: _parseNullableDate(json['createdAt']),
    );
  }
}

class CsvImportError {
  final int row;
  final String message;

  const CsvImportError({required this.row, required this.message});

  factory CsvImportError.fromJson(Map<String, dynamic> json) => CsvImportError(
        row: _asInt(json['row'], 0),
        message: (json['message'] as String?) ?? '',
      );
}

class CsvImportPreviewRow {
  final int row;
  final String fullName;
  final PersonKind kind;
  final String? email;
  final String? regNo;
  final String? session;
  final String? deptCode;
  final String action;

  const CsvImportPreviewRow({
    required this.row,
    required this.fullName,
    required this.kind,
    this.email,
    this.regNo,
    this.session,
    this.deptCode,
    required this.action,
  });

  factory CsvImportPreviewRow.fromJson(Map<String, dynamic> json) =>
      CsvImportPreviewRow(
        row: _asInt(json['row'], 0),
        fullName: (json['fullName'] ?? json['full_name'] ?? '') as String,
        kind: PersonKind.parse(json['kind'] as String?),
        email: json['email'] as String?,
        regNo: (json['regNo'] ?? json['reg_no']) as String?,
        session: json['session'] as String?,
        deptCode: (json['deptCode'] ?? json['dept_code']) as String?,
        action: (json['action'] as String?) ?? 'create',
      );
}

class CsvImportResult {
  final bool dryRun;
  final int totalRows;
  final int validRows;
  final int errorCount;
  final int createdCount;
  final int skippedCount;
  final List<CsvImportError> errors;
  final List<CsvImportPreviewRow> preview;

  const CsvImportResult({
    required this.dryRun,
    required this.totalRows,
    required this.validRows,
    required this.errorCount,
    required this.createdCount,
    required this.skippedCount,
    required this.errors,
    required this.preview,
  });

  factory CsvImportResult.fromJson(Map<String, dynamic> json) => CsvImportResult(
        dryRun: (json['dryRun'] as bool?) ?? true,
        totalRows: _asInt(json['totalRows']),
        validRows: _asInt(json['validRows']),
        errorCount: _asInt(json['errorCount']),
        createdCount: _asInt(json['createdCount']),
        skippedCount: _asInt(json['skippedCount']),
        errors: ((json['errors'] as List?) ?? const [])
            .map((e) => CsvImportError.fromJson(_asMap(e)))
            .toList(),
        preview: ((json['preview'] as List?) ?? const [])
            .map((e) => CsvImportPreviewRow.fromJson(_asMap(e)))
            .toList(),
      );
}

// ==================== COMMITTEE & MEMBERSHIPS ====================

class CommitteePosition {
  final String id;
  final String slug;
  final String title;
  final String groupName;
  final bool isGs;
  final bool allowMultiple;
  final int sortOrder;
  final List<String> defaultResponsibilities;

  const CommitteePosition({
    required this.id,
    required this.slug,
    required this.title,
    required this.groupName,
    required this.isGs,
    required this.allowMultiple,
    required this.sortOrder,
    required this.defaultResponsibilities,
  });

  factory CommitteePosition.fromJson(Map<String, dynamic> json) =>
      CommitteePosition(
        id: (json['id'] as String?) ?? '',
        slug: (json['slug'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        groupName: (json['groupName'] as String?) ?? 'Leadership',
        isGs: (json['isGs'] as bool?) ?? false,
        allowMultiple: (json['allowMultiple'] as bool?) ?? false,
        sortOrder: _asInt(json['sortOrder'], 99),
        defaultResponsibilities: _asStringList(json['defaultResponsibilities']),
      );
}

class CommitteeTerm {
  final String id;
  final String name;
  final String session;
  final TermStatus status;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final DateTime? activatedAt;
  final DateTime? archivedAt;
  final String? gsPersonId;
  final String? gsName;
  final int memberCount;
  final DateTime? createdAt;

  const CommitteeTerm({
    required this.id,
    required this.name,
    required this.session,
    required this.status,
    this.startsAt,
    this.endsAt,
    this.activatedAt,
    this.archivedAt,
    this.gsPersonId,
    this.gsName,
    this.memberCount = 0,
    this.createdAt,
  });

  factory CommitteeTerm.fromJson(Map<String, dynamic> json) => CommitteeTerm(
        id: (json['id'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        session: (json['session'] as String?) ?? '',
        status: TermStatus.parse(json['status'] as String?),
        startsAt: _parseNullableDate(json['startsAt']),
        endsAt: _parseNullableDate(json['endsAt']),
        activatedAt: _parseNullableDate(json['activatedAt']),
        archivedAt: _parseNullableDate(json['archivedAt']),
        gsPersonId: json['gsPersonId'] as String?,
        gsName: json['gsName'] as String?,
        memberCount: _asInt(json['memberCount'], 0),
        createdAt: _parseNullableDate(json['createdAt']),
      );
}

class CommitteeMember {
  final String id;
  final String termId;
  final String personId;
  final String positionId;
  final String positionSlug;
  final String positionTitle;
  final String? roleTitleOverride;
  final String roleTitle;
  final String groupName;
  final bool isGs;
  final List<String> responsibilities;
  final int sortOrder;
  final String fullName;
  final String photoUrl;
  final String session;
  final String? email;
  final PersonKind kind;
  final SocialLinks links;

  const CommitteeMember({
    required this.id,
    required this.termId,
    required this.personId,
    required this.positionId,
    this.positionSlug = '',
    this.positionTitle = '',
    this.roleTitleOverride,
    required this.roleTitle,
    this.groupName = 'Leadership',
    this.isGs = false,
    this.responsibilities = const [],
    this.sortOrder = 99,
    required this.fullName,
    this.photoUrl = '',
    this.session = '',
    this.email,
    this.kind = PersonKind.student,
    this.links = const SocialLinks(),
  });

  factory CommitteeMember.fromJson(Map<String, dynamic> json) {
    final posTitle = (json['positionTitle'] ?? json['title'] ?? '') as String;
    final override = json['roleTitleOverride'] as String?;
    final resolvedTitle = (override != null && override.trim().isNotEmpty)
        ? override
        : (posTitle.isNotEmpty
            ? posTitle
            : (json['roleTitle'] as String?) ?? '');
    return CommitteeMember(
      id: (json['id'] as String?) ?? '',
      termId: (json['termId'] as String?) ?? '',
      personId: (json['personId'] as String?) ?? '',
      positionId: (json['positionId'] as String?) ?? '',
      positionSlug: (json['positionSlug'] as String?) ?? '',
      positionTitle: posTitle,
      roleTitleOverride: override,
      roleTitle: resolvedTitle,
      groupName: (json['groupName'] as String?) ?? 'Leadership',
      isGs: (json['isGs'] as bool?) ?? false,
      responsibilities: _asStringList(json['responsibilities']),
      sortOrder: _asInt(json['sortOrder'], 99),
      fullName: (json['personName'] ??
          json['fullName'] ??
          json['name'] ??
          '') as String,
      photoUrl: (json['personPhotoUrl'] ?? json['photoUrl'] ?? '') as String,
      session: (json['personSession'] ?? json['session'] ?? '') as String,
      email: json['email'] as String?,
      kind: PersonKind.parse((json['personKind'] ?? json['kind']) as String?),
      links: SocialLinks.fromJson(
        json['links'] is Map ? _asMap(json['links']) : null,
      ),
    );
  }
}

class MembershipInfo {
  final String id;
  final String personId;
  final String fullName;
  final String? email;
  final String? regNo;
  final String? session;
  final String memberCode;
  final MembershipStatus status;
  final DateTime? paidUntil;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const MembershipInfo({
    required this.id,
    required this.personId,
    this.fullName = '',
    this.email,
    this.regNo,
    this.session,
    required this.memberCode,
    required this.status,
    this.paidUntil,
    this.createdAt,
    this.updatedAt,
  });

  factory MembershipInfo.fromJson(Map<String, dynamic> json) => MembershipInfo(
        id: (json['id'] as String?) ?? '',
        personId: (json['personId'] as String?) ?? '',
        fullName: (json['personName'] ?? json['fullName'] ?? '') as String,
        email: json['email'] as String?,
        regNo: (json['personRegNo'] ?? json['regNo']) as String?,
        session: (json['personSession'] ?? json['session']) as String?,
        memberCode: (json['memberCode'] as String?) ?? '',
        status: MembershipStatus.parse(json['status'] as String?),
        paidUntil: _parseNullableDate(json['paidUntil']),
        createdAt: _parseNullableDate(json['createdAt']),
        updatedAt: _parseNullableDate(json['updatedAt']),
      );
}

class MembershipPayment {
  final String id;
  final String membershipId;
  final String personId;
  final int amountBdt;
  final PaymentMethod paymentMethod;
  final String reference;
  final String? recordedByPersonId;
  final String? recordedByName;
  final DateTime paidAt;

  const MembershipPayment({
    required this.id,
    required this.membershipId,
    required this.personId,
    required this.amountBdt,
    required this.paymentMethod,
    this.reference = '',
    this.recordedByPersonId,
    this.recordedByName,
    required this.paidAt,
  });

  factory MembershipPayment.fromJson(Map<String, dynamic> json) =>
      MembershipPayment(
        id: (json['id'] as String?) ?? '',
        membershipId: (json['membershipId'] as String?) ?? '',
        personId: (json['personId'] as String?) ?? '',
        amountBdt: _asInt(json['amountBdt'], 1000),
        paymentMethod: PaymentMethod.parse(json['paymentMethod'] as String?),
        reference: (json['reference'] as String?) ?? '',
        recordedByPersonId: json['recordedByPersonId'] as String?,
        recordedByName: json['recordedByName'] as String?,
        paidAt: _parseDate(json['paidAt']),
      );
}

class MembershipRequestItem {
  final String id;
  final String personId;
  final String personName;
  final String? personEmail;
  final String? personRegNo;
  final String? personSession;
  final String personPhotoUrl;
  final String bankReference;
  final String status; // 'pending' | 'approved' | 'rejected'
  final String? rejectReason;
  final DateTime? reviewedAt;
  final DateTime createdAt;

  const MembershipRequestItem({
    required this.id,
    required this.personId,
    required this.personName,
    this.personEmail,
    this.personRegNo,
    this.personSession,
    this.personPhotoUrl = '',
    this.bankReference = '',
    required this.status,
    this.rejectReason,
    this.reviewedAt,
    required this.createdAt,
  });

  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';

  factory MembershipRequestItem.fromJson(Map<String, dynamic> json) =>
      MembershipRequestItem(
        id: (json['id'] as String?) ?? '',
        personId: (json['personId'] as String?) ?? '',
        personName: (json['personName'] as String?) ?? '',
        personEmail: json['personEmail'] as String?,
        personRegNo: json['personRegNo'] as String?,
        personSession: json['personSession'] as String?,
        personPhotoUrl: (json['personPhotoUrl'] as String?) ?? '',
        bankReference: (json['bankReference'] as String?) ?? '',
        status: (json['status'] as String?) ?? 'pending',
        rejectReason: json['rejectReason'] as String?,
        reviewedAt: _parseNullableDate(json['reviewedAt']),
        createdAt: _parseDate(json['createdAt']),
      );
}

class MyMembershipSummary {
  final bool isPaidMember;
  final String source; // 'membership' | 'committee' | 'none'
  final MembershipInfo? membership;
  final List<MembershipPayment> payments;
  final MembershipRequestItem? latestRequest;

  const MyMembershipSummary({
    required this.isPaidMember,
    required this.source,
    this.membership,
    this.payments = const [],
    this.latestRequest,
  });

  factory MyMembershipSummary.fromJson(Map<String, dynamic> json) =>
      MyMembershipSummary(
        isPaidMember: (json['isPaidMember'] as bool?) ?? false,
        source: (json['source'] as String?) ?? 'none',
        membership: json['membership'] is Map
            ? MembershipInfo.fromJson(_asMap(json['membership']))
            : null,
        payments: ((json['payments'] as List?) ?? const [])
            .map((e) => MembershipPayment.fromJson(_asMap(e)))
            .toList(),
        latestRequest: json['latestRequest'] is Map
            ? MembershipRequestItem.fromJson(_asMap(json['latestRequest']))
            : null,
      );
}

// ==================== FEED, CONNECTIONS & NOTIFICATIONS ====================

class PostItem {
  final String id;
  final String authorPersonId;
  final String authorName;
  final String authorPhoto;
  final String authorSession;
  final PersonKind authorKind;
  final bool asSociety;
  final String text;
  final String? linkUrl;
  final String? imageUrl;
  final PostStatus status;
  final String? rejectReason;
  final bool pinned;
  final Map<ReactionType, int> reactionCounts;
  final ReactionType? myReaction;
  final int commentCount;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const PostItem({
    required this.id,
    required this.authorPersonId,
    required this.authorName,
    this.authorPhoto = '',
    this.authorSession = '',
    this.authorKind = PersonKind.student,
    this.asSociety = false,
    required this.text,
    this.linkUrl,
    this.imageUrl,
    this.status = PostStatus.pending,
    this.rejectReason,
    this.pinned = false,
    this.reactionCounts = const {
      ReactionType.like: 0,
      ReactionType.celebrate: 0,
      ReactionType.insightful: 0,
    },
    this.myReaction,
    this.commentCount = 0,
    required this.createdAt,
    this.updatedAt,
  });

  int get totalReactions =>
      reactionCounts.values.fold(0, (acc, v) => acc + v);

  factory PostItem.fromJson(Map<String, dynamic> json) {
    final rc = _asMap(json['reactionCounts']);
    return PostItem(
      id: (json['id'] as String?) ?? '',
      authorPersonId:
          (json['authorPersonId'] ?? json['authorId'] ?? '') as String,
      authorName: (json['authorName'] as String?) ?? '',
      authorPhoto:
          (json['authorPhotoUrl'] ?? json['authorPhoto'] ?? '') as String,
      authorSession: (json['authorSession'] as String?) ?? '',
      authorKind: PersonKind.parse(json['authorKind'] as String?),
      asSociety: (json['asSociety'] as bool?) ?? false,
      text: (json['text'] as String?) ?? '',
      linkUrl: json['linkUrl'] as String?,
      imageUrl: json['imageUrl'] as String?,
      status: PostStatus.parse(json['status'] as String?),
      rejectReason: json['rejectReason'] as String?,
      pinned: (json['pinned'] as bool?) ?? false,
      reactionCounts: {
        ReactionType.like: _asInt(rc['like']),
        ReactionType.celebrate: _asInt(rc['celebrate']),
        ReactionType.insightful: _asInt(rc['insightful']),
      },
      myReaction: ReactionType.tryParse(json['myReaction'] as String?),
      commentCount: _asInt(json['commentCount']),
      createdAt: _parseDate(json['createdAt']),
      updatedAt: _parseNullableDate(json['updatedAt']),
    );
  }
}

class CommentItem {
  final String id;
  final String postId;
  final String authorPersonId;
  final String authorName;
  final String authorPhoto;
  final String authorSession;
  final String text;
  final String? parentId;
  final DateTime createdAt;

  const CommentItem({
    required this.id,
    required this.postId,
    required this.authorPersonId,
    required this.authorName,
    this.authorPhoto = '',
    this.authorSession = '',
    required this.text,
    this.parentId,
    required this.createdAt,
  });

  factory CommentItem.fromJson(Map<String, dynamic> json) => CommentItem(
        id: (json['id'] as String?) ?? '',
        postId: (json['postId'] as String?) ?? '',
        authorPersonId:
            (json['authorPersonId'] ?? json['authorId'] ?? '') as String,
        authorName: (json['authorName'] as String?) ?? '',
        authorPhoto:
            (json['authorPhotoUrl'] ?? json['authorPhoto'] ?? '') as String,
        authorSession: (json['authorSession'] as String?) ?? '',
        text: (json['text'] as String?) ?? '',
        parentId: json['parentId'] as String?,
        createdAt: _parseDate(json['createdAt']),
      );
}

class ConnectionItem {
  final String pairId;
  final String fromPersonId;
  final String toPersonId;
  final String status; // 'pending' | 'accepted'
  final PersonSummary? otherPerson;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const ConnectionItem({
    required this.pairId,
    required this.fromPersonId,
    required this.toPersonId,
    required this.status,
    this.otherPerson,
    this.createdAt,
    this.updatedAt,
  });

  bool get isAccepted => status == 'accepted';

  static String pairIdFor(String a, String b) {
    final sorted = [a, b]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  factory ConnectionItem.fromJson(Map<String, dynamic> json) => ConnectionItem(
        pairId: (json['pairId'] ?? json['id'] ?? '') as String,
        fromPersonId:
            (json['fromPersonId'] ?? json['from'] ?? '') as String,
        toPersonId: (json['toPersonId'] ?? json['to'] ?? '') as String,
        status: (json['status'] as String?) ?? 'pending',
        otherPerson: json['otherPerson'] is Map
            ? PersonSummary.fromJson(_asMap(json['otherPerson']))
            : null,
        createdAt: _parseNullableDate(json['createdAt']),
        updatedAt: _parseNullableDate(json['updatedAt']),
      );
}

class NotificationItem {
  final String id;
  final String type;
  final String title;
  final String body;
  final String? entityType;
  final String? entityId;
  final DateTime? readAt;
  final DateTime createdAt;

  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    this.body = '',
    this.entityType,
    this.entityId,
    this.readAt,
    required this.createdAt,
  });

  bool get isRead => readAt != null;

  NotificationItem copyWith({DateTime? readAt}) => NotificationItem(
        id: id,
        type: type,
        title: title,
        body: body,
        entityType: entityType,
        entityId: entityId,
        readAt: readAt ?? this.readAt,
        createdAt: createdAt,
      );

  factory NotificationItem.fromJson(Map<String, dynamic> json) =>
      NotificationItem(
        id: (json['id'] as String?) ?? '',
        type: (json['type'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        body: (json['body'] as String?) ?? '',
        entityType: json['entityType'] as String?,
        entityId: json['entityId'] as String?,
        readAt: _parseNullableDate(json['readAt']),
        createdAt: _parseDate(json['createdAt']),
      );
}

class NotificationsPage {
  final List<NotificationItem> items;
  final String? nextCursor;
  final bool hasMore;
  final int unreadCount;

  const NotificationsPage({
    required this.items,
    this.nextCursor,
    required this.hasMore,
    required this.unreadCount,
  });

  factory NotificationsPage.empty() => const NotificationsPage(
        items: [],
        nextCursor: null,
        hasMore: false,
        unreadCount: 0,
      );

  factory NotificationsPage.fromJson(Map<String, dynamic> json) {
    final raw = (json['items'] as List?) ?? const [];
    return NotificationsPage(
      items: raw.map((e) => NotificationItem.fromJson(_asMap(e))).toList(),
      nextCursor: json['nextCursor'] as String?,
      hasMore: (json['hasMore'] as bool?) ?? false,
      unreadCount: _asInt(json['unreadCount']),
    );
  }
}

// ==================== EVENTS, CALENDAR & ACHIEVEMENTS ====================

class EventItem {
  final String id;
  final String title;
  final DateTime startAt;
  final DateTime? endsAt;
  final String venue;
  final String organizer;
  final String description;
  final String? coverUrl;
  final String? registerUrl;
  final DateTime? createdAt;

  const EventItem({
    required this.id,
    required this.title,
    required this.startAt,
    this.endsAt,
    required this.venue,
    required this.organizer,
    required this.description,
    this.coverUrl,
    this.registerUrl,
    this.createdAt,
  });

  bool get isUpcoming =>
      startAt.isAfter(DateTime.now().subtract(const Duration(hours: 4)));

  factory EventItem.fromJson(Map<String, dynamic> json) => EventItem(
        id: (json['id'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        startAt: _parseDate(json['startAt']),
        endsAt: _parseNullableDate(json['endsAt']),
        venue: (json['venue'] as String?) ?? '',
        organizer: (json['organizer'] as String?) ?? 'SUST SWE Society',
        description: (json['description'] as String?) ?? '',
        coverUrl: json['coverUrl'] as String?,
        registerUrl: json['registerUrl'] as String?,
        createdAt: _parseNullableDate(json['createdAt']),
      );
}

class CalendarEntry {
  final String id;
  final DateTime entryDate;
  final String title;
  final CalendarCategory category;
  final String? sourceUrl;
  final DateTime? createdAt;

  const CalendarEntry({
    required this.id,
    required this.entryDate,
    required this.title,
    required this.category,
    this.sourceUrl,
    this.createdAt,
  });

  factory CalendarEntry.fromJson(Map<String, dynamic> json) => CalendarEntry(
        id: (json['id'] as String?) ?? '',
        entryDate: _parseDate(json['entryDate'] ?? json['date']),
        title: (json['title'] as String?) ?? '',
        category: CalendarCategory.parse(json['category'] as String?),
        sourceUrl: json['sourceUrl'] as String?,
        createdAt: _parseNullableDate(json['createdAt']),
      );
}

class AchievementItem {
  final String id;
  final String title;
  final String people;
  final AchievementCategory category;
  final DateTime achievedDate;
  final String description;
  final String? imageUrl;
  final PostStatus status;
  final bool featured;
  final String submittedByPersonId;
  final String? submittedByName;
  final DateTime? createdAt;

  const AchievementItem({
    required this.id,
    required this.title,
    required this.people,
    required this.category,
    required this.achievedDate,
    this.description = '',
    this.imageUrl,
    this.status = PostStatus.pending,
    this.featured = false,
    required this.submittedByPersonId,
    this.submittedByName,
    this.createdAt,
  });

  factory AchievementItem.fromJson(Map<String, dynamic> json) =>
      AchievementItem(
        id: (json['id'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        people: (json['people'] as String?) ?? '',
        category: AchievementCategory.parse(json['category'] as String?),
        achievedDate: _parseDate(json['achievedDate'] ?? json['date']),
        description: (json['description'] as String?) ?? '',
        imageUrl: json['imageUrl'] as String?,
        status: PostStatus.parse(json['status'] as String?),
        featured: (json['featured'] as bool?) ?? false,
        submittedByPersonId: (json['submittedByPersonId'] ??
            json['submittedBy'] ??
            '') as String,
        submittedByName: json['submittedByName'] as String?,
        createdAt: _parseNullableDate(json['createdAt']),
      );
}

// ==================== ANONYMOUS CONCERNS (OVIJOG) & REPORTS ====================

class ConcernReply {
  final String id;
  final String concernId;
  final String handlerRoleLabel;
  final String message;
  final DateTime createdAt;

  const ConcernReply({
    required this.id,
    required this.concernId,
    required this.handlerRoleLabel,
    required this.message,
    required this.createdAt,
  });

  factory ConcernReply.fromJson(Map<String, dynamic> json) => ConcernReply(
        id: (json['id'] as String?) ?? '',
        concernId: (json['concernId'] as String?) ?? '',
        handlerRoleLabel: (json['handlerRoleLabel'] as String?) ?? '',
        message: (json['message'] as String?) ?? '',
        createdAt: _parseDate(json['createdAt']),
      );
}

/// Strictly anonymous concern — contains zero user, person, or author fields.
class ConcernItem {
  final String id;
  final String? trackingCode;
  final String trackingHint;
  final ConcernRoute route;
  final String category;
  final String text;
  final ConcernStatus status;
  final bool isOverdue;
  final DateTime? escalatedAt;
  final List<ConcernReply> replies;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ConcernItem({
    required this.id,
    this.trackingCode,
    this.trackingHint = '',
    required this.route,
    required this.category,
    required this.text,
    this.status = ConcernStatus.submitted,
    this.isOverdue = false,
    this.escalatedAt,
    this.replies = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isClosed =>
      status == ConcernStatus.resolved || status == ConcernStatus.dismissed;

  factory ConcernItem.fromJson(Map<String, dynamic> json) => ConcernItem(
        id: (json['id'] as String?) ?? '',
        trackingCode: json['trackingCode'] as String?,
        trackingHint: (json['trackingHint'] as String?) ?? '',
        route: ConcernRoute.parse(json['route'] as String?),
        category: (json['category'] as String?) ?? 'Other',
        text: (json['text'] as String?) ?? '',
        status: ConcernStatus.parse(json['status'] as String?),
        isOverdue: (json['isOverdue'] as bool?) ?? false,
        escalatedAt: _parseNullableDate(json['escalatedAt']),
        replies: ((json['replies'] as List?) ?? const [])
            .map((e) => ConcernReply.fromJson(_asMap(e)))
            .toList(),
        createdAt: _parseDate(json['createdAt']),
        updatedAt: _parseDate(json['updatedAt'] ?? json['createdAt']),
      );
}

class ReportItem {
  final String id;
  final ReportTargetType targetType;
  final String targetId;
  final String targetPreview;
  final String reason;
  final ReportStatus status;
  final String? reportedByPersonId;
  final String? resolvedByPersonId;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const ReportItem({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.targetPreview,
    required this.reason,
    this.status = ReportStatus.open,
    this.reportedByPersonId,
    this.resolvedByPersonId,
    required this.createdAt,
    this.updatedAt,
  });

  factory ReportItem.fromJson(Map<String, dynamic> json) => ReportItem(
        id: (json['id'] as String?) ?? '',
        targetType: ReportTargetType.parse(json['targetType'] as String?),
        targetId: (json['targetId'] as String?) ?? '',
        targetPreview: (json['targetPreview'] as String?) ?? '',
        reason: (json['reason'] as String?) ?? '',
        status: ReportStatus.parse(json['status'] as String?),
        reportedByPersonId: json['reportedByPersonId'] as String?,
        resolvedByPersonId: json['resolvedByPersonId'] as String?,
        createdAt: _parseDate(json['createdAt']),
        updatedAt: _parseNullableDate(json['updatedAt']),
      );
}
