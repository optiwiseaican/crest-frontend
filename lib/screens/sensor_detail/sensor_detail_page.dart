/* -------------------- Sensor Detail Page (Complete) -------------------- */

import 'dart:async';

import 'package:crest_ui/config/constants.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/calibrate_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/log_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/ph_tab.dart';
import 'package:flutter/material.dart';

import '../../models/device_data.dart';
import '../../services/websocket_service.dart';
import '../../utils/sensor_type.dart';

class SensorDetailPage extends StatefulWidget {
  final SensorType sensorType;
  final DeviceData deviceData;

  const SensorDetailPage({
    super.key,
    required this.sensorType,
    required this.deviceData,
  });

  @override
  State<SensorDetailPage> createState() => _SensorDetailPageState();
}

class _SensorDetailPageState extends State<SensorDetailPage> {
  int _currentTab = 0;
  late final WSService _ws;
  StreamSubscription<Map<String, dynamic>>? _sub;
  late DeviceData deviceData;

  @override
  void initState() {
    super.initState();
    deviceData = widget.deviceData;

    // Connect to WebSocket for live updates
    _ws = WSService(AppConstants.wsUrl)..connect();
    _sub = _ws.stream.listen((data) {
      if (mounted) {
        setState(() {
          // Parse sensors_connected map
          Map<SensorType, bool> sensorsMap = {
            SensorType.ph: false,
            SensorType.ec: false,
          };

          if (data['sensors_connected'] != null) {
            final sc = data['sensors_connected'];
            sensorsMap = {
              SensorType.ph: sc['ph'] ?? false,
              SensorType.ec: sc['ec'] ?? false,
            };
          }

          deviceData = deviceData.copyWith(
            ph: _parseDouble(data['pH']) ?? deviceData.ph,
            temperature: _parseDouble(data['temp']) ?? deviceData.temperature,
            voltage: _parseDouble(data['adc']?['volt']) ?? deviceData.voltage,
            voltageMv: _parseDouble(data['voltage_mv']) ?? deviceData.voltageMv,
            // NEW
            battery: _parseDouble(data['bat']) ?? deviceData.battery,
            slope: _parseDouble(data['slope_total']) ?? deviceData.slope,
            isConnected: true,
            calibrationActive: data['calibration_active'] ?? false,
            status: data['status']?.toString() ?? deviceData.status,
            // NEW
            calibrationStep: data['calibration_step'] != null
                ? _parseCalibrationStep(data['calibration_step'])
                : null,
            // NEW
            expectedBufferPh: _parseDouble(data['expected_buffer_ph']),
            // NEW
            sensorsConnected: sensorsMap,
            dataSource:
                data['data_source']?.toString() ?? deviceData.dataSource, // NEW
          );
        });
      }
    });
  }

  double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) {
      // Handle special values during calibration
      if (value == 'CAL' ||
          value == '---' ||
          value.toLowerCase() == 'calibrating') {
        return null;
      }
      return double.tryParse(value);
    }
    return null;
  }

  int? _parseCalibrationStep(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) {
      // Parse "1/5" format
      final parts = value.split('/');
      if (parts.isNotEmpty) {
        return int.tryParse(parts[0]);
      }
    }
    return null;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ws.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // Top Status Bar
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.red.shade500, Colors.red.shade600],
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Socket ${deviceData.isConnected ? "Connected" : "Disconnected"}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () => _ws.connect(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white.withOpacity(0.2),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Connect'),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    'Device ID: ${deviceData.deviceId}',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                  const Spacer(),
                  if (deviceData.calibrationActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        deviceData.calibrationStep != null
                            ? 'CALIBRATING (${deviceData.calibrationStep}/5)'
                            : 'CALIBRATING',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Icon(
                    deviceData.isConnected ? Icons.wifi : Icons.wifi_off,
                    color: Colors.white,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),

          // Tab Bar
          Container(
            color: Colors.white,
            child: Row(
              children: [
                _buildTab(0, 'pH'),
                _buildTab(1, 'Calibrate'),
                _buildTab(2, 'Log'),
                _buildTab(3, 'Graph'),
              ],
            ),
          ),

          // Tab Content
          Expanded(
            child: IndexedStack(
              index: _currentTab,
              children: [
                PhTab(data: deviceData),
                CalibrateTab(data: deviceData),
                LogTab(),
                const Center(child: Text('Graph Tab - Coming Soon')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab(int index, String label) {
    final isActive = _currentTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _currentTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFF4A148C) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isActive ? Colors.white : Colors.grey.shade700,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
              fontSize: 15,
            ),
          ),
        ),
      ),
    );
  }
}
