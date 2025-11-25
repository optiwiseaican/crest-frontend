import 'package:flutter/material.dart';

enum SensorType {
  ph(
    label: 'pH',
    color: Colors.blue,
    icon: Icons.water_drop,
  ),
  ec(
    label: 'EC',
    color: Colors.green,
    icon: Icons.flash_on,
  ),
  doSensor(
    label: 'DO',
    color: Colors.purple,
    icon: Icons.hub_outlined,
  );

  final String label;
  final Color color;
  final IconData icon;

  const SensorType({
    required this.label,
    required this.color,
    required this.icon,
  });
}

class ConnectedDevice {
  final SensorType sensorType;
  final bool isOnline;
  final String dataSource;

  ConnectedDevice({
    required this.sensorType,
    required this.isOnline,
    required this.dataSource,
  });

  Color getStatusColor() {
    if (!isOnline) return Colors.red;
    return Colors.green;
  }

  String getStatusText() {
    if (!isOnline) return 'Offline';
    return 'Real Sensor';
  }
}