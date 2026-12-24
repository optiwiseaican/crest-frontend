import 'package:shared_preferences/shared_preferences.dart';

import '../models/password_policy.dart';
import '../state/device_store.dart';
import '../utils/app_log.dart';
import '../utils/json_parse.dart';
import '../utils/session_manager.dart';
import 'api_client.dart';
import 'websocket_service.dart';

/// Authentication, the current user and their permissions.
///
/// Everything is held in memory only: closing the app logs the user out, and
/// nothing sensitive (token, user record, permissions) is written to disk or
/// to the log.
///
/// Error convention:
///  * `login`, `createUser`, `updateUser`, `updateUserStatus`, `deleteUser`
///    and `refreshSession` never throw; they return `{'success': bool,
///    'error': String?}` with a message that is safe to show.
///  * every other call throws [ApiException].
class AuthService {
  const AuthService._();

  // Keys written by older versions of the app; removed on startup.
  static const List<String> _legacyPrefKeys = [
    'auth_token',
    'user_data',
    'session_timeout',
    'expires_at',
  ];

  static Map<String, dynamic>? _user;
  static Set<String> _permissions = <String>{};
  static bool _mustChangePassword = false;
  static bool _sessionEnding = false;

  /// Display names of roles, filled from the roles API when it is loaded.
  static final Map<String, String> _roleDisplayNames = {
    'admin': 'Admin',
    'lab_manager': 'Lab User',
    'viewer': 'Viewer',
  };

  // ---------------------------------------------------------------------------
  // State
  // ---------------------------------------------------------------------------

  /// Call once at startup: removes credentials an older build left on disk.
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in _legacyPrefKeys) {
        if (prefs.containsKey(key)) await prefs.remove(key);
      }
    } catch (e) {
      AppLog.w('Could not clear legacy credentials', e);
    }
  }

  static bool get isAuthenticated {
    final token = ApiClient.authToken;
    return token != null && token.isNotEmpty;
  }

  /// The access token, for the rare widget that must build a raw request.
  static String? get token => ApiClient.authToken;

  static Map<String, dynamic>? get currentUser => _user;

  static int? get currentUserId => parseIntOrNull(_user?['id']);

  /// True when the backend requires a new password before normal use.
  static bool get mustChangePassword => _mustChangePassword;

  /// Permission keys granted to the current user by their role.
  static Set<String> get permissions => Set.unmodifiable(_permissions);

  /// Whether the current user holds [permissionKey] (e.g. `perform_calibration`).
  /// The backend enforces the same keys; this only decides what the UI offers.
  static bool can(String permissionKey) => _permissions.contains(permissionKey);

  static bool canAny(Iterable<String> permissionKeys) => permissionKeys.any(_permissions.contains);

  static Future<String?> getToken() async => ApiClient.authToken;

  static Future<bool> isLoggedIn() async => isAuthenticated;

  static Future<Map<String, dynamic>?> getCurrentUser() async => _user;

  static void _setUser(Map<String, dynamic> user) {
    _user = Map<String, dynamic>.from(user);
    if (user['permissions'] is List) {
      _permissions = parseStringList(user['permissions']).toSet();
    }
    _mustChangePassword = parseBool(user['must_change_password']);
  }

  static void _clearLocalState() {
    ApiClient.authToken = null;
    _user = null;
    _permissions = <String>{};
    _mustChangePassword = false;
    SessionManager().stopSession();
    WSService.I.stop();
    DeviceStore.I.clear();
  }

  // ---------------------------------------------------------------------------
  // Login / logout / session
  // ---------------------------------------------------------------------------

  /// Whether the first administrator still has to be created:
  /// `{setup_required: bool, password_rules: String}`. Needs no login.
  /// Throws [ApiException] (e.g. when the instrument service is unreachable).
  static Future<Map<String, dynamic>> getSetupStatus() async {
    final data = asJsonMap(await ApiClient.get(
      '/api/auth/setup-status',
      auth: false,
      timeout: const Duration(seconds: 5),
    ));
    return {
      'setup_required': parseBool(data['setup_required']),
      'password_rules': parseString(data['password_rules']),
    };
  }

  /// Creates the first administrator; works only while there are no accounts.
  /// Returns `{message, username}`. Throws [ApiException]: 400 with what is
  /// wrong with the values, 409 when the system is already set up.
  static Future<Map<String, dynamic>> createFirstAdministrator({
    required String username,
    required String fullName,
    required String email,
    required String password,
  }) async =>
      asJsonMap(await ApiClient.post('/api/auth/setup', auth: false, body: {
        'username': username.trim(),
        'email': email.trim(),
        'full_name': fullName.trim(),
        'password': password,
      }));

  /// Whether an administrator can recover a forgotten password through Support.
  /// Needs no login, like the three calls below. All throw [ApiException].
  static Future<RecoveryStatus> getRecoveryStatus() async {
    final data = asJsonMap(await ApiClient.get('/api/auth/recovery/status', auth: false));
    return RecoveryStatus(
      available: parseBool(data['available']),
      passwordRules: parseString(data['password_rules']),
    );
  }

  /// The administrator's pending Request Code, or a new one. [replace] ends
  /// the pending request first.
  static Future<RecoveryRequest> startRecovery(String email, {bool replace = false}) async {
    final data = asJsonMap(await ApiClient.post('/api/auth/recovery/request', auth: false, body: {
      'email': email.trim(),
      'replace': replace,
    }));
    return RecoveryRequest(
      requestCode: parseString(data['request_code']),
      email: parseString(data['email']),
      instrumentId: parseString(data['instrument_id']),
      expiresInSeconds: parseInt(data['expires_in_seconds']),
    );
  }

  /// Sets the new password; returns the user name and a message. A 410 means
  /// the request is over (locked, expired or replaced) and a new one is needed.
  static Future<(String, String)> completeRecovery({
    required String requestCode,
    required String responseCode,
    required String newPassword,
  }) async {
    final data = asJsonMap(await ApiClient.post('/api/auth/recovery/complete', auth: false, body: {
      'request_code': requestCode,
      'response_code': responseCode.trim(),
      'new_password': newPassword,
    }));
    return (parseString(data['username']), parseString(data['message']));
  }

  static Future<void> cancelRecovery(String requestCode) => ApiClient.post(
        '/api/auth/recovery/cancel',
        auth: false,
        body: {'request_code': requestCode},
      );

  static Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      final data = asJsonMap(await ApiClient.post(
        '/api/auth/login',
        auth: false,
        body: {'username': username.trim(), 'password': password},
      ));

      final accessToken = parseStringOrNull(data['access_token']);
      if (accessToken == null) {
        return {'success': false, 'error': 'Unexpected response from the instrument service.'};
      }

      final sessionTimeout = parseInt(data['session_timeout'], fallback: 3600);
      final expiresAt = parseString(data['expires_at']);

      _sessionEnding = false;
      ApiClient.authToken = accessToken;
      _setUser(asJsonMap(data['user']));
      if (data.containsKey('must_change_password')) {
        _mustChangePassword = parseBool(data['must_change_password']);
      }

      SessionManager().startSession(sessionTimeout: sessionTimeout, expiresAt: expiresAt);
      WSService.I.start();

      return {
        'success': true,
        'user': _user,
        'session_timeout': sessionTimeout,
        'expires_at': expiresAt,
        'must_change_password': _mustChangePassword,
        // "Your password expires in 3 days" - null when there is nothing to say.
        'password_expiry_warning': parseStringOrNull(data['password_expiry_warning']),
        'password_expires_in_days': parseIntOrNull(data['password_expires_in_days']),
      };
    } on ApiException catch (e) {
      return {'success': false, 'error': e.userMessage, 'status': e.statusCode};
    }
  }

  /// Logs out. Local state is cleared first, so the app is logged out even if
  /// the backend cannot be reached.
  static Future<void> logout() async {
    final oldToken = ApiClient.authToken;
    _sessionEnding = true; // a late 401 from an in-flight request must not navigate
    _clearLocalState();

    if (oldToken != null && oldToken.isNotEmpty) {
      try {
        await ApiClient.post(
          '/api/auth/logout',
          tokenOverride: oldToken,
          endSessionOn401: false,
          timeout: const Duration(seconds: 4),
        );
      } on ApiException catch (e) {
        AppLog.w('Logout request failed', e.statusCode);
      }
    }
  }

  /// Ends the session locally and sends the user to the login screen exactly
  /// once. Called on a 401, on WebSocket close 4401 and on expiry.
  static Future<void> handleSessionEnded({String? message}) async {
    if (_sessionEnding) return;
    _sessionEnding = true;

    final hadSession = isAuthenticated;
    SessionManager.lastEndMessage =
        message ?? 'Your session has ended. Please log in again.';
    _clearLocalState();
    if (hadSession) SessionManager().notifySessionEnded();
  }

  /// `{valid, remaining_seconds, ...}` from the backend, `{valid: false}` when
  /// the session is over, or null when the backend could not be asked.
  static Future<Map<String, dynamic>?> getSessionStatus() async {
    if (!isAuthenticated) return {'valid': false};
    try {
      return asJsonMap(await ApiClient.get('/api/auth/session/status', endSessionOn401: false));
    } on ApiException catch (e) {
      if (e.statusCode == 401) return {'valid': false, 'expired': true, 'remaining_seconds': 0};
      return null;
    }
  }

  static Future<Map<String, dynamic>> refreshSession() async {
    if (!isAuthenticated) return {'success': false, 'error': 'You are not logged in.'};
    try {
      final data = asJsonMap(await ApiClient.post('/api/auth/session/refresh'));
      final accessToken = parseStringOrNull(data['access_token']);
      if (accessToken == null) {
        return {'success': false, 'error': 'Unexpected response from the instrument service.'};
      }
      final sessionTimeout = parseInt(data['session_timeout'], fallback: 3600);
      final expiresAt = parseString(data['expires_at']);

      ApiClient.authToken = accessToken;
      SessionManager().startSession(
        sessionTimeout: sessionTimeout,
        expiresAt: expiresAt,
        isRefresh: true,
      );
      return {'success': true, 'session_timeout': sessionTimeout, 'expires_at': expiresAt};
    } on ApiException catch (e) {
      return {'success': false, 'error': e.userMessage, 'status': e.statusCode};
    }
  }

  /// Reloads the current user (and permissions) from the backend. Returns the
  /// cached user when the backend cannot be reached, null when logged out.
  static Future<Map<String, dynamic>?> getUser() async {
    if (!isAuthenticated) return null;
    try {
      final user = asJsonMap(await ApiClient.get('/api/auth/me'));
      if (user.isNotEmpty) _setUser(user);
      return _user;
    } on ApiException catch (e) {
      if (e.isUnauthorized) return null;
      return _user;
    }
  }

  // ---------------------------------------------------------------------------
  // Passwords
  // ---------------------------------------------------------------------------

  /// Changes the logged-in user's password. Throws [ApiException].
  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await ApiClient.post('/api/auth/change-password', body: {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
    _mustChangePassword = false;
    _user?['must_change_password'] = false;
  }

  /// Confirms the logged-in user's password before a sensitive action; the
  /// confirmation is valid for a few minutes on the backend. Throws
  /// [ApiException]: 400 "Incorrect password." when it is wrong.
  static Future<void> reauthenticate(String password) async {
    await ApiClient.post('/api/auth/reauthenticate', body: {'password': password});
  }

  /// Sets another user's password (needs `manage_users`). The password is
  /// temporary: the user is signed out and must replace it at next login.
  /// [identity] is the user's e-mail address or full name, as they gave it.
  /// [reason] is mandatory on the backend (10-500 characters).
  /// Throws [ApiException].
  static Future<void> adminResetPassword(
    int userId,
    String newPassword, {
    required String identity,
    String? reason,
  }) async {
    await ApiClient.put('/api/auth/users/$userId/password', body: {
      'new_password': newPassword,
      'identity_verification': identity.trim(),
      if (_hasText(reason)) 'reason': reason!.trim(),
    });
  }

  /// The password and lockout rules in force: `{settings, limits, description}`.
  /// Any signed-in user may read them. Throws [ApiException].
  static Future<PasswordPolicy> getPasswordPolicy() async =>
      PasswordPolicy.fromJson(asJsonMap(await ApiClient.get('/api/auth/password-policy')));

  /// The sentence describing the password rules, for helper text under a
  /// password field. Null when it could not be loaded - the backend still
  /// validates the password and explains a refusal.
  static Future<String?> getPasswordPolicyDescription() async {
    try {
      final description = (await getPasswordPolicy()).description;
      return description.isEmpty ? null : description;
    } on ApiException catch (e) {
      AppLog.w('Could not load the password policy', e.statusCode);
      return null;
    }
  }

  /// Changes policy values (needs `manage_users`). Send only the keys that
  /// changed; [reason] is mandatory (10-500 characters). Returns the settings
  /// now in force. Throws [ApiException].
  static Future<Map<String, dynamic>> updatePasswordPolicy({
    required String reason,
    required Map<String, dynamic> settings,
  }) async {
    final data = asJsonMap(await ApiClient.put('/api/auth/password-policy', body: {
      'reason': reason.trim(),
      'settings': settings,
    }));
    return asJsonMap(data['settings']);
  }

  static bool _hasText(String? value) => value != null && value.trim().isNotEmpty;

  // ---------------------------------------------------------------------------
  // Users (need `manage_users`)
  // ---------------------------------------------------------------------------

  /// Throws [ApiException] - an empty list really means "no users".
  static Future<List<Map<String, dynamic>>> getAllUsers() async {
    final data = asJsonMap(await ApiClient.get('/api/auth/users'));
    return [for (final u in asJsonList(data['users'])) if (u is Map) asJsonMap(u)];
  }

  /// Throws [ApiException].
  static Future<Map<String, int>> getUserStats() async {
    final data = asJsonMap(await ApiClient.get('/api/auth/users/stats'));
    return {
      'total_users': parseInt(data['total_users']),
      'active_users': parseInt(data['active_users']),
      'biometric_enrolled': parseInt(data['biometric_enrolled']),
      'admins': parseInt(data['admins']),
    };
  }

  /// [role] is a role name from the roles API (`admin`, `lab_manager`,
  /// `viewer` or a custom role); alternatively pass [roleId].
  static Future<Map<String, dynamic>> createUser({
    required String username,
    required String email,
    required String password,
    String? role,
    int? roleId,
    String? fullName,
    int? sessionTimeout,
    bool? enableBiometric,
  }) =>
      _result(() async {
        final data = await ApiClient.post('/api/auth/users', body: {
          'username': username.trim(),
          'email': email.trim(),
          'password': password,
          if (role != null) 'role': role,
          if (roleId != null) 'role_id': roleId,
          if (fullName != null) 'full_name': fullName,
          if (sessionTimeout != null) 'session_timeout': sessionTimeout,
          if (enableBiometric != null) 'enable_biometric': enableBiometric,
        });
        return {'user': data};
      });

  /// Sends only the fields that are passed. Changing `sessionTimeout`, `role`
  /// or `isActive` ends that user's sessions, so pass them only when changed.
  /// [reason] is mandatory on the backend (10-500 characters).
  static Future<Map<String, dynamic>> updateUser({
    required int userId,
    String? fullName,
    String? email,
    String? role,
    int? roleId,
    int? sessionTimeout,
    bool? biometricEnrolled,
    bool? isActive,
    String? reason,
  }) =>
      _result(() async {
        final data = asJsonMap(await ApiClient.put('/api/auth/users/$userId', body: {
          if (fullName != null) 'full_name': fullName,
          if (email != null) 'email': email.trim(),
          if (role != null) 'role': role,
          if (roleId != null) 'role_id': roleId,
          if (sessionTimeout != null) 'session_timeout': sessionTimeout,
          if (biometricEnrolled != null) 'biometric_enrolled': biometricEnrolled,
          if (isActive != null) 'is_active': isActive,
          if (_hasText(reason)) 'reason': reason!.trim(),
        }));
        return {'user': data['user']};
      });

  /// [reason] is mandatory on the backend (10-500 characters).
  static Future<Map<String, dynamic>> updateUserStatus(
    int userId,
    bool isActive, {
    String? reason,
  }) =>
      _result(() async {
        await ApiClient.put('/api/auth/users/$userId/status', query: {
          'is_active': isActive,
          if (_hasText(reason)) 'reason': reason!.trim(),
        });
        return const {};
      });

  /// Removes a lockout and resets the failed-login counter. [reason] is
  /// mandatory (10-500 characters). Throws [ApiException]; 409 when the
  /// account is not locked.
  static Future<void> unlockUser(int userId, String reason) async {
    await ApiClient.post('/api/auth/users/$userId/unlock', body: {'reason': reason.trim()});
  }

  /// Every time the account was locked or unlocked, newest first:
  /// `{event_type, attempt_count, reason, created_at, performed_by_username}`.
  /// Throws [ApiException].
  static Future<List<Map<String, dynamic>>> getLockEvents(int userId) async {
    final data = asJsonMap(await ApiClient.get('/api/auth/users/$userId/lock-events'));
    return [for (final e in asJsonList(data['events'])) if (e is Map) asJsonMap(e)];
  }

  /// The backend answers 409 for a user with history; deactivate them instead.
  static Future<Map<String, dynamic>> deleteUser(int userId) => _result(() async {
        await ApiClient.delete('/api/auth/users/$userId');
        return const {};
      });

  static Future<Map<String, dynamic>> _result(
    Future<Map<String, dynamic>> Function() action,
  ) async {
    try {
      return {'success': true, ...await action()};
    } on ApiException catch (e) {
      return {'success': false, 'error': e.userMessage, 'status': e.statusCode};
    }
  }

  // ---------------------------------------------------------------------------
  // Permissions
  // ---------------------------------------------------------------------------

  /// Permission keys of the current user (from login / `/me`).
  static Future<List<String>> getUserPermissions() async {
    if (_permissions.isEmpty && isAuthenticated) await getUser();
    return _permissions.toList();
  }

  /// Async form of [can], kept for existing call sites.
  static Future<bool> hasSpecificPermission(String permission) async {
    if (_permissions.isEmpty && isAuthenticated) await getUser();
    return can(permission);
  }

  /// Kept so existing screens compile. Role names no longer decide access:
  /// `requiredRole == 'admin'` maps to the user-management permission and
  /// anything else to "is logged in". Use [can] with a permission key instead.
  @Deprecated('Use AuthService.can(permissionKey)')
  static bool hasPermission(String? userRole, String requiredRole) {
    if (!isAuthenticated) return false;
    if (requiredRole == 'admin' || requiredRole == 'super_admin') {
      return canAny(const ['manage_users', 'assign_roles', 'manage_roles']);
    }
    return true;
  }

  /// No-op kept for existing call sites; permissions are refreshed by [getUser].
  static void clearPermissionCache() {}

  // ---------------------------------------------------------------------------
  // Role presentation
  // ---------------------------------------------------------------------------

  /// Called by `RoleService` so custom roles show their real display name.
  static void registerRoleDisplayNames(Map<String, String> names) {
    _roleDisplayNames.addAll(names);
  }

  static String getRoleDisplayName(String? role) {
    if (role == null || role.isEmpty) return 'User';
    final known = _roleDisplayNames[role];
    if (known != null) return known;
    // "quality_lead" -> "Quality Lead"
    return role
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }

  static String getRoleColor(String? role) {
    switch (role) {
      case 'admin':
        return '#EF4444';
      case 'lab_manager':
        return '#3B82F6';
      case 'viewer':
        return '#F59E0B';
      default:
        return '#6B7280';
    }
  }
}

/// `GET /api/auth/recovery/status`.
class RecoveryStatus {
  /// False when the instrument has no recovery secret.
  final bool available;
  final String passwordRules;

  const RecoveryStatus({required this.available, required this.passwordRules});
}

/// A pending password recovery of an administrator.
class RecoveryRequest {
  final String requestCode;
  final String email;
  final String instrumentId;
  final int expiresInSeconds;

  const RecoveryRequest({
    required this.requestCode,
    required this.email,
    required this.instrumentId,
    required this.expiresInSeconds,
  });
}
