import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/session_manager.dart';

class AuthService {
  static const String baseUrl = 'http://localhost:8000';
  static Future<SharedPreferences> get _storage async => await SharedPreferences.getInstance();

  static const String _tokenKey = 'auth_token';
  static const String _userKey = 'user_data';
  static const String _sessionTimeoutKey = 'session_timeout';
  static const String _expiresAtKey = 'expires_at';

  static String? _cachedToken;
  static Map<String, dynamic>? _cachedUser;

  static String _parseError(dynamic errorBody, int statusCode) {
    try {
      final error = jsonDecode(errorBody);

      if (error is List) {
        final errorMessages = (error as List)
            .map((e) {
          if (e is Map && e.containsKey('msg')) {
            return e['msg'].toString();
          }
          return e.toString();
        })
            .join(', ');
        return errorMessages;
      }

      if (error is Map && error.containsKey('detail')) {
        return error['detail'].toString();
      }

      return 'Operation failed: $statusCode';
    } catch (e) {
      return 'Operation failed: $statusCode';
    }
  }

  static Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': username,
          'password': password,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        _cachedToken = data['access_token'];
        _cachedUser = data['user'];


        // Store authentication data
        final prefs = await _storage;
        await prefs.setString(_tokenKey, data['access_token']);
        await prefs.setString(_userKey, jsonEncode(data['user']));
        await prefs.setString(_sessionTimeoutKey, data['session_timeout'].toString());
        await prefs.setString(_expiresAtKey, data['expires_at']);

        // Clear permission cache to force reload with new user
        clearPermissionCache();

        // Start session monitoring
        print('🚀 Starting session monitoring after login...');
        SessionManager().startSession(
          sessionTimeout: data['session_timeout'],
          expiresAt: data['expires_at'],
        );

        return {
          'success': true,
          'user': data['user'],
          'token': data['access_token'],
          'session_timeout': data['session_timeout'],
          'expires_at': data['expires_at'],
        };
      } else {
        return {
          'success': false,
          'error': _parseError(response.body, response.statusCode),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Connection error: $e',
      };
    }
  }

  static Future<void> logout() async {
    try {
      _cachedToken = null;
      _cachedUser = null;
      final token = await getToken();
      if (token != null) {
        await http.post(
          Uri.parse('$baseUrl/api/auth/logout'),
          headers: {
            'Authorization': 'Bearer $token',
          },
        );
      }
    } catch (e) {
      print('Logout error: $e');
    } finally {
      // Clear all stored data
      final prefs = await _storage;
      await prefs.remove(_tokenKey);
      await prefs.remove(_userKey);
      await prefs.remove(_sessionTimeoutKey);
      await prefs.remove(_expiresAtKey);
      
      // Clear permission cache
      clearPermissionCache();
    }
  }

  static Future<String?> getToken2() async {
    final prefs = await _storage;
    return prefs.getString(_tokenKey);
  }

  static Future<String?> getToken() async {
    if (_cachedToken != null) return _cachedToken;
    final prefs = await _storage;
    _cachedToken = prefs.getString(_tokenKey);
    return _cachedToken;
  }

  static Future<int?> getSessionTimeout() async {
    final prefs = await _storage;
    final timeout = prefs.getString(_sessionTimeoutKey);
    return timeout != null ? int.tryParse(timeout) : null;
  }

  static Future<String?> getExpiresAt() async {
    final prefs = await _storage;
    return prefs.getString(_expiresAtKey);
  }

  static Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  static Future<Map<String, dynamic>?> getCurrentUser2() async {
    try {
      final prefs = await _storage;
      final userJson = prefs.getString(_userKey);
      if (userJson != null) {
        return Map<String, dynamic>.from(jsonDecode(userJson));
      }
    } catch (e) {
      print('Get user error: $e');
    }
    return null;
  }

  static Future<Map<String, dynamic>?> getCurrentUser() async {
    if (_cachedUser != null) return _cachedUser;

    try {
      final prefs = await _storage;
      final userJson = prefs.getString(_userKey);
      if (userJson != null) {
        _cachedUser = Map<String, dynamic>.from(jsonDecode(userJson));
        return _cachedUser;
      }
    } catch (e) {
      print('Get user error: $e');
    }
    return null;
  }

  static Future<Map<String, dynamic>?> getSessionStatus() async {
    try {
      final token = await getToken();
      if (token == null) return null;

      final response = await http.get(
        Uri.parse('$baseUrl/api/auth/session/status'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else if (response.statusCode == 401) {
        // Session expired
        return {
          'valid': false,
          'expired': true,
          'remaining_seconds': 0,
        };
      }
    } catch (e) {
      print('Get session status error: $e');
    }
    return null;
  }

  static Future<Map<String, dynamic>> refreshSession() async {
    try {
      final token = await getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.post(
        Uri.parse('$baseUrl/api/auth/session/refresh'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        // Update cached values
        _cachedToken = data['access_token'];

        // Store new authentication data
        final prefs = await _storage;
        await prefs.setString(_tokenKey, data['access_token']);
        await prefs.setString(_sessionTimeoutKey, data['session_timeout'].toString());
        await prefs.setString(_expiresAtKey, data['expires_at']);

        return {
          'success': true,
          'token': data['access_token'],
          'session_timeout': data['session_timeout'],
          'expires_at': data['expires_at'],
        };
      } else {
        return {
          'success': false,
          'error': _parseError(response.body, response.statusCode),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Connection error: $e',
      };
    }
  }


  static Future<Map<String, dynamic>?> getUser() async {
    try {
      final token = await getToken();
      if (token == null) return null;

      final response = await http.get(
        Uri.parse('$baseUrl/api/auth/me'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final user = jsonDecode(response.body);
        final prefs = await _storage;
        await prefs.setString(_userKey, jsonEncode(user));
        return user;
      } else if (response.statusCode == 401) {
        // Session expired, clear storage
        await logout();
        return null;
      }
    } catch (e) {
      print('Get user error: $e');
    }
    return null;
  }

  static Future<List<Map<String, dynamic>>> getAllUsers() async {
    try {
      final token = await getToken();
      if (token == null) return [];

      final response = await http.get(
        Uri.parse('$baseUrl/api/auth/users'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data.containsKey('users')) {
          return List<Map<String, dynamic>>.from(data['users']);
        }
        return [];
      }
    } catch (e) {
      print('Get users error: $e');
    }
    return [];
  }

  static Future<Map<String, int>> getUserStats() async {
    try {
      final token = await getToken();
      if (token == null) return {};

      final response = await http.get(
        Uri.parse('$baseUrl/api/auth/users/stats'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'total_users': data['total_users'] ?? 0,
          'active_users': data['active_users'] ?? 0,
          'biometric_enrolled': data['biometric_enrolled'] ?? 0,
          'admins': data['admins'] ?? 0,
        };
      }
    } catch (e) {
      print('Get user stats error: $e');
    }
    return {};
  }

  static Future<Map<String, dynamic>> createUser({
    required String username,
    required String email,
    required String password,
    required String role,
    String? fullName,
    int? sessionTimeout,
    bool? enableBiometric,
  }) async {
    try {
      final token = await getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.post(
        Uri.parse('$baseUrl/api/auth/users'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'username': username,
          'email': email,
          'password': password,
          'role': role,
          if (fullName != null) 'full_name': fullName,
          if (sessionTimeout != null) 'session_timeout': sessionTimeout,
          if (enableBiometric != null) 'enable_biometric': enableBiometric,
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return {
          'success': true,
          'user': data,
        };
      } else {
        return {
          'success': false,
          'error': _parseError(response.body, response.statusCode),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Connection error: $e',
      };
    }
  }

  static Future<Map<String, dynamic>> updateUser({
    required int userId,
    String? fullName,
    String? email,
    String? role,
    int? sessionTimeout,
    bool? biometricEnrolled,
    bool? isActive,
  }) async {
    try {
      final token = await getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final body = <String, dynamic>{};
      if (fullName != null) body['full_name'] = fullName;
      if (email != null) body['email'] = email;
      if (role != null) body['role'] = role;
      if (sessionTimeout != null) body['session_timeout'] = sessionTimeout;
      if (biometricEnrolled != null) body['biometric_enrolled'] = biometricEnrolled;
      if (isActive != null) body['is_active'] = isActive;

      final response = await http.put(
        Uri.parse('$baseUrl/api/auth/users/$userId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'error': _parseError(response.body, response.statusCode),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Connection error: $e',
      };
    }
  }

  static Future<Map<String, dynamic>> updateUserStatus(int userId, bool isActive) async {
    try {
      final token = await getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.put(
        Uri.parse('$baseUrl/api/auth/users/$userId/status?is_active=$isActive'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'error': _parseError(response.body, response.statusCode),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Connection error: $e',
      };
    }
  }

  static Future<Map<String, dynamic>> deleteUser(int userId) async {
    try {
      final token = await getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.delete(
        Uri.parse('$baseUrl/api/auth/users/$userId'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'error': _parseError(response.body, response.statusCode),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Connection error: $e',
      };
    }
  }

  // Cache for user permissions (loaded from API)
  static List<String>? _cachedPermissions;
  static int? _cachedUserId;

  /// Load user permissions from API based on their role
  static Future<List<String>> getUserPermissions() async {
    try {
      final user = await getCurrentUser();
      if (user == null) return [];

      final userId = user['id'];
      
      // Return cached permissions if available for this user
      if (_cachedUserId == userId && _cachedPermissions != null) {
        return _cachedPermissions!;
      }

      final token = await getToken();
      if (token == null) return [];

      final response = await http.get(
        Uri.parse('$baseUrl/api/auth/users/$userId/permissions'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final permissions = List<String>.from(data['permissions'] ?? []);
        
        print('✅ Loaded ${permissions.length} permissions for user $userId: $permissions');
        
        // Cache the permissions
        _cachedUserId = userId;
        _cachedPermissions = permissions;
        
        return permissions;
      } else {
        print('❌ Failed to load permissions: ${response.statusCode} - ${response.body}');
        return [];
      }
    } catch (e) {
      print('❌ Error loading permissions: $e');
      return [];
    }
  }

  /// Clear permission cache (call after login/logout/role change)
  static void clearPermissionCache() {
    _cachedPermissions = null;
    _cachedUserId = null;
  }

  /// Check if current user has a specific permission (dynamic from API)
  static Future<bool> hasSpecificPermission(String permission) async {
    final permissions = await getUserPermissions();
    return permissions.contains(permission);
  }

  /// Legacy hardcoded permission check (DEPRECATED - for backward compatibility only)
  static bool hasSpecificPermissionLegacy(String role, String permission) {
    const rolePermissions = {
      'viewer': {
        'view_live_data', 'view_historical_data', 'view_device_status',
        'view_calibration_reports', 'view_audit_trail'
      },
      'operator': {
        'view_live_data', 'view_historical_data', 'view_device_status',
        'view_calibration_reports', 'view_audit_trail', 'perform_calibration',
        'add_sample_metadata', 'export_data', 'reconnect_sensor',
        'acknowledge_alerts', 'print_reports'
      },
      'admin': {
        'view_live_data', 'view_historical_data', 'view_device_status',
        'view_calibration_reports', 'view_audit_trail', 'perform_calibration',
        'add_sample_metadata', 'export_data', 'reconnect_sensor',
        'acknowledge_alerts', 'manage_users', 'assign_roles',
        'configure_device', 'print_reports', 'firmware_update'
      }
    };
    return rolePermissions[role]?.contains(permission) ?? false;
  }

  /// Check if user has required role level (hierarchical)
  static bool hasPermission(String userRole, String requiredRole) {
    const roleHierarchy = {
      'viewer': 1,
      'operator': 2,
      'lab_tech': 2,
      'admin': 3,
      'super_admin': 4,
    };

    final userLevel = roleHierarchy[userRole] ?? 0;
    final requiredLevel = roleHierarchy[requiredRole] ?? 0;

    return userLevel >= requiredLevel;
  }

  static String getRoleDisplayName(String role) {
    switch (role) {
      case 'admin':
        return 'Admin';
      case 'viewer':
        return 'Viewer';
      default:
        return role;
    }
  }

  static String getRoleColor(String role) {
    switch (role) {
      case 'admin':
        return '#EF4444'; // Red
      case 'lab_tech':
        return '#3B82F6'; // Blue
      case 'viewer':
        return '#F59E0B'; // Amber
      default:
        return '#6B7280'; // Grey
    }
  }
}