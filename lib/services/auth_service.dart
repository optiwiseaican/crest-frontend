import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AuthService {
  static const String baseUrl = 'http://localhost:8000';
  static const _storage = FlutterSecureStorage();

  // Keys for secure storage
  static const String _tokenKey = 'auth_token';
  static const String _userKey = 'user_data';

  /// Helper method to handle error responses
  static String _parseError(dynamic errorBody, int statusCode) {
    try {
      final error = jsonDecode(errorBody);

      // FastAPI validation errors (422) return an array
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

      // Standard error format
      if (error is Map && error.containsKey('detail')) {
        return error['detail'].toString();
      }

      return 'Operation failed: $statusCode';
    } catch (e) {
      return 'Operation failed: $statusCode';
    }
  }

  /// Login user and store token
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

        // Store token securely
        await _storage.write(key: _tokenKey, value: data['access_token']);

        // Store user data
        await _storage.write(key: _userKey, value: jsonEncode(data['user']));

        return {
          'success': true,
          'user': data['user'],
          'token': data['access_token'],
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

  /// Logout user
  static Future<void> logout() async {
    try {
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
      // Clear stored data regardless of API call success
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _userKey);
    }
  }

  /// Get stored token
  static Future<String?> getToken() async {
    return await _storage.read(key: _tokenKey);
  }

  /// Check if user is logged in
  static Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  /// Get current user data from storage
  static Future<Map<String, dynamic>?> getCurrentUser() async {
    try {
      final userJson = await _storage.read(key: _userKey);
      if (userJson != null) {
        return Map<String, dynamic>.from(jsonDecode(userJson));
      }
    } catch (e) {
      print('Get user error: $e');
    }
    return null;
  }

  /// Get current user from API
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
        // Update stored user data
        await _storage.write(key: _userKey, value: jsonEncode(user));
        return user;
      }
    } catch (e) {
      print('Get user error: $e');
    }
    return null;
  }

  /// Get all users (Admin only)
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

  /// Create new user (Admin only)
  static Future<Map<String, dynamic>> createUser({
    required String username,
    required String email,
    required String password,
    required String role,
    String? fullName,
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

  /// Update user status (Admin only)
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

  /// Check if user has permission based on role
  static bool hasPermission(String userRole, String requiredRole) {
    const roleHierarchy = {
      'super_admin': 3,
      'admin': 2,
      'operator': 1,
    };

    final userLevel = roleHierarchy[userRole] ?? 0;
    final requiredLevel = roleHierarchy[requiredRole] ?? 0;

    return userLevel >= requiredLevel;
  }

  /// Get role display name
  static String getRoleDisplayName(String role) {
    switch (role) {
      case 'super_admin':
        return 'Super Admin';
      case 'admin':
        return 'Admin';
      case 'operator':
        return 'Operator';
      default:
        return role;
    }
  }

  /// Get role color
  static String getRoleColor(String role) {
    switch (role) {
      case 'super_admin':
        return '#9C27B0'; // Purple
      case 'admin':
        return '#2196F3'; // Blue
      case 'operator':
        return '#4CAF50'; // Green
      default:
        return '#757575'; // Grey
    }
  }

  /// Get user's activity log
  static Future<List<Map<String, dynamic>>> getUserActivity({
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final token = await getToken();
      if (token == null) return [];

      final response = await http.get(
        Uri.parse('$baseUrl/api/auth/audit/me?limit=$limit&offset=$offset'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data.containsKey('logs')) {
          return List<Map<String, dynamic>>.from(data['logs']);
        }
        return [];
      }
    } catch (e) {
      print('Get activity error: $e');
    }
    return [];
  }

  /// Get all audit logs (Admin only)
  static Future<Map<String, dynamic>> getAllAuditLogs({
    int limit = 50,
    int offset = 0,
    String? action,
    int? userId,
  }) async {
    try {
      final token = await getToken();
      if (token == null) {
        return {'logs': [], 'total': 0};
      }

      var url = '$baseUrl/api/auth/audit/all?limit=$limit&offset=$offset';
      if (action != null) url += '&action=$action';
      if (userId != null) url += '&user_id=$userId';

      final response = await http.get(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'logs': List<Map<String, dynamic>>.from(data['logs'] ?? []),
          'total': data['total'] ?? 0,
        };
      }
    } catch (e) {
      print('Get audit logs error: $e');
    }
    return {'logs': [], 'total': 0};
  }
}