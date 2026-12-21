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

  /// A probe in service occupies its sensor channel and cannot be moved.
  static bool inService(String? status) => status == active || status == restricted;

  /// Whether a probe in [status] may be assigned to another sensor (or none).
  /// The backend refuses it for Active, Restricted and Retired probes.
  static bool canAssign(String? status) => status == registered || status == inactive;

  static Color colorOf(String? status) {
    switch (status) {
      case active:
        return AppColors.success;
      case restricted:
        return AppColors.warning;
      case registered:
        return AppColors.info;
      case retired:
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

/// A registered probe.
class Probe {
  final String probeId;
  final String serialNumber;
  final String? manufacturer;
  final String? model;

  /// The sensor channel it is assigned to; null when unassigned.
  final String? sensorId;
  final String status;
  final String? notes;
  final String? registeredAt;
  final String? registeredBy;
  final String? activatedAt;
  final String? retiredAt;

  /// Statuses this probe may be moved to now; empty for a retired probe.
  final List<String> allowedTransitions;
  final String? statusMeaning;

  const Probe({
    required this.probeId,
    required this.serialNumber,
    this.manufacturer,
    this.model,
    this.sensorId,
    required this.status,
    this.notes,
    this.registeredAt,
    this.registeredBy,
    this.activatedAt,
    this.retiredAt,
    this.allowedTransitions = const [],
    this.statusMeaning,
  });

  /// Throws [FormatException] for a row without an id.
  factory Probe.fromJson(Map<String, dynamic> json) {
    final id = _text(json['probe_id']);
    if (id == null) throw const FormatException('probe without probe_id');
    return Probe(
      probeId: id,
      serialNumber: parseString(json['serial_number']),
      manufacturer: _text(json['manufacturer']),
      model: _text(json['model']),
      sensorId: _text(json['sensor_id']),
      status: _text(json['status']) ?? 'Unknown',
      notes: _text(json['notes']),
      registeredAt: _text(json['registered_at']),
      registeredBy: _text(json['registered_by_username']),
      activatedAt: _text(json['activated_at']),
      retiredAt: _text(json['retired_at']),
      allowedTransitions: parseStringList(json['allowed_transitions']),
      statusMeaning: _text(json['status_meaning']),
    );
  }

  bool get canChangeStatus => allowedTransitions.isNotEmpty;
  bool get canAssign => ProbeStatus.canAssign(status);

  /// "Mettler InLab Expert" / "InLab Expert" / null.
  String? get makeAndModel {
    final parts = [if (manufacturer != null) manufacturer!, if (model != null) model!];
    return parts.isEmpty ? null : parts.join(' ');
  }
}

/// One entry of a probe's history (`events` of `GET /api/probes/{id}`).
class ProbeEvent {
  final String event;
  final String? oldStatus;
  final String? newStatus;
  final String? sensorId;
  final String? detail;
  final String? reason;
  final String? performedBy;
  final String? createdAt;

  const ProbeEvent({
    required this.event,
    this.oldStatus,
    this.newStatus,
    this.sensorId,
    this.detail,
    this.reason,
    this.performedBy,
    this.createdAt,
  });

  factory ProbeEvent.fromJson(Map<String, dynamic> json) => ProbeEvent(
        event: parseString(json['event'], fallback: 'event'),
        oldStatus: _text(json['old_status']),
        newStatus: _text(json['new_status']),
        sensorId: _text(json['sensor_id']),
        detail: _text(json['detail']),
        reason: _text(json['reason']),
        performedBy: _text(json['performed_by_username']),
        createdAt: _text(json['created_at']),
      );

  /// "status_changed" -> "Status changed".
  String get label {
    final words = event.replaceAll('_', ' ').trim();
    return words.isEmpty ? 'Event' : words[0].toUpperCase() + words.substring(1);
  }

  /// "Registered → Active", or null when the status did not change.
  String? get transition {
    if (newStatus == null || oldStatus == newStatus) return null;
    return oldStatus == null ? newStatus : '$oldStatus → $newStatus';
  }
}

/// Checks of the "Register probe" form (unit tested). Lengths are the backend's.
class ProbeValidation {
  const ProbeValidation._();

  static const int maxProbeIdLength = 60;
  static const int maxSerialLength = 80;
  static const int maxMakeLength = 80;
  static const int maxNotesLength = 500;

  static String? _required(String value, String what, int max) {
    final text = value.trim();
    if (text.isEmpty) return 'Enter $what.';
    if (text.length > max) return 'Use at most $max characters.';
    return null;
  }

  static String? probeId(String value) => _required(value, 'a probe ID', maxProbeIdLength);
  static String? serialNumber(String value) =>
      _required(value, 'the serial number', maxSerialLength);

  static String? optional(String value, int max) =>
      value.trim().length > max ? 'Use at most $max characters.' : null;
}
