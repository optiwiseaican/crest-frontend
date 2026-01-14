import 'dart:convert';
import 'package:http/http.dart' as http;
import 'auth_service.dart';

class Role {
  final int id;
  final String name;
  final String displayName;
  final String? description;
  final bool isPredefined;
  final bool isActive;
  final String createdAt;
  final String updatedAt;
  final List<String> permissions;

  Role({
    required this.id,
    required this.name,
    required this.displayName,
    this.description,
    required this.isPredefined,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    required this.permissions,
  });

  factory Role.fromJson(Map<String, dynamic> json) {
    return Role(
      id: json['id'],
      name: json['name'],
      displayName: json['display_name'],
      description: json['description'],
      isPredefined: json['is_predefined'] ?? false,
      isActive: json['is_active'] ?? true,
      createdAt: json['created_at'],
      updatedAt: json['updated_at'],
      permissions: List<String>.from(json['permissions'] ?? []),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'display_name': displayName,
      'description': description,
      'is_predefined': isPredefined,
      'is_active': isActive,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'permissions': permissions,
    };
  }
}

class Permission {
  final String key;
  final String label;
  final String description;
  final String category;

  Permission({
    required this.key,
    required this.label,
    required this.description,
    required this.category,
  });

  factory Permission.fromJson(Map<String, dynamic> json) {
    return Permission(
      key: json['key'],
      label: json['label'],
      description: json['description'],
      category: json['category'],
    );
  }
}

class RoleService {
  static const String baseUrl = 'http://localhost:8000';

  /// Get all roles
  static Future<List<Role>> getAllRoles() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('Not authenticated');
      }

      final response = await http.get(
        Uri.parse('$baseUrl/api/roles'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final rolesList = data['roles'] as List;
        return rolesList.map((json) => Role.fromJson(json)).toList();
      } else if (response.statusCode == 403) {
        throw Exception('You do not have permission to view roles');
      } else {
        throw Exception('Failed to load roles: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error loading roles: $e');
    }
  }

  /// Get a specific role by ID
  static Future<Role> getRole(int roleId) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('Not authenticated');
      }

      final response = await http.get(
        Uri.parse('$baseUrl/api/roles/$roleId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        return Role.fromJson(jsonDecode(response.body));
      } else if (response.statusCode == 404) {
        throw Exception('Role not found');
      } else {
        throw Exception('Failed to load role: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error loading role: $e');
    }
  }

  /// Create a new role
  static Future<Role> createRole({
    required String name,
    required String displayName,
    String? description,
    required List<String> permissions,
  }) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('Not authenticated');
      }

      final response = await http.post(
        Uri.parse('$baseUrl/api/roles'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'name': name,
          'display_name': displayName,
          'description': description,
          'permissions': permissions,
        }),
      );

      if (response.statusCode == 201) {
        return Role.fromJson(jsonDecode(response.body));
      } else if (response.statusCode == 400) {
        final error = jsonDecode(response.body);
        throw Exception(error['detail'] ?? 'Invalid request');
      } else if (response.statusCode == 403) {
        throw Exception('You do not have permission to create roles');
      } else {
        throw Exception('Failed to create role: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error creating role: $e');
    }
  }

  /// Update role details
  static Future<void> updateRole({
    required int roleId,
    String? displayName,
    String? description,
  }) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('Not authenticated');
      }

      final body = <String, dynamic>{};
      if (displayName != null) body['display_name'] = displayName;
      if (description != null) body['description'] = description;

      final response = await http.put(
        Uri.parse('$baseUrl/api/roles/$roleId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to update role: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error updating role: $e');
    }
  }

  /// Update role permissions
  static Future<void> updateRolePermissions({
    required int roleId,
    required List<String> permissions,
  }) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('Not authenticated');
      }

      final response = await http.put(
        Uri.parse('$baseUrl/api/roles/$roleId/permissions'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'permissions': permissions,
        }),
      );

      if (response.statusCode != 200) {
        final error = jsonDecode(response.body);
        throw Exception(error['detail'] ?? 'Failed to update permissions');
      }
    } catch (e) {
      throw Exception('Error updating permissions: $e');
    }
  }

  /// Delete a role
  static Future<void> deleteRole(int roleId) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('Not authenticated');
      }

      final response = await http.delete(
        Uri.parse('$baseUrl/api/roles/$roleId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 400) {
        final error = jsonDecode(response.body);
        throw Exception(error['detail'] ?? 'Cannot delete role');
      } else if (response.statusCode != 200) {
        throw Exception('Failed to delete role: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error deleting role: $e');
    }
  }

  /// Get all available permissions
  static Future<List<Permission>> getAllPermissions() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('Not authenticated');
      }

      final response = await http.get(
        Uri.parse('$baseUrl/api/roles/permissions/available'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final permsList = data['permissions'] as List;
        return permsList.map((json) => Permission.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load permissions: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error loading permissions: $e');
    }
  }
}
