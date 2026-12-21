import '../utils/json_parse.dart';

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

  /// Throws [FormatException] for a row without an id or name.
  factory Role.fromJson(Map<String, dynamic> json) {
    final id = parseIntOrNull(json['id']);
    final name = parseStringOrNull(json['name']);
    if (id == null || name == null) throw const FormatException('role without id/name');
    return Role(
      id: id,
      name: name,
      displayName: parseStringOrNull(json['display_name']) ?? name,
      description: parseStringOrNull(json['description']),
      isPredefined: parseBool(json['is_predefined']),
      isActive: parseBool(json['is_active'], fallback: true),
      createdAt: parseString(json['created_at']),
      updatedAt: parseString(json['updated_at']),
      permissions: parseStringList(json['permissions']),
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

  /// Throws [FormatException] for a row without a key.
  factory Permission.fromJson(Map<String, dynamic> json) {
    final key = parseStringOrNull(json['key']);
    if (key == null) throw const FormatException('permission without key');
    return Permission(
      key: key,
      label: parseStringOrNull(json['label']) ?? key,
      description: parseString(json['description']),
      category: parseString(json['category'], fallback: 'Other'),
    );
  }
}
