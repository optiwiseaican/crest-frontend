

class CalibrationRow {
  final int index;
  double bufferPh;
  double? capturedVoltage;
  double? phAfterCal;
  double? slope;
  String? dateTime;
  double? livePhReading; // ADD THIS LINE

  CalibrationRow({
    required this.index,
    required this.bufferPh,
    this.capturedVoltage,
    this.phAfterCal,
    this.slope,
    this.dateTime,
    this.livePhReading, // ADD THIS LINE
  });

  bool get isCaptured => capturedVoltage != null;
}
