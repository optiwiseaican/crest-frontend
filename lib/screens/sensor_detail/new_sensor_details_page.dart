import 'dart:async';
import 'package:crest_ui/screens/sensor_detail/tabs/calibrate_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/new_calib_tab.dart';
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
        // Header with back button
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onBack,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _sensorName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  Text(
                    _sensorSubtitle,
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _isConnected ? Colors.green.shade50 : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _isConnected ? Colors.green.shade700 : Colors.red.shade700,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 8,
                      color: _isConnected ? Colors.green.shade700 : Colors.red.shade700,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _isConnected ? 'Connected' : 'Offline',
                      style: TextStyle(
                        color: _isConnected ? Colors.green.shade700 : Colors.red.shade700,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Tab Bar
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFF2563EB),
            unselectedLabelColor: Colors.grey.shade600,
            indicatorColor: const Color(0xFF2563EB),
            indicatorWeight: 3,
            tabs: const [
              Tab(text: 'Measurement'),
              Tab(text: 'Graph'),
              Tab(text: 'Data Log'),
              Tab(text: 'Calibration'),
              Tab(text: 'Settings'),
            ],
          ),
        ),

        // Tab Content
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildMeasurementTab(),
              _buildGraphTab(),
              _buildDataLogTab(),
              // CalibrateTab(
              //   data: widget.deviceData,
              //
              // ),
              CalibrationTab(
                sensorType: widget.sensorType,
                deviceData: widget.deviceData,
              ),
              _buildSettingsTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMeasurementTab() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.analytics_outlined, size: 64, color: Colors.blue.shade300),
          const SizedBox(height: 16),
          const Text(
            'Measurement Tab',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Real-time sensor readings will appear here',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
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
          Icon(Icons.show_chart, size: 64, color: Colors.green.shade300),
          const SizedBox(height: 16),
          const Text(
            'Graph Tab',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Historical data visualization will appear here',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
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
          Icon(Icons.table_chart, size: 64, color: Colors.orange.shade300),
          const SizedBox(height: 16),
          const Text(
            'Data Log Tab',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Logged sensor data will appear here',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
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
          Icon(Icons.settings, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          const Text(
            'Settings Tab',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Sensor-specific settings will appear here',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}

