import 'package:flutter/material.dart';

Color darkenColor(Color c, [double amount = 0.1]) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
}

Color getBatteryColor(double battery) {
  if (battery > 50) return Colors.green;
  if (battery > 20) return Colors.orange;
  return Colors.red;
}

Color getSlopeColor(double slope) {
  if (slope >= 95 && slope <= 105) return Colors.green;
  if (slope >= 90 && slope <= 110) return Colors.orange;
  return Colors.red;
}
