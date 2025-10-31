import 'package:flutter/material.dart';

enum SensorType { ph, ec }

extension SensorTypeExtension on SensorType {
  String get label => switch (this) {
    SensorType.ph => 'pH',
    SensorType.ec => 'EC',
  };

  Color get accentColor => switch (this) {
    SensorType.ph => const Color(0xFF1E88E5),
    SensorType.ec => const Color(0xFF7E57C2),
  };

  IconData get icon => switch (this) {
    SensorType.ph => Icons.science_outlined,
    SensorType.ec => Icons.water_drop_outlined,
  };

  String get unit => switch (this) {
    SensorType.ph => '',
    SensorType.ec => 'mS/cm',
  };
}