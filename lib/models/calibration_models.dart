class CalibrationPointDTO {
  final int stepIndex;
  final double expected;     // e.g., 4.01
  final double? measuredMv;  // captured mV
  final DateTime? capturedAt;
  final String status;       // pending/captured/ok/failed

  CalibrationPointDTO({
    required this.stepIndex,
    required this.expected,
    required this.measuredMv,
    required this.capturedAt,
    required this.status,
  });
}

class CalibrationCompletedEvent {
  final String sessionId;
  final String deviceId;
  final String sensorType;   // "ph", "ec", etc.
  final String mode;         // "5_point" | "3_point" | ...
  final String status;       // completed/failed/partial
  final double? slope;
  final double? offset;
  final double? r2;
  final double? temperatureC;
  final DateTime startedAt;
  final DateTime completedAt;
  final List<CalibrationPointDTO> points;
  final String? notes;

  CalibrationCompletedEvent({
    required this.sessionId,
    required this.deviceId,
    required this.sensorType,
    required this.mode,
    required this.status,
    required this.slope,
    required this.offset,
    required this.r2,
    required this.temperatureC,
    required this.startedAt,
    required this.completedAt,
    required this.points,
    this.notes,
  });
}
