class SystemStatus {
  final bool websocketConnected;
  final Map<String, bool> sensorStatus;

  SystemStatus({
    required this.websocketConnected,
    required this.sensorStatus,
  });

  factory SystemStatus.fromJson(Map<String, dynamic> json) {
    return SystemStatus(
      websocketConnected: json['websocket_connected'] ?? false,
      sensorStatus: {
        'ph': json['sensor_status']?['ph'] ?? false,
        'ec': json['sensor_status']?['ec'] ?? false,
        'do': json['sensor_status']?['do'] ?? false,
      },
    );
  }

  SystemStatus copyWith({
    bool? websocketConnected,
    Map<String, bool>? sensorStatus,
  }) {
    return SystemStatus(
      websocketConnected: websocketConnected ?? this.websocketConnected,
      sensorStatus: sensorStatus ?? this.sensorStatus,
    );
  }
}