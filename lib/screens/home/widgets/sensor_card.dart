import 'package:flutter/material.dart';

import '../../../models/device_data.dart';
import '../../../utils/sensor_type.dart';

class SensorCard extends StatelessWidget {
  const SensorCard({
    super.key,
    required this.width,
    required this.height,
    this.type,
    required this.value,
    required this.active,
    required this.connected,
    this.temperature,
    this.sensorModel,
    this.sensorId,
    this.sensorData,
  });

  final double width, height;
  final SensorType? type;
  final double value;
  final bool active;
  final bool connected;
  final double? temperature;
  final String? sensorModel;
  final String? sensorId;
  final dynamic sensorData;

  static const double _cornerRadius = 20.0;

  // Get gradient colors - VERY LIGHT PASTEL matching mockup exactly
  List<Color> _getGradientColors() {
    if (sensorId == null) {
      return [
        const Color(0xFFB3D9FF), // Very light blue
        const Color(0xFFE5D4FF), // Very light purple
      ];
    }
    
    // Different gradients for each sensor - EXACT MOCKUP COLORS
    switch (sensorId) {
      case 'PH-001':
        return [
          const Color(0xFFB3D9FF), // Very light blue
          const Color(0xFFE5D4FF), // Very light purple
        ];
      case 'PH-002':
        return [
          const Color(0xFFDAD1FF), // Very light indigo
          const Color(0xFFFFD9E8), // Very light pink
        ];
      case 'PH-003':
        return [
          const Color(0xFFE5D4FF), // Very light purple
          const Color(0xFFFFD9E8), // Very light pink
        ];
      case 'PH-004':
        return [
          const Color(0xFFB3D9FF), // Very light blue
          const Color(0xFFE5D4FF), // Very light purple
        ];
      default:
        return [
          const Color(0xFFB3D9FF),
          const Color(0xFFE5D4FF),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final gradientColors = _getGradientColors();
    final displayName = _getDisplayName();
    
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(_cornerRadius),
        border: Border.all(
          color: const Color(0xFFE8EDF5), // Light grayish-white border
          width: 2.5,
        ),
        boxShadow: [
          BoxShadow(
            color: gradientColors[0].withOpacity(0.12),
            blurRadius: 24,
            offset: const Offset(0, 10),
            spreadRadius: -2,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Icon and Status Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // White icon container
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.water_drop_rounded,
                    color: const Color(0xFF60A5FA),
                    size: 28,
                  ),
                ),
                // Offline badge
                _buildOfflineBadge(),
              ],
            ),
            
            const SizedBox(height: 16),
            
            // Sensor ID - BLACK for high contrast
            Text(
              displayName,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A), // Dark black
                letterSpacing: -0.5,
              ),
            ),
            
            const SizedBox(height: 2),
            
            // Sensor type - DARK GRAY for high contrast
            Text(
              'pH Sensor',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF475569), // Dark gray
              ),
            ),
            
            const Spacer(),
            
            // pH Value - BLACK
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  connected ? value.toStringAsFixed(2) : '0.00',
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A), // Dark black
                    height: 1.0,
                  ),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'pH',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF475569), // Dark gray
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 8),
            
            // Temperature - DARK GRAY
            Text(
              (connected && temperature != null && temperature! > 0)
                  ? 'Temperature: ${temperature!.toStringAsFixed(1)} °C'
                  : 'Temperature: 0.0 °C',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF475569), // Dark gray
              ),
            ),
            
            const SizedBox(height: 16),
            
            // View Details Button - PURE WHITE
            Container(
              width: double.infinity,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  'View Details',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0F172A), // Dark black
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineBadge() {
    if (connected) return const SizedBox.shrink();
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          const Text(
            'Offline',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  String _getDisplayName() {
    if (sensorId != null) {
      if (sensorData != null) {
        if (sensorData is Map && sensorData['friendly_name'] != null) {
          return sensorData['friendly_name'] as String;
        }
      }
      return sensorId!;
    }
    return type?.label ?? 'pH Sensor';
  }
}