class Sensor {
  final int? id;
  final String sensorId;
  final String sensorType;
  final String? friendlyName;
  final String? hardwarePort;
  final String? adcAddress;
  final int? adcChannel;

  // Real-time data
  final String? pH;
  final String? temperature;
  final double? voltageMv;
  final String? status;
  final bool isConnected;
  final bool isCalibrated;
  final bool calibrationActive;

  // Metadata
  final String? lastCalibrationDate;
  final double? lastSlope;
  final String? lastSeen;

  Sensor({
    this.id,
    required this.sensorId,
    this.sensorType = 'ph',
    this.friendlyName,
    this.hardwarePort,
    this.adcAddress,
    this.adcChannel,
    this.pH,
    this.temperature,
    this.voltageMv,
    this.status,
    this.isConnected = false,
    this.isCalibrated = false,
    this.calibrationActive = false,
    this.lastCalibrationDate,
    this.lastSlope,
    this.lastSeen,
  });

  factory Sensor.fromJson(Map<String, dynamic> json) {
    return Sensor(
      id: json['id'],
      sensorId: json['sensor_id'] ?? json['sensorId'] ?? '',
      sensorType: json['sensor_type'] ?? json['sensorType'] ?? 'ph',
      friendlyName: json['friendly_name'] ?? json['friendlyName'],
      hardwarePort: json['hardware_port'] ?? json['hardwarePort'],
      adcAddress: json['adc_address'] ?? json['adcAddress'],
      adcChannel: json['adc_channel'] ?? json['adcChannel'],
      pH: json['pH'] ?? json['ph'],
      temperature: json['temp'] ?? json['temperature'],
      voltageMv: json['voltage_mv']?.toDouble() ?? json['voltageMv']?.toDouble(),
      status: json['status'],
      isConnected: json['connection_status'] == 'connected' ||
          json['isConnected'] == true,
      isCalibrated: json['is_calibrated'] ?? json['isCalibrated'] ?? false,
      calibrationActive: json['calibration_active'] ?? json['calibrationActive'] ?? false,
      lastCalibrationDate: json['last_calibration_date'] ?? json['lastCalibrationDate'],
      lastSlope: json['last_slope']?.toDouble() ?? json['lastSlope']?.toDouble(),
      lastSeen: json['last_seen'] ?? json['lastSeen'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sensor_id': sensorId,
      'sensor_type': sensorType,
      'friendly_name': friendlyName,
      'hardware_port': hardwarePort,
      'adc_address': adcAddress,
      'adc_channel': adcChannel,
      'pH': pH,
      'temperature': temperature,
      'voltage_mv': voltageMv,
      'status': status,
      'connection_status': isConnected ? 'connected' : 'disconnected',
      'is_calibrated': isCalibrated,
      'calibration_active': calibrationActive,
      'last_calibration_date': lastCalibrationDate,
      'last_slope': lastSlope,
      'last_seen': lastSeen,
    };
  }

  Sensor copyWith({
    int? id,
    String? sensorId,
    String? sensorType,
    String? friendlyName,
    String? hardwarePort,
    String? adcAddress,
    int? adcChannel,
    String? pH,
    String? temperature,
    double? voltageMv,
    String? status,
    bool? isConnected,
    bool? isCalibrated,
    bool? calibrationActive,
    String? lastCalibrationDate,
    double? lastSlope,
    String? lastSeen,
  }) {
    return Sensor(
      id: id ?? this.id,
      sensorId: sensorId ?? this.sensorId,
      sensorType: sensorType ?? this.sensorType,
      friendlyName: friendlyName ?? this.friendlyName,
      hardwarePort: hardwarePort ?? this.hardwarePort,
      adcAddress: adcAddress ?? this.adcAddress,
      adcChannel: adcChannel ?? this.adcChannel,
      pH: pH ?? this.pH,
      temperature: temperature ?? this.temperature,
      voltageMv: voltageMv ?? this.voltageMv,
      status: status ?? this.status,
      isConnected: isConnected ?? this.isConnected,
      isCalibrated: isCalibrated ?? this.isCalibrated,
      calibrationActive: calibrationActive ?? this.calibrationActive,
      lastCalibrationDate: lastCalibrationDate ?? this.lastCalibrationDate,
      lastSlope: lastSlope ?? this.lastSlope,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }

  String get displayName => friendlyName ?? sensorId;
}