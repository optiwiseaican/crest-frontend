import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../utils/json_parse.dart';

/// Date ranges offered in the audit filter.
enum AuditRange { all, today, last7, last30, last90, custom }

const Map<AuditRange, String> kAuditRangeLabels = {
  AuditRange.all: 'All time',
  AuditRange.today: 'Today',
  AuditRange.last7: 'Last 7 days',
  AuditRange.last30: 'Last 30 days',
  AuditRange.last90: 'Last 90 days',
  AuditRange.custom: 'Custom',
};

/// A local calendar day as the backend expects it: `2026-01-31`.
String auditDay(DateTime day) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-${two(day.day)}';
}

/// The filters of the "all users" audit list. [toQuery] is sent unchanged to
/// the list and to both exports, so a file always matches what is on screen.
class AuditFilters {
  final AuditRange range;

  /// Only used with [AuditRange.custom]; either end may be left open.
  final DateTime? customFrom;
  final DateTime? customTo;

  final int? userId;
  final String? action;
  final String? module;
  final String? result;
  final String search;

  const AuditFilters({
    this.range = AuditRange.last7,
    this.customFrom,
    this.customTo,
    this.userId,
    this.action,
    this.module,
    this.result,
    this.search = '',
  });

  /// Pass a closure for each value to change; `() => null` clears it.
  AuditFilters copyWith({
    AuditRange? range,
    DateTime? Function()? customFrom,
    DateTime? Function()? customTo,
    int? Function()? userId,
    String? Function()? action,
    String? Function()? module,
    String? Function()? result,
    String? search,
  }) =>
      AuditFilters(
        range: range ?? this.range,
        customFrom: customFrom != null ? customFrom() : this.customFrom,
        customTo: customTo != null ? customTo() : this.customTo,
        userId: userId != null ? userId() : this.userId,
        action: action != null ? action() : this.action,
        module: module != null ? module() : this.module,
        result: result != null ? result() : this.result,
        search: search ?? this.search,
      );

  /// True when nothing differs from what the screen opens with.
  bool get isDefault =>
      range == AuditRange.last7 &&
      userId == null &&
      action == null &&
      module == null &&
      result == null &&
      search.trim().isEmpty;

  /// First and last local day of the range (inclusive); null means open.
  (DateTime?, DateTime?) days({DateTime? now}) {
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);
    DateTime back(int days) => DateTime(today.year, today.month, today.day - (days - 1));
    switch (range) {
      case AuditRange.all:
        return (null, null);
      case AuditRange.today:
        return (today, today);
      case AuditRange.last7:
        return (back(7), today);
      case AuditRange.last30:
        return (back(30), today);
      case AuditRange.last90:
        return (back(90), today);
      case AuditRange.custom:
        return (customFrom, customTo);
    }
  }

  /// Query parameters for `/api/audit/all`, `/export` and `/export-pdf`.
  /// Unused filters are null, which the API client drops.
  Map<String, dynamic> toQuery({DateTime? now}) {
    final (from, to) = days(now: now);
    final text = search.trim();
    return {
      'user_id': userId,
      'action': action,
      'module': module,
      'result': result,
      'date_from': from == null ? null : auditDay(from),
      'date_to': to == null ? null : auditDay(to),
      'search': text.isEmpty ? null : text,
    };
  }
}

/// "SYSTEM_SETTINGS" -> "SYSTEM SETTINGS"; "-" when the row has no module.
String auditModuleLabel(dynamic module) {
  final text = parseString(module).trim().replaceAll('_', ' ');
  return text.isEmpty ? '-' : text;
}

/// The outcome shown in the result pill: `result` when the row has one,
/// otherwise the older `status`. Always upper case.
String auditResultLabel(Map<String, dynamic> row) {
  final result = parseString(row['result']).trim();
  if (result.isNotEmpty) return result.toUpperCase();
  final status = parseString(row['status']).trim();
  return status.isEmpty ? 'SUCCESS' : status.toUpperCase();
}

/// Colour of a result pill.
Color auditResultColor(String result) {
  switch (result.toUpperCase()) {
    case 'SUCCESS':
      return AppColors.success;
    case 'FAILED':
    case 'REJECTED':
      return AppColors.error;
    case 'DENIED':
    case 'BLOCKED':
      return const Color(0xFFC2410C);
    case 'WARNING':
      return AppColors.warning;
    case 'CANCELLED':
      return AppColors.textMedium;
    default:
      return AppColors.info;
  }
}

/// One entry of a row's `changes` list.
class AuditChange {
  final String field;
  final String oldValue;
  final String newValue;

  const AuditChange({required this.field, required this.oldValue, required this.newValue});

  static String _value(dynamic value, String? unit) {
    if (value == null) return '-';
    final text = value.toString();
    if (text.isEmpty) return '-';
    return unit == null ? text : '$text $unit';
  }

  factory AuditChange.fromJson(Map<String, dynamic> json) {
    final unit = parseStringOrNull(json['unit']);
    return AuditChange(
      field: parseString(json['field'], fallback: '-'),
      oldValue: _value(json['old'], unit),
      newValue: _value(json['new'], unit),
    );
  }
}

/// The `changes` of an audit row; malformed entries are skipped.
List<AuditChange> auditChanges(Map<String, dynamic> row) => [
      for (final entry in asJsonList(row['changes']))
        if (entry is Map) AuditChange.fromJson(asJsonMap(entry)),
    ];

/// Answer of `GET /api/audit/verify`.
class AuditVerifyResult {
  final bool valid;
  final int verifiedRecords;
  final int? failedRecordId;
  final String? failedSequence;
  final String? reason;
  final DateTime? checkedAt;

  const AuditVerifyResult({
    required this.valid,
    this.verifiedRecords = 0,
    this.failedRecordId,
    this.failedSequence,
    this.reason,
    this.checkedAt,
  });

  factory AuditVerifyResult.fromJson(Map<String, dynamic> json) => AuditVerifyResult(
        // Anything but an explicit `true` is a failure.
        valid: json['valid'] == true,
        verifiedRecords: parseInt(json['verified_records']),
        failedRecordId: parseIntOrNull(json['failed_record_id']),
        failedSequence: parseStringOrNull(json['failed_sequence']),
        reason: parseStringOrNull(json['reason']),
        checkedAt: parseDateTime(json['checked_at']),
      );

  /// "128 records verified" or "Integrity failure at AUID-07: hash mismatch".
  String get message {
    if (valid) {
      return verifiedRecords == 1 ? '1 record verified' : '$verifiedRecords records verified';
    }
    final where = failedSequence ?? (failedRecordId == null ? null : 'record #$failedRecordId');
    final why = reason ?? 'the audit trail could not be verified';
    return where == null ? 'Integrity failure: $why' : 'Integrity failure at $where: $why';
  }
}
