import 'package:flutter/material.dart';

import '../../../models/device_data.dart';
import '../../../utils/sensor_type.dart';

extension _ColorAdjust on Color {
  Color darken([double amount = .1]) {
    assert(amount >= 0 && amount <= 1);
    final f = 1 - amount;
    return Color.fromARGB(
      alpha,
      (red * f).round().clamp(0, 255),
      (green * f).round().clamp(0, 255),
      (blue * f).round().clamp(0, 255),
    );
  }
}


class SensorCard extends StatelessWidget {
  const SensorCard({
    super.key,
    required this.width,
    required this.height,
    this.type, // Optional for backward compatibility
    required this.value,
    required this.active,
    required this.connected,
    this.temperature,
    this.sensorModel,
    this.sensorId, // NEW: For multi-sensor support
    this.sensorData, // NEW: For multi-sensor support
  });

  final double width, height;
  final SensorType? type; // Made optional
  final double value;
  final bool active;
  final bool connected;
  final double? temperature;
  final String? sensorModel;
  final String? sensorId; // NEW
  final dynamic sensorData; // NEW: DeviceData or Map

  static const double _cornerRadius = 24.0;
  static const double _topStripHeight = 6.0;

  // Calculate scale factor based on card size (for compact cards)
  double get _scaleFactor {
    // If card is smaller than 250px wide, scale down content
    if (width < 250) {
      return (width / 280).clamp(0.75, 1.0);
    }
    return 1.0;
  }

  @override
  Widget build(BuildContext context) {
    // Use pH sensor color for all pH sensors (PH-001, PH-002, etc.)
    final accent = type?.accentColor ?? SensorType.ph.accentColor;
    final displayName = _getDisplayName();
    final displayModel = _getDisplayModel();
    final scale = _scaleFactor;

    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: Colors.transparent,
        elevation: active ? 5 : 2,
        borderRadius: BorderRadius.circular(_cornerRadius),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_cornerRadius),
          child: Stack(
            children: [
              // 1. Main white card
              Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    if (active)
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      )
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(12 * scale, (12 + _topStripHeight) * scale, 12 * scale, 12 * scale),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Icon and Status
                      Row(
                        children: [
                          // Icon container
                          Container(
                            width: 36 * scale,
                            height: 36 * scale,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  accent,
                                  accent.withOpacity(0.75),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withOpacity(0.24),
                                  blurRadius: 6,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Icon(type?.icon ?? SensorType.ph.icon, color: Colors.white, size: 20 * scale),
                          ),
                          const Spacer(),
                          _buildStatusPill(connected, scale),
                        ],
                      ),

                      SizedBox(height: 8 * scale),

                      // Sensor name and model
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              displayName,
                              style: TextStyle(
                                fontSize: 13 * scale,  // Slightly larger
                                fontWeight: FontWeight.w800,  // Much bolder
                                color: const Color(0xFF0F172A),  // Darker black
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 2 * scale),
                      Text(
                        displayModel,
                        style: TextStyle(
                          fontSize: 10 * scale,  // Slightly larger
                          fontWeight: FontWeight.w800,  // Bolder
                          color: const Color(0xFF475569),  // Darker gray
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),

                      SizedBox(height: 10 * scale),

                      // Value and Unit
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            connected ? value.toStringAsFixed(2) : '0.00',
                            style: TextStyle(
                              fontSize: 32 * scale,
                              fontWeight: FontWeight.w900,  // Extra bold
                              color: connected ? const Color(0xFF0F172A) : Color(0xFF94A3B8),  // Darker black
                              height: 1.0,
                            ),
                          ),
                          SizedBox(width: 6 * scale),
                          Padding(
                            padding: EdgeInsets.only(bottom: 7 * scale),
                            child: Text(
                              type?.unit ?? 'pH',
                              style: TextStyle(
                                fontSize: 15 * scale,  // Slightly larger
                                fontWeight: FontWeight.w700,  // Bolder
                                color: const Color(0xFF475569),  // Darker gray
                              ),
                            ),
                          ),
                        ],
                      ),

                      SizedBox(height: 8 * scale),

                      // Temperature
                      Text(
                        (connected && temperature != null && temperature! > 0)
                            ? 'Temperature: ${temperature!.toStringAsFixed(1)} °C'
                            : 'Temperature: 0.0 °C',
                        style: TextStyle(
                          fontSize: 10 * scale,  // Slightly larger
                          fontWeight: FontWeight.w800,  // Bolder
                          color: const Color(0xFF475569),  // Darker gray
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Colored top strip
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: _topStripHeight,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        accent.darken(0.06),
                        accent,
                        accent.withOpacity(0.9),
                        accent.darken(0.04),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withOpacity(0.18),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      )
                    ],
                  ),
                ),
              ),

              // 3. The Border
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(_cornerRadius),
                    border: Border.all(color: accent.withOpacity(0.22), width: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusPill(bool connected, double scale) {
    final isStable = connected;
    final bgColor = isStable ? const Color(0xFF16A34A) : Color(0xFF475569);
    final text = isStable ? 'Online' : 'Offline';

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 5 * scale),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16 * scale),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5 * scale,
            height: 5 * scale,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: 5 * scale),
          Text(
            text,
            style: TextStyle(
              fontSize: 9 * scale,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  String _getDefaultModel() {
    if (sensorId != null) {
      return 'pH Sensor';
    }
    return switch (type) {
      SensorType.ph => 'Electrode PH-701',
      SensorType.ec => 'Conductivity EC-301',
      SensorType.dox => 'DO Sensor DO-801',
      null => 'pH Sensor',
    };
  }

  String _getDisplayName() {
    if (sensorId != null) {
      // Try to get friendly name from sensorData
      if (sensorData != null) {
        if (sensorData is Map && sensorData['friendly_name'] != null) {
          return sensorData['friendly_name'] as String;
        }
        // Could also check DeviceData if needed
      }
      return sensorId!; // Return sensor ID (PH-001, PH-002, etc.)
    }
    return type?.label ?? 'pH Sensor';
  }

  String _getDisplayModel() {
    if (sensorModel != null) return sensorModel!;
    return _getDefaultModel();
  }
}