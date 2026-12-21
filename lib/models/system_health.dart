import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../utils/json_parse.dart';

/// Health levels, as the backend names them.
class HealthLevel {
  const HealthLevel._();

  static const String healthy = 'Healthy';
  static const String warning = 'Warning';
  static const String critical = 'Critical';
  static const String offline = 'Offline';

  static Color colorOf(String status) {
    switch (status) {
      case healthy:
        return AppColors.success;
      case warning:
        return AppColors.warning;
      case critical:
        return AppColors.error;
      case offline:
        return AppColors.textMedium;
      default:
        return AppColors.textMedium;
    }
  }

  static IconData iconOf(String status) {
    switch (status) {
      case healthy:
        return Icons.check_circle_outline_rounded;
      case warning:
        return Icons.warning_amber_rounded;
      case critical:
        return Icons.error_outline_rounded;
      case offline:
        return Icons.power_off_outlined;
      default:
        return Icons.help_outline_rounded;
    }
  }
}

/// One part of the system in the health report.
class HealthComponent {
  final String key;
  final String name;
  final String status;
  final String message;

  /// Extra facts as (label, value) lines, in the order the backend sent them.
  final List<(String, String)> details;

  const HealthComponent({
    required this.key,
    required this.name,
    required this.status,
    required this.message,
    this.details = const [],
  });

  factory HealthComponent.fromJson(Map<String, dynamic> json) {
    final key = parseString(json['key']);
    return HealthComponent(
      key: key,
      name: parseStringOrNull(json['name']) ?? detailLabel(key),
      status: parseString(json['status'], fallback: 'Unknown'),
      message: parseString(json['message']),
      details: [
        for (final entry in asJsonMap(json['details']).entries)
          if (entry.value != null) (detailLabel(entry.key), detailValue(entry.value)),
      ],
    );
  }

  /// "free_percent" -> "Free percent".
  static String detailLabel(String key) {
    final words = key.replaceAll('_', ' ').trim();
    return words.isEmpty ? key : words[0].toUpperCase() + words.substring(1);
  }

  /// A readable form of any JSON value.
  static String detailValue(dynamic value) {
    if (value is bool) return value ? 'Yes' : 'No';
    if (value is double) {
      return value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
    }
    if (value is List) return value.isEmpty ? '--' : value.map(detailValue).join(', ');
    if (value is Map) {
      return value.isEmpty
          ? '--'
          : value.entries.map((e) => '${e.key}: ${detailValue(e.value)}').join(', ');
    }
    final text = value.toString();
    return text.isEmpty ? '--' : text;
  }
}

/// `GET /api/system/health`.
class SystemHealth {
  /// `Healthy`, `Warning`, `Critical` or `Offline`.
  final String overall;
  final List<String> affected;
  final int issueCount;
  final List<HealthComponent> components;
  final String? checkedAt;

  const SystemHealth({
    required this.overall,
    this.affected = const [],
    this.issueCount = 0,
    this.components = const [],
    this.checkedAt,
  });

  factory SystemHealth.fromJson(Map<String, dynamic> json) {
    final components = [
      for (final item in asJsonList(json['components']))
        if (item is Map) HealthComponent.fromJson(asJsonMap(item)),
    ];
    return SystemHealth(
      overall: parseString(json['overall'], fallback: 'Unknown'),
      affected: parseStringList(json['affected']),
      issueCount: parseInt(json['issue_count'],
          fallback: components.where((c) => c.status != HealthLevel.healthy).length),
      components: components,
      checkedAt: parseStringOrNull(json['checked_at']),
    );
  }

  String get summary {
    if (issueCount <= 0) return 'Every part of the system is working normally.';
    final where = affected.isEmpty ? '' : ': ${affected.join(', ')}';
    return '$issueCount ${issueCount == 1 ? 'part needs' : 'parts need'} attention$where.';
  }
}
