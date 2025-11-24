import 'package:flutter/material.dart';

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
    required this.type,
    required this.value,
    required this.active,
    required this.connected,
    this.temperature,
    this.sensorModel,
  });

  final double width, height;
  final SensorType type;
  final double value;
  final bool active;
  final bool connected;
  final double? temperature;
  final String? sensorModel;

  static const double _cornerRadius = 24.0;
  static const double _topStripHeight = 6.0;

  @override
  Widget build(BuildContext context) {
    final accent = type.accentColor;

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
                  padding: const EdgeInsets.fromLTRB(14, 14 + _topStripHeight, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Icon and Status
                      Row(
                        children: [
                          // Icon container
                          Container(
                            width: 42,
                            height: 42,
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
                            child: Icon(type.icon, color: Colors.white, size: 24),
                          ),
                          const Spacer(),
                          _buildStatusPill(connected),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // Sensor name and model
                      Text(
                        '${type.label} Sensor',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sensorModel ?? _getDefaultModel(),
                        style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                      ),

                      const SizedBox(height: 14),

                      // Value and Unit
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            connected ? value.toStringAsFixed(2) : '--',
                            style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey.shade900,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: Text(
                              type.unit,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      // Temperature
                      Text(
                        (connected && temperature != null)
                            ? 'Temperature: ${temperature!.toStringAsFixed(1)} °C'
                            : 'Temperature: -- °C',
                        style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                      ),

                      const Spacer(),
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

  Widget _buildStatusPill(bool connected) {
    final isStable = connected;
    final bgColor = isStable ? const Color(0xFF16A34A) : Colors.red.shade600;
    final text = isStable ? 'Stable ✓' : 'Offline';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  String _getDefaultModel() {
    return switch (type) {
      SensorType.ph => 'Electrode PH-701',
      SensorType.ec => 'Conductivity EC-301',
      SensorType.dox => 'DO Sensor DO-801',
    };
  }
}