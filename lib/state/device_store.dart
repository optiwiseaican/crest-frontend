import 'package:flutter/foundation.dart';
import '../models/device_data.dart';

/// Global statistics for the system
class GlobalStats {
  final int activeSensors;
  final int logsToday;
  final int activeAlerts;
  final String lastCalibration;
  final String device;

  GlobalStats({
    this.activeSensors = 0,
    this.logsToday = 0,
    this.activeAlerts = 0,
    this.lastCalibration = 'Never',
    this.device = 'EPT2006',
  });

  GlobalStats copyWith({
    int? activeSensors,
    int? logsToday,
    int? activeAlerts,
    String? lastCalibration,
    String? device,
  }) {
    return GlobalStats(
      activeSensors: activeSensors ?? this.activeSensors,
      logsToday: logsToday ?? this.logsToday,
      activeAlerts: activeAlerts ?? this.activeAlerts,
      lastCalibration: lastCalibration ?? this.lastCalibration,
      device: device ?? this.device,
    );
  }
}

class DeviceStore {
  DeviceStore._();
  static final DeviceStore I = DeviceStore._();

  // Map of sensor_id -> DeviceData for multi-sensor support
  final ValueNotifier<Map<String, DeviceData>> sensors = ValueNotifier({});

  // Selected sensor ID for detail view
  final ValueNotifier<String?> selectedSensorId = ValueNotifier(null);

  // Global system statistics
  final ValueNotifier<GlobalStats> stats = ValueNotifier(GlobalStats());

  // Legacy support: Get first sensor or default (for backward compatibility)
  ValueNotifier<DeviceData> get device {
    return ValueNotifier(_getFirstSensorOrDefault());
  }

  DeviceData _getFirstSensorOrDefault() {
    if (sensors.value.isEmpty) {
      return DeviceData(
        device: 'EPT2006',
        status: 'INIT',
        pH: '0.00',
        temp: '0.0',
        bat: '0.00',
        voltageDisplay: '0.00',
        calibrationActive: false,
        calMode: 5,
        currentBufferIndex: 0,
        bufferValue: [],
        phCalValue: [],
        phCalCoeff: [],
        bufSlope: [],
        slopeTotal: 0.0,
        adc: AdcData(ain0Samples: [], ain0Avg: 0, volt: 0.0),
        sensorsConnected: SensorsConnected(ph: false, ec: false, doSensor: false),
        dataSource: 'real_sensor',
        isCalibrated: false,
        activeSensors: 0,
        logsToday: 0,
        activeAlerts: 0,
        lastCalibration: 'Never',
      );
    }
    return sensors.value.values.first;
  }

  /// Update data for a specific sensor
  void updateSensor(String sensorId, DeviceData sensorData) {
    final currentSensors = Map<String, DeviceData>.from(sensors.value);
    currentSensors[sensorId] = sensorData;
    sensors.value = currentSensors;
  }

  /// Get data for a specific sensor
  DeviceData? getSensor(String sensorId) {
    return sensors.value[sensorId];
  }

  /// Get all sensor IDs
  List<String> getSensorIds() {
    return sensors.value.keys.toList()..sort();
  }

  /// Get all sensors as a list
  List<DeviceData> getAllSensors() {
    return sensors.value.values.toList();
  }

  /// Update multiple sensors at once
  void updateSensors(Map<String, DeviceData> newSensors) {
    sensors.value = Map<String, DeviceData>.from(newSensors);
  }

  /// Update global statistics
  void updateStats(GlobalStats newStats) {
    stats.value = newStats;
  }

  /// Legacy support: Update method for backward compatibility
  void update(DeviceData Function(DeviceData cur) f) {
    if (sensors.value.isEmpty) {
      // Create default sensor if none exist
      final defaultSensor = _getFirstSensorOrDefault();
      updateSensor('PH-001', f(defaultSensor));
    } else {
      // Update first sensor (legacy behavior)
      final firstId = sensors.value.keys.first;
      final firstSensor = sensors.value[firstId]!;
      updateSensor(firstId, f(firstSensor));
    }
  }

  /// Set selected sensor for detail view
  void selectSensor(String? sensorId) {
    selectedSensorId.value = sensorId;
  }

  /// Clear all sensors
  void clear() {
    sensors.value = {};
    selectedSensorId.value = null;
  }
}