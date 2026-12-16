import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:sust_swe_society/core/network/api_client.dart';
import 'package:sust_swe_society/core/network/token_store.dart';
import 'package:sust_swe_society/core/providers/app_providers.dart';

class MockHttpResponse {
  final int statusCode;
  final Object? body;

  const MockHttpResponse(this.statusCode, [this.body]);
}

class _CallbackHttpAdapter implements HttpClientAdapter {
  final Future<MockHttpResponse> Function(RequestOptions options) handler;
  _CallbackHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final res = await handler(options);
    if (res.statusCode == 204) {
      return ResponseBody.fromString('', 204);
    }
    return ResponseBody.fromString(
      jsonEncode(res.body),
      res.statusCode,
      headers: const {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// In-memory stateful `/api/v1` HTTP mock server aligned with `server/openapi.yaml`
/// used exclusively by `test/`. Exercises the real `ApiClient` (interceptors,
/// `X-Step-Up`, 401 refresh) and real `ApiRepository` without network calls.
class MockApiServer {
  final InMemoryTokenStore tokenStore = InMemoryTokenStore();
  late final HttpClientAdapter adapter = _CallbackHttpAdapter(_handle);

  bool failNextGet = false;
  bool failNextMutation = false;
  String? failMessage;
  int stepUpCounter = 0;
  String? lastValidStepUpToken;
  String lastOtp = '123456';

  String? currentPersonId;
  String? primaryAdminPersonId;
  String? activeTermId;

  Map<String, dynamic> settings = {
    'studentEmailDomain': 'student.sust.edu',
    'studentDeptCode': '831',
    'minSessionYear': 2016,
    'rollMin': 1,
    'rollMax': 999,
    'facultyEmailDomain': 'sust.edu',
    'facultyDeptCodes': ['swe', 'iict', 'cse'],
    'membershipFeeBdt': 1000,
    'concernOverdueDays': 7,
    'updatedAt': DateTime.now().toIso8601String(),
  };

  final Map<String, Map<String, dynamic>> persons = {};
  final Map<String, Map<String, dynamic>> usersByEmail = {};
  final Map<String, String> passwordsByEmail = {};
  final List<Map<String, dynamic>> positions = [
    {
      'id': 'pos_gs',
      'slug': 'general_secretary',
      'title': 'General Secretary',
      'groupName': 'Leadership',
      'isGs': true,
      'allowMultiple': false,
      'sortOrder': 1,
      'defaultResponsibilities': ['Lead executive committee operations'],
    },
    {
      'id': 'pos_vp',
      'slug': 'vice_president',
      'title': 'Vice President',
      'groupName': 'Leadership',
      'isGs': false,
      'allowMultiple': false,
      'sortOrder': 2,
      'defaultResponsibilities': ['Coordinate events and teams'],
    },
    {
      'id': 'pos_sec',
      'slug': 'organizing_secretary',
      'title': 'Organizing Secretary',
      'groupName': 'Secretaries',
      'isGs': false,
      'allowMultiple': true,
      'sortOrder': 10,
      'defaultResponsibilities': ['Organize department events'],
    },
  ];
  final Map<String, Map<String, dynamic>> terms = {};
  final Map<String, List<Map<String, dynamic>>> termMembers = {};
  final Map<String, Map<String, dynamic>> memberships = {};
  final List<Map<String, dynamic>> membershipPayments = [];
  final List<Map<String, dynamic>> posts = [];
  final Map<String, List<Map<String, dynamic>>> commentsByPost = {};
  final List<Map<String, dynamic>> reports = [];
  final List<Map<String, dynamic>> connections = [];
  final List<Map<String, dynamic>> notifications = [];
  final List<Map<String, dynamic>> events = [];
  final List<Map<String, dynamic>> calendar = [];
  final List<Map<String, dynamic>> achievements = [];
  final List<Map<String, dynamic>> concerns = [];

  int _seq = 100;
  int _memberSeq = 1;
  String _nextId(String prefix) => '${prefix}_${++_seq}';

  MockApiServer({bool emptyDatabase = false}) {
    if (!emptyDatabase) {
      _populateInitialTestState();
    }
  }

  void _populateInitialTestState() {
    final nowIso = DateTime.now().toIso8601String();
    primaryAdminPersonId = 'p_gs';
    activeTermId = 'term_active';

    persons['p_gs'] = {
      'id': 'p_gs',
      'fullName': 'Shahin Ahmed',
      'kind': 'student',
      'email': '2021831001@student.sust.edu',
      'regNo': '2021831001',
      'session': '2021-22',
      'deptCode': null,
      'designation': '',
      'company': '',
      'jobRole': '',
      'location': '',
      'domain': '',
      'openToMentor': false,
      'bio': 'General Secretary of SUST SWE Society.',
      'skills': ['Flutter', 'TypeScript', 'PostgreSQL'],
      'links': {'github': 'https://github.com/shahin'},
      'photoUrl': '',
      'roles': ['admin'],
      'isPrimaryAdmin': true,
      'isCommitteeMember': true,
      'isPaidMember': true,
      'memberCode': 'SWE-2026-0001',
      'userStatus': 'active',
      'hasAccount': true,
      'createdAt': nowIso,
    };
    _registerAccount(
      personId: 'p_gs',
      email: '2021831001@student.sust.edu',
      password: 'Password123!',
      status: 'active',
      onboardingComplete: true,
    );

    persons['p_advisor'] = {
      'id': 'p_advisor',
      'fullName': 'Dr. Karim Uddin',
      'kind': 'faculty',
      'email': 'karim-swe@sust.edu',
      'regNo': null,
      'session': null,
      'deptCode': 'swe',
      'designation': 'Associate Professor',
      'company': '',
      'jobRole': '',
      'location': '',
      'domain': '',
      'openToMentor': false,
      'bio': 'Faculty Advisor.',
      'skills': ['Distributed Systems'],
      'links': <String, dynamic>{},
      'photoUrl': '',
      'roles': ['advisor'],
      'isPrimaryAdmin': false,
      'isCommitteeMember': false,
      'isPaidMember': false,
      'memberCode': null,
      'userStatus': 'active',
      'hasAccount': true,
      'createdAt': nowIso,
    };
    _registerAccount(
      personId: 'p_advisor',
      email: 'karim-swe@sust.edu',
      password: 'Password123!',
      status: 'active',
      onboardingComplete: true,
    );

    persons['p_mod'] = {
      'id': 'p_mod',
      'fullName': 'Rafi Hasan',
      'kind': 'student',
      'email': '2022831010@student.sust.edu',
      'regNo': '2022831010',
      'session': '2022-23',
      'deptCode': null,
      'designation': '',
      'company': '',
      'jobRole': '',
      'location': '',
      'domain': '',
      'openToMentor': false,
      'bio': 'Society moderator.',
      'skills': ['Kotlin'],
      'links': <String, dynamic>{},
      'photoUrl': '',
      'roles': ['moderator'],
      'isPrimaryAdmin': false,
      'isCommitteeMember': false,
      'isPaidMember': true,
      'memberCode': 'SWE-2026-0002',
      'userStatus': 'active',
      'hasAccount': true,
      'createdAt': nowIso,
    };
    _registerAccount(
      personId: 'p_mod',
      email: '2022831010@student.sust.edu',
      password: 'Password123!',
      status: 'active',
      onboardingComplete: true,
    );

    persons['p_student'] = {
      'id': 'p_student',
      'fullName': 'Nadia Islam',
      'kind': 'student',
      'email': '2023831015@student.sust.edu',
      'regNo': '2023831015',
      'session': '2023-24',
      'deptCode': null,
      'designation': '',
      'company': '',
      'jobRole': '',
      'location': '',
      'domain': '',
      'openToMentor': false,
      'bio': '',
      'skills': ['Dart'],
      'links': {'linkedin': 'https://www.linkedin.com/in/nadia'},
      'photoUrl': '',
      'roles': <String>[],
      'isPrimaryAdmin': false,
      'isCommitteeMember': false,
      'isPaidMember': false,
      'memberCode': null,
      'userStatus': 'active',
      'hasAccount': true,
      'createdAt': nowIso,
    };
    _registerAccount(
      personId: 'p_student',
      email: '2023831015@student.sust.edu',
      password: 'Password123!',
      status: 'active',
      onboardingComplete: true,
    );

    persons['p_alumni'] = {
      'id': 'p_alumni',
      'fullName': 'Sajid Hossain',
      'kind': 'alumni',
      'email': 'sajid.hossain@gmail.com',
      'regNo': '2018831020',
      'session': '2018-19',
      'deptCode': null,
      'designation': '',
      'company': 'Acme Tech',
      'jobRole': 'Staff Engineer',
      'location': 'Dhaka',
      'domain': 'Software',
      'openToMentor': true,
      'bio': 'Helping juniors break into systems engineering.',
      'skills': ['Go', 'PostgreSQL'],
      'links': {'github': 'https://github.com/sajid'},
      'photoUrl': '',
      'roles': <String>[],
      'isPrimaryAdmin': false,
      'isCommitteeMember': false,
      'isPaidMember': false,
      'memberCode': null,
      'userStatus': 'active',
      'hasAccount': true,
      'createdAt': nowIso,
    };
    _registerAccount(
      personId: 'p_alumni',
      email: 'sajid.hossain@gmail.com',
      password: 'Password123!',
      status: 'active',
      onboardingComplete: true,
    );

    terms['term_active'] = {
      'id': 'term_active',
      'name': 'Executive Committee 2025–26',
      'session': '2025-26',
      'status': 'active',
      'startsAt': '2025-07-01',
      'endsAt': '2026-06-30',
      'activatedAt': nowIso,
      'archivedAt': null,
      'createdAt': nowIso,
    };
    termMembers['term_active'] = [
      {
        'id': 'cm_gs',
        'termId': 'term_active',
        'personId': 'p_gs',
        'positionId': 'pos_gs',
        'positionSlug': 'general_secretary',
        'positionTitle': 'General Secretary',
        'groupName': 'Leadership',
        'isGs': true,
        'roleTitleOverride': null,
        'responsibilities': ['Lead executive committee operations'],
        'sortOrder': 1,
        'personName': 'Shahin Ahmed',
        'personKind': 'student',
        'personSession': '2021-22',
        'personPhotoUrl': '',
      },
    ];

    memberships['p_gs'] = {
      'id': 'mem_1',
      'personId': 'p_gs',
      'personName': 'Shahin Ahmed',
      'personRegNo': '2021831001',
      'personSession': '2021-22',
      'memberCode': 'SWE-2026-0001',
      'status': 'active',
      'paidUntil': null,
      'createdAt': nowIso,
      'updatedAt': nowIso,
    };
    _memberSeq = 2;

    posts.add({
      'id': 'post_1',
      'authorPersonId': 'p_gs',
      'authorName': 'Shahin Ahmed',
      'authorPhotoUrl': '',
      'asSociety': true,
      'text': 'Welcome to the SUST SWE Society v3 portal!',
      'linkUrl': null,
      'imageUrl': null,
      'status': 'live',
      'rejectReason': null,
      'pinned': true,
      'reactionCounts': {'like': 4, 'celebrate': 2, 'insightful': 1},
      'myReaction': null,
      'commentCount': 1,
      'createdAt':
          DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
      'updatedAt':
          DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
    });
    commentsByPost['post_1'] = [
      {
        'id': 'cmt_1',
        'postId': 'post_1',
        'authorPersonId': 'p_student',
        'authorName': 'Nadia Islam',
        'authorPhotoUrl': '',
        'parentId': null,
        'text': 'Excited to be here!',
        'createdAt': DateTime.now()
            .subtract(const Duration(hours: 1))
            .toIso8601String(),
      },
    ];

    events.add({
      'id': 'ev_1',
      'title': 'SUST SWE Hackathon 2026',
      'startAt': DateTime.now().add(const Duration(days: 5)).toIso8601String(),
      'endsAt': null,
      'venue': 'IICT Building, SUST',
      'organizer': 'SUST SWE Society',
      'description': 'Annual 24-hour software engineering hackathon.',
      'coverUrl': null,
      'registerUrl': null,
      'createdAt': nowIso,
      'updatedAt': nowIso,
    });

    calendar.add({
      'id': 'cal_1',
      'entryDate':
          DateTime.now().add(const Duration(days: 10)).toIso8601String().split('T').first,
      'title': 'Midterm Examinations Begin',
      'category': 'exam',
      'sourceUrl': 'https://www.sust.edu/d/swe',
      'createdAt': nowIso,
      'updatedAt': nowIso,
    });

    achievements.add({
      'id': 'ach_1',
      'title': 'Champion — NCPC 2025',
      'people': 'Team SUST_SWE',
      'category': 'contest',
      'achievedDate': DateTime.now()
          .subtract(const Duration(days: 30))
          .toIso8601String()
          .split('T')
          .first,
      'description': 'First place in national collegiate programming contest.',
      'imageUrl': null,
      'status': 'live',
      'featured': true,
      'submittedByPersonId': 'p_gs',
      'createdAt': nowIso,
      'updatedAt': nowIso,
    });

    notifications.add({
      'id': 'notif_1',
      'type': 'post_live',
      'title': 'Welcome to SUST SWE Society',
      'body': 'Your account is active.',
      'entityType': 'post',
      'entityId': 'post_1',
      'readAt': null,
      'createdAt': DateTime.now()
          .subtract(const Duration(minutes: 15))
          .toIso8601String(),
    });
  }

  void _registerAccount({
    required String personId,
    required String email,
    required String password,
    required String status,
    required bool onboardingComplete,
    bool emailVerified = true,
  }) {
    final lower = email.toLowerCase();
    usersByEmail[lower] = {
      'userId': 'u_$personId',
      'personId': personId,
      'email': lower,
      'status': status,
      'emailVerified': emailVerified,
      'onboardingComplete': onboardingComplete,
      'createdAt': DateTime.now().toIso8601String(),
    };
    passwordsByEmail[lower] = password;
  }

  Future<void> signInAs(String personId) async {
    currentPersonId = personId;
    await tokenStore.saveTokens(
      accessToken: 'access_$personId',
      refreshToken: 'refresh_$personId',
    );
  }

  Future<void> signOut() async {
    currentPersonId = null;
    await tokenStore.clear();
  }

  Map<String, dynamic> _buildSessionUser(String personId) {
    final p = persons[personId]!;
    final email = p['email'] as String?;
    final u = email != null ? usersByEmail[email.toLowerCase()] : null;
    final mem = memberships[personId];
    return {
      'userId': u?['userId'] ?? 'u_$personId',
      'personId': personId,
      'email': email ?? '',
      'kind': p['kind'],
      'status': u?['status'] ?? 'active',
      'emailVerified': u?['emailVerified'] ?? true,
      'onboardingComplete': u?['onboardingComplete'] ?? true,
      'roles': p['roles'] ?? const <String>[],
      'isPrimaryAdmin': personId == primaryAdminPersonId,
      'isCommitteeMember': p['isCommitteeMember'] ?? false,
      'isPaidMember':
          (mem != null && mem['status'] == 'active') ||
              (p['isCommitteeMember'] == true) ||
              (p['isPaidMember'] == true),
      'memberCode': mem?['memberCode'] ?? p['memberCode'],
      'fullName': p['fullName'],
      'regNo': p['regNo'],
      'session': p['session'],
      'deptCode': p['deptCode'],
      'designation': p['designation'] ?? '',
      'company': p['company'] ?? '',
      'jobRole': p['jobRole'] ?? '',
      'location': p['location'] ?? '',
      'domain': p['domain'] ?? '',
      'openToMentor': p['openToMentor'] ?? false,
      'bio': p['bio'] ?? '',
      'skills': p['skills'] ?? const <String>[],
      'links': p['links'] ?? const <String, dynamic>{},
      'photoUrl': p['photoUrl'] ?? '',
      'createdAt': u?['createdAt'] ?? p['createdAt'] ?? DateTime.now().toIso8601String(),
    };
  }

  Map<String, dynamic> _toPersonSummary(Map<String, dynamic> p) {
    final pid = p['id'] as String;
    final mem = memberships[pid];
    return {
      'id': pid,
      'fullName': p['fullName'],
      'kind': p['kind'],
      'regNo': p['regNo'],
      'session': p['session'],
      'deptCode': p['deptCode'],
      'designation': p['designation'] ?? '',
      'company': p['company'] ?? '',
      'jobRole': p['jobRole'] ?? '',
      'location': p['location'] ?? '',
      'domain': p['domain'] ?? '',
      'openToMentor': p['openToMentor'] ?? false,
      'bio': p['bio'] ?? '',
      'skills': p['skills'] ?? const <String>[],
      'photoUrl': p['photoUrl'] ?? '',
      'isCommitteeMember': p['isCommitteeMember'] ?? false,
      'isPaidMember':
          (mem != null && mem['status'] == 'active') ||
              (p['isCommitteeMember'] == true) ||
              (p['isPaidMember'] == true),
      'memberCode': mem?['memberCode'] ?? p['memberCode'],
      'roles': p['roles'] ?? const <String>[],
    };
  }

  Map<String, dynamic> _toAdminPerson(Map<String, dynamic> p) {
    return {
      ..._toPersonSummary(p),
      'email': p['email'],
      'hasAccount': p['hasAccount'] ?? false,
      'userStatus': p['userStatus'],
      'isPrimaryAdmin': p['id'] == primaryAdminPersonId,
      'createdAt': p['createdAt'] ?? DateTime.now().toIso8601String(),
    };
  }

  bool _callerHasRole(String? callerId, String role) {
    if (callerId == null) return false;
    final p = persons[callerId];
    if (p == null) return false;
    final roles = List<String>.from(p['roles'] as List? ?? const []);
    return roles.contains(role);
  }

  bool _isAdmin(String? callerId) =>
      callerId != null &&
      (callerId == primaryAdminPersonId || _callerHasRole(callerId, 'admin'));

  bool _isModOrAbove(String? callerId) =>
      _isAdmin(callerId) || _callerHasRole(callerId, 'moderator');

  List<Override> providerOverrides() => [
        tokenStoreProvider.overrideWithValue(tokenStore),
        apiClientProvider.overrideWith((ref) {
          return ApiClient(
            baseUrl: 'http://localhost:4000',
            tokenStore: tokenStore,
            dio: Dio()..httpClientAdapter = adapter,
            onSessionExpired: () {
              ref.read(authProvider.notifier).handleSessionExpired();
            },
          );
        }),
      ];

  Map<String, dynamic> _readBody(RequestOptions options) {
    final d = options.data;
    if (d is Map<String, dynamic>) return d;
    if (d is Map) return d.map((k, v) => MapEntry(k.toString(), v));
    if (d is String && d.isNotEmpty) {
      final decoded = jsonDecode(d);
      if (decoded is Map<String, dynamic>) return decoded;
    }
    return const {};
  }

  String? _callerPersonId(RequestOptions options) {
    final auth = options.headers['Authorization'] as String?;
    if (auth == null || !auth.startsWith('Bearer ')) return null;
    final token = auth.substring('Bearer '.length);
    if (token.startsWith('access_')) {
      return token.substring('access_'.length);
    }
    return currentPersonId;
  }

  Future<MockHttpResponse> _handle(RequestOptions options) async {
    final method = options.method.toUpperCase();
    final path = options.path;
    final query = options.queryParameters;

    if (method == 'GET' && failNextGet) {
      failNextGet = false;
      return MockHttpResponse(
        503,
        {
          'code': 'network_error',
          'message': failMessage ?? 'Service unavailable.',
        },
      );
    }
    if (method != 'GET' && failNextMutation) {
      failNextMutation = false;
      return MockHttpResponse(
        503,
        {
          'code': 'network_error',
          'message':
              failMessage ?? 'Cannot reach server. Check your connection.',
        },
      );
    }

    final body = _readBody(options);
    final callerId = _callerPersonId(options);

    // ---- PLATFORM ----
    if (method == 'GET' && path == '/api/v1/healthz') {
      return MockHttpResponse(200, {
        'status': 'ok',
        'timestamp': DateTime.now().toIso8601String(),
      });
    }
    if (method == 'GET' && path == '/api/v1/readyz') {
      return MockHttpResponse(200, {
        'status': 'ready',
        'database': 'ok',
        'timestamp': DateTime.now().toIso8601String(),
      });
    }
    if (method == 'GET' && path == '/api/v1/settings/public') {
      return MockHttpResponse(200, settings);
    }
    if (method == 'PUT' && path == '/api/v1/settings/identity') {
      if (callerId != primaryAdminPersonId) {
        return const MockHttpResponse(
          403,
          {'code': 'forbidden', 'message': 'Primary admin required.'},
        );
      }
      if (options.headers['X-Step-Up'] == null) {
        return const MockHttpResponse(
          403,
          {'code': 'step_up_required', 'message': 'Step-up required.'},
        );
      }
      settings = {
        ...settings,
        ...body,
        'updatedAt': DateTime.now().toIso8601String(),
      };
      return MockHttpResponse(200, settings);
    }

    // ---- AUTH ----
    if (method == 'POST' && path == '/api/v1/auth/identify') {
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      final existing = usersByEmail[email];
      if (existing != null) {
        if (existing['status'] == 'suspended') {
          return const MockHttpResponse(
            403,
            {'code': 'account_suspended', 'message': 'Account suspended.'},
          );
        }
        if (existing['emailVerified'] != true) {
          final p = persons[existing['personId']]!;
          return MockHttpResponse(200, {
            'action': 'resend_otp',
            'kind': p['kind'],
            'email': email,
            'cooldownSecRemaining': 0,
          });
        }
        final p = persons[existing['personId']]!;
        return MockHttpResponse(200, {
          'action': 'login',
          'kind': p['kind'],
          'email': email,
        });
      }
      final classified = _classifyEmail(email);
      if (classified == null) {
        return const MockHttpResponse(
          422,
          {'code': 'invalid_email', 'message': 'Invalid institutional email.'},
        );
      }
      return MockHttpResponse(200, {
        'action': 'signup',
        'kind': classified['kind'],
        'email': email,
        'derived': classified['derived'],
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/signup') {
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      final password = body['password'] as String? ?? '';
      final fullName = (body['fullName'] as String? ?? '').trim();
      if (usersByEmail.containsKey(email)) {
        return const MockHttpResponse(
          409,
          {'code': 'account_exists', 'message': 'Account already exists.'},
        );
      }
      final classified = _classifyEmail(email);
      if (classified == null) {
        return const MockHttpResponse(
          422,
          {'code': 'invalid_email', 'message': 'Invalid email.'},
        );
      }
      final derived = classified['derived'] as Map<String, dynamic>;
      String? matchedId;
      for (final entry in persons.entries) {
        final p = entry.value;
        if (p['email'] == email ||
            (derived['regNo'] != null && p['regNo'] == derived['regNo'])) {
          matchedId = entry.key;
          p['email'] = email;
          p['hasAccount'] = true;
          p['userStatus'] = 'unverified';
          break;
        }
      }
      final personId = matchedId ?? _nextId('p');
      if (matchedId == null) {
        persons[personId] = {
          'id': personId,
          'fullName': fullName,
          'kind': classified['kind'],
          'email': email,
          'regNo': derived['regNo'],
          'session': derived['session'],
          'deptCode': derived['deptCode'],
          'designation': '',
          'company': '',
          'jobRole': '',
          'location': '',
          'domain': '',
          'openToMentor': false,
          'bio': '',
          'roles': <String>[],
          'links': <String, dynamic>{},
          'skills': <String>[],
          'photoUrl': '',
          'isCommitteeMember': false,
          'isPaidMember': false,
          'memberCode': null,
          'hasAccount': true,
          'userStatus': 'unverified',
          'createdAt': DateTime.now().toIso8601String(),
        };
      }
      _registerAccount(
        personId: personId,
        email: email,
        password: password,
        status: 'unverified',
        onboardingComplete: false,
        emailVerified: false,
      );
      final userRow = usersByEmail[email]!;
      return MockHttpResponse(201, {
        'userId': userRow['userId'],
        'personId': personId,
        'email': email,
        'kind': classified['kind'],
        'status': 'unverified',
        'emailVerified': false,
        'message': 'Verification code sent.',
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/verify-otp') {
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      final otp = (body['otp'] as String? ?? '').trim();
      final user = usersByEmail[email];
      if (user == null || otp != lastOtp) {
        return const MockHttpResponse(
          400,
          {'code': 'invalid_otp', 'message': 'Invalid verification code.'},
        );
      }
      final personId = user['personId'] as String;
      final person = persons[personId]!;
      user['emailVerified'] = true;
      user['status'] =
          person['kind'] == 'alumni' ? 'pending_approval' : 'active';
      person['userStatus'] = user['status'];
      currentPersonId = personId;
      return MockHttpResponse(200, {
        'accessToken': 'access_$personId',
        'refreshToken': 'refresh_$personId',
        'expiresInSec': 900,
        'user': _buildSessionUser(personId),
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/resend-otp') {
      return const MockHttpResponse(200, {
        'sent': true,
        'cooldownSec': 60,
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/login') {
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      final password = body['password'] as String? ?? '';
      final user = usersByEmail[email];
      if (user == null || passwordsByEmail[email] != password) {
        return const MockHttpResponse(
          401,
          {
            'code': 'invalid_credentials',
            'message': 'Invalid email or password.',
          },
        );
      }
      final personId = user['personId'] as String;
      currentPersonId = personId;
      return MockHttpResponse(200, {
        'accessToken': 'access_$personId',
        'refreshToken': 'refresh_$personId',
        'expiresInSec': 900,
        'user': _buildSessionUser(personId),
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/refresh') {
      final rt = body['refreshToken'] as String? ?? '';
      if (!rt.startsWith('refresh_')) {
        return const MockHttpResponse(
          401,
          {'code': 'invalid_refresh_token', 'message': 'Invalid refresh token.'},
        );
      }
      final pid = rt.substring('refresh_'.length);
      if (!persons.containsKey(pid)) {
        return const MockHttpResponse(
          401,
          {'code': 'invalid_refresh_token', 'message': 'Invalid refresh token.'},
        );
      }
      return MockHttpResponse(200, {
        'accessToken': 'access_$pid',
        'refreshToken': 'refresh_$pid',
        'expiresInSec': 900,
        'user': _buildSessionUser(pid),
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/logout') {
      currentPersonId = null;
      return const MockHttpResponse(204);
    }

    if (method == 'POST' && path == '/api/v1/auth/forgot-password') {
      return const MockHttpResponse(200, {
        'message': 'If that email exists, a reset code has been sent.',
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/reset-password') {
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      final otp = (body['otp'] as String? ?? '').trim();
      final newPass = body['newPassword'] as String? ?? '';
      if (otp != lastOtp || !usersByEmail.containsKey(email)) {
        return const MockHttpResponse(
          400,
          {'code': 'invalid_otp', 'message': 'Invalid reset code.'},
        );
      }
      passwordsByEmail[email] = newPass;
      return const MockHttpResponse(200, {
        'message': 'Password reset successfully.',
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/step-up') {
      if (callerId == null) {
        return const MockHttpResponse(
          401,
          {'code': 'unauthorized', 'message': 'Unauthorized.'},
        );
      }
      final person = persons[callerId]!;
      final email = (person['email'] as String).toLowerCase();
      if (passwordsByEmail[email] != body['password']) {
        return const MockHttpResponse(
          401,
          {
            'code': 'invalid_credentials',
            'message': 'Incorrect password.',
          },
        );
      }
      lastValidStepUpToken = 'stepup_${++stepUpCounter}';
      return MockHttpResponse(200, {
        'stepUpToken': lastValidStepUpToken,
        'expiresInSec': 300,
      });
    }

    if (method == 'POST' && path == '/api/v1/auth/change-password') {
      if (callerId == null) {
        return const MockHttpResponse(
          401,
          {'code': 'unauthorized', 'message': 'Unauthorized.'},
        );
      }
      final person = persons[callerId]!;
      final email = (person['email'] as String).toLowerCase();
      if (passwordsByEmail[email] != body['currentPassword']) {
        return const MockHttpResponse(
          401,
          {
            'code': 'invalid_credentials',
            'message': 'Current password is incorrect.',
          },
        );
      }
      passwordsByEmail[email] = body['newPassword'] as String;
      currentPersonId = null;
      return const MockHttpResponse(200, {
        'message': 'Password updated. Please sign in again.',
      });
    }

    if (method == 'GET' && path == '/api/v1/auth/me') {
      if (callerId == null || !persons.containsKey(callerId)) {
        return const MockHttpResponse(
          401,
          {'code': 'unauthorized', 'message': 'Session expired.'},
        );
      }
      return MockHttpResponse(200, _buildSessionUser(callerId));
    }

    if (method == 'PUT' && path == '/api/v1/auth/onboarding') {
      if (callerId == null) {
        return const MockHttpResponse(
          401,
          {'code': 'unauthorized', 'message': 'Unauthorized.'},
        );
      }
      final p = persons[callerId]!;
      final kind = p['kind'] as String;
      final err = _validateKindFields(kind, body);
      if (err != null) {
        return MockHttpResponse(
          422,
          {'code': 'invalid_fields_for_kind', 'message': err},
        );
      }
      p.addAll(body);
      final u = usersByEmail[(p['email'] as String).toLowerCase()]!;
      u['onboardingComplete'] = true;
      return MockHttpResponse(200, _buildSessionUser(callerId));
    }

    if (method == 'PATCH' && path == '/api/v1/auth/me') {
      if (callerId == null) {
        return const MockHttpResponse(
          401,
          {'code': 'unauthorized', 'message': 'Unauthorized.'},
        );
      }
      final p = persons[callerId]!;
      final kind = p['kind'] as String;
      final err = _validateKindFields(kind, body);
      if (err != null) {
        return MockHttpResponse(
          422,
          {'code': 'invalid_fields_for_kind', 'message': err},
        );
      }
      p.addAll(body);
      return MockHttpResponse(200, _buildSessionUser(callerId));
    }

    // ---- DIRECTORY & PERSONS ----
    if (method == 'GET' && path == '/api/v1/directory/members') {
      final q = (query['q'] as String? ?? '').toLowerCase();
      final sessionFilter = query['session'] as String?;
      final list = persons.values
          .where((p) => p['kind'] == 'student' && p['userStatus'] == 'active')
          .where((p) =>
              sessionFilter == null || p['session'] == sessionFilter)
          .where((p) =>
              q.isEmpty ||
              (p['fullName'] as String).toLowerCase().contains(q) ||
              ((p['regNo'] as String?) ?? '').contains(q) ||
              ((p['session'] as String?) ?? '').toLowerCase().contains(q))
          .map(_toPersonSummary)
          .toList();
      return MockHttpResponse(200, {
        'items': list,
        'nextCursor': null,
        'hasMore': false,
      });
    }

    if (method == 'GET' && path == '/api/v1/directory/alumni') {
      final q = (query['q'] as String? ?? '').toLowerCase();
      final domain = query['domain'] as String?;
      final openToMentor = query['openToMentor'];
      final list = persons.values
          .where((p) => p['kind'] == 'alumni' && p['userStatus'] == 'active')
          .where((p) =>
              q.isEmpty || (p['fullName'] as String).toLowerCase().contains(q))
          .where((p) => domain == null || p['domain'] == domain)
          .where(
            (p) =>
                openToMentor == null ||
                p['openToMentor'] ==
                    (openToMentor == true || openToMentor == 'true'),
          )
          .map(_toPersonSummary)
          .toList();
      return MockHttpResponse(200, {
        'items': list,
        'nextCursor': null,
        'hasMore': false,
      });
    }

    if (method == 'GET' && path == '/api/v1/directory/faculty') {
      final deptCode = query['deptCode'] as String?;
      final list = persons.values
          .where((p) => p['kind'] == 'faculty' && p['userStatus'] == 'active')
          .where((p) => deptCode == null || p['deptCode'] == deptCode)
          .map(_toPersonSummary)
          .toList();
      return MockHttpResponse(200, {
        'items': list,
        'nextCursor': null,
        'hasMore': false,
      });
    }

    if (method == 'GET' && path.startsWith('/api/v1/directory/people/')) {
      final personId = path.split('/').last;
      final p = persons[personId];
      if (p == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Person not found.'},
        );
      }
      final summary = _toPersonSummary(p);
      final isSelf = callerId == personId;
      final isCommittee = p['isCommitteeMember'] == true;
      Map<String, dynamic>? connMatch;
      if (callerId != null && !isSelf) {
        for (final c in connections) {
          if ((c['fromPersonId'] == callerId && c['toPersonId'] == personId) ||
              (c['toPersonId'] == callerId && c['fromPersonId'] == personId)) {
            connMatch = c;
            break;
          }
        }
      }
      final isConnected = connMatch?['status'] == 'accepted';
      return MockHttpResponse(200, {
        ...summary,
        'links': (isSelf || isConnected || isCommittee)
            ? (p['links'] ?? const <String, dynamic>{})
            : <String, dynamic>{},
        'connectionStatus': connMatch?['status'],
        'connectionPairId': connMatch?['pairId'],
      });
    }

    if (method == 'GET' && path == '/api/v1/persons') {
      final pendingOnly = query['pendingApproval'] == true ||
          query['pendingApproval'] == 'true';
      if (pendingOnly) {
        if (!_isModOrAbove(callerId)) {
          return const MockHttpResponse(
            403,
            {'code': 'forbidden', 'message': 'Moderator access required.'},
          );
        }
      } else if (!_isAdmin(callerId)) {
        return const MockHttpResponse(
          403,
          {'code': 'forbidden', 'message': 'Admin access required.'},
        );
      }

      final q = (query['q'] as String? ?? '').toLowerCase();
      final kind = query['kind'] as String?;
      final role = query['role'] as String?;
      final list = persons.values
          .where((p) => kind == null || p['kind'] == kind)
          .where(
            (p) => !pendingOnly || p['userStatus'] == 'pending_approval',
          )
          .where((p) {
            if (role == null || role.isEmpty) return true;
            final roles = (p['roles'] as List?) ?? const [];
            if (role == 'admin' && p['id'] == primaryAdminPersonId) return true;
            return roles.contains(role);
          })
          .where((p) =>
              q.isEmpty ||
              (p['fullName'] as String).toLowerCase().contains(q) ||
              ((p['email'] as String?) ?? '').toLowerCase().contains(q) ||
              ((p['regNo'] as String?) ?? '').contains(q))
          .map(_toAdminPerson)
          .toList();
      return MockHttpResponse(200, {
        'items': list,
        'nextCursor': null,
        'hasMore': false,
      });
    }

    if (method == 'POST' && path == '/api/v1/persons') {
      final id = _nextId('p');
      final p = {
        'id': id,
        'email': null,
        'regNo': null,
        'session': null,
        'deptCode': null,
        'designation': '',
        'company': '',
        'jobRole': '',
        'location': '',
        'domain': '',
        'openToMentor': false,
        'bio': '',
        'photoUrl': '',
        'roles': <String>[],
        'links': <String, dynamic>{},
        'skills': <String>[],
        'isCommitteeMember': false,
        'isPaidMember': false,
        'memberCode': null,
        'hasAccount': false,
        'userStatus': null,
        'createdAt': DateTime.now().toIso8601String(),
        ...body,
      };
      persons[id] = p;
      return MockHttpResponse(201, _toAdminPerson(p));
    }

    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/persons/[^/]+$').hasMatch(path)) {
      final personId = path.split('/').last;
      final p = persons[personId];
      if (p == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Person not found.'},
        );
      }
      p.addAll(body);
      return MockHttpResponse(200, _toAdminPerson(p));
    }

    if (method == 'POST' && path.startsWith('/api/v1/persons/import')) {
      final dryRun = query['dryRun'] == true || query['dryRun'] == 'true';
      final csv = (body['csv'] as String? ?? '').trim();
      final lines = csv.split('\n').where((l) => l.trim().isNotEmpty).toList();
      final dataRows = lines.length > 1 ? lines.sublist(1) : const <String>[];
      int created = 0;
      final previewRows = <Map<String, dynamic>>[];
      for (int i = 0; i < dataRows.length; i++) {
        final cols = dataRows[i].split(',');
        if (cols.length >= 2) {
          final fullName = cols[0].trim();
          final kind = cols[1].trim();
          final email = cols.length > 2 && cols[2].trim().isNotEmpty
              ? cols[2].trim()
              : null;
          final regNo = cols.length > 3 && cols[3].trim().isNotEmpty
              ? cols[3].trim()
              : null;
          final session = cols.length > 4 && cols[4].trim().isNotEmpty
              ? cols[4].trim()
              : null;
          previewRows.add({
            'row': i + 2,
            'fullName': fullName,
            'kind': kind,
            'email': email,
            'regNo': regNo,
            'action': 'create',
          });
          if (!dryRun) {
            final id = _nextId('p');
            persons[id] = {
              'id': id,
              'fullName': fullName,
              'kind': kind,
              'email': email,
              'regNo': regNo,
              'session': session,
              'deptCode': cols.length > 5 && cols[5].trim().isNotEmpty
                  ? cols[5].trim()
                  : null,
              'designation': cols.length > 6 ? cols[6].trim() : '',
              'company': '',
              'jobRole': '',
              'location': '',
              'domain': '',
              'openToMentor': false,
              'bio': '',
              'photoUrl': '',
              'roles': <String>[],
              'links': <String, dynamic>{},
              'skills': <String>[],
              'hasAccount': false,
              'userStatus': null,
              'createdAt': DateTime.now().toIso8601String(),
            };
            created++;
          }
        }
      }
      return MockHttpResponse(200, {
        'dryRun': dryRun,
        'totalRows': dataRows.length,
        'validRows': dataRows.length,
        'errorCount': 0,
        'createdCount': created,
        'skippedCount': 0,
        'errors': <Map<String, dynamic>>[],
        'preview': previewRows,
      });
    }

    if (method == 'POST' &&
        RegExp(r'^/api/v1/persons/[^/]+/approve$').hasMatch(path)) {
      final personId = path.split('/')[4];
      final p = persons[personId];
      if (p == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Person not found.'},
        );
      }
      final approved = body['approved'] == true;
      p['userStatus'] = approved ? 'active' : 'suspended';
      final email = (p['email'] as String?)?.toLowerCase();
      if (email != null && usersByEmail.containsKey(email)) {
        usersByEmail[email]!['status'] = p['userStatus'];
      }
      return MockHttpResponse(200, _toAdminPerson(p));
    }

    if (method == 'POST' &&
        RegExp(r'^/api/v1/persons/[^/]+/roles$').hasMatch(path)) {
      final personId = path.split('/')[4];
      final role = body['role'] as String;
      if ((role == 'admin' || role == 'advisor') &&
          (callerId != primaryAdminPersonId ||
              options.headers['X-Step-Up'] == null)) {
        return const MockHttpResponse(
          403,
          {'code': 'forbidden', 'message': 'GS + X-Step-Up required.'},
        );
      }
      final p = persons[personId]!;
      if (role == 'advisor' && p['kind'] != 'faculty') {
        return const MockHttpResponse(
          422,
          {'code': 'advisor_requires_faculty', 'message': 'Faculty required.'},
        );
      }
      final roles = List<String>.from(p['roles'] as List? ?? const []);
      if (!roles.contains(role)) roles.add(role);
      p['roles'] = roles;
      return MockHttpResponse(200, _toAdminPerson(p));
    }

    if (method == 'DELETE' &&
        RegExp(r'^/api/v1/persons/[^/]+/roles/[^/]+$').hasMatch(path)) {
      final parts = path.split('/');
      final personId = parts[4];
      final role = parts[6];
      if ((role == 'admin' || role == 'advisor') &&
          (callerId != primaryAdminPersonId ||
              options.headers['X-Step-Up'] == null)) {
        return const MockHttpResponse(
          403,
          {'code': 'forbidden', 'message': 'GS + X-Step-Up required.'},
        );
      }
      if (role == 'admin' && personId == primaryAdminPersonId) {
        return const MockHttpResponse(
          409,
          {
            'code': 'cannot_remove_primary_admin',
            'message': 'Cannot remove primary admin role.',
          },
        );
      }
      final p = persons[personId]!;
      final roles = List<String>.from(p['roles'] as List? ?? const []);
      roles.remove(role);
      p['roles'] = roles;
      return MockHttpResponse(200, _toAdminPerson(p));
    }

    // ---- COMMITTEE & HANDOVER ----
    if (method == 'GET' && path == '/api/v1/committee/positions') {
      return MockHttpResponse(200, positions);
    }
    if (method == 'GET' && path == '/api/v1/committee/active') {
      final term = activeTermId != null ? terms[activeTermId] : null;
      if (term == null) {
        return const MockHttpResponse(200, null);
      }
      return MockHttpResponse(200, {
        ...term,
        'members': termMembers[activeTermId] ?? const [],
      });
    }
    if (method == 'GET' && path == '/api/v1/committee/terms') {
      return MockHttpResponse(200, terms.values.toList());
    }
    if (method == 'POST' && path == '/api/v1/committee/terms') {
      final id = _nextId('term');
      final t = {
        'id': id,
        'name': body['name'],
        'session': body['session'],
        'status': body['status'],
        'startsAt': body['startsAt'],
        'endsAt': body['endsAt'],
        'activatedAt': null,
        'archivedAt': body['status'] == 'archived'
            ? DateTime.now().toIso8601String()
            : null,
        'createdAt': DateTime.now().toIso8601String(),
      };
      terms[id] = t;
      termMembers[id] = [];
      return MockHttpResponse(201, t);
    }
    if (method == 'GET' &&
        RegExp(r'^/api/v1/committee/terms/[^/]+$').hasMatch(path)) {
      final termId = path.split('/').last;
      final t = terms[termId];
      if (t == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Term not found.'},
        );
      }
      return MockHttpResponse(200, {
        ...t,
        'members': termMembers[termId] ?? const [],
      });
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/committee/terms/[^/]+$').hasMatch(path)) {
      final termId = path.split('/').last;
      final t = terms[termId];
      if (t == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Term not found.'},
        );
      }
      t.addAll(body);
      return MockHttpResponse(200, t);
    }
    if (method == 'PUT' &&
        RegExp(r'^/api/v1/committee/terms/[^/]+/members$').hasMatch(path)) {
      final termId = path.split('/')[4];
      final t = terms[termId];
      if (t == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Term not found.'},
        );
      }
      final raw = (body['members'] as List? ?? const []);
      final built = <Map<String, dynamic>>[];
      for (final m in raw) {
        final map = m as Map<String, dynamic>;
        final person = persons[map['personId']]!;
        final pos = positions.firstWhere((e) => e['id'] == map['positionId']);
        built.add({
          'id': _nextId('cm'),
          'termId': termId,
          'personId': person['id'],
          'positionId': pos['id'],
          'positionSlug': pos['slug'],
          'positionTitle': pos['title'],
          'groupName': pos['groupName'],
          'isGs': pos['isGs'],
          'roleTitleOverride': map['roleTitleOverride'],
          'responsibilities': map['responsibilities'] ?? const <String>[],
          'sortOrder': map['sortOrder'] ?? pos['sortOrder'],
          'personName': person['fullName'],
          'personKind': person['kind'],
          'personSession': person['session'],
          'personPhotoUrl': person['photoUrl'] ?? '',
        });
      }
      termMembers[termId] = built;
      return MockHttpResponse(200, {
        ...t,
        'members': built,
      });
    }
    if (method == 'POST' &&
        RegExp(r'^/api/v1/committee/terms/[^/]+/activate$').hasMatch(path)) {
      final termId = path.split('/')[4];
      if (callerId != primaryAdminPersonId) {
        return const MockHttpResponse(
          403,
          {'code': 'forbidden', 'message': 'Primary admin required.'},
        );
      }
      if (options.headers['X-Step-Up'] == null) {
        return const MockHttpResponse(
          403,
          {'code': 'step_up_required', 'message': 'Step-up required.'},
        );
      }
      final gsPersonId = body['gsPersonId'] as String;
      final keepOutgoing = body['keepOutgoingAsAdmin'] == true;
      final gsPerson = persons[gsPersonId];
      if (gsPerson == null || gsPerson['hasAccount'] != true) {
        return const MockHttpResponse(
          422,
          {
            'code': 'gs_needs_account',
            'message': 'Incoming GS does not have an active verified account.',
          },
        );
      }
      if (activeTermId != null && terms.containsKey(activeTermId)) {
        terms[activeTermId]!['status'] = 'archived';
        terms[activeTermId]!['archivedAt'] = DateTime.now().toIso8601String();
      }
      terms[termId]!['status'] = 'active';
      terms[termId]!['activatedAt'] = DateTime.now().toIso8601String();
      activeTermId = termId;

      final outgoingId = primaryAdminPersonId;
      if (outgoingId != null && outgoingId != gsPersonId && !keepOutgoing) {
        final oldRoles =
            List<String>.from(persons[outgoingId]!['roles'] as List? ?? const []);
        oldRoles.remove('admin');
        persons[outgoingId]!['roles'] = oldRoles;
        persons[outgoingId]!['isPrimaryAdmin'] = false;
      }
      final newRoles =
          List<String>.from(gsPerson['roles'] as List? ?? const []);
      if (!newRoles.contains('admin')) newRoles.add('admin');
      gsPerson['roles'] = newRoles;
      gsPerson['isPrimaryAdmin'] = true;
      primaryAdminPersonId = gsPersonId;

      return MockHttpResponse(200, {
        'term': terms[termId],
        'transferId': _nextId('tr'),
        'primaryAdminPersonId': primaryAdminPersonId,
        'outgoingPersonId': outgoingId,
        'keepOutgoingAsAdmin': keepOutgoing,
      });
    }

    // ---- MEMBERSHIPS ----
    if (method == 'GET' && path == '/api/v1/memberships/me') {
      final mem = callerId != null ? memberships[callerId] : null;
      final isCommittee = callerId != null &&
          persons[callerId]?['isCommitteeMember'] == true;
      final payments = callerId == null
          ? const <Map<String, dynamic>>[]
          : membershipPayments
              .where((p) => p['personId'] == callerId)
              .toList();
      return MockHttpResponse(200, {
        'isPaidMember':
            (mem != null && mem['status'] == 'active') || isCommittee,
        'source': mem != null
            ? 'membership'
            : (isCommittee ? 'committee' : 'none'),
        'membership': mem,
        'payments': payments,
      });
    }
    if (method == 'GET' && path == '/api/v1/memberships') {
      final q = (query['q'] as String? ?? '').toLowerCase();
      final status = query['status'] as String?;
      final list = memberships.values
          .where((m) => status == null || m['status'] == status)
          .where((m) =>
              q.isEmpty ||
              (m['personName'] as String).toLowerCase().contains(q) ||
              (m['memberCode'] as String).toLowerCase().contains(q) ||
              ((m['personRegNo'] as String?) ?? '').contains(q))
          .toList();
      return MockHttpResponse(200, {
        'items': list,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'POST' && path == '/api/v1/memberships') {
      final pid = body['personId'] as String;
      final person = persons[pid];
      if (person == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Person not found.'},
        );
      }
      final nowIso = DateTime.now().toIso8601String();
      final existing = memberships[pid];
      final memId = existing?['id'] as String? ?? _nextId('mem');
      final code = existing?['memberCode'] as String? ??
          'SWE-2026-${(++_memberSeq).toString().padLeft(4, '0')}';
      final mem = {
        'id': memId,
        'personId': pid,
        'personName': person['fullName'],
        'personRegNo': person['regNo'],
        'personSession': person['session'],
        'memberCode': code,
        'status': 'active',
        'paidUntil': body['paidUntil'],
        'createdAt': existing?['createdAt'] ?? nowIso,
        'updatedAt': nowIso,
      };
      memberships[pid] = mem;
      person['isPaidMember'] = true;
      person['memberCode'] = code;
      final payment = {
        'id': _nextId('pay'),
        'membershipId': memId,
        'personId': pid,
        'amountBdt': body['amountBdt'] ?? 1000,
        'paymentMethod': body['paymentMethod'] ?? 'cash',
        'reference': body['reference'] ?? '',
        'paidAt': nowIso,
      };
      membershipPayments.add(payment);
      return MockHttpResponse(201, {'membership': mem, 'payment': payment});
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/memberships/[^/]+$').hasMatch(path)) {
      final memId = path.split('/').last;
      final match = memberships.values.where((m) => m['id'] == memId).firstOrNull;
      if (match == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Membership not found.'},
        );
      }
      if (body['status'] != null) match['status'] = body['status'];
      if (body.containsKey('paidUntil')) match['paidUntil'] = body['paidUntil'];
      match['updatedAt'] = DateTime.now().toIso8601String();
      return MockHttpResponse(200, match);
    }

    // ---- POSTS, COMMENTS & REPORTS ----
    if (method == 'GET' && path == '/api/v1/posts') {
      final filter = query['filter'] as String? ?? 'all';
      final live = posts.where((p) => p['status'] == 'live').where((p) {
        if (filter == 'society') return p['asSociety'] == true;
        if (filter == 'students') return p['asSociety'] != true;
        return true;
      }).toList();
      return MockHttpResponse(200, {
        'items': live,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'GET' && path == '/api/v1/posts/mine') {
      final mine =
          posts.where((p) => p['authorPersonId'] == callerId).toList();
      return MockHttpResponse(200, {
        'items': mine,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'GET' && path == '/api/v1/posts/pending') {
      final pending = posts.where((p) => p['status'] == 'pending').toList();
      return MockHttpResponse(200, {
        'items': pending,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'POST' && path == '/api/v1/posts') {
      final p = persons[callerId]!;
      final asSociety = body['asSociety'] == true;
      final nowIso = DateTime.now().toIso8601String();
      final post = {
        'id': _nextId('post'),
        'authorPersonId': callerId,
        'authorName': p['fullName'],
        'authorPhotoUrl': p['photoUrl'] ?? '',
        'asSociety': asSociety,
        'text': body['text'],
        'linkUrl': body['linkUrl'],
        'imageUrl': body['imageUrl'],
        'status': asSociety ? 'live' : 'pending',
        'rejectReason': null,
        'pinned': false,
        'reactionCounts': {'like': 0, 'celebrate': 0, 'insightful': 0},
        'myReaction': null,
        'commentCount': 0,
        'createdAt': nowIso,
        'updatedAt': nowIso,
      };
      posts.insert(0, post);
      return MockHttpResponse(201, post);
    }
    if (method == 'GET' &&
        RegExp(r'^/api/v1/posts/[^/]+$').hasMatch(path)) {
      final postId = path.split('/').last;
      final post = posts.where((p) => p['id'] == postId).firstOrNull;
      if (post == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Post not found.'},
        );
      }
      return MockHttpResponse(200, post);
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/posts/[^/]+$').hasMatch(path)) {
      final postId = path.split('/').last;
      final post = posts.where((p) => p['id'] == postId).firstOrNull;
      if (post == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Post not found.'},
        );
      }
      post.addAll(body);
      post['updatedAt'] = DateTime.now().toIso8601String();
      return MockHttpResponse(200, post);
    }
    if (method == 'DELETE' &&
        RegExp(r'^/api/v1/posts/[^/]+$').hasMatch(path)) {
      final postId = path.split('/').last;
      posts.removeWhere((p) => p['id'] == postId);
      commentsByPost.remove(postId);
      return const MockHttpResponse(204);
    }
    if (method == 'PUT' &&
        RegExp(r'^/api/v1/posts/[^/]+/reactions$').hasMatch(path)) {
      final postId = path.split('/')[4];
      final post = posts.where((p) => p['id'] == postId).firstOrNull;
      if (post == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Post not found.'},
        );
      }
      final type = body['type'] as String?;
      final counts = Map<String, dynamic>.from(post['reactionCounts'] as Map);
      final prev = post['myReaction'] as String?;
      if (prev != null) {
        final cur = (counts[prev] as int?) ?? 1;
        counts[prev] = cur > 0 ? cur - 1 : 0;
      }
      if (type == null) {
        post['myReaction'] = null;
      } else {
        counts[type] = ((counts[type] as int?) ?? 0) + 1;
        post['myReaction'] = type;
      }
      post['reactionCounts'] = counts;
      return MockHttpResponse(200, post);
    }
    if (method == 'GET' &&
        RegExp(r'^/api/v1/posts/[^/]+/comments$').hasMatch(path)) {
      final postId = path.split('/')[4];
      return MockHttpResponse(200, {
        'items': commentsByPost[postId] ?? const [],
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'POST' &&
        RegExp(r'^/api/v1/posts/[^/]+/comments$').hasMatch(path)) {
      final postId = path.split('/')[4];
      final p = persons[callerId]!;
      final c = {
        'id': _nextId('cmt'),
        'postId': postId,
        'authorPersonId': callerId,
        'authorName': p['fullName'],
        'authorPhotoUrl': p['photoUrl'] ?? '',
        'parentId': body['parentId'],
        'text': body['text'],
        'createdAt': DateTime.now().toIso8601String(),
      };
      commentsByPost.putIfAbsent(postId, () => []).add(c);
      final post = posts.where((e) => e['id'] == postId).firstOrNull;
      if (post != null) {
        post['commentCount'] = ((post['commentCount'] as int?) ?? 0) + 1;
      }
      return MockHttpResponse(201, c);
    }
    if (method == 'DELETE' &&
        RegExp(r'^/api/v1/posts/[^/]+/comments/[^/]+$').hasMatch(path)) {
      final parts = path.split('/');
      final postId = parts[4];
      final commentId = parts[6];
      commentsByPost[postId]?.removeWhere((c) => c['id'] == commentId);
      return const MockHttpResponse(204);
    }
    if (method == 'GET' && path == '/api/v1/reports') {
      return MockHttpResponse(200, {
        'items': reports,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'POST' && path == '/api/v1/reports') {
      final nowIso = DateTime.now().toIso8601String();
      final r = {
        'id': _nextId('rep'),
        ...body,
        'targetPreview': 'Reported item',
        'status': 'open',
        'createdAt': nowIso,
        'updatedAt': nowIso,
      };
      reports.add(r);
      return MockHttpResponse(201, r);
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/reports/[^/]+$').hasMatch(path)) {
      final reportId = path.split('/').last;
      final r = reports.where((e) => e['id'] == reportId).firstOrNull;
      if (r == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Report not found.'},
        );
      }
      r['status'] = body['status'];
      r['updatedAt'] = DateTime.now().toIso8601String();
      return MockHttpResponse(200, r);
    }

    // ---- CONNECTIONS & NOTIFICATIONS ----
    if (method == 'GET' && path == '/api/v1/connections') {
      final statusFilter = query['status'] as String?;
      final mine = connections
          .where((c) =>
              c['fromPersonId'] == callerId || c['toPersonId'] == callerId)
          .where((c) => statusFilter == null || c['status'] == statusFilter)
          .map((c) {
        final otherId =
            c['fromPersonId'] == callerId ? c['toPersonId'] : c['fromPersonId'];
        return {
          ...c,
          'otherPerson': _toPersonSummary(persons[otherId]!),
        };
      }).toList();
      return MockHttpResponse(200, mine);
    }
    if (method == 'POST' && path == '/api/v1/connections') {
      final toId = body['toPersonId'] as String;
      final ids = [callerId!, toId]..sort();
      final pairId = '${ids[0]}_${ids[1]}';
      final nowIso = DateTime.now().toIso8601String();
      final conn = {
        'pairId': pairId,
        'fromPersonId': callerId,
        'toPersonId': toId,
        'status': 'pending',
        'createdAt': nowIso,
        'updatedAt': nowIso,
      };
      connections.add(conn);
      return MockHttpResponse(201, {
        ...conn,
        'otherPerson': _toPersonSummary(persons[toId]!),
      });
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/connections/[^/]+/accept$').hasMatch(path)) {
      final pairId = path.split('/')[4];
      final conn = connections.firstWhere((c) => c['pairId'] == pairId);
      conn['status'] = 'accepted';
      conn['updatedAt'] = DateTime.now().toIso8601String();
      final otherId =
          conn['fromPersonId'] == callerId ? conn['toPersonId'] : conn['fromPersonId'];
      return MockHttpResponse(200, {
        ...conn,
        'otherPerson': _toPersonSummary(persons[otherId]!),
      });
    }
    if (method == 'DELETE' &&
        RegExp(r'^/api/v1/connections/[^/]+$').hasMatch(path)) {
      final pairId = path.split('/').last;
      connections.removeWhere((c) => c['pairId'] == pairId);
      return const MockHttpResponse(204);
    }
    if (method == 'GET' && path == '/api/v1/notifications') {
      final unread = notifications.where((n) => n['readAt'] == null).length;
      return MockHttpResponse(200, {
        'items': notifications,
        'nextCursor': null,
        'hasMore': false,
        'unreadCount': unread,
      });
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/notifications/[^/]+/read$').hasMatch(path)) {
      final id = path.split('/')[4];
      final n = notifications.where((e) => e['id'] == id).firstOrNull;
      if (n == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Notification not found.'},
        );
      }
      n['readAt'] = DateTime.now().toIso8601String();
      return MockHttpResponse(200, n);
    }
    if (method == 'POST' && path == '/api/v1/notifications/read-all') {
      int updated = 0;
      for (final n in notifications) {
        if (n['readAt'] == null) {
          n['readAt'] = DateTime.now().toIso8601String();
          updated++;
        }
      }
      return MockHttpResponse(200, {'updatedCount': updated});
    }

    // ---- EVENTS, CALENDAR, ACHIEVEMENTS ----
    if (method == 'GET' && path == '/api/v1/events') {
      return MockHttpResponse(200, {
        'items': events,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'POST' && path == '/api/v1/events') {
      final nowIso = DateTime.now().toIso8601String();
      final ev = {
        'id': _nextId('ev'),
        'venue': '',
        'organizer': 'SUST SWE Society',
        'description': '',
        'coverUrl': null,
        'registerUrl': null,
        'endsAt': null,
        'createdAt': nowIso,
        'updatedAt': nowIso,
        ...body,
      };
      events.insert(0, ev);
      return MockHttpResponse(201, ev);
    }
    if (method == 'GET' &&
        RegExp(r'^/api/v1/events/[^/]+$').hasMatch(path)) {
      final id = path.split('/').last;
      final ev = events.where((e) => e['id'] == id).firstOrNull;
      if (ev == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Event not found.'},
        );
      }
      return MockHttpResponse(200, ev);
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/events/[^/]+$').hasMatch(path)) {
      final id = path.split('/').last;
      final ev = events.where((e) => e['id'] == id).firstOrNull;
      if (ev == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Event not found.'},
        );
      }
      ev.addAll(body);
      ev['updatedAt'] = DateTime.now().toIso8601String();
      return MockHttpResponse(200, ev);
    }
    if (method == 'DELETE' &&
        RegExp(r'^/api/v1/events/[^/]+$').hasMatch(path)) {
      final id = path.split('/').last;
      events.removeWhere((e) => e['id'] == id);
      return const MockHttpResponse(204);
    }
    if (method == 'GET' && path == '/api/v1/calendar') {
      return MockHttpResponse(200, {
        'items': calendar,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'POST' && path == '/api/v1/calendar') {
      final nowIso = DateTime.now().toIso8601String();
      final entry = {
        'id': _nextId('cal'),
        'sourceUrl': null,
        'createdAt': nowIso,
        'updatedAt': nowIso,
        ...body,
      };
      calendar.add(entry);
      return MockHttpResponse(201, entry);
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/calendar/[^/]+$').hasMatch(path)) {
      final id = path.split('/').last;
      final entry = calendar.where((e) => e['id'] == id).firstOrNull;
      if (entry == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Calendar entry not found.'},
        );
      }
      entry.addAll(body);
      entry['updatedAt'] = DateTime.now().toIso8601String();
      return MockHttpResponse(200, entry);
    }
    if (method == 'DELETE' &&
        RegExp(r'^/api/v1/calendar/[^/]+$').hasMatch(path)) {
      final id = path.split('/').last;
      calendar.removeWhere((e) => e['id'] == id);
      return const MockHttpResponse(204);
    }
    if (method == 'GET' && path == '/api/v1/achievements') {
      final cat = query['category'] as String?;
      final live = achievements
          .where((a) => a['status'] == 'live')
          .where((a) => cat == null || a['category'] == cat)
          .toList();
      return MockHttpResponse(200, {
        'items': live,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'GET' && path == '/api/v1/achievements/pending') {
      final pending =
          achievements.where((a) => a['status'] == 'pending').toList();
      return MockHttpResponse(200, {
        'items': pending,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'POST' && path == '/api/v1/achievements') {
      final nowIso = DateTime.now().toIso8601String();
      final ach = {
        'id': _nextId('ach'),
        'description': '',
        'imageUrl': null,
        ...body,
        'status': _isModOrAbove(callerId) ? 'live' : 'pending',
        'featured': false,
        'submittedByPersonId': callerId,
        'createdAt': nowIso,
        'updatedAt': nowIso,
      };
      achievements.add(ach);
      return MockHttpResponse(201, ach);
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/achievements/[^/]+$').hasMatch(path)) {
      final id = path.split('/').last;
      final ach = achievements.where((a) => a['id'] == id).firstOrNull;
      if (ach == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Achievement not found.'},
        );
      }
      if (body['featured'] == true) {
        for (final other in achievements) {
          other['featured'] = false;
        }
      }
      ach.addAll(body);
      ach['updatedAt'] = DateTime.now().toIso8601String();
      return MockHttpResponse(200, ach);
    }
    if (method == 'DELETE' &&
        RegExp(r'^/api/v1/achievements/[^/]+$').hasMatch(path)) {
      final id = path.split('/').last;
      achievements.removeWhere((a) => a['id'] == id);
      return const MockHttpResponse(204);
    }

    // ---- CONCERNS (OVIJOG — STRICTLY ANONYMOUS) ----
    if (method == 'POST' && path == '/api/v1/concerns') {
      const code = 'SWE-7K4P-92QX';
      final nowIso = DateTime.now().toIso8601String();
      final concern = {
        'id': _nextId('con'),
        'trackingCode': code,
        'trackingHint': 'SWE-****-92QX',
        'route': body['route'],
        'category': body['category'],
        'text': body['text'],
        'status': 'submitted',
        'isOverdue': false,
        'escalatedAt': null,
        'replies': <Map<String, dynamic>>[],
        'createdAt': nowIso,
        'updatedAt': nowIso,
      };
      concerns.add(concern);
      return MockHttpResponse(201, {
        'trackingCode': code,
        'trackingHint': 'SWE-****-92QX',
        'route': body['route'],
        'category': body['category'],
        'status': 'submitted',
        'createdAt': nowIso,
      });
    }
    if (method == 'GET' && path.startsWith('/api/v1/concerns/track/')) {
      final code = Uri.decodeComponent(path.split('/').last).toUpperCase();
      final c = concerns.where((e) => e['trackingCode'] == code).firstOrNull;
      if (c == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Concern not found.'},
        );
      }
      return MockHttpResponse(200, {
        'trackingHint': c['trackingHint'],
        'route': c['route'],
        'category': c['category'],
        'status': c['status'],
        'isOverdue': c['isOverdue'],
        'replies': c['replies'],
        'createdAt': c['createdAt'],
        'updatedAt': c['updatedAt'],
      });
    }
    if (method == 'GET' && path == '/api/v1/concerns') {
      final isAdvisor = _callerHasRole(callerId, 'advisor');
      final routeFilter = query['route'] as String?;
      if (routeFilter == 'advisor' && !isAdvisor) {
        return const MockHttpResponse(
          403,
          {'code': 'forbidden', 'message': 'Advisor access required.'},
        );
      }
      final list = concerns.where((c) {
        if (!isAdvisor && c['route'] != 'society') return false;
        if (routeFilter != null && c['route'] != routeFilter) return false;
        return true;
      }).map((c) {
        return Map<String, dynamic>.from(c)..remove('trackingCode');
      }).toList();
      return MockHttpResponse(200, {
        'items': list,
        'nextCursor': null,
        'hasMore': false,
      });
    }
    if (method == 'PATCH' &&
        RegExp(r'^/api/v1/concerns/[^/]+$').hasMatch(path)) {
      final id = path.split('/').last;
      final c = concerns.where((e) => e['id'] == id).firstOrNull;
      if (c == null) {
        return const MockHttpResponse(
          404,
          {'code': 'not_found', 'message': 'Concern not found.'},
        );
      }
      if (body['status'] != null) c['status'] = body['status'];
      if (body['route'] != null) {
        c['route'] = body['route'];
        if (body['route'] == 'advisor') {
          c['escalatedAt'] = DateTime.now().toIso8601String();
        }
      }
      if (body['replyMessage'] != null) {
        final replies = List<Map<String, dynamic>>.from(c['replies'] as List);
        replies.add({
          'id': _nextId('rep'),
          'handlerRoleLabel': _callerHasRole(callerId, 'advisor')
              ? 'Faculty Advisor'
              : 'General Secretary',
          'message': body['replyMessage'],
          'createdAt': DateTime.now().toIso8601String(),
        });
        c['replies'] = replies;
      }
      c['updatedAt'] = DateTime.now().toIso8601String();
      final masked = Map<String, dynamic>.from(c)..remove('trackingCode');
      return MockHttpResponse(200, masked);
    }

    return MockHttpResponse(
      404,
      {'code': 'not_found', 'message': 'Mock route not found: $method $path'},
    );
  }

  Map<String, dynamic>? _classifyEmail(String email) {
    final studentMatch =
        RegExp(r'^(\d{4})(831)(\d{3})@student\.sust\.edu$').firstMatch(email);
    if (email.endsWith('@student.sust.edu')) {
      if (studentMatch == null) return null;
      final year = int.parse(studentMatch.group(1)!);
      final roll = int.parse(studentMatch.group(3)!);
      if (year < 2016 || year > DateTime.now().year || roll < 1 || roll > 999) {
        return null;
      }
      return {
        'kind': 'student',
        'derived': {
          'regNo': '${studentMatch.group(1)}831${studentMatch.group(3)}',
          'session': '$year-${((year + 1) % 100).toString().padLeft(2, '0')}',
        },
      };
    }
    final facultyMatch =
        RegExp(r'^[a-z][a-z0-9._-]{1,39}-(swe|iict|cse)@sust\.edu$')
            .firstMatch(email);
    if (email.endsWith('@sust.edu')) {
      if (facultyMatch == null) return null;
      return {
        'kind': 'faculty',
        'derived': {'deptCode': facultyMatch.group(1)},
      };
    }
    if (!RegExp(r'^[a-z0-9._-]+@[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(email)) {
      return null;
    }
    return {'kind': 'alumni', 'derived': <String, dynamic>{}};
  }

  String? _validateKindFields(String kind, Map<String, dynamic> body) {
    const forbiddenByKind = {
      'student': {
        'deptCode',
        'designation',
        'company',
        'jobRole',
        'location',
        'domain',
        'openToMentor',
      },
      'faculty': {
        'regNo',
        'session',
        'company',
        'jobRole',
        'location',
        'domain',
        'openToMentor',
      },
      'alumni': {'deptCode', 'designation'},
    };
    final forbidden = forbiddenByKind[kind] ?? const <String>{};
    for (final k in body.keys) {
      if (forbidden.contains(k)) {
        return 'Field "$k" is not allowed for $kind.';
      }
    }
    return null;
  }
}
