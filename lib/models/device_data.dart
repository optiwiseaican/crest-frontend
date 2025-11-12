import '../utils/sensor_type.dart';

class DeviceData {
  final double ph;
  final double ec;
  final double dox; // <-- ADDED
  final double temperature;
  final double voltage;
  final double voltageMv;
  final double battery;
  final double slope;
  final bool isConnected;
  final String deviceId;
  final bool calibrationActive;
  final String status;
  final int? calibrationStep;
  final double? expectedBufferPh;
  final String dataSource;
  final Map<SensorType, bool> sensorsConnected;
  final bool isCalibrated;
  final double? lastCalibrationTimestamp;
  final String? lastCalibrationMode;

  // --- ADDED Summary Fields ---
  final String activeSensors;
  final String logsToday;
  final String activeAlerts;
  final String lastCalibration;

  DeviceData({
    this.ph = 0.0,
    this.ec = 0.0,
    this.dox = 0.0, // <-- ADDED
    this.temperature = 0.0,
    this.voltage = 0.0,
    this.voltageMv = 0.0,
    this.battery = 0.0,
    this.slope = 0.0,
    this.isConnected = false,
    this.deviceId = 'EPT2006',
    this.calibrationActive = false,
    this.status = 'RUN',
    this.calibrationStep,
    this.expectedBufferPh,
    this.dataSource = 'dummy',
    this.sensorsConnected = const {
      SensorType.ph: false,
      SensorType.ec: false,
      SensorType.dox: false, // <-- ADDED
    },
    this.isCalibrated = false,
    this.lastCalibrationTimestamp,
    this.lastCalibrationMode,
    // --- ADDED Summary Fields ---
    this.activeSensors = '',
    this.logsToday = '',
    this.activeAlerts = '',
    this.lastCalibration = '',
  });

  DeviceData copyWith({
    double? ph,
    double? ec,
    double? dox, // <-- ADDED
    double? temperature,
    double? voltage,
    double? voltageMv,
    double? battery,
    double? slope,
    bool? isConnected,
    String? deviceId,
    bool? calibrationActive,
    String? status,
    int? calibrationStep,
    double? expectedBufferPh,
    String? dataSource,
    Map<SensorType, bool>? sensorsConnected,
    bool? isCalibrated,
    double? lastCalibrationTimestamp,
    String? lastCalibrationMode,
    // --- ADDED Summary Fields ---
    String? activeSensors,
    String? logsToday,
    String? activeAlerts,
    String? lastCalibration,
  }) {
    return DeviceData(
      ph: ph ?? this.ph,
      ec: ec ?? this.ec,
      dox: dox ?? this.dox, // <-- ADDED
      temperature: temperature ?? this.temperature,
      voltage: voltage ?? this.voltage,
      voltageMv: voltageMv ?? this.voltageMv,
      battery: battery ?? this.battery,
      slope: slope ?? this.slope,
      isConnected: isConnected ?? this.isConnected,
      deviceId: deviceId ?? this.deviceId,
      calibrationActive: calibrationActive ?? this.calibrationActive,
      status: status ?? this.status,
      calibrationStep: calibrationStep ?? this.calibrationStep,
      expectedBufferPh: expectedBufferPh ?? this.expectedBufferPh,
      dataSource: dataSource ?? this.dataSource,
      sensorsConnected: sensorsConnected ?? this.sensorsConnected,
      isCalibrated: isCalibrated ?? this.isCalibrated,
      lastCalibrationTimestamp:
      lastCalibrationTimestamp ?? this.lastCalibrationTimestamp,
      lastCalibrationMode: lastCalibrationMode ?? this.lastCalibrationMode,
      // --- ADDED Summary Fields ---
      activeSensors: activeSensors ?? this.activeSensors,
      logsToday: logsToday ?? this.logsToday,
      activeAlerts: activeAlerts ?? this.activeAlerts,
      lastCalibration: lastCalibration ?? this.lastCalibration,
    );
  }

  double getValue(SensorType type) => switch (type) {
    SensorType.ph => ph,
    SensorType.ec => ec,
    SensorType.dox => dox, // <-- ADDED
  };

  String get connectionStatusMessage {
    if (dataSource == 'dummy') {
      return 'Using simulated data';
    } else if (dataSource == 'real_sensor') {
      return 'Connected to real sensor';
    } else if (dataSource == 'fallback_dummy') {
      return 'Real sensor not found - using simulated data';
    }
    return 'Unknown status';
  }

  bool get isUsingRealSensor => dataSource == 'real_sensor';
  bool get isSensorMissing => dataSource == 'fallback_dummy';

  String get lastCalibrationReadable {
    if (lastCalibrationTimestamp == null) return 'Never calibrated';

    final dt = DateTime.fromMillisecondsSinceEpoch(
      (lastCalibrationTimestamp! * 1000).toInt(),
    );
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inMinutes < 1) {
      return 'Just now';
    } else if (diff.inHours < 1) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inDays < 1) {
      return '${diff.inHours}h ago';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    } else {
      return '${(diff.inDays / 7).floor()}w ago';
    }
  }
}