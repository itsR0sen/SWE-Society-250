import 'package:cloud_firestore/cloud_firestore.dart';

enum UserType { student, alumni, faculty }

enum UserRole { user, committee, moderator, gs, advisor }

enum PostStatus { pending, live, rejected, needsEdit }

enum ReactionType { like, celebrate, insightful }

enum ConnectionStatus { none, pendingOutgoing, pendingIncoming, accepted }

enum ComplaintRoute { society, advisor }

enum ComplaintStatus {
  submitted,
  underReview,
  escalated,
  resolved,
  dismissed,
  forwarded,
}

enum CalendarCategory { exam, holiday, deadline, society }

enum AchievementCategory { contest, research, job, hackathon, scholarship }

DateTime _parseDate(dynamic v) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
  return DateTime.now();
}

class SocialLinks {
  final String linkedin;
  final String github;
  final String facebook;
  final String instagram;
  final String codeforces;
  final String portfolio;

  const SocialLinks({
    this.linkedin = '',
    this.github = '',
    this.facebook = '',
    this.instagram = '',
    this.codeforces = '',
    this.portfolio = '',
  });

  factory SocialLinks.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const SocialLinks();
    return SocialLinks(
      linkedin: (map['linkedin'] ?? '') as String,
      github: (map['github'] ?? '') as String,
      facebook: (map['facebook'] ?? '') as String,
      instagram: (map['instagram'] ?? '') as String,
      codeforces: (map['codeforces'] ?? '') as String,
      portfolio: (map['portfolio'] ?? '') as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'linkedin': linkedin.trim(),
        'github': github.trim(),
        'facebook': facebook.trim(),
        'instagram': instagram.trim(),
        'codeforces': codeforces.trim(),
        'portfolio': portfolio.trim(),
      };

  bool get hasAny =>
      linkedin.isNotEmpty ||
      github.isNotEmpty ||
      facebook.isNotEmpty ||
      instagram.isNotEmpty ||
      codeforces.isNotEmpty ||
      portfolio.isNotEmpty;

  SocialLinks copyWith({
    String? linkedin,
    String? github,
    String? facebook,
    String? instagram,
    String? codeforces,
    String? portfolio,
  }) =>
      SocialLinks(
        linkedin: linkedin ?? this.linkedin,
        github: github ?? this.github,
        facebook: facebook ?? this.facebook,
        instagram: instagram ?? this.instagram,
        codeforces: codeforces ?? this.codeforces,
        portfolio: portfolio ?? this.portfolio,
      );
}

class AppUser {
  final String uid;
  final String name;
  final String email;
  final String photoUrl;
  final String regNo;
  final String session;
  final UserType type;
  final bool approved;
  final bool isMember;
  final String? memberId;
  final UserRole role;
  final String company;
  final String jobRole;
  final String location;
  final String domain;
  final bool openToMentor;
  final String bio;
  final List<String> skills;
  final SocialLinks links;
  final bool onboardingComplete;
  /// Runtime auth session fields sourced from Firebase Auth (not trusted from Firestore).
  final bool emailVerified;
  final String authProvider; // 'password' | 'google'
  final DateTime? lastSignInAt;

  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    this.photoUrl = '',
    this.regNo = '',
    this.session = '',
    this.type = UserType.student,
    this.approved = true,
    this.isMember = false,
    this.memberId,
    this.role = UserRole.user,
    this.company = '',
    this.jobRole = '',
    this.location = '',
    this.domain = '',
    this.openToMentor = false,
    this.bio = '',
    this.skills = const [],
    this.links = const SocialLinks(),
    this.onboardingComplete = false,
    this.emailVerified = true,
    this.authProvider = 'google',
    this.lastSignInAt,
  });

  bool get isCommitteeOrAbove => role.index >= UserRole.committee.index;
  bool get isModeratorOrAbove => role.index >= UserRole.moderator.index;
  bool get isGs => role == UserRole.gs;
  bool get isAdvisor => role == UserRole.advisor;
  bool get canPost => approved && (isMember || isCommitteeOrAbove);
  bool get canHandleComplaints => isGs || isAdvisor;

  int get profileCompletionSteps {
    int count = 0;
    if (name.trim().isNotEmpty) count++;
    if (regNo.trim().isNotEmpty && session.trim().isNotEmpty) count++;
    if (bio.trim().isNotEmpty) count++;
    if (skills.isNotEmpty) count++;
    if (links.hasAny) count++;
    if (isMember || type == UserType.alumni) count++;
    return count;
  }

  String get subtitle {
    if (type == UserType.faculty) {
      return jobRole.isNotEmpty ? '$jobRole · SWE Faculty' : 'Faculty · SWE Department';
    }
    if (type == UserType.alumni) {
      final parts = [
        if (jobRole.isNotEmpty && company.isNotEmpty) '$jobRole at $company'
        else if (company.isNotEmpty) company
        else if (jobRole.isNotEmpty) jobRole,
        if (location.isNotEmpty) location,
      ];
      return parts.isEmpty ? 'Alumni · $session' : parts.join(' · ');
    }
    return session.isEmpty ? 'Student' : 'Student · $session';
  }

  factory AppUser.fromMap(
    Map<String, dynamic> map, {
    bool emailVerified = true,
    String authProvider = 'google',
    DateTime? lastSignInAt,
  }) {
    return AppUser(
      uid: (map['uid'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      email: (map['email'] ?? '') as String,
      photoUrl: (map['photoUrl'] ?? '') as String,
      regNo: (map['regNo'] ?? '') as String,
      session: (map['session'] ?? '') as String,
      type: _parseUserType(map['type'] as String?),
      approved: (map['approved'] ?? false) as bool,
      isMember: (map['isMember'] ?? false) as bool,
      memberId: map['memberId'] as String?,
      role: _parseRole(map['role'] as String?),
      company: (map['company'] ?? '') as String,
      jobRole: (map['jobRole'] ?? '') as String,
      location: (map['location'] ?? '') as String,
      domain: (map['domain'] ?? '') as String,
      openToMentor: (map['openToMentor'] ?? false) as bool,
      bio: (map['bio'] ?? '') as String,
      skills: List<String>.from((map['skills'] ?? const []) as List),
      links: SocialLinks.fromMap(map['links'] as Map<String, dynamic>?),
      onboardingComplete: (map['onboardingComplete'] ?? false) as bool,
      emailVerified: emailVerified,
      authProvider: authProvider,
      lastSignInAt: lastSignInAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'name': name,
        'email': email,
        'photoUrl': photoUrl,
        'regNo': regNo,
        'session': session,
        'type': type.name,
        'approved': approved,
        'isMember': isMember,
        'memberId': memberId,
        'role': role.name,
        'company': company,
        'jobRole': jobRole,
        'location': location,
        'domain': domain,
        'openToMentor': openToMentor,
        'bio': bio,
        'skills': skills.take(5).toList(),
        'links': links.toMap(),
        'onboardingComplete': onboardingComplete,
      };

  AppUser copyWith({
    String? name,
    String? photoUrl,
    String? regNo,
    String? session,
    UserType? type,
    bool? approved,
    bool? isMember,
    String? memberId,
    UserRole? role,
    String? company,
    String? jobRole,
    String? location,
    String? domain,
    bool? openToMentor,
    String? bio,
    List<String>? skills,
    SocialLinks? links,
    bool? onboardingComplete,
    bool? emailVerified,
    String? authProvider,
    DateTime? lastSignInAt,
  }) =>
      AppUser(
        uid: uid,
        name: name ?? this.name,
        email: email,
        photoUrl: photoUrl ?? this.photoUrl,
        regNo: regNo ?? this.regNo,
        session: session ?? this.session,
        type: type ?? this.type,
        approved: approved ?? this.approved,
        isMember: isMember ?? this.isMember,
        memberId: memberId ?? this.memberId,
        role: role ?? this.role,
        company: company ?? this.company,
        jobRole: jobRole ?? this.jobRole,
        location: location ?? this.location,
        domain: domain ?? this.domain,
        openToMentor: openToMentor ?? this.openToMentor,
        bio: bio ?? this.bio,
        skills: skills ?? this.skills,
        links: links ?? this.links,
        onboardingComplete: onboardingComplete ?? this.onboardingComplete,
        emailVerified: emailVerified ?? this.emailVerified,
        authProvider: authProvider ?? this.authProvider,
        lastSignInAt: lastSignInAt ?? this.lastSignInAt,
      );

  static UserType _parseUserType(String? s) => switch (s) {
        'alumni' => UserType.alumni,
        'faculty' => UserType.faculty,
        _ => UserType.student,
      };

  static UserRole _parseRole(String? s) => switch (s) {
        'committee' => UserRole.committee,
        'moderator' => UserRole.moderator,
        'gs' => UserRole.gs,
        'advisor' => UserRole.advisor,
        _ => UserRole.user,
      };
}

class PostItem {
  final String id;
  final String authorId;
  final String authorName;
  final String authorPhoto;
  final String authorSession;
  final bool asSociety;
  final String text;
  final String? linkUrl;
  final String? imageUrl;
  final PostStatus status;
  final String? rejectReason;
  final bool pinned;
  final Map<ReactionType, int> reactionCounts;
  final int commentCount;
  final DateTime createdAt;

  const PostItem({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorPhoto = '',
    this.authorSession = '',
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
    this.commentCount = 0,
    required this.createdAt,
  });

  int get totalReactions =>
      reactionCounts.values.fold(0, (acc, v) => acc + v);

  factory PostItem.fromMap(String id, Map<String, dynamic> map) {
    final rc = (map['reactionCounts'] as Map<String, dynamic>?) ?? const {};
    return PostItem(
      id: id,
      authorId: (map['authorId'] ?? '') as String,
      authorName: (map['authorName'] ?? '') as String,
      authorPhoto: (map['authorPhoto'] ?? '') as String,
      authorSession: (map['authorSession'] ?? '') as String,
      asSociety: (map['asSociety'] ?? false) as bool,
      text: (map['text'] ?? '') as String,
      linkUrl: map['linkUrl'] as String?,
      imageUrl: map['imageUrl'] as String?,
      status: _parseStatus(map['status'] as String?),
      rejectReason: map['rejectReason'] as String?,
      pinned: (map['pinned'] ?? false) as bool,
      reactionCounts: {
        ReactionType.like: (rc['like'] ?? 0) as int,
        ReactionType.celebrate: (rc['celebrate'] ?? 0) as int,
        ReactionType.insightful: (rc['insightful'] ?? 0) as int,
      },
      commentCount: (map['commentCount'] ?? 0) as int,
      createdAt: _parseDate(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'authorId': authorId,
        'authorName': authorName,
        'authorPhoto': authorPhoto,
        'authorSession': authorSession,
        'asSociety': asSociety,
        'text': text,
        'linkUrl': linkUrl,
        'imageUrl': imageUrl,
        'status': _statusToString(status),
        'rejectReason': rejectReason,
        'pinned': pinned,
        'reactionCounts': {
          'like': reactionCounts[ReactionType.like] ?? 0,
          'celebrate': reactionCounts[ReactionType.celebrate] ?? 0,
          'insightful': reactionCounts[ReactionType.insightful] ?? 0,
        },
        'commentCount': commentCount,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  PostItem copyWith({
    PostStatus? status,
    String? rejectReason,
    bool? pinned,
    Map<ReactionType, int>? reactionCounts,
    int? commentCount,
  }) =>
      PostItem(
        id: id,
        authorId: authorId,
        authorName: authorName,
        authorPhoto: authorPhoto,
        authorSession: authorSession,
        asSociety: asSociety,
        text: text,
        linkUrl: linkUrl,
        imageUrl: imageUrl,
        status: status ?? this.status,
        rejectReason: rejectReason ?? this.rejectReason,
        pinned: pinned ?? this.pinned,
        reactionCounts: reactionCounts ?? this.reactionCounts,
        commentCount: commentCount ?? this.commentCount,
        createdAt: createdAt,
      );

  static PostStatus _parseStatus(String? s) => switch (s) {
        'live' => PostStatus.live,
        'rejected' => PostStatus.rejected,
        'needs_edit' => PostStatus.needsEdit,
        _ => PostStatus.pending,
      };

  static String _statusToString(PostStatus s) => switch (s) {
        PostStatus.live => 'live',
        PostStatus.rejected => 'rejected',
        PostStatus.needsEdit => 'needs_edit',
        PostStatus.pending => 'pending',
      };
}

class CommentItem {
  final String id;
  final String authorId;
  final String authorName;
  final String authorPhoto;
  final String text;
  final String? parentId;
  final DateTime createdAt;

  const CommentItem({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorPhoto = '',
    required this.text,
    this.parentId,
    required this.createdAt,
  });

  factory CommentItem.fromMap(String id, Map<String, dynamic> map) {
    return CommentItem(
      id: id,
      authorId: (map['authorId'] ?? '') as String,
      authorName: (map['authorName'] ?? '') as String,
      authorPhoto: (map['authorPhoto'] ?? '') as String,
      text: (map['text'] ?? '') as String,
      parentId: map['parentId'] as String?,
      createdAt: _parseDate(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'authorId': authorId,
        'authorName': authorName,
        'authorPhoto': authorPhoto,
        'text': text,
        'parentId': parentId,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

class ConnectionRecord {
  final String id;
  final String from;
  final String to;
  final String status; // 'pending' | 'accepted'

  const ConnectionRecord({
    required this.id,
    required this.from,
    required this.to,
    required this.status,
  });

  factory ConnectionRecord.fromMap(String id, Map<String, dynamic> map) {
    return ConnectionRecord(
      id: id,
      from: (map['from'] ?? '') as String,
      to: (map['to'] ?? '') as String,
      status: (map['status'] ?? 'pending') as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'from': from,
        'to': to,
        'status': status,
      };

  static String pairId(String a, String b) {
    final sorted = [a, b]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }
}

class CommitteeMember {
  final String id;
  final String? uid;
  final String name;
  final String photoUrl;
  final String roleTitle;
  final String group; // 'Leadership' | 'Secretaries'
  final String session;
  final int order;
  final List<String> responsibilities;
  final String email;
  final SocialLinks links;

  const CommitteeMember({
    required this.id,
    this.uid,
    required this.name,
    this.photoUrl = '',
    required this.roleTitle,
    this.group = 'Leadership',
    this.session = '',
    required this.order,
    required this.responsibilities,
    this.email = '',
    this.links = const SocialLinks(),
  });

  factory CommitteeMember.fromMap(String id, Map<String, dynamic> map) {
    return CommitteeMember(
      id: id,
      uid: map['uid'] as String?,
      name: (map['name'] ?? '') as String,
      photoUrl: (map['photoUrl'] ?? '') as String,
      roleTitle: (map['role'] ?? '') as String,
      group: (map['group'] ?? 'Leadership') as String,
      session: (map['session'] ?? '') as String,
      order: (map['order'] ?? 99) as int,
      responsibilities:
          List<String>.from((map['responsibilities'] ?? const []) as List),
      email: (map['email'] ?? '') as String,
      links: SocialLinks.fromMap(map['links'] as Map<String, dynamic>?),
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'name': name,
        'photoUrl': photoUrl,
        'role': roleTitle,
        'group': group,
        'session': session,
        'order': order,
        'responsibilities': responsibilities,
        'email': email,
        'links': links.toMap(),
      };
}

class EventItem {
  final String id;
  final String title;
  final DateTime startAt;
  final String venue;
  final String organizer;
  final String description;
  final String? coverUrl;
  final String? registerUrl;

  const EventItem({
    required this.id,
    required this.title,
    required this.startAt,
    required this.venue,
    required this.organizer,
    required this.description,
    this.coverUrl,
    this.registerUrl,
  });

  bool get isUpcoming => startAt.isAfter(DateTime.now().subtract(const Duration(hours: 4)));

  factory EventItem.fromMap(String id, Map<String, dynamic> map) {
    return EventItem(
      id: id,
      title: (map['title'] ?? '') as String,
      startAt: _parseDate(map['startAt']),
      venue: (map['venue'] ?? '') as String,
      organizer: (map['organizer'] ?? '') as String,
      description: (map['description'] ?? '') as String,
      coverUrl: map['coverUrl'] as String?,
      registerUrl: map['registerUrl'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'startAt': Timestamp.fromDate(startAt),
        'venue': venue,
        'organizer': organizer,
        'description': description,
        'coverUrl': coverUrl,
        'registerUrl': registerUrl,
      };
}

class CalendarEntry {
  final String id;
  final DateTime date;
  final String title;
  final CalendarCategory category;
  final String? sourceUrl;

  const CalendarEntry({
    required this.id,
    required this.date,
    required this.title,
    required this.category,
    this.sourceUrl,
  });

  factory CalendarEntry.fromMap(String id, Map<String, dynamic> map) {
    return CalendarEntry(
      id: id,
      date: _parseDate(map['date']),
      title: (map['title'] ?? '') as String,
      category: _parseCat(map['category'] as String?),
      sourceUrl: map['sourceUrl'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'date': Timestamp.fromDate(date),
        'title': title,
        'category': category.name,
        'sourceUrl': sourceUrl,
      };

  static CalendarCategory _parseCat(String? s) => switch (s) {
        'exam' => CalendarCategory.exam,
        'holiday' => CalendarCategory.holiday,
        'deadline' => CalendarCategory.deadline,
        _ => CalendarCategory.society,
      };
}

class AchievementItem {
  final String id;
  final String title;
  final String people;
  final AchievementCategory category;
  final DateTime date;
  final String description;
  final String? imageUrl;
  final PostStatus status;
  final bool featured;
  final String submittedBy;

  const AchievementItem({
    required this.id,
    required this.title,
    required this.people,
    required this.category,
    required this.date,
    this.description = '',
    this.imageUrl,
    this.status = PostStatus.pending,
    this.featured = false,
    required this.submittedBy,
  });

  factory AchievementItem.fromMap(String id, Map<String, dynamic> map) {
    return AchievementItem(
      id: id,
      title: (map['title'] ?? '') as String,
      people: (map['people'] ?? '') as String,
      category: _parseCat(map['category'] as String?),
      date: _parseDate(map['date']),
      description: (map['description'] ?? '') as String,
      imageUrl: map['imageUrl'] as String?,
      status: PostItem._parseStatus(map['status'] as String?),
      featured: (map['featured'] ?? false) as bool,
      submittedBy: (map['submittedBy'] ?? '') as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'people': people,
        'category': category.name,
        'date': Timestamp.fromDate(date),
        'description': description,
        'imageUrl': imageUrl,
        'status': PostItem._statusToString(status),
        'featured': featured,
        'submittedBy': submittedBy,
      };

  AchievementItem copyWith({PostStatus? status, bool? featured}) =>
      AchievementItem(
        id: id,
        title: title,
        people: people,
        category: category,
        date: date,
        description: description,
        imageUrl: imageUrl,
        status: status ?? this.status,
        featured: featured ?? this.featured,
        submittedBy: submittedBy,
      );

  static AchievementCategory _parseCat(String? s) => switch (s) {
        'contest' => AchievementCategory.contest,
        'research' => AchievementCategory.research,
        'job' => AchievementCategory.job,
        'hackathon' => AchievementCategory.hackathon,
        _ => AchievementCategory.scholarship,
      };
}

/// Strictly anonymous complaint — contains NO uid, email, or author name.
class ComplaintItem {
  final String trackingCode;
  final ComplaintRoute route;
  final String category;
  final String text;
  final ComplaintStatus status;
  final String response;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ComplaintItem({
    required this.trackingCode,
    required this.route,
    required this.category,
    required this.text,
    this.status = ComplaintStatus.submitted,
    this.response = '',
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isClosed =>
      status == ComplaintStatus.resolved || status == ComplaintStatus.dismissed;

  bool get isOverdue =>
      !isClosed && DateTime.now().difference(createdAt).inDays >= 7;

  factory ComplaintItem.fromMap(String code, Map<String, dynamic> map) {
    return ComplaintItem(
      trackingCode: code,
      route: map['route'] == 'advisor'
          ? ComplaintRoute.advisor
          : ComplaintRoute.society,
      category: (map['category'] ?? 'Other') as String,
      text: (map['text'] ?? '') as String,
      status: _parseStatus(map['status'] as String?),
      response: (map['response'] ?? '') as String,
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'route': route.name,
        'category': category,
        'text': text,
        'status': _statusToString(status),
        'response': response,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': Timestamp.fromDate(updatedAt),
      };

  ComplaintItem copyWith({
    ComplaintRoute? route,
    ComplaintStatus? status,
    String? response,
    DateTime? updatedAt,
  }) =>
      ComplaintItem(
        trackingCode: trackingCode,
        route: route ?? this.route,
        category: category,
        text: text,
        status: status ?? this.status,
        response: response ?? this.response,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  static ComplaintStatus _parseStatus(String? s) => switch (s) {
        'under_review' => ComplaintStatus.underReview,
        'escalated' => ComplaintStatus.escalated,
        'resolved' => ComplaintStatus.resolved,
        'dismissed' => ComplaintStatus.dismissed,
        'forwarded' => ComplaintStatus.forwarded,
        _ => ComplaintStatus.submitted,
      };

  static String _statusToString(ComplaintStatus s) => switch (s) {
        ComplaintStatus.submitted => 'submitted',
        ComplaintStatus.underReview => 'under_review',
        ComplaintStatus.escalated => 'escalated',
        ComplaintStatus.resolved => 'resolved',
        ComplaintStatus.dismissed => 'dismissed',
        ComplaintStatus.forwarded => 'forwarded',
      };
}

class ReportItem {
  final String id;
  final String targetPath;
  final String targetPreview;
  final String reason;
  final DateTime createdAt;

  const ReportItem({
    required this.id,
    required this.targetPath,
    required this.targetPreview,
    required this.reason,
    required this.createdAt,
  });

  factory ReportItem.fromMap(String id, Map<String, dynamic> map) {
    return ReportItem(
      id: id,
      targetPath: (map['targetPath'] ?? '') as String,
      targetPreview: (map['targetPreview'] ?? '') as String,
      reason: (map['reason'] ?? '') as String,
      createdAt: _parseDate(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'targetPath': targetPath,
        'targetPreview': targetPreview,
        'reason': reason,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

/// User-facing authentication error mapped from FirebaseAuthException or validation.
class AuthFailure implements Exception {
  final String code;
  final String message;

  const AuthFailure(this.code, this.message);

  @override
  String toString() => message;
}
