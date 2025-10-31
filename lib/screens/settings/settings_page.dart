import 'package:flutter/material.dart';

import '../../models/device_data.dart';
import '../../services/api_service.dart';
import '../../state/device_store.dart';

class SettingsPage extends StatefulWidget {
  // Keep the parameter for compatibility (we'll use the live store instead)
  final DeviceData deviceData;
  const SettingsPage({super.key, required this.deviceData});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _isLoading = false;
  bool _useDummyData = true;
  String _statusMessage = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentMode();
  }

  Future<void> _loadCurrentMode() async {
    setState(() => _isLoading = true);
    try {
      final mode = await ApiService.getSensorMode();
      if (mounted) {
        setState(() {
          // CRITICAL: Set _useDummyData from the API response
          _useDummyData = mode['use_dummy_data'] ?? true;
          _statusMessage = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Error loading mode: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _toggleSensorMode(bool value) async {
    setState(() => _isLoading = true);
    try {
      final result = await ApiService.setSensorMode(value);

      // Update local state first
      setState(() {
        _useDummyData = value;
        _statusMessage = result['message'] ?? 'Mode updated successfully';
      });

      // Then update global store - this will trigger UI updates elsewhere
      DeviceStore.I.update((cur) => cur.copyWith(
        dataSource: result['data_source'] ?? (value ? 'dummy' : 'real_sensor'),
      ));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_statusMessage),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      // Revert local state on error
      setState(() {
        _useDummyData = !value;
        _statusMessage = 'Error changing mode: $e';
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_statusMessage),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DeviceData>(
      valueListenable: DeviceStore.I.device,
      builder: (_, deviceData, __) {
        // Determine status based on live data source
        String dataSourceStatus;
        Color statusColor;
        IconData statusIcon;

        switch (deviceData.dataSource) {
          case 'dummy':
            dataSourceStatus = 'Using Simulated Data';
            statusColor = Colors.blue;
            statusIcon = Icons.science_outlined;
            break;
          case 'real_sensor':
            dataSourceStatus = 'Using Real Sensor';
            statusColor = Colors.green;
            statusIcon = Icons.sensors;
            break;
          case 'fallback_dummy':
            dataSourceStatus = 'Sensor Not Found - Using Dummy Data';
            statusColor = Colors.orange;
            statusIcon = Icons.warning_amber_rounded;
            break;
          default:
            dataSourceStatus = 'Unknown Status';
            statusColor = Colors.grey;
            statusIcon = Icons.help_outline;
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Settings'),
            backgroundColor: Colors.purple.shade700,
            foregroundColor: Colors.white,
          ),
          body: Container(
            color: Colors.grey.shade50,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Current Status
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

                      // Status banner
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
                                    deviceData.connectionStatusMessage,
                                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ),
                            if (deviceData.dataSource == 'fallback_dummy')
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: statusColor.withOpacity(0.5),
                                      blurRadius: 8,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),

                      if (deviceData.dataSource == 'fallback_dummy') ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.warning_amber, color: Colors.orange.shade700, size: 20),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Real sensor mode is active but hardware not detected. '
                                      'Check sensor connection or switch to dummy mode.',
                                  style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Data Source toggle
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
                          Icon(Icons.toggle_on, color: Colors.purple.shade700, size: 28),
                          const SizedBox(width: 12),
                          Text(
                            'Data Source',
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
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _useDummyData ? 'Simulated Data Mode' : 'Real Sensor Mode',
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _useDummyData
                                        ? 'Using computer-generated test data'
                                        : 'Reading from ADS1115 hardware sensor',
                                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            if (_isLoading)
                              const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            else
                              Switch(
                                value: _useDummyData,
                                onChanged: _toggleSensorMode,
                                activeColor: Colors.blue,
                                inactiveThumbColor: Colors.green,
                                inactiveTrackColor: Colors.green.withOpacity(0.3),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _TipRow(),
                            SizedBox(height: 8),
                            _InfoRow('🔵 Simulated Mode', 'Use for testing without hardware'),
                            SizedBox(height: 4),
                            _InfoRow('🟢 Real Sensor Mode', 'Use with connected ADS1115 hardware'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Device information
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
                      _deviceInfoRow('Device ID', deviceData.deviceId, Icons.fingerprint),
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
                        '${deviceData.battery.toStringAsFixed(1)}%',
                        Icons.battery_full,
                        statusColor: _batteryColor(deviceData.battery),
                      ),
                      const Divider(height: 24),
                      _deviceInfoRow(
                        'Temperature',
                        '${deviceData.temperature.toStringAsFixed(1)}°C',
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

/* -------------------- Small UI helpers -------------------- */

class _InfoRow extends StatelessWidget {
  final String label;
  final String description;
  const _InfoRow(this.label, this.description);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(description, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ),
      ],
    );
  }
}

class _TipRow extends StatelessWidget {
  const _TipRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.lightbulb_outline, size: 16, color: Colors.blue.shade700),
        const SizedBox(width: 8),
        Text(
          'About Data Modes:',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.blue.shade700),
        ),
      ],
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
  if (battery > 50) return Colors.green;
  if (battery > 20) return Colors.orange;
  return Colors.red;
}