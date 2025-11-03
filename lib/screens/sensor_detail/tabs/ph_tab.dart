import 'package:flutter/material.dart';
import '../../../models/device_data.dart';
import '../../../widgets/common/data_source_banner.dart';

class PhTab extends StatelessWidget {
  final DeviceData data;

  const PhTab({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final availableHeight = screenHeight - 200; // Account for header/tabs

    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          SizedBox(
            height: 35,
            child: DataSourceBanner(dataSource: data.dataSource),
          ),
          const SizedBox(height: 8),

          SizedBox(
            height: availableHeight,
            child: Row(
              children: [
                // Left side - Main pH Display
                Expanded(
                  flex: 3,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 70,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(5),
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
                        const SizedBox(width: 14),
                        Expanded(
                          child: data.calibrationActive
                              ? _buildCalibrationDisplay()
                              : _buildNormalDisplay(),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 10),

                // Right side - Info Cards
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.05),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Device Status',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Flexible(
                                child: _detailRow(
                                  'Temperature',
                                  '${data.temperature.toStringAsFixed(1)}°C',
                                  Icons.thermostat,
                                  Colors.orange,
                                ),
                              ),
                              const Divider(height: 12),
                              Flexible(
                                child: _detailRow(
                                  'Voltage',
                                  data.calibrationActive
                                      ? '${data.voltageMv.toStringAsFixed(1)} mV'
                                      : '${(data.voltage * 1000).toStringAsFixed(1)} mV',
                                  Icons.bolt,
                                  Colors.blue,
                                ),
                              ),
                              const Divider(height: 12),
                              Flexible(
                                child: _detailRow(
                                  'Battery',
                                  '${data.battery.toStringAsFixed(0)}%',
                                  Icons.battery_full,
                                  _getBatteryColor(data.battery),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.05),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Calibration',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Flexible(
                                child: _detailRow(
                                  'Slope',
                                  '${data.slope.toStringAsFixed(1)}%',
                                  Icons.trending_up,
                                  _getSlopeColor(data.slope),
                                ),
                              ),
                              const Divider(height: 12),
                              Flexible(
                                child: _detailRow(
                                  'Status',
                                  data.calibrationActive ? 'Calibrating' : 'Ready',
                                  data.calibrationActive ? Icons.science : Icons.check_circle,
                                  data.calibrationActive ? Colors.orange : Colors.green,
                                ),
                              ),
                              const Divider(height: 12),
                              Flexible(
                                child: _detailRow(
                                  'Device',
                                  data.deviceId,
                                  Icons.memory,
                                  Colors.blue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNormalDisplay() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Text(
              'pH',
              style: TextStyle(
                fontSize: 16,
                color: Colors.black54,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: data.isConnected ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              data.isConnected ? 'LIVE' : 'OFF',
              style: TextStyle(
                fontSize: 9,
                color: data.isConnected ? Colors.green : Colors.grey,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          data.ph.toStringAsFixed(2),
          style: const TextStyle(
            fontSize: 42,
            fontWeight: FontWeight.bold,
            height: 1.0,
          ),
        ),
      ],
    );
  }

  Widget _buildCalibrationDisplay() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.orange.shade100,
            borderRadius: BorderRadius.circular(5),
          ),
          child: const Text(
            'CALIBRATING',
            style: TextStyle(
              fontSize: 10,
              color: Colors.orange,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (data.expectedBufferPh != null) ...[
          Text(
            'Expected: pH ${data.expectedBufferPh!.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 3),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Icon(Icons.bolt, color: Colors.blue, size: 20),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                '${data.voltageMv.toStringAsFixed(1)}',
                style: const TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  height: 1.0,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 3),
            const Padding(
              padding: EdgeInsets.only(bottom: 5),
              child: Text(
                'mV',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.black54,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value, IconData icon, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Icon(icon, color: color, size: 14),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 9, color: Colors.grey.shade600),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
                overflow: TextOverflow.ellipsis,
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