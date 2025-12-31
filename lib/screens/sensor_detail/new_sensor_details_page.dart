import 'dart:async';
import 'package:crest_ui/screens/sensor_detail/tabs/new_calib_tab.dart';
import 'package:flutter/material.dart';
import '../../models/device_data.dart';
import '../../utils/sensor_type.dart';
import '../../services/api_service.dart';

// Import your tabs
import 'tabs/calibrate_tab.dart';
import 'tabs/data_log.dart';
import 'tabs/graph_tab.dart';
import 'tabs/new_measurement_tab.dart';
import 'tabs/settings_tab.dart';

class SensorDetailWithTabs extends StatefulWidget {
  final String sensorId; // NEW: Multi-sensor support
  final DeviceData sensorData; // NEW: Per-sensor data
  final VoidCallback onBack;
  final SensorType? sensorType; // Optional for backward compatibility

  const SensorDetailWithTabs({
    Key? key,
    required this.sensorId,
    required this.sensorData,
    required this.onBack,
    this.sensorType, // Optional
  }) : super(key: key);

  @override
  State<SensorDetailWithTabs> createState() => _SensorDetailWithTabsState();
}

class _SensorDetailWithTabsState extends State<SensorDetailWithTabs>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // LIFTED STATE: This ID is shared across the header and all tabs
  String _currentDeviceId = "Loading...";

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _initializeDeviceId();
  }

  /// Initial fetch of the Device ID
  Future<void> _initializeDeviceId() async {
    try {
      // Get device_id for this specific sensor
      final id = await ApiService.getSensorDeviceId(widget.sensorId);
      if (mounted) {
        setState(() => _currentDeviceId = id);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _currentDeviceId = "EPT2006"); // Fallback
      }
    }
  }

  /// Callback function to be passed to SettingsTab
  void _updateGlobalDeviceId(String newId) {
    setState(() {
      _currentDeviceId = newId;
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String get _sensorName {
    // Try to get friendly name, fallback to sensor ID
    // Could also check sensorData for friendly_name if it's a Map
    return widget.sensorId; // Display sensor ID (PH-001, PH-002, etc.)
  }

  String get _sensorSubtitle {
    return 'pH Sensor'; // All sensors are pH sensors for now
  }

  bool get _isConnected {
    return widget.sensorData.connectionStatus == 'connected' ||
        widget.sensorData.status == 'RUN';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // --- TOP HEADER AREA ---
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onBack,
                iconSize: 18,
                padding: const EdgeInsets.all(0),
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        _sensorName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // DISPLAYING DEVICE ID IN HEADER
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _currentDeviceId,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _sensorSubtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              _buildConnectionStatus(),
            ],
          ),
        ),

        // --- TAB BAR ---
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Colors.grey.shade200, width: 1)),
          ),
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFF2563EB),
            unselectedLabelColor: Colors.grey.shade600,
            indicatorColor: const Color(0xFF2563EB),
            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            tabAlignment: TabAlignment.start,
            isScrollable: true,
            tabs: const [
              Tab(height: 32, text: 'Measurement'),
              Tab(height: 32, text: 'Graph'),
              Tab(height: 32, text: 'Data Log'),
              Tab(height: 32, text: 'Calibration'),
              Tab(height: 32, text: 'Settings'),
            ],
          ),
        ),

        // --- TAB CONTENT ---
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              // Pass _currentDeviceId to any tab that needs to display it
              MeasurementTab(deviceData: widget.sensorData, sensorId: widget.sensorId),
              GraphTab(data: widget.sensorData, sensorId: widget.sensorId),
              DataLogTab(sensorId: widget.sensorId),
              CalibrationTab(
                sensorId: widget.sensorId,
                sensorData: widget.sensorData,
                sensorType: widget.sensorType ?? SensorType.ph, // Default to pH
              ),
              // Pass the callback to SettingsTab to update the UI
              SettingsTab(
                sensorId: widget.sensorId, // NEW: Pass sensorId
                onDeviceIdUpdated: _updateGlobalDeviceId,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConnectionStatus() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _isConnected ? Colors.green.shade50 : Colors.red.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isConnected ? Colors.green.shade700 : Colors.red.shade700,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.circle, size: 6, color: _isConnected ? Colors.green.shade700 : Colors.red.shade700),
          const SizedBox(width: 4),
          Text(
            _isConnected ? 'Connected' : 'Offline',
            style: TextStyle(
              color: _isConnected ? Colors.green.shade700 : Colors.red.shade700,
              fontWeight: FontWeight.w600,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}