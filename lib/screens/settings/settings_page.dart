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
            padding: const EdgeInsets.all(8), // Reduced outer padding (20 -> 8)
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // --- CARD 1: STATUS ---
                Container(
                  padding: const EdgeInsets.all(12), // Reduced card padding (20 -> 12)
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.info_outline,
                              color: Colors.purple.shade700, size: 20), // Icon (28 -> 20)
                          const SizedBox(width: 8),
                          Text(
                            'Current Status',
                            style: const TextStyle(
                              fontSize: 14, // Font (TitleLarge -> 14)
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10), // Spacing (20 -> 10)

                      Container(
                        padding: const EdgeInsets.all(8), // Inner padding (16 -> 8)
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: statusColor, width: 1), // Thinner border
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6), // Icon box padding (12 -> 6)
                              decoration: BoxDecoration(
                                color: statusColor.withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(statusIcon, color: statusColor, size: 20), // Icon (32 -> 20)
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dataSourceStatus,
                                    style: TextStyle(
                                      fontSize: 13, // Font (16 -> 13)
                                      fontWeight: FontWeight.w600,
                                      color: statusColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    deviceData.sensorsConnected.ph
                                        ? 'Reading from ADS1115 hardware'
                                        : 'Check hardware connection',
                                    style: TextStyle(
                                        fontSize: 10, // Font (13 -> 10)
                                        color: Colors.grey.shade600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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

                const SizedBox(height: 8), // Gap between cards (24 -> 8)

                // --- CARD 2: DEVICE INFO ---
                // Wrapped in Expanded to fill remaining space without scrolling
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12), // Reduced padding
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header
                        Row(
                          children: [
                            Icon(Icons.memory,
                                color: Colors.purple.shade700, size: 20),
                            const SizedBox(width: 8),
                            const Text(
                              'Device Information',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // List Items (Distributed evenly to fill space)
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _deviceInfoRow('Device ID', deviceData.device, Icons.fingerprint),
                              _buildDivider(),
                              _deviceInfoRow(
                                'Status',
                                deviceData.status,
                                Icons.circle,
                                statusColor: deviceData.calibrationActive ? Colors.orange : Colors.green,
                              ),
                              _buildDivider(),
                              _deviceInfoRow(
                                'Battery',
                                '${deviceData.bat}V',
                                Icons.battery_full,
                                statusColor: _batteryColor(double.tryParse(deviceData.bat) ?? 0.0),
                              ),
                              _buildDivider(),
                              _deviceInfoRow(
                                'Temperature',
                                '${deviceData.temp}°C',
                                Icons.thermostat,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Helper for thin dividers
  Widget _buildDivider() {
    return Divider(height: 8, color: Colors.grey.shade200);
  }
}

// Compact version of your info row
Widget _deviceInfoRow(String label, String value, IconData icon, {Color? statusColor}) {
  return Row(
    children: [
      Container(
        padding: const EdgeInsets.all(6), // Reduced padding (8 -> 6)
        decoration: BoxDecoration(
          color: (statusColor ?? Colors.grey).withOpacity(0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, color: statusColor ?? Colors.grey.shade700, size: 16), // Icon (20 -> 16)
      ),
      const SizedBox(width: 10), // Spacing (16 -> 10)
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: TextStyle(fontSize: 10, color: Colors.grey.shade600)), // Font (13 -> 10)
            Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), // Font (16 -> 13)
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