import 'package:flutter/material.dart';
import '../models/sensor.dart';

class SensorTileCard extends StatelessWidget {
  final Sensor sensor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const SensorTileCard({
    Key? key,
    required this.sensor,
    required this.onTap,
    this.onLongPress,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: _getGradientColors(),
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  const Icon(Icons.science, color: Colors.white, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sensor.displayName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          sensor.sensorId,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildStatusBadge(),
                ],
              ),

              const SizedBox(height: 20),

              // pH Value or Status
              if (sensor.isConnected && !sensor.calibrationActive) ...[
                Text(
                  sensor.pH ?? '--',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                  ),
                ),
                const Text(
                  'pH',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.thermostat, color: Colors.white70, size: 16),
                    const SizedBox(width: 4),
                    Text(
                      '${sensor.temperature ?? '--'}°C',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Icon(Icons.bolt, color: Colors.white70, size: 16),
                    const SizedBox(width: 4),
                    Text(
                      '${sensor.voltageMv?.toStringAsFixed(1) ?? '--'} mV',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ] else if (sensor.calibrationActive) ...[
                const Icon(Icons.tune, color: Colors.white70, size: 64),
                const SizedBox(height: 8),
                const Text(
                  'Calibrating...',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ] else if (!sensor.isCalibrated && sensor.isConnected) ...[
                const Icon(Icons.warning_amber, color: Colors.white70, size: 64),
                const SizedBox(height: 8),
                const Text(
                  'Not Calibrated',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ] else ...[
                const Icon(Icons.sensors_off, color: Colors.white70, size: 64),
                const SizedBox(height: 8),
                const Text(
                  'Disconnected',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                  ),
                ),
              ],

              const Spacer(),

              // Hardware Port
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  sensor.hardwarePort ?? 'No port',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge() {
    Color color;
    String text;

    if (!sensor.isConnected) {
      color = Colors.red;
      text = 'OFF';
    } else if (sensor.calibrationActive) {
      color = Colors.orange;
      text = 'CAL';
    } else if (!sensor.isCalibrated) {
      color = Colors.amber;
      text = 'NEW';
    } else {
      color = Colors.green;
      text = 'OK';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  List<Color> _getGradientColors() {
    if (!sensor.isConnected) {
      return [Colors.grey.shade700, Colors.grey.shade500];
    } else if (sensor.calibrationActive) {
      return [Colors.orange.shade700, Colors.orange.shade400];
    } else if (sensor.status == 'RUN') {
      return [Colors.blue.shade700, Colors.blue.shade400];
    } else if (!sensor.isCalibrated) {
      return [Colors.amber.shade700, Colors.amber.shade500];
    } else {
      return [Colors.grey.shade600, Colors.grey.shade400];
    }
  }
}