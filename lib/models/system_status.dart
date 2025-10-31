// lib/models/system_status.dart
class SensorStatus {
  final bool connected;    // physical connection (true/false)
  final bool simulated;    // using dummy data (true/false)

  const SensorStatus({required this.connected, required this.simulated});

  factory SensorStatus.fromJson(Map<String, dynamic> j) => SensorStatus(
    connected: j['connected'] == true,
    simulated: j['simulated'] == true,
  );
}

class SystemStatus {
  final bool socketConnected;   // frontend ↔ backend WS link
  final bool useDummyData;      // global simulated flag from backend
  final Map<String, SensorStatus> sensors;

  const SystemStatus({
    required this.socketConnected,
    required this.useDummyData,
    required this.sensors,
  });

  factory SystemStatus.fromJson(Map<String, dynamic> j) {
    final m = <String, SensorStatus>{};
    final sj = j['sensors'] as Map<String, dynamic>? ?? {};
    for (final entry in sj.entries) {
      m[entry.key] = SensorStatus.fromJson((entry.value as Map).cast<String, dynamic>());
    }
    return SystemStatus(
      socketConnected: j['socket_connected'] == true,
      useDummyData: j['use_dummy_data'] == true,
      sensors: m,
    );
  }

  SystemStatus copyWith({
    bool? socketConnected,
    bool? useDummyData,
    Map<String, SensorStatus>? sensors,
  }) => SystemStatus(
    socketConnected: socketConnected ?? this.socketConnected,
    useDummyData: useDummyData ?? this.useDummyData,
    sensors: sensors ?? this.sensors,
  );
}
