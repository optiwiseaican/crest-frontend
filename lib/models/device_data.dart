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
  final String? connectionStatus; // NEW: For multi-sensor support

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
    this.connectionStatus,
    this.activeSensors = 0,
    this.logsToday = 0,
    this.activeAlerts = 0,
    this.lastCalibration = 'Never',
  });

  factory DeviceData.fromJson(Map<String, dynamic> json) {
    // Convert LinkedMap to Map<String, dynamic> if needed
    final jsonMap = json is Map ? Map<String, dynamic>.from(json) : json;
    
    // Helper function to safely parse doubles
    double _parseDouble(dynamic value, double defaultValue) {
      if (value == null) return defaultValue;
      if (value is double) return value;
      if (value is int) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? defaultValue;
      return defaultValue;
    }

    // Helper function to safely parse ints
    int _parseInt(dynamic value, int defaultValue) {
      if (value == null) return defaultValue;
      if (value is int) return value;
      if (value is double) return value.toInt();
      if (value is String) return int.tryParse(value) ?? defaultValue;
      return defaultValue;
    }

    // Helper function to safely parse double lists
    List<double> _parseDoubleList(dynamic value) {
      if (value == null) return [];
      if (value is! List) return [];
      return value.map((e) {
        if (e is double) return e;
        if (e is int) return e.toDouble();
        if (e is String) return double.tryParse(e) ?? 0.0;
        return 0.0;
      }).toList();
    }

    return DeviceData(
      device: jsonMap['device']?.toString() ?? 'EPT2006',
      status: jsonMap['status']?.toString() ?? 'INIT',
      pH: jsonMap['pH']?.toString() ?? '0.00',
      temp: jsonMap['temp']?.toString() ?? '0.0',
      bat: jsonMap['bat']?.toString() ?? '0.00',
      voltageDisplay: jsonMap['voltage_mv']?.toString() ?? '0.00',
      calibrationActive: jsonMap['calibration_active'] == true,
      calibrationStep: jsonMap['calibration_step']?.toString(),
      expectedBufferPh: _parseDouble(jsonMap['expected_buffer_ph'], 0.0),
      calMode: _parseInt(jsonMap['cal_mode'], 5),
      currentBufferIndex: _parseInt(jsonMap['current_buffer_index'], 0),
      bufferValue: _parseDoubleList(jsonMap['bufferValue']),
      phCalValue: _parseDoubleList(jsonMap['phCalValue']),
      phCalCoeff: _parseDoubleList(jsonMap['phCalCoeff']),
      bufSlope: _parseDoubleList(jsonMap['buf_slope']),
      slopeTotal: _parseDouble(jsonMap['slope_total'], 0.0),
      adc: AdcData.fromJson(_convertMap(jsonMap['adc'] ?? {})),
      sensorsConnected: SensorsConnected.fromJson(_convertMap(jsonMap['sensors_connected'] ?? {})),
      dataSource: jsonMap['data_source']?.toString() ?? 'real_sensor',
      isCalibrated: jsonMap['is_calibrated'] == true,
      lastCalibrationTimestamp: jsonMap['last_calibration_timestamp']?.toString(),
      connectionStatus: jsonMap['connection_status']?.toString(),
      activeSensors: _parseInt(jsonMap['active_sensors'], 0),
      logsToday: _parseInt(jsonMap['logs_today'], 0),
      activeAlerts: _parseInt(jsonMap['active_alerts'], 0),
      lastCalibration: jsonMap['last_calibration']?.toString() ?? 'Never',
    );
  }
  
  // Helper to convert LinkedMap to Map<String, dynamic>
  static Map<String, dynamic> _convertMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return value as Map<String, dynamic>? ?? {};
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
    // Convert LinkedMap to Map<String, dynamic> if needed
    final jsonMap = json is Map ? Map<String, dynamic>.from(json) : json;
    
    // Helper function to safely parse int lists
    List<int> _parseIntList(dynamic value) {
      if (value == null) return [];
      if (value is! List) return [];
      return value.map((e) {
        if (e is int) return e;
        if (e is double) return e.toInt();
        if (e is String) return int.tryParse(e) ?? 0;
        return 0;
      }).toList();
    }

    // Helper function to safely parse doubles
    double _parseDouble(dynamic value) {
      if (value == null) return 0.0;
      if (value is double) return value;
      if (value is int) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? 0.0;
      return 0.0;
    }

    // Helper function to safely parse ints
    int _parseInt(dynamic value) {
      if (value == null) return 0;
      if (value is int) return value;
      if (value is double) return value.toInt();
      if (value is String) return int.tryParse(value) ?? 0;
      return 0;
    }

    return AdcData(
      ain0Samples: _parseIntList(json['ain0_samples']),
      ain0Avg: _parseInt(json['ain0_avg']),
      volt: _parseDouble(json['volt']),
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
    // Convert LinkedMap to Map<String, dynamic> if needed
    final jsonMap = json is Map ? Map<String, dynamic>.from(json) : json;
    
    // Helper function to safely parse booleans
    bool _parseBool(dynamic value) {
      if (value == null) return false;
      if (value is bool) return value;
      if (value is int) return value != 0;
      if (value is String) {
        final lower = value.toLowerCase();
        return lower == 'true' || lower == '1';
      }
      return false;
    }

    return SensorsConnected(
      ph: _parseBool(jsonMap['ph']),
      ec: _parseBool(jsonMap['ec']),
      doSensor: _parseBool(jsonMap['do']),
    );
  }
}