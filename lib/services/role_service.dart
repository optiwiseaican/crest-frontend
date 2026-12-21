import '../models/role.dart';
import '../utils/json_parse.dart';
import 'api_client.dart';
import 'auth_service.dart';

export '../models/role.dart';

/// Roles and permissions (needs `assign_roles` or `manage_roles`).
/// Methods throw [ApiException]; show `e.userMessage`. Updating or deleting
/// a role is a controlled change: the backend refuses it without a `reason`.
class RoleService {
  const RoleService._();

  static Future<List<Role>> getAllRoles() async {
    final data = await ApiClient.getMap('/api/roles');
    final roles = parseList(data['roles'], Role.fromJson, label: 'role');
    AuthService.registerRoleDisplayNames({for (final r in roles) r.name: r.displayName});
    return roles;
  }

  static Future<Role> createRole({
    required String name,
    required String displayName,
    String? description,
    required List<String> permissions,
  }) async {
    final data = await ApiClient.post('/api/roles', body: {
      'name': name,
      'display_name': displayName,
      'description': description,
      'permissions': permissions,
    });
    return Role.fromJson(asJsonMap(data));
  }

  static Future<void> updateRole({
    required int roleId,
    String? displayName,
    String? description,
    String? reason,
  }) async {
    await ApiClient.put(
      '/api/roles/$roleId',
      body: {
        if (displayName != null) 'display_name': displayName,
        if (description != null) 'description': description,
      },
      reason: reason,
    );
  }

  /// Also needs a recent password confirmation: call it through `Reauth.run`.
  static Future<void> updateRolePermissions({
    required int roleId,
    required List<String> permissions,
    String? reason,
  }) async {
    await ApiClient.put(
      '/api/roles/$roleId/permissions',
      body: {'permissions': permissions},
      reason: reason,
    );
  }

  static Future<void> deleteRole(int roleId, {String? reason}) async {
    await ApiClient.delete('/api/roles/$roleId', reason: reason);
  }

  static Future<List<Permission>> getAllPermissions() async {
    final data = await ApiClient.getMap('/api/roles/permissions/available');
    return parseList(data['permissions'], Permission.fromJson, label: 'permission');
  }
}
