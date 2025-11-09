
import 'package:flutter/material.dart';

enum SensorType {
  ph,
  ec,
}

extension SensorTypeExtension on SensorType {
  String get label => switch (this) {
    SensorType.ph => 'pH',
    SensorType.ec => 'EC',
  };

  Color get accentColor => switch (this) {
    SensorType.ph => const Color(0xFF1E88E5), // Blue
    SensorType.ec => const Color(0xFF43A047), // Green
  };

  IconData get icon => switch (this) {
    SensorType.ph => Icons.water_drop,
    SensorType.ec => Icons.flash_on,
  };

  String get unit => switch (this) {
    SensorType.ph => 'pH',
    SensorType.ec => 'mS/cm',
  };
}