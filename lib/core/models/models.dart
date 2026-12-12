import 'package:cloud_firestore/cloud_firestore.dart';

DateTime _dt(dynamic v) => v is Timestamp ? v.toDate() : (v is DateTime ? v : DateTime.tryParse('$v') ?? DateTime.now());

enum UserType { student, alumni }
enum UserRole { user, committee, moderator, gs, advisor }
enum ReactionType { like, celebrate, insightful }
enum ComplaintRoute { society, advisor }

enum PostStatus {
  pending('pending', 'Pending'),
  live('live', 'Live'),
  rejected('rejected', 'Rejected'),
  needsEdit('needs_edit', 'Needs edit');
  final String key, label;
  const PostStatus(this.key, this.label);
  static PostStatus parse(String? s) => values.firstWhere((e) => e.key == s, orElse: () => PostStatus.pending);
}

enum ComplaintStatus {
  submitted('submitted', 'Submitted'),
  underReview('under_review', 'Under review'),
  escalated('escalated', 'Escalated'),
  forwarded('forwarded', 'Forwarded'),
  resolved('resolved', 'Resolved'),
  dismissed('dismissed', 'Dismissed');
  final String key, label;
  const ComplaintStatus(this.key, this.label);
  static ComplaintStatus parse(String? s) => values.firstWhere((e) => e.key == s, orElse: () => ComplaintStatus.submitted);
}

enum CalendarCategory {
  exam('Exam'), holiday('Holiday'), deadline('Deadline'), society('Society');
  final String label;
  const CalendarCategory(this.label);
  static CalendarCategory parse(String? s) => values.firstWhere((e) => e.name == s, orElse: () => CalendarCategory.society);
}

enum AchievementCategory {
  contest('Contest'), research('Research'), job('Job'), hackathon('Hackathon'), scholarship('Scholarship');
  final String label;
  const AchievementCategory(this.label);
  static AchievementCategory parse(String? s) => values.firstWhere((e) => e.name == s, orElse: () => AchievementCategory.contest);
}

class SocialLinks {
  final String linkedin, github, facebook, instagram, codeforces, portfolio;
  const SocialLinks({this.linkedin = '', this.github = '', this.facebook = '', this.instagram = '', this.codeforces = '', this.portfolio = ''});

  factory SocialLinks.fromMap(Map<String, dynamic>? m) => m == null
      ? const SocialLinks()
      : SocialLinks(linkedin: '${m['linkedin'] ?? ''}', github: '${m['github'] ?? ''}', facebook: '${m['facebook'] ?? ''}', instagram: '${m['instagram'] ?? ''}', codeforces: '${m['codeforces'] ?? ''}', portfolio: '${m['portfolio'] ?? ''}');

  Map<String, dynamic> toMap() => {'linkedin': linkedin.trim(), 'github': github.trim(), 'facebook': facebook.trim(), 'instagram': instagram.trim(), 'codeforces': codeforces.trim(), 'portfolio': portfolio.trim()};
  bool get hasAny => [linkedin, github, facebook, instagram, codeforces, portfolio].any((s) => s.isNotEmpty);
}

class AppUser {
  final String uid, name, email, photoUrl, regNo, session, company, jobRole, location, domain, bio;
  final UserType type;
  final bool approved, isMember, openToMentor, onboardingComplete;
  final String? memberId;
  final UserRole role;
  final List<String> skills;
  final SocialLinks links;

  const AppUser({
    required this.uid, required this.name, required this.email,
    this.photoUrl = '', this.regNo = '', this.session = '', this.type = UserType.student,
    this.approved = true, this.isMember = false, this.memberId, this.role = UserRole.user,
    this.company = '', this.jobRole = '', this.location = '', this.domain = '',
    this.openToMentor = false, this.bio = '', this.skills = const [],
    this.links = const SocialLinks(), this.onboardingComplete = false,
  });

  bool get isCommitteeOrAbove => role.index >= UserRole.committee.index;
  bool get isModeratorOrAbove => role.index >= UserRole.moderator.index;
  bool get isGs => role == UserRole.gs;
  bool get isAdvisor => role == UserRole.advisor;
  bool get canPost => approved && (isMember || isCommitteeOrAbove);
  bool get canHandleComplaints => isGs || isAdvisor;
  int get completionSteps => [name.trim().isNotEmpty, regNo.trim().isNotEmpty && session.trim().isNotEmpty, bio.trim().isNotEmpty, skills.isNotEmpty, links.hasAny, isMember || type == UserType.alumni].where((b) => b).length;

  String get subtitle {
    if (type == UserType.alumni) {
      final p = [if (jobRole.isNotEmpty && company.isNotEmpty) '$jobRole at $company' else if (company.isNotEmpty) company else if (jobRole.isNotEmpty) jobRole, if (location.isNotEmpty) location];
      return p.isEmpty ? 'Alumni · $session' : p.join(' · ');
    }
    return session.isEmpty ? 'Student' : '$session · Student';
  }

  factory AppUser.fromMap(Map<String, dynamic> m) => AppUser(
        uid: '${m['uid'] ?? ''}', name: '${m['name'] ?? ''}', email: '${m['email'] ?? ''}',
        photoUrl: '${m['photoUrl'] ?? ''}', regNo: '${m['regNo'] ?? ''}', session: '${m['session'] ?? ''}',
        type: m['type'] == 'alumni' ? UserType.alumni : UserType.student,
        approved: (m['approved'] ?? false) as bool, isMember: (m['isMember'] ?? false) as bool,
        memberId: m['memberId'] as String?,
        role: UserRole.values.firstWhere((r) => r.name == m['role'], orElse: () => UserRole.user),
        company: '${m['company'] ?? ''}', jobRole: '${m['jobRole'] ?? ''}', location: '${m['location'] ?? ''}',
        domain: '${m['domain'] ?? ''}', openToMentor: (m['openToMentor'] ?? false) as bool,
        bio: '${m['bio'] ?? ''}', skills: List<String>.from((m['skills'] ?? const []) as List),
        links: SocialLinks.fromMap(m['links'] as Map<String, dynamic>?),
        onboardingComplete: (m['onboardingComplete'] ?? false) as bool,
      );

  Map<String, dynamic> toMap() => {
        'uid': uid, 'name': name, 'email': email, 'photoUrl': photoUrl, 'regNo': regNo, 'session': session,
        'type': type.name, 'approved': approved, 'isMember': isMember, 'memberId': memberId, 'role': role.name,
        'company': company, 'jobRole': jobRole, 'location': location, 'domain': domain,
        'openToMentor': openToMentor, 'bio': bio, 'skills': skills.take(5).toList(), 'links': links.toMap(),
        'onboardingComplete': onboardingComplete,
      };

  AppUser copyWith({String? name, String? photoUrl, String? regNo, String? session, UserType? type, bool? approved, bool? isMember, String? memberId, UserRole? role, String? company, String? jobRole, String? location, String? domain, bool? openToMentor, String? bio, List<String>? skills, SocialLinks? links, bool? onboardingComplete}) =>
      AppUser(uid: uid, email: email, name: name ?? this.name, photoUrl: photoUrl ?? this.photoUrl, regNo: regNo ?? this.regNo, session: session ?? this.session, type: type ?? this.type, approved: approved ?? this.approved, isMember: isMember ?? this.isMember, memberId: memberId ?? this.memberId, role: role ?? this.role, company: company ?? this.company, jobRole: jobRole ?? this.jobRole, location: location ?? this.location, domain: domain ?? this.domain, openToMentor: openToMentor ?? this.openToMentor, bio: bio ?? this.bio, skills: skills ?? this.skills, links: links ?? this.links, onboardingComplete: onboardingComplete ?? this.onboardingComplete);
}

class PostItem {
  final String id, authorId, authorName, authorPhoto, authorSession, text;
  final bool asSociety, pinned;
  final String? linkUrl, imageUrl, rejectReason;
  final PostStatus status;
  final Map<ReactionType, int> reactionCounts;
  final int commentCount;
  final DateTime createdAt;

  const PostItem({required this.id, required this.authorId, required this.authorName, this.authorPhoto = '', this.authorSession = '', this.asSociety = false, required this.text, this.linkUrl, this.imageUrl, this.status = PostStatus.pending, this.rejectReason, this.pinned = false, this.reactionCounts = const {ReactionType.like: 0, ReactionType.celebrate: 0, ReactionType.insightful: 0}, this.commentCount = 0, required this.createdAt});

  int get totalReactions => reactionCounts.values.fold(0, (a, b) => a + b);

  factory PostItem.fromMap(String id, Map<String, dynamic> m) {
    final rc = (m['reactionCounts'] as Map<String, dynamic>?) ?? const {};
    return PostItem(id: id, authorId: '${m['authorId'] ?? ''}', authorName: '${m['authorName'] ?? ''}', authorPhoto: '${m['authorPhoto'] ?? ''}', authorSession: '${m['authorSession'] ?? ''}', asSociety: (m['asSociety'] ?? false) as bool, text: '${m['text'] ?? ''}', linkUrl: m['linkUrl'] as String?, imageUrl: m['imageUrl'] as String?, status: PostStatus.parse(m['status'] as String?), rejectReason: m['rejectReason'] as String?, pinned: (m['pinned'] ?? false) as bool, reactionCounts: {for (final r in ReactionType.values) r: (rc[r.name] ?? 0) as int}, commentCount: (m['commentCount'] ?? 0) as int, createdAt: _dt(m['createdAt']));
  }

  Map<String, dynamic> toMap() => {'authorId': authorId, 'authorName': authorName, 'authorPhoto': authorPhoto, 'authorSession': authorSession, 'asSociety': asSociety, 'text': text, 'linkUrl': linkUrl, 'imageUrl': imageUrl, 'status': status.key, 'rejectReason': rejectReason, 'pinned': pinned, 'reactionCounts': {for (final r in ReactionType.values) r.name: reactionCounts[r] ?? 0}, 'commentCount': commentCount, 'createdAt': Timestamp.fromDate(createdAt)};

  PostItem copyWith({PostStatus? status, String? rejectReason, bool? pinned, Map<ReactionType, int>? reactionCounts, int? commentCount}) =>
      PostItem(id: id, authorId: authorId, authorName: authorName, authorPhoto: authorPhoto, authorSession: authorSession, asSociety: asSociety, text: text, linkUrl: linkUrl, imageUrl: imageUrl, status: status ?? this.status, rejectReason: rejectReason ?? this.rejectReason, pinned: pinned ?? this.pinned, reactionCounts: reactionCounts ?? this.reactionCounts, commentCount: commentCount ?? this.commentCount, createdAt: createdAt);
}

class CommentItem {
  final String id, authorId, authorName, authorPhoto, text;
  final String? parentId;
  final DateTime createdAt;
  const CommentItem({required this.id, required this.authorId, required this.authorName, this.authorPhoto = '', required this.text, this.parentId, required this.createdAt});
  factory CommentItem.fromMap(String id, Map<String, dynamic> m) => CommentItem(id: id, authorId: '${m['authorId'] ?? ''}', authorName: '${m['authorName'] ?? ''}', authorPhoto: '${m['authorPhoto'] ?? ''}', text: '${m['text'] ?? ''}', parentId: m['parentId'] as String?, createdAt: _dt(m['createdAt']));
}

class ConnectionRecord {
  final String id, from, to, status;
  const ConnectionRecord({required this.id, required this.from, required this.to, required this.status});
  factory ConnectionRecord.fromMap(String id, Map<String, dynamic> m) => ConnectionRecord(id: id, from: '${m['from'] ?? ''}', to: '${m['to'] ?? ''}', status: '${m['status'] ?? 'pending'}');
  static String pairId(String a, String b) => ([a, b]..sort()).join('_');
}

class CommitteeMember {
  final String id, name, photoUrl, roleTitle, group, session, email;
  final String? uid;
  final int order;
  final List<String> responsibilities;
  final SocialLinks links;
  const CommitteeMember({required this.id, this.uid, required this.name, this.photoUrl = '', required this.roleTitle, this.group = 'Leadership', this.session = '', required this.order, required this.responsibilities, this.email = '', this.links = const SocialLinks()});
  factory CommitteeMember.fromMap(String id, Map<String, dynamic> m) => CommitteeMember(id: id, uid: m['uid'] as String?, name: '${m['name'] ?? ''}', photoUrl: '${m['photoUrl'] ?? ''}', roleTitle: '${m['role'] ?? ''}', group: '${m['group'] ?? 'Leadership'}', session: '${m['session'] ?? ''}', order: (m['order'] ?? 99) as int, responsibilities: List<String>.from((m['responsibilities'] ?? const []) as List), email: '${m['email'] ?? ''}', links: SocialLinks.fromMap(m['links'] as Map<String, dynamic>?));
  Map<String, dynamic> toMap() => {'uid': uid, 'name': name, 'photoUrl': photoUrl, 'role': roleTitle, 'group': group, 'session': session, 'order': order, 'responsibilities': responsibilities, 'email': email, 'links': links.toMap()};
}

class EventItem {
  final String id, title, venue, organizer, description;
  final DateTime startAt;
  final String? coverUrl, registerUrl;
  const EventItem({required this.id, required this.title, required this.startAt, required this.venue, required this.organizer, required this.description, this.coverUrl, this.registerUrl});
  bool get isUpcoming => startAt.isAfter(DateTime.now().subtract(const Duration(hours: 4)));
  factory EventItem.fromMap(String id, Map<String, dynamic> m) => EventItem(id: id, title: '${m['title'] ?? ''}', startAt: _dt(m['startAt']), venue: '${m['venue'] ?? ''}', organizer: '${m['organizer'] ?? ''}', description: '${m['description'] ?? ''}', coverUrl: m['coverUrl'] as String?, registerUrl: m['registerUrl'] as String?);
  Map<String, dynamic> toMap() => {'title': title, 'startAt': Timestamp.fromDate(startAt), 'venue': venue, 'organizer': organizer, 'description': description, 'coverUrl': coverUrl, 'registerUrl': registerUrl};
}

class CalendarEntry {
  final String id, title;
  final DateTime date;
  final CalendarCategory category;
  final String? sourceUrl;
  const CalendarEntry({required this.id, required this.date, required this.title, required this.category, this.sourceUrl});
  factory CalendarEntry.fromMap(String id, Map<String, dynamic> m) => CalendarEntry(id: id, date: _dt(m['date']), title: '${m['title'] ?? ''}', category: CalendarCategory.parse(m['category'] as String?), sourceUrl: m['sourceUrl'] as String?);
  Map<String, dynamic> toMap() => {'date': Timestamp.fromDate(date), 'title': title, 'category': category.name, 'sourceUrl': sourceUrl};
}

class AchievementItem {
  final String id, title, people, description, submittedBy;
  final AchievementCategory category;
  final DateTime date;
  final String? imageUrl;
  final PostStatus status;
  final bool featured;
  const AchievementItem({required this.id, required this.title, required this.people, required this.category, required this.date, this.description = '', this.imageUrl, this.status = PostStatus.pending, this.featured = false, required this.submittedBy});
  factory AchievementItem.fromMap(String id, Map<String, dynamic> m) => AchievementItem(id: id, title: '${m['title'] ?? ''}', people: '${m['people'] ?? ''}', category: AchievementCategory.parse(m['category'] as String?), date: _dt(m['date']), description: '${m['description'] ?? ''}', imageUrl: m['imageUrl'] as String?, status: PostStatus.parse(m['status'] as String?), featured: (m['featured'] ?? false) as bool, submittedBy: '${m['submittedBy'] ?? ''}');
  Map<String, dynamic> toMap() => {'title': title, 'people': people, 'category': category.name, 'date': Timestamp.fromDate(date), 'description': description, 'imageUrl': imageUrl, 'status': status.key, 'featured': featured, 'submittedBy': submittedBy};
  AchievementItem copyWith({PostStatus? status, bool? featured}) => AchievementItem(id: id, title: title, people: people, category: category, date: date, description: description, imageUrl: imageUrl, status: status ?? this.status, featured: featured ?? this.featured, submittedBy: submittedBy);
}

class ComplaintItem {
  final String trackingCode, category, text, response;
  final ComplaintRoute route;
  final ComplaintStatus status;
  final DateTime createdAt, updatedAt;
  const ComplaintItem({required this.trackingCode, required this.route, required this.category, required this.text, this.status = ComplaintStatus.submitted, this.response = '', required this.createdAt, required this.updatedAt});
  bool get isClosed => status == ComplaintStatus.resolved || status == ComplaintStatus.dismissed;
  bool get isOverdue => !isClosed && DateTime.now().difference(createdAt).inDays >= 7;
  factory ComplaintItem.fromMap(String code, Map<String, dynamic> m) => ComplaintItem(trackingCode: code, route: m['route'] == 'advisor' ? ComplaintRoute.advisor : ComplaintRoute.society, category: '${m['category'] ?? 'Other'}', text: '${m['text'] ?? ''}', status: ComplaintStatus.parse(m['status'] as String?), response: '${m['response'] ?? ''}', createdAt: _dt(m['createdAt']), updatedAt: _dt(m['updatedAt']));
  ComplaintItem copyWith({ComplaintRoute? route, ComplaintStatus? status, String? response, DateTime? updatedAt}) => ComplaintItem(trackingCode: trackingCode, route: route ?? this.route, category: category, text: text, status: status ?? this.status, response: response ?? this.response, createdAt: createdAt, updatedAt: updatedAt ?? this.updatedAt);
}

class ReportItem {
  final String id, targetPath, targetPreview, reason;
  final DateTime createdAt;
  const ReportItem({required this.id, required this.targetPath, required this.targetPreview, required this.reason, required this.createdAt});
  factory ReportItem.fromMap(String id, Map<String, dynamic> m) => ReportItem(id: id, targetPath: '${m['targetPath'] ?? ''}', targetPreview: '${m['targetPreview'] ?? ''}', reason: '${m['reason'] ?? ''}', createdAt: _dt(m['createdAt']));
}

class MembershipPayment {
  final String trxId, uid, userName, regNo, method, senderNumber, status;
  final DateTime createdAt;
  const MembershipPayment({required this.trxId, required this.uid, required this.userName, required this.regNo, required this.method, required this.senderNumber, this.status = 'pending', required this.createdAt});
  factory MembershipPayment.fromMap(String id, Map<String, dynamic> m) => MembershipPayment(trxId: id, uid: '${m['uid'] ?? ''}', userName: '${m['userName'] ?? ''}', regNo: '${m['regNo'] ?? ''}', method: '${m['method'] ?? 'bKash'}', senderNumber: '${m['senderNumber'] ?? ''}', status: '${m['status'] ?? 'pending'}', createdAt: _dt(m['createdAt']));
  Map<String, dynamic> toMap() => {'uid': uid, 'userName': userName, 'regNo': regNo, 'method': method, 'senderNumber': senderNumber, 'status': status, 'createdAt': Timestamp.fromDate(createdAt)};
}

class NotificationItem {
  final String id, uid, text;
  final bool read;
  final DateTime createdAt;
  const NotificationItem({required this.id, required this.uid, required this.text, this.read = false, required this.createdAt});
  factory NotificationItem.fromMap(String id, Map<String, dynamic> m) => NotificationItem(id: id, uid: '${m['uid'] ?? ''}', text: '${m['text'] ?? ''}', read: (m['read'] ?? false) as bool, createdAt: _dt(m['createdAt']));
  NotificationItem copyWith({bool? read}) => NotificationItem(id: id, uid: uid, text: text, read: read ?? this.read, createdAt: createdAt);
}
