import 'dart:math';
import '../models/device_data.dart';

/// Service for generating dummy/mock sensor data for testing
/// when real sensors are not connected
class DummySensorService {
  static final DummySensorService instance = DummySensorService._();
  DummySensorService._();

  final Random _random = Random();
  final Map<String, double> _basePhValues = {};
  final Map<String, double> _baseVoltages = {};

  /// Check if dummy mode should be enabled
  /// Returns true if no real sensors are detected
  static bool shouldUseDummyMode(int realSensorCount) {
    return realSensorCount == 0;
  }

  /// Generate dummy sensor IDs (PH-001 to PH-005 for 5 sensors)
  List<String> generateDummySensorIds({int count = 5}) {
    return List.generate(count, (index) => 'PH-${(index + 1).toString().padLeft(3, '0')}');
  }

  /// Generate dummy sensor data for a specific sensor ID
  DeviceData generateDummySensorData(String sensorId, {double? basePh}) {
    // Initialize base values for this sensor if not exists
    if (!_basePhValues.containsKey(sensorId)) {
      _basePhValues[sensorId] = basePh ?? (6.5 + _random.nextDouble() * 2.0); // Random pH between 6.5-8.5
    }
    if (!_baseVoltages.containsKey(sensorId)) {
      _baseVoltages[sensorId] = 1000.0 + _random.nextDouble() * 500.0; // Random voltage 1000-1500mV
    }

    // Add small random variation to simulate real sensor behavior
    final currentPh = _basePhValues[sensorId]! + (_random.nextDouble() - 0.5) * 0.1;
    final currentVoltage = _baseVoltages[sensorId]! + (_random.nextDouble() - 0.5) * 10.0;
    final temperature = 25.0 + (_random.nextDouble() - 0.5) * 2.0; // 24-26°C

    return DeviceData(
      device: 'EPT2006',
      status: 'RUN',
      pH: currentPh.toStringAsFixed(2),
      temp: temperature.toStringAsFixed(1),
      bat: '3.90',
      voltageDisplay: currentVoltage.toStringAsFixed(2),
      calibrationActive: false,
      calMode: 5,
      currentBufferIndex: 0,
      bufferValue: [4.01, 6.86, 7.00, 9.18, 10.01],
      phCalValue: [],
      phCalCoeff: [0.001, 0.0, 1500.0, 0.001, 0.0, 2000.0, 0.001, 0.0], // Dummy calibration
      bufSlope: [98.5, 99.2, 97.8, 98.9],
      slopeTotal: 98.6,
      adc: AdcData(
        ain0Samples: List.generate(10, (_) => 1500 + _random.nextInt(100)),
        ain0Avg: 1550,
        volt: currentVoltage / 1000.0,
      ),
      sensorsConnected: SensorsConnected(ph: true, ec: false, doSensor: false),
      dataSource: 'dummy_sensor',
      isCalibrated: true,
      connectionStatus: 'connected',
      activeSensors: 5,
      logsToday: 0,
      activeAlerts: 0,
      lastCalibration: '2d ago',
    );
  }

  /// Generate all dummy sensors
  Map<String, DeviceData> generateAllDummySensors({int count = 5}) {
    final sensorIds = generateDummySensorIds(count: count);
    final sensors = <String, DeviceData>{};

    // Different base pH values for variety
    final basePhValues = [7.00, 6.85, 7.15, 6.95, 7.05];

    for (int i = 0; i < sensorIds.length; i++) {
      final sensorId = sensorIds[i];
      final basePh = i < basePhValues.length ? basePhValues[i] : 7.0;
      sensors[sensorId] = generateDummySensorData(sensorId, basePh: basePh);
    }

    return sensors;
  }

  /// Update dummy sensor data (simulates real-time updates)
  DeviceData updateDummySensorData(String sensorId, DeviceData currentData) {
    final basePh = _basePhValues[sensorId] ?? double.tryParse(currentData.pH) ?? 7.0;
    return generateDummySensorData(sensorId, basePh: basePh);
  }

  /// Reset dummy sensor base values (useful for testing)
  void resetDummySensors() {
    _basePhValues.clear();
    _baseVoltages.clear();
  }
}

