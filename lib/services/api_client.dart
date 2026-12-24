import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/constants.dart';
import '../utils/app_log.dart';
import 'auth_service.dart';

/// Error raised by every call that goes through [ApiClient].
///
/// [statusCode] is the HTTP status, or one of the negative codes below when no
/// response was received. [message] is short and safe to show to the user.
class ApiException implements Exception {
  static const int network = -1;
  static const int timeout = -2;
  static const int notAuthenticated = -3;

  final int statusCode;
  final String message;

  /// Decoded response body, when there was one.
  final dynamic body;

  /// Value of the `X-Reason` response header, when the backend sent one
  /// (e.g. [reauthenticationRequired]).
  final String? reason;

  /// `X-Reason` of a 403 that asks the user to confirm their password first.
  static const String reauthenticationRequired = 'REAUTHENTICATION_REQUIRED';
  static const String reauthenticationDetail = 'Please confirm your password to continue.';

  /// `X-Reason` of a 400 that asks for the reason of a controlled change
  /// (sent back in the `X-Change-Reason` request header, see `ChangeReason.run`).
  static const String changeReasonRequired = 'CHANGE_REASON_REQUIRED';

  const ApiException(this.statusCode, this.message, {this.body, this.reason});

  bool get isUnauthorized => statusCode == 401 || statusCode == notAuthenticated;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isNetwork => statusCode == network || statusCode == timeout;

  /// True for the 403 that is answered until the password was confirmed with
  /// `POST /api/auth/reauthenticate` (see `Reauth.run`).
  bool get needsReauthentication =>
      statusCode == 403 &&
      (reason == reauthenticationRequired || message == reauthenticationDetail);

  /// True for the 400 that is answered while a controlled change carries no
  /// (or an unacceptable) reason.
  bool get needsChangeReason => statusCode == 400 && reason == changeReasonRequired;

  /// Text for a SnackBar / error label.
  String get userMessage => message;

  @override
  String toString() => message;
}

/// The one place HTTP requests are made from.
///
/// * builds URLs from [AppConstants.baseUrl] with proper query encoding
/// * adds the bearer token
/// * applies a timeout to every request
/// * decodes JSON without ever throwing on a non-JSON body
/// * turns failures into [ApiException]
/// * on a 401 ends the session centrally (see [AuthService.handleSessionEnded])
class ApiClient {
  const ApiClient._();

  static const Duration defaultTimeout = Duration(seconds: 10);
  static const Duration exportTimeout = Duration(seconds: 60);

  /// A backup or a restore copies the whole database.
  static const Duration longTimeout = Duration(minutes: 5);

  /// Request header carrying the reason for a controlled change.
  static const String changeReasonHeader = 'X-Change-Reason';

  /// In-memory access token. Never persisted and never logged.
  static String? authToken;

  static http.Client _http = http.Client();

  /// Lets tests supply a mock client.
  @visibleForTesting
  static set httpClient(http.Client client) => _http = client;

  /// Builds a full URL. Null query values are dropped; the rest are
  /// percent-encoded, so ids containing `&`, `#` or spaces are safe.
  static Uri uri(String path, [Map<String, dynamic>? query]) {
    final base = Uri.parse(AppConstants.baseUrl);
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    final normalised = path.startsWith('/') ? path : '/$path';

    Map<String, String>? params;
    if (query != null) {
      params = <String, String>{};
      query.forEach((key, value) {
        if (value != null) params![key] = value.toString();
      });
      if (params.isEmpty) params = null;
    }

    return base.replace(path: '$basePath$normalised', queryParameters: params);
  }

  /// Headers for a request. Use this when a widget must make a raw request
  /// (e.g. a file download through another package).
  static Map<String, String> headers({bool json = true, bool auth = true}) {
    final token = authToken;
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      if (auth && token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    Duration? timeout,
    bool auth = true,
    bool endSessionOn401 = true,
  }) =>
      _send('GET', path,
          query: query, timeout: timeout, auth: auth, endSessionOn401: endSessionOn401);

  /// [reason] (also on [put] and [delete]) is the reason for a controlled
  /// change; it is sent percent-encoded in the `X-Change-Reason` header.
  static Future<dynamic> post(
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    Duration? timeout,
    bool auth = true,
    bool endSessionOn401 = true,
    String? tokenOverride,
    String? reason,
  }) =>
      _send('POST', path,
          query: query,
          body: body,
          timeout: timeout,
          auth: auth,
          endSessionOn401: endSessionOn401,
          tokenOverride: tokenOverride,
          reason: reason);

  static Future<dynamic> put(
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    Duration? timeout,
    String? reason,
  }) =>
      _send('PUT', path, query: query, body: body, timeout: timeout, reason: reason);

  static Future<dynamic> delete(
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    Duration? timeout,
    String? reason,
  }) =>
      _send('DELETE', path, query: query, body: body, timeout: timeout, reason: reason);

  /// Same as [get] but guarantees a JSON object (empty when the body is not one).
  static Future<Map<String, dynamic>> getMap(
    String path, {
    Map<String, dynamic>? query,
    Duration? timeout,
  }) async =>
      _asMap(await get(path, query: query, timeout: timeout));

  /// Downloads a file (CSV / PDF export). Returns the raw response so the
  /// caller can read `bodyBytes` and the `content-disposition` header.
  static Future<http.Response> download(
    String path, {
    Map<String, dynamic>? query,
    Duration timeout = exportTimeout,
  }) async {
    final response = await _raw('GET', path, query: query, timeout: timeout, json: false);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw await _failure(response, endSessionOn401: true);
    }
    return response;
  }

  // ---------------------------------------------------------------------------

  static Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    Duration? timeout,
    bool auth = true,
    bool endSessionOn401 = true,
    String? tokenOverride,
    String? reason,
  }) async {
    final response = await _raw(method, path,
        query: query,
        body: body,
        timeout: timeout ?? defaultTimeout,
        auth: auth,
        tokenOverride: tokenOverride,
        reason: reason);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decodeBody(response.body);
    }
    throw await _failure(response, endSessionOn401: auth && endSessionOn401);
  }

  static Future<http.Response> _raw(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    required Duration timeout,
    bool auth = true,
    bool json = true,
    String? tokenOverride,
    String? reason,
  }) async {
    if (auth && tokenOverride == null && (authToken == null || authToken!.isEmpty)) {
      throw const ApiException(ApiException.notAuthenticated, 'You are not logged in.');
    }

    final target = uri(path, query);
    final requestHeaders = headers(json: json, auth: auth && tokenOverride == null);
    if (tokenOverride != null) requestHeaders['Authorization'] = 'Bearer $tokenOverride';
    final changeReason = reason?.trim() ?? '';
    if (changeReason.isNotEmpty) {
      // Header values must be ASCII; the server decodes the percent-encoding.
      requestHeaders[changeReasonHeader] = Uri.encodeComponent(changeReason);
    }
    final encoded = body == null ? null : jsonEncode(body);

    try {
      final Future<http.Response> call;
      switch (method) {
        case 'GET':
          call = _http.get(target, headers: requestHeaders);
        case 'POST':
          call = _http.post(target, headers: requestHeaders, body: encoded);
        case 'PUT':
          call = _http.put(target, headers: requestHeaders, body: encoded);
        case 'DELETE':
          call = _http.delete(target, headers: requestHeaders, body: encoded);
        default:
          throw ArgumentError('Unsupported HTTP method $method');
      }
      return await call.timeout(timeout);
    } on TimeoutException {
      AppLog.w('$method $path timed out');
      throw const ApiException(
          ApiException.timeout, 'The instrument service took too long to respond.');
    } on ApiException {
      rethrow;
    } on ArgumentError {
      rethrow;
    } catch (e) {
      // http.ClientException / SocketException / TLS errors.
      AppLog.w('$method $path failed', e.runtimeType);
      throw const ApiException(
          ApiException.network, 'Cannot reach the instrument service. Check that it is running.');
    }
  }

  static Future<ApiException> _failure(
    http.Response response, {
    required bool endSessionOn401,
  }) async {
    final decoded = decodeBody(response.body);
    final exception = ApiException(
      response.statusCode,
      errorMessage(decoded, response.statusCode),
      body: decoded,
      reason: response.headers['x-reason'],
    );
    if (response.statusCode == 401 && endSessionOn401) {
      await AuthService.handleSessionEnded();
    }
    return exception;
  }

  /// Decodes a JSON body; returns null for an empty or non-JSON body.
  static dynamic decodeBody(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  /// Extracts a readable message from a FastAPI error body
  /// (`{"detail": "..."}` or `{"detail": [{"msg": "..."}]}`).
  static String errorMessage(dynamic decoded, int statusCode) {
    dynamic detail = decoded;
    if (decoded is Map && decoded.containsKey('detail')) detail = decoded['detail'];

    if (detail is String && detail.trim().isNotEmpty) return detail.trim();
    if (detail is List) {
      final parts = <String>[];
      for (final item in detail) {
        if (item is Map && item['msg'] != null) {
          final loc = item['loc'];
          final field = (loc is List && loc.isNotEmpty) ? loc.last.toString() : null;
          final msg = item['msg'].toString();
          parts.add(field == null || field == 'body' ? msg : '$field: $msg');
        } else if (item != null) {
          parts.add(item.toString());
        }
      }
      if (parts.isNotEmpty) return parts.join('; ');
    }
    if (detail is Map && detail['message'] is String) return detail['message'] as String;

    switch (statusCode) {
      case 400:
        return 'The request was not accepted.';
      case 401:
        return 'Your session has ended. Please log in again.';
      case 403:
        return 'You do not have permission to do this.';
      case 404:
        return 'Not found.';
      case 409:
        return 'This conflicts with the current state. Refresh and try again.';
      case 422:
        return 'Some of the values entered are not valid.';
      case 429:
        return 'Too many attempts. Please wait and try again.';
      default:
        return statusCode >= 500
            ? 'The instrument service reported an error ($statusCode).'
            : 'Request failed ($statusCode).';
    }
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return value.map((k, v) => MapEntry(k.toString(), v));
    return <String, dynamic>{};
  }
}
