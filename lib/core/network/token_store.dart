import 'dart:async';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction over persisted auth tokens so production uses
/// [FlutterSecureStorage] and unit/widget tests can inject [InMemoryTokenStore].
abstract interface class TokenStore {
  Future<String?> getAccessToken();
  Future<String?> getRefreshToken();
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  });
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  static const _accessKey = 'swe_access_token';
  static const _refreshKey = 'swe_refresh_token';

  final FlutterSecureStorage _storage;
  String? _cachedAccess;
  String? _cachedRefresh;
  bool _hydrated = false;
  Future<void> _queue = Future<void>.value();

  SecureTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> _ensureHydrated() async {
    if (_hydrated) return;
    try {
      _cachedAccess = await _storage.read(key: _accessKey);
      _cachedRefresh = await _storage.read(key: _refreshKey);
    } catch (_) {
      _cachedAccess = null;
      _cachedRefresh = null;
      try {
        await _storage.deleteAll();
      } catch (_) {}
    }
    _hydrated = true;
  }

  @override
  Future<String?> getAccessToken() => _enqueue(() async {
        await _ensureHydrated();
        return _cachedAccess;
      });

  @override
  Future<String?> getRefreshToken() => _enqueue(() async {
        await _ensureHydrated();
        return _cachedRefresh;
      });

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) =>
      _enqueue(() async {
        _cachedAccess = accessToken;
        _cachedRefresh = refreshToken;
        _hydrated = true;
        try {
          await _storage.write(key: _accessKey, value: accessToken);
          await _storage.write(key: _refreshKey, value: refreshToken);
        } catch (_) {}
      });

  @override
  Future<void> clear() => _enqueue(() async {
        _cachedAccess = null;
        _cachedRefresh = null;
        _hydrated = true;
        try {
          await _storage.delete(key: _accessKey);
          await _storage.delete(key: _refreshKey);
        } catch (_) {}
      });
}

class InMemoryTokenStore implements TokenStore {
  String? _accessToken;
  String? _refreshToken;

  InMemoryTokenStore({
    String? accessToken,
    String? refreshToken,
  })  : _accessToken = accessToken, // ignore: prefer_initializing_formals
        _refreshToken = refreshToken; // ignore: prefer_initializing_formals

  @override
  Future<String?> getAccessToken() async => _accessToken;

  @override
  Future<String?> getRefreshToken() async => _refreshToken;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
  }

  @override
  Future<void> clear() async {
    _accessToken = null;
    _refreshToken = null;
  }
}
