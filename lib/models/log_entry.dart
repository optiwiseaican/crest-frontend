import '../utils/json_parse.dart';

/// One recorded measurement.
class LogEntry {
  final int? id;
  final String displayId;
  final int? userId;
  final String? userName;
  final String? sensorId;

  /// Timestamp as sent by the backend (ISO-8601); empty when missing.
  final String dateTime;
  final double ph;
  final double temperature;
  final String field1;
  final String field2;
  final String field3;
  final String customField1;
  final String customField2;
  final String mode;

  /// True when [temperature] is the instrument's 25 °C fallback, not a measurement.
  final bool tempIsFallback;

  /// Permanent record id (`MEAS-...`); null for rows made before records
  /// carried one.
  final String? recordId;

  /// When the record was made, in UTC, as sent by the backend.
  final String? timestampUtc;

  /// Electrode voltage (mV) the pH was computed from.
  final double? voltageMv;

  /// The calibration (`CAL-...`) and probe in use when it was recorded.
  final String? calibrationId;
  final String? probeId;

  /// Role of the user at the time of recording.
  final String? userRole;

  /// SHA-256 over the record's content; checked by "Verify records".
  final String? recordHash;

  LogEntry({
    this.id,
    required this.displayId,
    this.userId,
    this.userName,
    this.sensorId,
    required this.dateTime,
    required this.ph,
    required this.temperature,
    required this.field1,
    required this.field2,
    required this.field3,
    required this.customField1,
    required this.customField2,
    required this.mode,
    this.tempIsFallback = false,
    this.recordId,
    this.timestampUtc,
    this.voltageMv,
    this.calibrationId,
    this.probeId,
    this.userRole,
    this.recordHash,
  });

  /// Throws [FormatException] when the row has no usable reading, so callers
  /// using `parseList` skip it instead of showing a made-up 0.00.
  factory LogEntry.fromJson(Map<String, dynamic> json) {
    final ph = parseDoubleOrNull(json['ph']);
    if (ph == null) throw const FormatException('log row without a pH value');
    final id = parseIntOrNull(json['id']);

    return LogEntry(
      id: id,
      displayId: 'ID-${(id ?? 0).toString().padLeft(3, '0')}',
      userId: parseIntOrNull(json['user_id']),
      userName: parseStringOrNull(json['user_name']) ?? parseStringOrNull(json['username']),
      sensorId: parseStringOrNull(json['sensor_id']),
      dateTime: parseString(json['date_time']),
      ph: ph,
      temperature: parseDouble(json['temperature']),
      field1: parseString(json['field1']),
      field2: parseString(json['field2']),
      field3: parseString(json['field3']),
      customField1: parseString(json['custom_field_1']),
      customField2: parseString(json['custom_field_2']),
      mode: parseString(json['mode']),
      tempIsFallback: parseBool(json['temp_is_fallback']),
      recordId: _text(json['record_id']),
      timestampUtc: _text(json['timestamp_utc']),
      voltageMv: parseDoubleOrNull(json['voltage_mv']),
      calibrationId: _text(json['calibration_id']),
      probeId: _text(json['probe_id']),
      userRole: _text(json['user_role']),
      recordHash: _text(json['record_hash']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (userName != null) 'user_name': userName,
      if (sensorId != null) 'sensor_id': sensorId,
      'date_time': dateTime,
      'ph': ph,
      'temperature': temperature,
      'field1': field1,
      'field2': field2,
      'field3': field3,
      'custom_field_1': customField1,
      'custom_field_2': customField2,
      'mode': mode,
      'temp_is_fallback': tempIsFallback,
      if (recordId != null) 'record_id': recordId,
      if (timestampUtc != null) 'timestamp_utc': timestampUtc,
      if (voltageMv != null) 'voltage_mv': voltageMv,
      if (calibrationId != null) 'calibration_id': calibrationId,
      if (probeId != null) 'probe_id': probeId,
      if (userRole != null) 'user_role': userRole,
      if (recordHash != null) 'record_hash': recordHash,
    };
  }

  /// Trimmed text, or null when missing or blank.
  static String? _text(dynamic value) {
    final text = parseStringOrNull(value)?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  /// Parsed [dateTime] in local time, or null when it is missing/invalid.
  DateTime? get timestamp => parseDateTime(dateTime);

  /// `dd/MM/yyyy`, or `--` when there is no valid timestamp.
  String get formattedDate {
    final dt = timestamp;
    if (dt == null) return '--';
    return '${_two(dt.day)}/${_two(dt.month)}/${dt.year}';
  }

  /// `HH:mm:ss`, or `--` when there is no valid timestamp.
  String get formattedTime {
    final dt = timestamp;
    if (dt == null) return '--';
    return '${_two(dt.hour)}:${_two(dt.minute)}:${_two(dt.second)}';
  }

  String get formattedPh => ph.toStringAsFixed(2);
  String get formattedTemp => temperature.toStringAsFixed(1);

  static String _two(int v) => v.toString().padLeft(2, '0');
}

class LogFieldConfig {
  final String label;
  final String value;

  LogFieldConfig({required this.label, required this.value});

  factory LogFieldConfig.fromJson(Map<String, dynamic> json) {
    return LogFieldConfig(
      label: parseString(json['label']),
      value: parseString(json['value']),
    );
  }

  Map<String, dynamic> toJson() => {'label': label, 'value': value};
}

/// Result of `GET /api/logs/verify`: every permanent measurement record is
/// re-hashed and compared with the hash stored when it was made.
class LogVerification {
  final bool valid;
  final int verifiedRecords;

  /// Record ids whose content no longer matches (at most 100 are sent).
  final List<String> failedRecordIds;

  /// Rows recorded before records carried a hash; they cannot be checked.
  final int legacyRecordsWithoutHash;

  const LogVerification({
    required this.valid,
    required this.verifiedRecords,
    required this.failedRecordIds,
    required this.legacyRecordsWithoutHash,
  });

  factory LogVerification.fromJson(Map<String, dynamic> json) {
    final failed = parseStringList(json['failed_record_ids']);
    return LogVerification(
      // Never report "valid" when failures are listed.
      valid: parseBool(json['valid']) && failed.isEmpty,
      verifiedRecords: parseInt(json['verified_records']),
      failedRecordIds: failed,
      legacyRecordsWithoutHash: parseInt(json['legacy_records_without_hash']),
    );
  }

  String get headline => valid
      ? 'All $verifiedRecords measurement records are unchanged.'
      : '${failedRecordIds.length} of $verifiedRecords measurement records '
          'no longer match their stored hash.';

  /// Null when every row could be checked.
  String? get legacyNote => legacyRecordsWithoutHash <= 0
      ? null
      : '$legacyRecordsWithoutHash older records were made before hashing and cannot be checked.';
}
