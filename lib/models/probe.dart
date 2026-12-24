import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../utils/json_parse.dart';

String? _text(dynamic value) {
  final text = parseStringOrNull(value)?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// The lifecycle statuses of a probe (electrode), as the backend names them.
class ProbeStatus {
  const ProbeStatus._();

  static const String registered = 'Registered';
  static const String active = 'Active';
  static const String restricted = 'Restricted';
  static const String inactive = 'Inactive';
  static const String retired = 'Retired';

  /// Conditions the backend derives from the expiry date.
  static const String expiringSoon = 'Expiring soon';
  static const String expired = 'Expired';

  /// Colour of a status or a condition.
  static Color colorOf(String? status) {
    switch (status) {
      case active:
        return AppColors.success;
      case restricted:
      case expiringSoon:
        return AppColors.warning;
      case registered:
        return AppColors.info;
      case retired:
      case expired:
        return AppColors.error;
      default:
        return AppColors.textMedium;
    }
  }
}

/// One status with its meaning and where it may go next
/// (`statuses` of `GET /api/probes`).
class ProbeStatusInfo {
  final String key;
  final String meaning;
  final List<String> allowedTransitions;

  const ProbeStatusInfo({
    required this.key,
    required this.meaning,
    required this.allowedTransitions,
  });

  factory ProbeStatusInfo.fromJson(Map<String, dynamic> json) {
    final key = _text(json['key']);
    if (key == null) throw const FormatException('probe status without key');
    return ProbeStatusInfo(
      key: key,
      meaning: parseString(json['meaning']),
      allowedTransitions: parseStringList(json['allowed_transitions']),
    );
  }
}

/// Where a probe's calibration stands (`calibration` of a probe).
class ProbeCalibrationState {
  final int count;
  final int failedCount;
  final String? lastAt;
  final String? lastResult;

  /// `NOT_CALIBRATED`, `VALID`, `DUE_SOON`, `OVERDUE` or `FAILED`.
  final String? status;
  final String? label;
  final String? dueAt;
  final double? latestOffsetMv;
  final int? intervalDays;

  ProbeCalibrationState.fromJson(Map<String, dynamic> json)
      : count = parseInt(json['count']),
        failedCount = parseInt(json['failed_count']),
        lastAt = _text(json['last_at']),
        lastResult = _text(json['last_result']),
        status = _text(json['status']),
        label = _text(json['label']),
        dueAt = _text(json['due_at']),
        latestOffsetMv = parseDoubleOrNull(json['latest_offset_mv']),
        intervalDays = parseIntOrNull(json['interval_days']);

  bool get needsAttention => status == 'DUE_SOON' || status == 'OVERDUE' || status == 'FAILED';
}

/// Slope degradation across a probe's calibrations (`trend` of a probe).
class ProbeTrend {
  final String status;
  final String label;
  final String summary;
  final double? baselineSlope;
  final double? latestSlope;
  final double? previousSlope;
  final double? changeFromPrevious;
  final double? degradationPct;
  final int consecutiveDeclines;
  final int consecutiveFailures;

  ProbeTrend.fromJson(Map<String, dynamic> json)
      : status = parseString(json['status'], fallback: 'NO_DATA'),
        label = parseString(json['label'], fallback: 'No data'),
        summary = parseString(json['summary']),
        baselineSlope = parseDoubleOrNull(json['baseline_slope']),
        latestSlope = parseDoubleOrNull(json['latest_slope']),
        previousSlope = parseDoubleOrNull(json['previous_slope']),
        changeFromPrevious = parseDoubleOrNull(json['change_from_previous']),
        degradationPct = parseDoubleOrNull(json['degradation_pct']),
        consecutiveDeclines = parseInt(json['consecutive_declines']),
        consecutiveFailures = parseInt(json['consecutive_failures']);

  Color get color {
    switch (status) {
      case 'GOOD':
        return AppColors.success;
      case 'MONITOR':
      case 'WARNING':
        return AppColors.warning;
      case 'ACTION_REQUIRED':
      case 'INVESTIGATION_REQUIRED':
        return AppColors.error;
      default:
        return AppColors.textMedium;
    }
  }
}

/// Totals over all measurement sessions (`usage` of a probe).
class ProbeUsage {
  final int sessions;
  final int readings;
  final int durationSeconds;
  final String? firstUsedAt;
  final String? lastUsedAt;
  final String? lastUsedBy;

  ProbeUsage.fromJson(Map<String, dynamic> json)
      : sessions = parseInt(json['sessions']),
        readings = parseInt(json['readings']),
        durationSeconds = parseInt(json['duration_seconds']),
        firstUsedAt = _text(json['first_used_at']),
        lastUsedAt = _text(json['last_used_at']),
        lastUsedBy = _text(json['last_used_by']);

  /// "42 min" / "3 h 5 min".
  static String duration(int seconds) {
    final minutes = seconds ~/ 60;
    return minutes < 60 ? '$minutes min' : '${minutes ~/ 60} h ${minutes % 60} min';
  }
}

/// A registered probe.
class Probe {
  /// The row as received; the edit form reads the master data from it.
  final Map<String, dynamic> json;
  final String probeId;
  final String serialNumber;
  final String status;

  /// The status once expiry is taken into account ("Expired", "Expiring soon").
  final String condition;

  /// The sensor channel it is assigned to; null when unassigned.
  final String? sensorId;

  /// The sensor it is in service on: assigned there and Active or Restricted.
  final String? fittedSensorId;

  /// Statuses this probe may be moved to now; empty for a retired probe.
  final List<String> allowedTransitions;
  final bool usable;
  final bool overridable;
  final String? blockReason;
  final String? expiryDate;
  final String? operationalExpiryDate;
  final int? daysRemaining;
  final bool hasPhoto;
  final String? photoUpdatedAt;

  /// Only in the answer of `GET /api/probes/selectable`.
  final bool isCurrent;
  final ProbeCalibrationState calibration;
  final ProbeTrend trend;
  final ProbeUsage usage;

  Probe._(this.json, this.probeId)
      : serialNumber = parseString(json['serial_number']),
        status = _text(json['status']) ?? 'Unknown',
        condition = _text(json['condition']) ?? _text(json['status']) ?? 'Unknown',
        sensorId = _text(json['sensor_id']),
        fittedSensorId = _text(json['fitted_sensor_id']),
        allowedTransitions = parseStringList(json['allowed_transitions']),
        usable = parseBool(asJsonMap(json['use'])['allowed']),
        overridable = parseBool(asJsonMap(json['use'])['overridable']),
        blockReason = _text(asJsonMap(json['use'])['message']),
        expiryDate = _text(asJsonMap(json['expiry'])['expiry_date']),
        operationalExpiryDate = _text(asJsonMap(json['expiry'])['operational_expiry_date']),
        daysRemaining = parseIntOrNull(asJsonMap(json['expiry'])['days_remaining']),
        hasPhoto = parseBool(json['has_photo']),
        photoUpdatedAt = _text(json['photo_updated_at']),
        isCurrent = parseBool(json['is_current']),
        calibration = ProbeCalibrationState.fromJson(asJsonMap(json['calibration'])),
        trend = ProbeTrend.fromJson(asJsonMap(json['trend'])),
        usage = ProbeUsage.fromJson(asJsonMap(json['usage']));

  /// Throws [FormatException] for a row without an id.
  factory Probe.fromJson(Map<String, dynamic> json) {
    final id = _text(json['probe_id']);
    if (id == null) throw const FormatException('probe without probe_id');
    return Probe._(json, id);
  }

  /// A master-data column as text, or null when blank.
  String? field(String key) => _text(json[key]);

  String? get name => field('name');
  String? get statusMeaning => field('status_meaning');
  bool get isRetired => status == ProbeStatus.retired;
  bool get canAssign => !isRetired;
  bool get canEdit => !isRetired;

  /// "Mettler InLab Expert" / "InLab Expert" / null.
  String? get makeAndModel {
    final parts = [field('manufacturer'), field('model')].nonNulls;
    return parts.isEmpty ? null : parts.join(' ');
  }

  /// "Expires 2026-05-01 (12 days left)", or null without an expiry date.
  String? get expiryText {
    final date = expiryDate, days = daysRemaining;
    if (date == null) return null;
    if (days == null) return 'Expires $date';
    if (days < 0) return 'Expired $date';
    return 'Expires $date (${days == 0 ? 'last day' : '$days day${days == 1 ? '' : 's'} left'})';
  }

  /// Whether [query] occurs in what identifies the probe.
  bool matches(String query) {
    final wanted = query.trim().toLowerCase();
    if (wanted.isEmpty) return true;
    return [probeId, serialNumber, sensorId, name, field('probe_type'), makeAndModel]
        .nonNulls
        .any((text) => text.toLowerCase().contains(wanted));
  }
}

/// The groups of the probe list, in the order they are offered.
enum ProbeFilter {
  all('All'),
  active('Active'),
  expiringSoon('Expiring soon'),
  expired('Expired'),
  calibration('Calibration due'),
  restricted('Restricted'),
  registered('Registered'),
  inactive('Inactive'),
  retired('Retired');

  const ProbeFilter(this.label);

  final String label;

  bool accepts(Probe probe) {
    switch (this) {
      case all:
        return true;
      case active:
        return probe.usable;
      case calibration:
        return !probe.isRetired && probe.calibration.needsAttention;
      default:
        return probe.condition == label;
    }
  }
}

/// A calibration made with the probe.
class ProbeCalibration {
  final String calibrationId;
  final String? timestamp;
  final String? sensorId;
  final String? mode;
  final double? slope;
  final double? offsetMv;
  final String result;
  final bool accepted;
  final String? performedBy;
  final String? remarks;

  ProbeCalibration.fromJson(Map<String, dynamic> json)
      : calibrationId = parseString(json['calibration_id'], fallback: '--'),
        timestamp = _text(json['timestamp']),
        sensorId = _text(json['sensor_id']),
        mode = _text(json['mode']),
        slope = parseDoubleOrNull(json['slope_average']),
        offsetMv = parseDoubleOrNull(json['offset_mv']),
        result = _text(json['result_label']) ?? '--',
        accepted = parseBool(json['accepted']),
        performedBy = _text(json['performed_by']),
        remarks = _text(json['invalidation_reason']) ??
            _text(parseStringList(json['failure_reasons']).join(' '));
}

/// A period the probe was in service on a sensor.
class ProbeAssignment {
  final String sensorId;
  final String? assignedAt;
  final String? assignedBy;
  final String? reason;
  final String? unassignedAt;
  final String? unassignedBy;
  final String? endReason;

  ProbeAssignment.fromJson(Map<String, dynamic> json)
      : sensorId = parseString(json['sensor_id'], fallback: '--'),
        assignedAt = _text(json['assigned_at']),
        assignedBy = _text(json['assigned_by_username']),
        reason = _text(json['reason']),
        unassignedAt = _text(json['unassigned_at']),
        unassignedBy = _text(json['unassigned_by_username']),
        endReason = _text(json['end_reason']);
}

/// A period a sensor page was open with the probe fitted.
class ProbeSession {
  final String sensorId;
  final String? username;
  final String? startedAt;
  final String? endedAt;
  final bool inProgress;
  final int durationSeconds;

  ProbeSession.fromJson(Map<String, dynamic> json)
      : sensorId = parseString(json['sensor_id'], fallback: '--'),
        username = _text(json['username']),
        startedAt = _text(json['started_at']),
        endedAt = _text(json['ended_at']),
        inProgress = parseBool(json['in_progress']),
        durationSeconds = parseInt(json['duration_seconds']);
}

/// One entry of a probe's lifecycle (`events` of `GET /api/probes/{id}`).
class ProbeEvent {
  final String event;
  final String? oldStatus;
  final String? newStatus;
  final String? sensorId;
  final String? detail;
  final String? reason;
  final String? performedBy;
  final String? createdAt;

  ProbeEvent.fromJson(Map<String, dynamic> json)
      : event = parseString(json['event'], fallback: 'event'),
        oldStatus = _text(json['old_status']),
        newStatus = _text(json['new_status']),
        sensorId = _text(json['sensor_id']),
        detail = _text(json['detail']),
        reason = _text(json['reason']),
        performedBy = _text(json['performed_by_username']),
        createdAt = _text(json['created_at']);

  /// "STATUS_CHANGED" -> "Status changed".
  String get label => sentenceOf(event, fallback: 'Event');

  static String sentenceOf(String code, {String fallback = '--'}) {
    final words = code.replaceAll('_', ' ').trim().toLowerCase();
    return words.isEmpty ? fallback : words[0].toUpperCase() + words.substring(1);
  }

  /// "Registered → Active", or null when the status did not change.
  String? get transition {
    if (newStatus == null || oldStatus == newStatus) return null;
    return oldStatus == null ? newStatus : '$oldStatus → $newStatus';
  }
}

/// One entry of the audit trail about the probe.
class ProbeAuditEntry {
  final String action;
  final String? timestamp;
  final String? user;
  final String? oldValue;
  final String? newValue;
  final String? reason;

  ProbeAuditEntry.fromJson(Map<String, dynamic> json)
      : action = ProbeEvent.sentenceOf(parseString(json['action'])),
        timestamp = _text(json['timestamp']),
        user = _text(json['performed_by_name']) ?? _text(json['performed_by_username']),
        oldValue = _text(json['old_value']),
        newValue = _text(json['new_value']),
        reason = _text(json['reason']);
}

class ProbeAuditPage {
  final List<ProbeAuditEntry> entries;
  final int page;
  final int pageSize;
  final int total;

  ProbeAuditPage.fromJson(Map<String, dynamic> json)
      : entries = parseList(json['rows'], ProbeAuditEntry.fromJson, label: 'probe audit entry'),
        page = parseInt(json['page']),
        pageSize = parseInt(json['page_size'], fallback: 20),
        total = parseInt(json['total']);

  int get pages => total <= 0 ? 1 : (total - 1) ~/ pageSize + 1;
}

/// `GET /api/probes/{id}`: the probe with its latest history, newest first.
class ProbeProfile {
  final Probe probe;
  final List<ProbeCalibration> calibrations;
  final List<ProbeAssignment> assignments;
  final List<ProbeSession> sessions;
  final List<ProbeEvent> events;

  ProbeProfile.fromJson(Map<String, dynamic> json)
      : probe = Probe.fromJson(asJsonMap(json['probe'])),
        calibrations =
            parseList(json['calibrations'], ProbeCalibration.fromJson, label: 'calibration'),
        assignments = parseList(json['assignments'], ProbeAssignment.fromJson, label: 'assignment'),
        sessions = parseList(json['sessions'], ProbeSession.fromJson, label: 'probe session'),
        events = parseList(json['events'], ProbeEvent.fromJson, label: 'probe event');

  /// The accepted calibrations the trend compares, oldest first: those made
  /// with the same method as the latest accepted one.
  List<ProbeCalibration> get trendPoints {
    final accepted = [
      for (final c in calibrations)
        if (c.accepted && c.slope != null && parseDateTime(c.timestamp) != null) c,
    ];
    if (accepted.isEmpty) return const [];
    return accepted.where((c) => c.mode == accepted.first.mode).toList().reversed.toList();
  }
}

/// Checks of the probe form (unit tested). The limits are the backend's.
class ProbeValidation {
  const ProbeValidation._();

  static const int maxProbeIdLength = 60;
  static const int maxNotesLength = 500;
  static const int maxLifeMonths = 600;
  static const int maxIntervalDays = 3650;

  static String? required(String value, String what, int max) =>
      value.trim().isEmpty ? 'Enter $what.' : optional(value, max);

  static String? optional(String value, int max) =>
      value.trim().length > max ? 'Use at most $max characters.' : null;

  /// Blank is fine: the instrument then gives the next free number.
  static String? probeId(String value) {
    final text = value.trim();
    if (text.isNotEmpty && !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(text)) {
      return 'Use letters, numbers, dots, hyphens and underscores only.';
    }
    return optional(text, maxProbeIdLength);
  }

  /// A whole number from 0 to [max]; blank counts as 0.
  static String? number(String value, int max) {
    final text = value.trim();
    if (text.isEmpty) return null;
    final number = int.tryParse(text);
    return number == null || number < 0 || number > max
        ? 'Enter a whole number from 0 to $max.'
        : null;
  }
}
