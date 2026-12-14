import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../models/models.dart';
import 'app_repository.dart';

/// Production REST API repository backed by Node.js + Express + PostgreSQL.
/// Zero mock responses: all data reads and writes persist in PostgreSQL.
class ApiRepository implements AppRepository {
  final String baseUrl;
  final HttpClient _client = HttpClient();
  final _userController = StreamController<AppUser?>.broadcast();
  final _refreshTick = StreamController<int>.broadcast();
  final Map<String, ReactionType?> _myReactionsCache = {};

  String? _accessToken;
  String? _refreshToken;
  AppUser? _apiUser;
  String? lastDemoResetCode;
  bool _initialized = false;
  int _tick = 0;

  ApiRepository({required this.baseUrl}) {
    _client.connectionTimeout = const Duration(seconds: 10);
  }

  @override
  bool get isDemoMode => false;

  @override
  AppUser? get currentUser => _apiUser;

  void _notifyDataChanged() {
    _tick++;
    if (!_refreshTick.isClosed) _refreshTick.add(_tick);
  }

  Stream<T> _liveQuery<T>(Future<T> Function() fetch) async* {
    yield await fetch();
    await for (final _ in _refreshTick.stream) {
      if (_apiUser == null) continue;
      try {
        yield await fetch();
      } catch (_) {}
    }
  }

  File _sessionFile() {
    final dir = Directory('${Directory.systemTemp.path}/sust_swe_society');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}/session.json');
  }

  Future<void> _saveTokens(String accessToken, String refreshToken) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    try {
      await _sessionFile().writeAsString(
        jsonEncode({
          'accessToken': accessToken,
          'refreshToken': refreshToken,
        }),
        flush: true,
      );
    } catch (_) {}
  }

  Future<void> _clearTokens() async {
    _accessToken = null;
    _refreshToken = null;
    _myReactionsCache.clear();
    try {
      final file = _sessionFile();
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<void> _restoreSession() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final file = _sessionFile();
      if (!await file.exists()) return;
      final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _accessToken = raw['accessToken'] as String?;
      _refreshToken = raw['refreshToken'] as String?;
      if (_accessToken == null && _refreshToken == null) return;
      final res = await _request('GET', '/api/users/me', authenticated: true);
      _setApiUser(_parseUser(res['user'] as Map<String, dynamic>));
    } catch (_) {
      await _clearTokens();
      _setApiUser(null);
    }
  }

  void _setApiUser(AppUser? user) {
    _apiUser = user;
    if (!_userController.isClosed) _userController.add(user);
    _notifyDataChanged();
  }

  AppUser _parseUser(Map<String, dynamic> map) {
    final lastSignInRaw = map['lastSignInAt'] as String?;
    return AppUser.fromMap(
      map,
      emailVerified: (map['emailVerified'] ?? false) as bool,
      authProvider: (map['authProvider'] ?? 'password') as String,
      lastSignInAt:
          lastSignInRaw != null ? DateTime.tryParse(lastSignInRaw) : null,
    );
  }

  PostItem _parsePost(Map<String, dynamic> map) {
    final id = (map['id'] ?? '') as String;
    final myR = map['myReaction'] as String?;
    _myReactionsCache[id] = switch (myR) {
      'like' => ReactionType.like,
      'celebrate' => ReactionType.celebrate,
      'insightful' => ReactionType.insightful,
      _ => null,
    };
    return PostItem.fromMap(id, map);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool authenticated = false,
    bool retried = false,
  }) async {
    final uri = Uri.parse('${baseUrl.replaceAll(RegExp(r'/$'), '')}$path');
    final HttpClientResponse res;
    try {
      final req = await _client.openUrl(method, uri);
      req.headers.contentType = ContentType.json;
      if (authenticated && _accessToken != null) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_accessToken');
      }
      if (body != null) {
        req.write(jsonEncode(body));
      }
      res = await req.close().timeout(const Duration(seconds: 15));
    } on SocketException {
      throw AuthFailure(
        'network-error',
        'Cannot reach server at $baseUrl. Make sure the backend is running.',
      );
    } on TimeoutException {
      throw AuthFailure(
        'timeout',
        'Server at $baseUrl timed out. Make sure the backend is running.',
      );
    } on HttpException catch (e) {
      throw AuthFailure('http-error', 'Connection error: ${e.message}');
    }
    final rawText = await res.transform(utf8.decoder).join();
    Map<String, dynamic> data = {};
    if (rawText.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawText);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {}
    }

    if (res.statusCode == 401 &&
        authenticated &&
        !retried &&
        _refreshToken != null) {
      final refreshed = await _tryRefreshToken();
      if (refreshed) {
        return _request(
          method,
          path,
          body: body,
          authenticated: true,
          retried: true,
        );
      }
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AuthFailure(
        (data['code'] ?? 'api-error') as String,
        (data['message'] ?? 'Request failed (${res.statusCode}).') as String,
      );
    }
    return data;
  }

  Future<bool> _tryRefreshToken() async {
    final rt = _refreshToken;
    if (rt == null) return false;
    try {
      final data = await _request(
        'POST',
        '/api/auth/refresh',
        body: {'refreshToken': rt},
      );
      await _saveTokens(
        data['accessToken'] as String,
        data['refreshToken'] as String,
      );
      if (data['user'] is Map<String, dynamic>) {
        _setApiUser(_parseUser(data['user'] as Map<String, dynamic>));
      }
      return true;
    } catch (_) {
      await _clearTokens();
      _setApiUser(null);
      return false;
    }
  }

  // ==================== AUTH & PROFILE ====================

  @override
  Stream<AppUser?> watchCurrentUser() async* {
    await _restoreSession();
    yield _apiUser;
    yield* _userController.stream;
  }

  @override
  Future<AppUser?> signInWithGoogle({bool asAlumni = false}) async {
    throw const AuthFailure(
      'google-not-configured',
      'Use email & password sign-in with the PostgreSQL backend.',
    );
  }

  @override
  Future<AppUser?> registerWithEmailPassword({
    required String name,
    required String email,
    required String password,
    required UserType type,
  }) async {
    final data = await _request(
      'POST',
      '/api/auth/register',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'type': type.name,
      },
    );
    await _saveTokens(
      data['accessToken'] as String,
      data['refreshToken'] as String,
    );
    final user = _parseUser(data['user'] as Map<String, dynamic>);
    _setApiUser(user);
    return user;
  }

  @override
  Future<AppUser?> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    final data = await _request(
      'POST',
      '/api/auth/login',
      body: {'email': email.trim(), 'password': password},
    );
    await _saveTokens(
      data['accessToken'] as String,
      data['refreshToken'] as String,
    );
    final user = _parseUser(data['user'] as Map<String, dynamic>);
    _setApiUser(user);
    return user;
  }

  @override
  Future<void> sendEmailVerification() async {
    await _request('POST', '/api/auth/resend-verification', authenticated: true);
  }

  @override
  Future<bool> reloadAndCheckEmailVerified() async {
    final data = await _request(
      'POST',
      '/api/auth/verify-email-confirm',
      authenticated: true,
    );
    final user = _parseUser(data['user'] as Map<String, dynamic>);
    _setApiUser(user);
    return user.emailVerified;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    final data = await _request(
      'POST',
      '/api/auth/forgot-password',
      body: {'email': email.trim()},
    );
    lastDemoResetCode = data['demoResetCode'] as String?;
  }

  @override
  Future<void> confirmPasswordReset({
    required String code,
    required String newPassword,
  }) async {
    await _request(
      'POST',
      '/api/auth/reset-password',
      body: {'code': code.trim(), 'newPassword': newPassword},
    );
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final data = await _request(
      'POST',
      '/api/auth/change-password',
      authenticated: true,
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
    if (data['accessToken'] is String && data['refreshToken'] is String) {
      await _saveTokens(
        data['accessToken'] as String,
        data['refreshToken'] as String,
      );
    }
  }

  @override
  Future<void> refreshSession() async {
    final ok = await _tryRefreshToken();
    if (!ok) {
      throw const AuthFailure('session-expired', 'Please sign in again.');
    }
  }

  @override
  Future<void> signOut() async {
    final rt = _refreshToken;
    if (rt != null) {
      try {
        await _request('POST', '/api/auth/logout', body: {'refreshToken': rt});
      } catch (_) {}
    }
    await _clearTokens();
    _setApiUser(null);
  }

  @override
  Future<void> completeOnboarding(AppUser updatedUser) async {
    final data = await _request(
      'PUT',
      '/api/users/me/onboarding',
      authenticated: true,
      body: updatedUser.toMap(),
    );
    _setApiUser(_parseUser(data['user'] as Map<String, dynamic>));
  }

  @override
  Future<void> updateMyProfile(AppUser updatedUser) async {
    final data = await _request(
      'PATCH',
      '/api/users/me',
      authenticated: true,
      body: updatedUser.toMap(),
    );
    _setApiUser(_parseUser(data['user'] as Map<String, dynamic>));
  }

  @override
  Future<void> switchDemoRole(
    UserRole role, {
    bool? isMember,
    UserType? type,
  }) async {}

  // ==================== USERS DIRECTORY ====================

  @override
  Stream<List<AppUser>> watchAllUsers() => _liveQuery(() async {
        final path = (_apiUser?.isModeratorOrAbove ?? false)
            ? '/api/admin/users'
            : '/api/users';
        final data = await _request('GET', path, authenticated: true);
        final list = (data['users'] as List? ?? const []);
        return list
            .map((e) => _parseUser(e as Map<String, dynamic>))
            .toList();
      });

  @override
  Future<AppUser?> getUserById(String uid) async {
    try {
      final data =
          await _request('GET', '/api/users/$uid', authenticated: true);
      return _parseUser(data['user'] as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  // ==================== FEED, REACTIONS, COMMENTS ====================

  @override
  Stream<List<PostItem>> watchLivePosts({int limit = 20}) => _liveQuery(() async {
        final data = await _request(
          'GET',
          '/api/posts?limit=$limit',
          authenticated: true,
        );
        return (data['posts'] as List? ?? const [])
            .map((e) => _parsePost(e as Map<String, dynamic>))
            .toList();
      });

  @override
  Stream<List<PostItem>> watchMyPosts(String uid) => _liveQuery(() async {
        final data =
            await _request('GET', '/api/posts/mine', authenticated: true);
        return (data['posts'] as List? ?? const [])
            .map((e) => _parsePost(e as Map<String, dynamic>))
            .toList();
      });

  @override
  Stream<List<PostItem>> watchPendingPosts() => _liveQuery(() async {
        final data =
            await _request('GET', '/api/posts/pending', authenticated: true);
        return (data['posts'] as List? ?? const [])
            .map((e) => _parsePost(e as Map<String, dynamic>))
            .toList();
      });

  @override
  Stream<PostItem?> watchPost(String postId) => _liveQuery(() async {
        try {
          final data = await _request(
            'GET',
            '/api/posts/$postId',
            authenticated: true,
          );
          return _parsePost(data['post'] as Map<String, dynamic>);
        } catch (_) {
          return null;
        }
      });

  @override
  Future<void> createPost({
    required AppUser author,
    required String text,
    required bool asSociety,
    String? linkUrl,
    String? imageUrl,
  }) async {
    await _request(
      'POST',
      '/api/posts',
      authenticated: true,
      body: {
        'text': text.trim(),
        'asSociety': asSociety,
        'linkUrl': linkUrl,
        'imageUrl': imageUrl,
      },
    );
    _notifyDataChanged();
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
    await _request(
      'PATCH',
      '/api/posts/$postId',
      authenticated: true,
      body: {
        'status': statusStr,
        'rejectReason': ?rejectReason,
        'pinned': ?pinned,
      },
    );
    _notifyDataChanged();
  }

  @override
  Future<void> deletePost(String postId) async {
    await _request('DELETE', '/api/posts/$postId', authenticated: true);
    _notifyDataChanged();
  }

  @override
  Stream<ReactionType?> watchMyReaction(String postId, String uid) async* {
    yield _myReactionsCache[postId];
    await for (final _ in _refreshTick.stream) {
      yield _myReactionsCache[postId];
    }
  }

  @override
  Future<void> toggleReaction(
    String postId,
    String uid,
    ReactionType type,
  ) async {
    final data = await _request(
      'PUT',
      '/api/posts/$postId/reactions',
      authenticated: true,
      body: {'type': type.name},
    );
    if (data['post'] is Map<String, dynamic>) {
      _parsePost(data['post'] as Map<String, dynamic>);
    }
    _notifyDataChanged();
  }

  @override
  Stream<List<CommentItem>> watchComments(String postId) => _liveQuery(() async {
        final data = await _request(
          'GET',
          '/api/posts/$postId/comments',
          authenticated: true,
        );
        return (data['comments'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return CommentItem.fromMap((m['id'] ?? '') as String, m);
            })
            .toList();
      });

  @override
  Future<void> addComment({
    required String postId,
    required AppUser author,
    required String text,
    String? parentId,
  }) async {
    await _request(
      'POST',
      '/api/posts/$postId/comments',
      authenticated: true,
      body: {'text': text.trim(), 'parentId': parentId},
    );
    _notifyDataChanged();
  }

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    await _request(
      'DELETE',
      '/api/posts/$postId/comments/$commentId',
      authenticated: true,
    );
    _notifyDataChanged();
  }

  // ==================== CONNECTIONS ====================

  @override
  Stream<List<ConnectionRecord>> watchMyConnections(String uid) =>
      _liveQuery(() async {
        final data =
            await _request('GET', '/api/connections', authenticated: true);
        return (data['connections'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return ConnectionRecord.fromMap((m['id'] ?? '') as String, m);
            })
            .toList();
      });

  @override
  Future<void> sendConnectionRequest(String fromUid, String toUid) async {
    await _request(
      'POST',
      '/api/connections',
      authenticated: true,
      body: {'toUid': toUid},
    );
    _notifyDataChanged();
  }

  @override
  Future<void> acceptConnectionRequest(String pairId) async {
    await _request(
      'PATCH',
      '/api/connections/$pairId/accept',
      authenticated: true,
    );
    _notifyDataChanged();
  }

  @override
  Future<void> removeConnection(String pairId) async {
    await _request('DELETE', '/api/connections/$pairId', authenticated: true);
    _notifyDataChanged();
  }

  // ==================== COMMITTEE ====================

  @override
  Stream<List<CommitteeMember>> watchCommittee() => _liveQuery(() async {
        final data =
            await _request('GET', '/api/committee', authenticated: true);
        return (data['committee'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return CommitteeMember.fromMap((m['id'] ?? '') as String, m);
            })
            .toList();
      });

  @override
  Future<void> saveCommitteeMember(CommitteeMember member) async {
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(member.id);
    if (isUuid) {
      await _request(
        'PUT',
        '/api/committee/${member.id}',
        authenticated: true,
        body: member.toMap(),
      );
    } else {
      await _request(
        'POST',
        '/api/committee',
        authenticated: true,
        body: member.toMap(),
      );
    }
    _notifyDataChanged();
  }

  @override
  Future<void> deleteCommitteeMember(String id) async {
    await _request('DELETE', '/api/committee/$id', authenticated: true);
    _notifyDataChanged();
  }

  // ==================== EVENTS ====================

  @override
  Stream<List<EventItem>> watchEvents() => _liveQuery(() async {
        final data = await _request('GET', '/api/events', authenticated: true);
        return (data['events'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return EventItem.fromMap((m['id'] ?? '') as String, m);
            })
            .toList();
      });

  @override
  Future<void> createEvent(EventItem event) async {
    await _request(
      'POST',
      '/api/events',
      authenticated: true,
      body: {
        'title': event.title,
        'startAt': event.startAt.toIso8601String(),
        'venue': event.venue,
        'organizer': event.organizer,
        'description': event.description,
        'coverUrl': event.coverUrl,
        'registerUrl': event.registerUrl,
      },
    );
    _notifyDataChanged();
  }

  @override
  Future<void> deleteEvent(String id) async {
    await _request('DELETE', '/api/events/$id', authenticated: true);
    _notifyDataChanged();
  }

  // ==================== ACADEMIC CALENDAR ====================

  @override
  Stream<List<CalendarEntry>> watchCalendar() => _liveQuery(() async {
        final data =
            await _request('GET', '/api/calendar', authenticated: true);
        return (data['entries'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return CalendarEntry.fromMap((m['id'] ?? '') as String, m);
            })
            .toList();
      });

  @override
  Future<void> createCalendarEntry(CalendarEntry entry) async {
    await _request(
      'POST',
      '/api/calendar',
      authenticated: true,
      body: {
        'date': entry.date.toIso8601String(),
        'title': entry.title,
        'category': entry.category.name,
        'sourceUrl': entry.sourceUrl,
      },
    );
    _notifyDataChanged();
  }

  @override
  Future<void> deleteCalendarEntry(String id) async {
    await _request('DELETE', '/api/calendar/$id', authenticated: true);
    _notifyDataChanged();
  }

  // ==================== ACHIEVEMENTS ====================

  @override
  Stream<List<AchievementItem>> watchLiveAchievements() => _liveQuery(() async {
        final data =
            await _request('GET', '/api/achievements', authenticated: true);
        return (data['achievements'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return AchievementItem.fromMap((m['id'] ?? '') as String, m);
            })
            .toList();
      });

  @override
  Stream<List<AchievementItem>> watchPendingAchievements() =>
      _liveQuery(() async {
        final data = await _request(
          'GET',
          '/api/achievements/pending',
          authenticated: true,
        );
        return (data['achievements'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return AchievementItem.fromMap((m['id'] ?? '') as String, m);
            })
            .toList();
      });

  @override
  Future<void> submitAchievement(AchievementItem item) async {
    await _request(
      'POST',
      '/api/achievements',
      authenticated: true,
      body: {
        'title': item.title,
        'people': item.people,
        'category': item.category.name,
        'date': item.date.toIso8601String(),
        'description': item.description,
        'imageUrl': item.imageUrl,
      },
    );
    _notifyDataChanged();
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
    await _request(
      'PATCH',
      '/api/achievements/$id',
      authenticated: true,
      body: {
        'status': statusStr,
        'featured': ?featured,
      },
    );
    _notifyDataChanged();
  }

  // ==================== ANONYMOUS COMPLAINTS ====================

  @override
  Future<String> submitAnonymousComplaint({
    required ComplaintRoute route,
    required String category,
    required String text,
  }) async {
    final data = await _request(
      'POST',
      '/api/complaints',
      authenticated: true,
      body: {'route': route.name, 'category': category, 'text': text.trim()},
    );
    return data['trackingCode'] as String;
  }

  @override
  Future<ComplaintItem?> trackComplaint(String trackingCode) async {
    final code = trackingCode.trim().toUpperCase();
    if (code.isEmpty) return null;
    try {
      final data = await _request(
        'GET',
        '/api/complaints/track/$code',
        authenticated: true,
      );
      final m = data['complaint'] as Map<String, dynamic>;
      return ComplaintItem.fromMap((m['trackingCode'] ?? code) as String, m);
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<List<ComplaintItem>> watchComplaintsForHandler(AppUser handler) =>
      _liveQuery(() async {
        final data =
            await _request('GET', '/api/complaints', authenticated: true);
        return (data['complaints'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return ComplaintItem.fromMap(
                (m['trackingCode'] ?? '') as String,
                m,
              );
            })
            .toList();
      });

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
    await _request(
      'PATCH',
      '/api/complaints/${trackingCode.trim().toUpperCase()}',
      authenticated: true,
      body: {
        'status': statusStr,
        'route': ?route?.name,
        'response': response.trim(),
      },
    );
    _notifyDataChanged();
  }

  // ==================== REPORTS & ADMIN ====================

  @override
  Stream<List<ReportItem>> watchReports() => _liveQuery(() async {
        final data = await _request('GET', '/api/reports', authenticated: true);
        return (data['reports'] as List? ?? const [])
            .map((e) {
              final m = e as Map<String, dynamic>;
              return ReportItem.fromMap((m['id'] ?? '') as String, m);
            })
            .toList();
      });

  @override
  Future<void> submitReport({
    required String targetPath,
    required String targetPreview,
    required String reason,
  }) async {
    await _request(
      'POST',
      '/api/reports',
      authenticated: true,
      body: {
        'targetPath': targetPath,
        'targetPreview': targetPreview,
        'reason': reason,
      },
    );
    _notifyDataChanged();
  }

  @override
  Future<void> dismissReport(String reportId) async {
    await _request('DELETE', '/api/reports/$reportId', authenticated: true);
    _notifyDataChanged();
  }

  @override
  Future<void> approveAlumni(String uid, bool approved) async {
    await _request(
      'PATCH',
      '/api/admin/users/$uid/approve',
      authenticated: true,
      body: {'approved': approved},
    );
    _notifyDataChanged();
  }

  @override
  Future<void> toggleMembership(String uid, bool isMember) async {
    await _request(
      'PATCH',
      '/api/admin/users/$uid/membership',
      authenticated: true,
      body: {'isMember': isMember},
    );
    _notifyDataChanged();
  }

  @override
  Future<void> updateUserRole(String uid, UserRole role) async {
    await _request(
      'PATCH',
      '/api/admin/users/$uid/role',
      authenticated: true,
      body: {'role': role.name},
    );
    _notifyDataChanged();
  }

  @override
  Future<void> seedInitialData() async {
    // Seeding is managed server-side on PostgreSQL.
  }
}
