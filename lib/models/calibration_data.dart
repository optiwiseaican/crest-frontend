import '../utils/json_parse.dart';

/// One stored calibration.
class CalibrationData {
  final int id;
  final String calibrationId;
  final String? sensorId;
  final String deviceId;
  final String mode;

  /// ISO-8601 timestamp from the backend; empty when missing.
  final String timestamp;

  /// Null when the backend recorded no temperature.
  final double? temperatureOrNull;
  final double slopeAverage;

  /// Offset at pH 7 in mV, when the backend reports it.
  final double? offsetMv;

  /// Backend's quality band for the slope (`Excellent` / `Good` / `Poor`).
  final String? slopeStatus;
  final List<CalibrationPoint> points;
  final String? performedBy;
  final String? notes;

  /// `completed` (accepted), `failed` (stored, never applied) or `imported`
  /// (record only); null on old rows.
  final String? recordStatus;

  /// Acceptance verdict: `PASS`, `FAIL`, or null for records made before
  /// acceptance checks existed.
  final String? result;
  final List<String> failureReasons;

  /// Largest distance of a buffer from the fitted line, in pH.
  final double? maxDeviationPh;

  /// When the sensor must be calibrated again (naive local time); null for a
  /// failed or old record.
  final String? nextDueAt;

  /// True when the record was taken out of use. The record itself is kept.
  final bool invalidated;
  final String? invalidationReason;
  final String? invalidatedAt;
  final String? invalidatedByUsername;

  /// Accepted on this instrument and not invalidated.
  final bool usable;

  /// Electronic-signature stage: `PENDING`, `PREPARED`, `REVIEWED`,
  /// `APPROVED` or `REJECTED`; null when the backend did not report it.
  final String? reviewStage;
  final String? reviewStageLabel;

  /// The limits the record was judged against; null on old records.
  final Map<String, dynamic>? acceptanceProfile;

  CalibrationData({
    required this.id,
    required this.calibrationId,
    this.sensorId,
    required this.deviceId,
    required this.mode,
    required this.timestamp,
    double? temperature,
    required this.slopeAverage,
    this.offsetMv,
    this.slopeStatus,
    required this.points,
    this.performedBy,
    this.notes,
    this.recordStatus,
    this.result,
    this.failureReasons = const [],
    this.maxDeviationPh,
    this.nextDueAt,
    this.invalidated = false,
    this.invalidationReason,
    this.invalidatedAt,
    this.invalidatedByUsername,
    bool? usable,
    this.reviewStage,
    this.reviewStageLabel,
    this.acceptanceProfile,
  })  : temperatureOrNull = temperature,
        usable = usable ??
            (!invalidated && (recordStatus == null || recordStatus == 'completed'));

  /// Temperature for display code that expects a number (0 when unknown -
  /// check [temperatureOrNull] before printing it as a measurement).
  double get temperature => temperatureOrNull ?? 0.0;

  DateTime? get performedAt => parseDateTime(timestamp);

  bool get passed => result == 'PASS';
  bool get failed => result == 'FAIL' || recordStatus == 'failed';

  /// `PASS`, `FAIL`, or `—` for a record without a verdict.
  String get resultLabel => result ?? (recordStatus == 'failed' ? 'FAIL' : noResult);

  static const String noResult = '—';

  factory CalibrationData.fromJson(Map<String, dynamic> json) {
    final result = parseStringOrNull(json['result'])?.trim().toUpperCase();
    final profile = json['acceptance_profile'];
    final invalidatedAt = parseStringOrNull(json['invalidated_at']);
    final invalidated = json['invalidated'] == null
        ? invalidatedAt != null
        : parseBool(json['invalidated']);
    return CalibrationData(
      id: parseInt(json['id']),
      calibrationId: parseString(json['calibration_id']),
      sensorId: parseStringOrNull(json['sensor_id']),
      deviceId: parseString(json['device_id']),
      mode: parseString(json['mode'], fallback: '5_point'),
      timestamp: parseString(json['timestamp']),
      temperature: parseDoubleOrNull(json['temperature']),
      slopeAverage: parseDouble(json['slope_average']),
      offsetMv: parseDoubleOrNull(json['offset_mv']),
      slopeStatus: parseStringOrNull(json['slope_status']),
      points: parseList(json['points'], CalibrationPoint.fromJson, label: 'calibration point'),
      performedBy: parseStringOrNull(json['performed_by_username']) ??
          parseStringOrNull(json['performed_by']),
      notes: parseStringOrNull(json['notes']),
      recordStatus: parseStringOrNull(json['status']),
      result: (result == 'PASS' || result == 'FAIL') ? result : null,
      failureReasons: parseStringList(json['failure_reasons']),
      maxDeviationPh: parseDoubleOrNull(json['max_deviation_ph']),
      nextDueAt: parseStringOrNull(json['next_due_at']),
      invalidated: invalidated,
      invalidationReason: parseStringOrNull(json['invalidation_reason']),
      invalidatedAt: invalidatedAt,
      invalidatedByUsername: parseStringOrNull(json['invalidated_by_username']),
      usable: json['usable'] == null ? null : parseBool(json['usable']),
      reviewStage: parseStringOrNull(json['review_stage'])?.toUpperCase(),
      reviewStageLabel: parseStringOrNull(json['review_stage_label']),
      acceptanceProfile: profile is Map ? asJsonMap(profile) : null,
    );
  }
}

/// One captured buffer of a calibration.
class CalibrationPoint {
  final int step;
  final double bufferPh;
  final String bufferName;
  final double capturedVoltage;

  /// ISO-8601 capture time; empty when missing.
  final String datetime;

  /// The pH this buffer reads with the fitted calibration; null on old records.
  final double? backCalculatedPh;

  /// Distance between [backCalculatedPh] and [bufferPh]; null on old records.
  final double? deviationPh;

  CalibrationPoint({
    required this.step,
    required this.bufferPh,
    required this.bufferName,
    required this.capturedVoltage,
    required this.datetime,
    this.backCalculatedPh,
    this.deviationPh,
  });

  DateTime? get capturedAt => parseDateTime(datetime);

  factory CalibrationPoint.fromJson(Map<String, dynamic> json) {
    return CalibrationPoint(
      step: parseInt(json['step']),
      bufferPh: parseDouble(json['buffer_ph']),
      bufferName: parseString(json['buffer_name']),
      capturedVoltage: parseDouble(json['captured_voltage']),
      datetime: parseString(json['datetime']),
      backCalculatedPh: parseDoubleOrNull(json['back_calculated_ph']),
      deviationPh: parseDoubleOrNull(json['deviation_ph']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'step': step,
      'buffer_ph': bufferPh,
      'buffer_name': bufferName,
      'captured_voltage': capturedVoltage,
      'datetime': datetime,
    };
  }
}
