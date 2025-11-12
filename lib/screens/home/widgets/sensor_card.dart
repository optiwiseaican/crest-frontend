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

  static const double _cornerRadius = 30.0;
  static const double _topStripHeight = 8.0;

  @override
  Widget build(BuildContext context) {
    final accent = type.accentColor;

    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: Colors.transparent,
        elevation: active ? 6 : 2,
        // The Material widget provides the shadow shape
        borderRadius: BorderRadius.circular(_cornerRadius),
        child: ClipRRect(
          // This is the single, most important widget.
          // It clips all children (the stack) to one uniform radius.
          borderRadius: BorderRadius.circular(_cornerRadius),
          child: Stack(
            children: [
              // 1. Main white card (sits at the bottom of the stack)
              Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    if (active)
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 26,
                        offset: const Offset(0, 12),
                      )
                  ],
                  // NO border or radius here!
                ),
                child: Padding(
                  // Adjust top padding to be below the strip + base padding
                  padding: const EdgeInsets.fromLTRB(20, 20 + _topStripHeight, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Icon and Status
                      Row(
                        children: [
                          // Icon container
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  accent,
                                  accent.withOpacity(0.75),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withOpacity(0.24),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Icon(type.icon, color: Colors.white, size: 32),
                          ),
                          const Spacer(),
                          _buildStatusPill(connected),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Sensor name and model
                      Text(
                        '${type.label} Sensor',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sensorModel ?? _getDefaultModel(),
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                      ),

                      const SizedBox(height: 20),

                      // Value and Unit
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            connected ? value.toStringAsFixed(2) : '--', // Removed ORP logic
                            style: TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey.shade900,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              type.unit,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // Temperature
                      Text(
                        // Use the passed temperature value
                        (connected && temperature != null)
                            ? 'Temperature: ${temperature!.toStringAsFixed(1)} °C'
                            : 'Temperature: -- °C',
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                      ),

                      const Spacer(),
                    ],
                  ),
                ),
              ),

              // 2. Colored top strip (sits on top of the white bg)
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
                    // NO border radius here. The parent ClipRRect handles it.
                    boxShadow: [
                      BoxShadow(
                        color: accent.withOpacity(0.18),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      )
                    ],
                  ),
                ),
              ),

              // 3. The Border (sits on top of everything)
              // This container is transparent and just draws the border
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    // The border's radius MUST match the parent ClipRRect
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

  // ... (Paste your unchanged _buildStatusPill and _getDefaultModel helpers here) ...

  // Helper method for the status pill
  Widget _buildStatusPill(bool connected) {
    final isStable = connected;
    // --- UPDATED: Show "Offline" if not connected ---
    final bgColor = isStable ? const Color(0xFF16A34A) : Colors.red.shade600;
    final text = isStable ? 'Stable ✓' : 'Offline';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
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
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // Helper method for the default model
  String _getDefaultModel() {
    // Requires SensorType enum
    return switch (type) {
      SensorType.ph => 'Electrode PH-701',
      SensorType.ec => 'Conductivity EC-301',
      SensorType.dox => 'DO Sensor DO-801', // <-- ADDED
    };
  }
}