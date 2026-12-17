import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'token_store.dart';

/// Standardized error thrown by [ApiClient] matching the backend
/// `{ code, message, details? }` error contract.
class ApiException implements Exception {
  final int? statusCode;
  final String code;
  final String message;
  final dynamic details;

  const ApiException({
    this.statusCode,
    required this.code,
    required this.message,
    this.details,
  });

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isValidation => statusCode == 400 || statusCode == 422;

  @override
  String toString() => message;
}

/// HTTP client built on [Dio] with Bearer token injection, `X-Step-Up` header
/// support, and a single-flight 401 refresh lock.
class ApiClient {
  final String baseUrl;
  final TokenStore tokenStore;
  final Dio dio;
  final void Function()? onSessionExpired;

  Completer<bool>? _refreshCompleter;

  ApiClient({
    required String baseUrl,
    required this.tokenStore,
    Dio? dio,
    this.onSessionExpired,
  })  : baseUrl = _normalizeBaseUrl(baseUrl),
        dio = dio ?? Dio() {
    if (dio == null && this.dio.httpClientAdapter is IOHttpClientAdapter) {
      (this.dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient =
          () {
        final client = HttpClient();
        client.idleTimeout = const Duration(seconds: 15);
        return client;
      };
    }

    this.dio.options = this.dio.options.copyWith(
          baseUrl: this.baseUrl,
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
          contentType: Headers.jsonContentType,
          responseType: ResponseType.json,
        );

    this.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            final skipAuth = options.extra['skipAuth'] == true;
            if (!skipAuth) {
              final token = await tokenStore.getAccessToken();
              if (token != null && token.isNotEmpty) {
                options.headers['Authorization'] = 'Bearer $token';
              }
            }
            final stepUp = options.extra['stepUpToken'];
            if (stepUp is String && stepUp.isNotEmpty) {
              options.headers['X-Step-Up'] = stepUp;
            }
          } catch (_) {}
          handler.next(options);
        },
        onError: (err, handler) async {
          try {
            final extra = err.requestOptions.extra;

            // Retry once on transient stale keep-alive socket resets
            if (extra['connRetried'] != true && _isStaleSocketError(err)) {
              try {
                final retryOpts = err.requestOptions;
                retryOpts.extra = {...retryOpts.extra, 'connRetried': true};
                final response = await this.dio.fetch<dynamic>(retryOpts);
                handler.resolve(response);
                return;
              } on DioException catch (retryErr) {
                err = retryErr;
              }
            }

            final status = err.response?.statusCode;
            final errData = err.response?.data;
            final errCode = errData is Map ? errData['code'] as String? : null;

            // Wrong password (e.g. step-up / change-password / login) is NOT an expired JWT
            if (status == 401 && errCode == 'invalid_credentials') {
              handler.next(err);
              return;
            }

            // Explicitly revoked session cannot be refreshed
            if (status == 401 &&
                extra['skipAuth'] != true &&
                errCode == 'token_revoked') {
              await tokenStore.clear();
              _notifySessionExpired();
              handler.next(err);
              return;
            }

            final shouldRefresh = status == 401 &&
                extra['skipAuth'] != true &&
                extra['isRefresh'] != true &&
                extra['retried'] != true;

            if (!shouldRefresh) {
              if (status == 401 && extra['skipAuth'] != true) {
                await tokenStore.clear();
                _notifySessionExpired();
              }
              handler.next(err);
              return;
            }

            final rt = await tokenStore.getRefreshToken();
            if (rt == null || rt.isEmpty) {
              await tokenStore.clear();
              _notifySessionExpired();
              handler.next(err);
              return;
            }

            final failedAuth =
                err.requestOptions.headers['Authorization'] as String?;
            final refreshed =
                await _refreshSingleFlight(failedAuth: failedAuth);
            if (!refreshed) {
              handler.next(err);
              return;
            }

            final newToken = await tokenStore.getAccessToken();
            if (newToken == null || newToken.isEmpty) {
              handler.next(err);
              return;
            }

            try {
              final retryOptions = err.requestOptions;
              retryOptions.extra = {...retryOptions.extra, 'retried': true};
              retryOptions.headers['Authorization'] = 'Bearer $newToken';
              final response = await this.dio.fetch<dynamic>(retryOptions);
              handler.resolve(response);
              return;
            } on DioException catch (retryErr) {
              handler.next(retryErr);
              return;
            }
          } catch (_) {
            handler.next(err);
          }
        },
      ),
    );
  }

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'http://localhost:4000';
    return trimmed.replaceAll(RegExp(r'/+$'), '');
  }

  static bool _isStaleSocketError(DioException err) {
    if (err.response != null) return false;
    if (err.type != DioExceptionType.connectionError &&
        err.type != DioExceptionType.unknown) {
      return false;
    }
    final msg = '${err.error ?? ''} ${err.message ?? ''}'.toLowerCase();
    return msg.contains('connection closed before full header') ||
        msg.contains('connection reset by peer') ||
        msg.contains('broken pipe') ||
        msg.contains('software caused connection abort');
  }

  void _notifySessionExpired() {
    final cb = onSessionExpired;
    if (cb == null) return;
    scheduleMicrotask(() {
      try {
        cb();
      } catch (_) {}
    });
  }

  Future<bool> _refreshSingleFlight({String? failedAuth}) async {
    final inFlight = _refreshCompleter;
    if (inFlight != null) {
      return inFlight.future;
    }

    // Lock synchronously BEFORE any await to prevent concurrent refresh-token reuse
    final completer = Completer<bool>();
    _refreshCompleter = completer;

    try {
      // If a sibling request already refreshed the token before we locked, reuse it.
      final currentAccess = await tokenStore.getAccessToken();
      if (currentAccess != null &&
          currentAccess.isNotEmpty &&
          failedAuth != null &&
          'Bearer $currentAccess' != failedAuth) {
        completer.complete(true);
        return true;
      }

      final refreshToken = await tokenStore.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        await tokenStore.clear();
        _notifySessionExpired();
        completer.complete(false);
        return false;
      }

      final res = await dio.post<dynamic>(
        '/api/v1/auth/refresh',
        data: {'refreshToken': refreshToken},
        options: Options(extra: const {'skipAuth': true, 'isRefresh': true}),
      );

      final data = _asMap(res.data);
      final newAccess = data['accessToken'] as String?;
      final newRefresh = data['refreshToken'] as String?;
      if (newAccess == null ||
          newAccess.isEmpty ||
          newRefresh == null ||
          newRefresh.isEmpty) {
        await tokenStore.clear();
        _notifySessionExpired();
        completer.complete(false);
        return false;
      }

      await tokenStore.saveTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
      );
      completer.complete(true);
      return true;
    } catch (_) {
      await tokenStore.clear();
      _notifySessionExpired();
      completer.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  Options _options({
    bool auth = true,
    String? stepUpToken,
    String? contentType,
  }) {
    return Options(
      contentType: contentType ?? Headers.jsonContentType,
      extra: {
        if (!auth) 'skipAuth': true,
        if (stepUpToken != null && stepUpToken.isNotEmpty)
          'stepUpToken': stepUpToken,
      },
    );
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool auth = true,
  }) async {
    try {
      final res = await dio.get<dynamic>(
        path,
        queryParameters: _cleanQuery(queryParameters),
        options: _options(auth: auth),
      );
      return _asMap(res.data);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? body,
    Map<String, dynamic>? queryParameters,
    bool auth = true,
    String? stepUpToken,
  }) async {
    try {
      final res = await dio.post<dynamic>(
        path,
        data: body,
        queryParameters: _cleanQuery(queryParameters),
        options: _options(auth: auth, stepUpToken: stepUpToken),
      );
      return _asMap(res.data);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    Object? body,
    Map<String, dynamic>? queryParameters,
    bool auth = true,
    String? stepUpToken,
  }) async {
    try {
      final res = await dio.put<dynamic>(
        path,
        data: body,
        queryParameters: _cleanQuery(queryParameters),
        options: _options(auth: auth, stepUpToken: stepUpToken),
      );
      return _asMap(res.data);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    Object? body,
    Map<String, dynamic>? queryParameters,
    bool auth = true,
    String? stepUpToken,
  }) async {
    try {
      final res = await dio.patch<dynamic>(
        path,
        data: body,
        queryParameters: _cleanQuery(queryParameters),
        options: _options(auth: auth, stepUpToken: stepUpToken),
      );
      return _asMap(res.data);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Object? body,
    Map<String, dynamic>? queryParameters,
    bool auth = true,
    String? stepUpToken,
  }) async {
    try {
      final res = await dio.delete<dynamic>(
        path,
        data: body,
        queryParameters: _cleanQuery(queryParameters),
        options: _options(auth: auth, stepUpToken: stepUpToken),
      );
      return _asMap(res.data);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  Map<String, dynamic>? _cleanQuery(Map<String, dynamic>? raw) {
    if (raw == null || raw.isEmpty) return null;
    final cleaned = <String, dynamic>{};
    for (final entry in raw.entries) {
      final v = entry.value;
      if (v != null && (v is! String || v.isNotEmpty)) {
        cleaned[entry.key] = v;
      }
    }
    return cleaned.isEmpty ? null : cleaned;
  }

  static Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) {
      return data.map((k, v) => MapEntry(k.toString(), v));
    }
    if (data == null || (data is String && data.isEmpty)) {
      return const {};
    }
    return {'data': data};
  }

  ApiException mapDioException(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    if (data is Map) {
      final map = _asMap(data);
      final code = map['code'] as String? ?? 'api_error';
      final message = map['message'] as String? ??
          'Request failed (${status ?? 'unknown'}).';
      return ApiException(
        statusCode: status,
        code: code,
        message: message,
        details: map['details'],
      );
    }

    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        ApiException(
          statusCode: status,
          code: 'timeout',
          message: 'Server at $baseUrl timed out. Please try again.',
        ),
      DioExceptionType.connectionError => ApiException(
          statusCode: status,
          code: 'network_error',
          message: 'Cannot reach server at $baseUrl. Check your connection.',
        ),
      DioExceptionType.cancel => const ApiException(
          code: 'request_cancelled',
          message: 'Request was cancelled.',
        ),
      _ => ApiException(
          statusCode: status,
          code: 'api_error',
          message: status != null
              ? 'Request failed with status $status.'
              : 'Network error occurred. Please try again.',
        ),
    };
  }
}
