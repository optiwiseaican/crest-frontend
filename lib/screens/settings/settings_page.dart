import 'package:flutter/material.dart';

import '../../models/device_data.dart';
import '../../state/device_store.dart';

class SettingsPage extends StatefulWidget {
  final DeviceData deviceData;
  const SettingsPage({super.key, required this.deviceData});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DeviceData>(
      valueListenable: DeviceStore.I.device,
      builder: (_, deviceData, __) {
        String dataSourceStatus;
        Color statusColor;
        IconData statusIcon;

        if (deviceData.sensorsConnected.ph) {
          dataSourceStatus = 'Using Real Sensor';
          statusColor = Colors.green;
          statusIcon = Icons.sensors;
        } else {
          dataSourceStatus = 'Sensor Offline';
          statusColor = Colors.red;
          statusIcon = Icons.warning_amber_rounded;
        }

        return Scaffold(
          body: Container(
            color: Colors.grey.shade50,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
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
                      Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.purple.shade700, size: 28),
                          const SizedBox(width: 12),
                          Text(
                            'Current Status',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: statusColor, width: 2),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: statusColor.withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(statusIcon, color: statusColor, size: 32),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dataSourceStatus,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: statusColor,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    deviceData.sensorsConnected.ph
                                        ? 'Reading from ADS1115 hardware sensor'
                                        : 'Check hardware connection',
                                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                Container(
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
                      Row(
                        children: [
                          Icon(Icons.memory, color: Colors.purple.shade700, size: 28),
                          const SizedBox(width: 12),
                          Text(
                            'Device Information',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _deviceInfoRow('Device ID', deviceData.device, Icons.fingerprint),
                      const Divider(height: 24),
                      _deviceInfoRow(
                        'Status',
                        deviceData.status,
                        Icons.circle,
                        statusColor: deviceData.calibrationActive ? Colors.orange : Colors.green,
                      ),
                      const Divider(height: 24),
                      _deviceInfoRow(
                        'Battery',
                        '${deviceData.bat}V',
                        Icons.battery_full,
                        statusColor: _batteryColor(double.tryParse(deviceData.bat) ?? 0.0),
                      ),
                      const Divider(height: 24),
                      _deviceInfoRow(
                        'Temperature',
                        '${deviceData.temp}°C',
                        Icons.thermostat,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 40),
              ],
            ),
          ),
        );
      },
    );
  }
}

Widget _deviceInfoRow(String label, String value, IconData icon, {Color? statusColor}) {
  return Row(
    children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: (statusColor ?? Colors.grey).withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: statusColor ?? Colors.grey.shade700, size: 20),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    ],
  );
}

Color _batteryColor(double battery) {
  if (battery > 3.5) return Colors.green;
  if (battery > 3.2) return Colors.orange;
  return Colors.red;
}