import '../utils/sensor_type.dart';

class ConnectedDevice {
  final SensorType type;
  final bool online;
  final String dataSource; // NEW: "dummy", "real_sensor", "fallback_dummy"

  ConnectedDevice(this.type, this.online, {this.dataSource = 'dummy'});

  String get name => switch (type) {
    SensorType.ph => 'pH Probe',
    SensorType.ec => 'EC Sensor',
    SensorType.dox => 'DO Sensor', // <-- ADDED
  };

  // NEW: Get detailed status text based on connection and data source
  String get detailedStatus {
    if (dataSource == 'dummy') {
      return 'Simulated (dummy mode)';
    } else if (dataSource == 'real_sensor') {
      return 'Connected';
    } else if (dataSource == 'fallback_dummy') {
      return 'Not found - using dummy data';
    }
    return online ? 'Connected' : 'Not connected';
  }

  // NEW: Get simple status for UI
  String get simpleStatus {
    if (dataSource == 'dummy') {
      return 'Simulated';
    } else if (dataSource == 'real_sensor') {
      return 'Connected';
    } else if (dataSource == 'fallback_dummy') {
      return 'Not connected';
    }
    return online ? 'Connected' : 'Not connected';
  }

  // NEW: Get status color based on data source
  // Green = real sensor
  // Blue = dummy mode (intentional simulation)
  // Orange = fallback dummy (sensor requested but not found)
  // Red = completely offline
  bool get isGreen => dataSource == 'real_sensor';
  bool get isBlue => dataSource == 'dummy';
  bool get isOrange => dataSource == 'fallback_dummy';
  bool get isRed => !online && dataSource != 'dummy';
}