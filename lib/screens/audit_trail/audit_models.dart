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

/// The activity tabs of the "all users" list and the audit categories each one shows.
enum AuditTab {
  all('All Audit Logs', []),
  user('User Activity', ['USER']),
  device('Device Activity', ['DEVICE', 'PROBE', 'MACHINE']),
  calibration('Calibration Activity', ['CALIBRATION']),
  measurement('Measurement Activity', ['MEASUREMENT']),
  system('System Activity', ['SYSTEM', 'GENERAL', 'UNKNOWN']),
  report('Report / Print / Export', ['REPORT_PRINT_EXPORT']),
  backup('Backup / Restore', ['BACKUP_RESTORE']),
  signature('E-Signature Activity', ['E_SIGNATURE']),
  admin('Admin / Support Activity', ['ADMIN_SUPPORT']),
  alarm('Alarm Activity', ['ALARM']);

  final String label;
  final List<String> categories;
  const AuditTab(this.label, this.categories);

  /// Records in this tab, from the `category_counts` of the list.
  int count(Map<String, int> counts) => this == all
      ? counts.values.fold(0, (sum, n) => sum + n)
      : categories.fold(0, (sum, category) => sum + (counts[category] ?? 0));
}

/// Order of the "all users" list, as the backend names it.
enum AuditSort {
  time('time'),
  sequenceAscending('sequence_asc'),
  sequenceDescending('sequence_desc');

  final String key;
  const AuditSort(this.key);
}

/// The files the audit trail can be turned into.
enum AuditFile {
  csv('/api/audit/export', 'csv'),
  pdf('/api/audit/export-pdf', 'pdf'),
  excel('/api/audit/export-xlsx', 'xlsx'),
  print('/api/audit/print', 'pdf');

  final String path;
  final String extension;
  const AuditFile(this.path, this.extension);
}

/// The number in "AUID-07", "auid 7" or "7"; null when there is none.
int? auditSequence(String text) {
  final match = RegExp(r'^\s*(?:AUID[-\s]*)?(\d{1,18})\s*$', caseSensitive: false).firstMatch(text);
  final value = match == null ? null : int.parse(match.group(1)!);
  return value == 0 ? null : value;
}

/// A local calendar day as the backend expects it: `2026-01-31`.
String auditDay(DateTime day) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-${two(day.day)}';
}

/// The filters of the "all users" audit list. [toQuery] is sent unchanged to
/// the list and to every export, so a file always matches what is on screen.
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

  final AuditTab tab;
  final String? role;
  final String? sensorId;
  final String? probeId;

  /// Id of the affected record; the whole id when [recordExact], otherwise part of it.
  final String recordId;
  final bool recordExact;

  /// An audit sequence number as typed: "7" or "AUID-07".
  final String sequence;

  const AuditFilters({
    this.range = AuditRange.last7,
    this.customFrom,
    this.customTo,
    this.userId,
    this.action,
    this.module,
    this.result,
    this.search = '',
    this.tab = AuditTab.all,
    this.role,
    this.sensorId,
    this.probeId,
    this.recordId = '',
    this.recordExact = false,
    this.sequence = '',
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
    AuditTab? tab,
    String? Function()? role,
    String? Function()? sensorId,
    String? Function()? probeId,
    String? recordId,
    bool? recordExact,
    String? sequence,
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
        tab: tab ?? this.tab,
        role: role != null ? role() : this.role,
        sensorId: sensorId != null ? sensorId() : this.sensorId,
        probeId: probeId != null ? probeId() : this.probeId,
        recordId: recordId ?? this.recordId,
        recordExact: recordExact ?? this.recordExact,
        sequence: sequence ?? this.sequence,
      );

  /// How many of the filters behind "More filters" are in use.
  int get moreCount => [
        module != null,
        userId != null,
        role != null,
        action != null,
        result != null,
        recordId.trim().isNotEmpty,
        sensorId != null,
        probeId != null,
        sequence.trim().isNotEmpty,
      ].where((used) => used).length;

  /// True when nothing differs from what the screen opens with.
  bool get isDefault =>
      range == AuditRange.last7 &&
      tab == AuditTab.all &&
      moreCount == 0 &&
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

  /// Query parameters for `/api/audit/all` and every [AuditFile].
  /// Unused filters are null, which the API client drops.
  Map<String, dynamic> toQuery({DateTime? now}) {
    final (from, to) = days(now: now);
    final text = search.trim();
    final record = recordId.trim();
    return {
      'category': tab.categories.isEmpty ? null : tab.categories.join(','),
      'role': role,
      'sensor_id': sensorId,
      'probe_id': probeId,
      'record_id': record.isEmpty ? null : record,
      'record_exact': record.isNotEmpty && recordExact ? true : null,
      'sequence': auditSequence(sequence),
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
