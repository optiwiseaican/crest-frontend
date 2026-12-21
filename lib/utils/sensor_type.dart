import 'package:flutter/material.dart';

enum SensorType {
  ph,
  ec,
  dox, // <-- ADDED
}

extension SensorTypeExtension on SensorType {
  String get label => switch (this) {
    SensorType.ph => 'pH',
    SensorType.ec => 'EC',
    SensorType.dox => 'Dissolved Oxygen', // <-- ADDED
  };

  Color get accentColor => switch (this) {
    SensorType.ph => const Color(0xFF5D5FEF), // Indigo
    SensorType.ec => const Color(0xFF43A047), // Green
    SensorType.dox => const Color(0xFF8E24AA), // Purple <-- ADDED
  };

  IconData get icon => switch (this) {
    SensorType.ph => Icons.water_drop,
    SensorType.ec => Icons.flash_on,
    SensorType.dox => Icons.hub_outlined, // <-- ADDED
  };

  String get unit => switch (this) {
    SensorType.ph => 'pH',
    SensorType.ec => 'mS/cm',
    SensorType.dox => 'mg/L', // <-- ADDED
  };
}