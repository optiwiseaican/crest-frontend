class DeviceData {
  final String device;
  final String status;
  final String pH;
  final String temp;
  final String bat;
  final String voltageDisplay;
  final bool calibrationActive;
  final String? calibrationStep;
  final double? expectedBufferPh;
  final int calMode;
  final int currentBufferIndex;
  final List<double> bufferValue;
  final List<double> phCalValue;
  final List<double> phCalCoeff;
  final List<double> bufSlope;
  final double slopeTotal;
  final AdcData adc;
  final SensorsConnected sensorsConnected;
  final String dataSource;
  final bool isCalibrated;
  final String? lastCalibrationTimestamp;

  // Summary fields
  final int activeSensors;
  final int logsToday;
  final int activeAlerts;
  final String lastCalibration;

  DeviceData({
    required this.device,
    required this.status,
    required this.pH,
    required this.temp,
    required this.bat,
    required this.voltageDisplay,
    required this.calibrationActive,
    this.calibrationStep,
    this.expectedBufferPh,
    required this.calMode,
    required this.currentBufferIndex,
    required this.bufferValue,
    required this.phCalValue,
    required this.phCalCoeff,
    required this.bufSlope,
    required this.slopeTotal,
    required this.adc,
    required this.sensorsConnected,
    required this.dataSource,
    required this.isCalibrated,
    this.lastCalibrationTimestamp,
    this.activeSensors = 0,
    this.logsToday = 0,
    this.activeAlerts = 0,
    this.lastCalibration = 'Never',
  });

  factory DeviceData.fromJson(Map<String, dynamic> json) {
    return DeviceData(
      device: json['device'] ?? 'EPT2006',
      status: json['status'] ?? 'INIT',
      pH: json['pH']?.toString() ?? '0.00',
      temp: json['temp']?.toString() ?? '0.0',
      bat: json['bat']?.toString() ?? '0.00',
      voltageDisplay: json['voltage_mv']?.toString() ?? '0.00',
      calibrationActive: json['calibration_active'] ?? false,
      calibrationStep: json['calibration_step'],
      expectedBufferPh: json['expected_buffer_ph']?.toDouble(),
      calMode: json['cal_mode'] ?? 5,
      currentBufferIndex: json['current_buffer_index'] ?? 0,
      bufferValue: (json['bufferValue'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList() ??
          [],
      phCalValue: (json['phCalValue'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList() ??
          [],
      phCalCoeff: (json['phCalCoeff'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList() ??
          [],
      bufSlope: (json['buf_slope'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList() ??
          [],
      slopeTotal: json['slope_total']?.toDouble() ?? 0.0,
      adc: AdcData.fromJson(json['adc'] ?? {}),
      sensorsConnected:
      SensorsConnected.fromJson(json['sensors_connected'] ?? {}),
      dataSource: json['data_source'] ?? 'real_sensor',
      isCalibrated: json['is_calibrated'] ?? false,
      lastCalibrationTimestamp: json['last_calibration_timestamp'],
      activeSensors: json['active_sensors'] ?? 0,
      logsToday: json['logs_today'] ?? 0,
      activeAlerts: json['active_alerts'] ?? 0,
      lastCalibration: json['last_calibration'] ?? 'Never',
    );
  }
}

class AdcData {
  final List<int> ain0Samples;
  final int ain0Avg;
  final double volt;

  AdcData({
    required this.ain0Samples,
    required this.ain0Avg,
    required this.volt,
  });

  factory AdcData.fromJson(Map<String, dynamic> json) {
    return AdcData(
      ain0Samples: (json['ain0_samples'] as List<dynamic>?)
          ?.map((e) => (e as num).toInt())
          .toList() ??
          [],
      ain0Avg: json['ain0_avg'] ?? 0,
      volt: json['volt']?.toDouble() ?? 0.0,
    );
  }
}

class SensorsConnected {
  final bool ph;
  final bool ec;
  final bool doSensor;

  SensorsConnected({
    required this.ph,
    required this.ec,
    required this.doSensor,
  });

  factory SensorsConnected.fromJson(Map<String, dynamic> json) {
    return SensorsConnected(
      ph: json['ph'] ?? false,
      ec: json['ec'] ?? false,
      doSensor: json['do'] ?? false,
    );
  }
}