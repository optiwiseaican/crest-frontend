import 'package:crest_ui/screens/sensor_detail/tabs/data_log.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/graph_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/new_calib_tab.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/new_measurement_tab.dart';
import 'package:flutter/material.dart';
import '../../models/sensor.dart';
import '../settings/sensor_settings_tab.dart';

class SensorDetailScreen extends StatefulWidget {
  final Sensor sensor;

  const SensorDetailScreen({
    Key? key,
    required this.sensor,
  }) : super(key: key);

  @override
  State<SensorDetailScreen> createState() => _SensorDetailScreenState();
}

class _SensorDetailScreenState extends State<SensorDetailScreen>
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.sensor.displayName),
            Text(
              widget.sensor.sensorId,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Measurement'),
            Tab(text: 'Graph'),
            Tab(text: 'Data Log'),
            Tab(text: 'Calibration'),
            Tab(text: 'Settings'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          MeasurementTab(sensorId: widget.sensor.sensorId),
          GraphTab(sensorId: widget.sensor.sensorId),
          DataLogTab(sensorId: widget.sensor.sensorId),
          CalibrationTab(sensorId: widget.sensor.sensorId),
          SensorSettingsTab(sensor: widget.sensor),
        ],
      ),
    );
  }
}