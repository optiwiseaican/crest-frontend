import 'package:flutter/material.dart';

import '../../../models/device_data.dart';
import '../../../widgets/common/data_source_banner.dart';

class PhTab extends StatelessWidget {
  final DeviceData data;

  const PhTab({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [

          DataSourceBanner(dataSource: data.dataSource),
          const SizedBox(height: 16),

          // Main pH Display Card
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // pH Color Bar
                Container(
                  width: 50,
                  height: 120,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.red,
                        Colors.orange,
                        Colors.yellow,
                        Colors.green,
                        Colors.cyan,
                        Colors.blue,
                        Colors.purple,
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 32),

                // pH Value - Large Display (or Calibration Status)
                Expanded(
                  child: data.calibrationActive
                      ? _buildCalibrationDisplay(context)
                      : _buildNormalDisplay(context),
                ),

                // Right Side - Info Cards
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _infoCard(
                      'Temperature',
                      '${data.temperature.toStringAsFixed(1)} °C',
                      Icons.thermostat,
                      Colors.orange,
                    ),
                    const SizedBox(height: 12),
                    _infoCard(
                      'Voltage',
                      data.calibrationActive
                          ? '${data.voltageMv.toStringAsFixed(2)} mV'
                          : '${(data.voltage * 1000).toStringAsFixed(1)} mV',
                      Icons.bolt,
                      Colors.blue,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.purple.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.purple.shade200,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.trending_up,
                                size: 16,
                                color: Colors.purple.shade700,
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'Avg. Slope',
                                style: TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${data.slope.toStringAsFixed(1)}%',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Colors.purple.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Bottom Info Panel - Side by Side Cards
          Expanded(
            child: Row(
              children: [
                // Left Card - Battery & Status
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Device Status',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _detailRow(
                          'Battery',
                          '${data.battery.toStringAsFixed(1)}%',
                          Icons.battery_full,
                          _getBatteryColor(data.battery),
                        ),
                        const Divider(height: 32),
                        _detailRow(
                          'Connection',
                          data.isConnected ? 'Connected' : 'Disconnected',
                          data.isConnected ? Icons.wifi : Icons.wifi_off,
                          data.isConnected ? Colors.green : Colors.red,
                        ),
                        const Divider(height: 32),
                        _detailRow(
                          'Device ID',
                          data.deviceId,
                          Icons.memory,
                          Colors.blue,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 20),

                // Right Card - Calibration Info
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Calibration',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _detailRow(
                          'Slope',
                          '${data.slope.toStringAsFixed(1)}%',
                          Icons.trending_up,
                          _getSlopeColor(data.slope),
                        ),
                        const Divider(height: 32),
                        _detailRow(
                          'Status',
                          data.calibrationActive ? 'Calibrating...' : 'Ready',
                          data.calibrationActive
                              ? Icons.science
                              : Icons.check_circle,
                          data.calibrationActive ? Colors.orange : Colors.green,
                        ),
                        const Divider(height: 32),
                        _detailRow('Offset', '--', Icons.tune, Colors.grey),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  // Normal pH display
  Widget _buildNormalDisplay(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'pH',
              style: TextStyle(
                fontSize: 24,
                color: Colors.black54,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: data.isConnected ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
                boxShadow: data.isConnected
                    ? [
                  BoxShadow(
                    color: Colors.green.withOpacity(0.5),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ]
                    : [],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              data.isConnected ? 'LIVE' : 'OFFLINE',
              style: TextStyle(
                fontSize: 11,
                color: data.isConnected ? Colors.green : Colors.grey,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          data.ph.toStringAsFixed(2),
          style: const TextStyle(
            fontSize: 72,
            fontWeight: FontWeight.bold,
            height: 1.0,
          ),
        ),
      ],
    );
  }

  // Calibration mode display
  Widget _buildCalibrationDisplay(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'CALIBRATING',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.orange,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: Colors.orange,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.orange.withOpacity(0.5),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (data.expectedBufferPh != null) ...[
          Text(
            'Expected: pH ${data.expectedBufferPh!.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Icon(Icons.bolt, color: Colors.blue, size: 32),
            const SizedBox(width: 8),
            Text(
              '${data.voltageMv.toStringAsFixed(2)}',
              style: const TextStyle(
                fontSize: 56,
                fontWeight: FontWeight.bold,
                height: 1.0,
              ),
            ),
            const SizedBox(width: 8),
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'mV',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                  color: Colors.black54,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Live voltage reading',
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey.shade500,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }

  Widget _infoCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value, IconData icon, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _getBatteryColor(double battery) {
    if (battery > 50) return Colors.green;
    if (battery > 20) return Colors.orange;
    return Colors.red;
  }

  Color _getSlopeColor(double slope) {
    if (slope >= 95 && slope <= 105) return Colors.green;
    if (slope >= 90 && slope <= 110) return Colors.orange;
    return Colors.red;
  }
}