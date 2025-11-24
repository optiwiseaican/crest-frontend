import 'dart:async';
import 'package:crest_ui/screens/sensor_detail/tabs/calibrate_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/data_log.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/graph_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/new_calib_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/new_measurement_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/settings_tab.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import '../../config/constants.dart';
import '../../models/device_data.dart';
import '../../services/auth_service.dart';
import '../../utils/sensor_type.dart';

class SensorDetailWithTabs extends StatefulWidget {
  final SensorType sensorType;
  final DeviceData deviceData;
  final VoidCallback onBack;

  const SensorDetailWithTabs({
    Key? key,
    required this.sensorType,
    required this.deviceData,
    required this.onBack,
  }) : super(key: key);

  @override
  State<SensorDetailWithTabs> createState() => _SensorDetailWithTabsState();
}

class _SensorDetailWithTabsState extends State<SensorDetailWithTabs>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    // Assuming 5 tabs: Measurement, Graph, Data Log, Calibration, Settings
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String get _sensorName {
    switch (widget.sensorType) {
      case SensorType.ph:
        return 'pH Sensor';
      case SensorType.ec:
        return 'EC Sensor';
      case SensorType.dox:
        return 'DO Sensor';
    }
  }

  String get _sensorSubtitle {
    switch (widget.sensorType) {
      case SensorType.ph:
        return 'Electrode PH-701';
      case SensorType.ec:
        return 'Conductivity EC-301';
      case SensorType.dox:
        return 'Dissolved Oxygen DO-501';
    }
  }

  bool get _isConnected {
    return widget.deviceData.sensorsConnected[widget.sensorType] ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header with back button - MINIMIZED HEIGHT
        Container(
          color: Colors.white,
          // MINIMIZED VERTICAL PADDING
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onBack,
                iconSize: 18,
                // Reduced padding to minimize button size
                padding: const EdgeInsets.all(0),
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _sensorName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2937),
                      height: 1.0,
                    ),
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
              // Status Pill (Compact)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _isConnected
                      ? Colors.green.shade50
                      : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _isConnected
                        ? Colors.green.shade700
                        : Colors.red.shade700,
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 6,
                      color: _isConnected
                          ? Colors.green.shade700
                          : Colors.red.shade700,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _isConnected ? 'Connected' : 'Offline',
                      style: TextStyle(
                        color: _isConnected
                            ? Colors.green.shade700
                            : Colors.red.shade700,
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Tab Bar - MINIMIZED HEIGHT & ERROR FIX
        Container(
          // REMOVED direct color: Colors.white,
          // Reduced vertical padding on the TabBar container for tighter fit
          padding: const EdgeInsets.symmetric(vertical: 0),
          decoration: BoxDecoration(
            color: Colors.white, // <--- FIX: Color moved inside BoxDecoration
            border: Border(
              bottom: BorderSide(color: Colors.grey.shade200, width: 1),
            ),
          ),
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFF2563EB),
            unselectedLabelColor: Colors.grey.shade600,
            indicatorColor: const Color(0xFF2563EB),
            indicatorWeight: 2,
            labelStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelStyle: const TextStyle(fontSize: 12),
            tabAlignment: TabAlignment.start,
            isScrollable: true,
            // Set fixed tab height for minimum size
            indicatorSize: TabBarIndicatorSize.tab,
            tabs: const [
              Tab(height: 32, text: 'Measurement'),
              Tab(height: 32, text: 'Graph'),
              Tab(height: 32, text: 'Data Log'),
              Tab(height: 32, text: 'Calibration'),
              Tab(height: 32, text: 'Settings'),
            ],
          ),
        ),

        // Tab Content
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              MeasurementTab(deviceData: widget.deviceData),
              GraphTab(data: widget.deviceData),
              DataLogTab(),
              // CalibrateTab is here
              CalibrationTab(
                sensorType: widget.sensorType,
                deviceData: widget.deviceData,
              ),
              SettingsTab(),
            ],
          ),
        ),
      ],
    );
  }

  // Updated placeholder tabs (already compact)
  Widget _buildMeasurementTab() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.analytics_outlined, size: 40, color: Colors.blue.shade300),
          const SizedBox(height: 10),
          const Text(
            'Measurement Tab',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Real-time sensor readings will appear here',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildGraphTab() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.show_chart, size: 40, color: Colors.green.shade300),
          const SizedBox(height: 10),
          const Text(
            'Graph Tab',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Historical data visualization will appear here',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildDataLogTab() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.table_chart, size: 40, color: Colors.orange.shade300),
          const SizedBox(height: 10),
          const Text(
            'Data Log Tab',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Logged sensor data will appear here',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTab() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.settings, size: 40, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          const Text(
            'Settings Tab',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Sensor-specific settings will appear here',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}
