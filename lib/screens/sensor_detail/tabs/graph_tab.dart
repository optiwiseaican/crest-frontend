// graph_tab.dart (UPDATED: 0-14 pH Y-Axis, 0-30s X-Axis)
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import '../../../models/device_data.dart';
import '../../../state/device_store.dart';

class GraphTab extends StatefulWidget {
  final DeviceData data;
  final String sensorId; // NEW: Multi-sensor support

  const GraphTab({super.key, required this.data, required this.sensorId});

  @override
  State<GraphTab> createState() => _GraphTabState();
}

class _GraphTabState extends State<GraphTab> {
  final List<PhDataPoint> _dataPoints = [];

  final int _intervalSeconds = 1;
  Timer? _recordTimer;
  bool _isRecording = false;
  String _selectedMode = 'Live';

  // --- CONFIGURATION CONSTANTS ---
  static const int _windowDurationSeconds = 30; // X-Axis Range
  static const double _yAxisMax = 14.0;         // Y-Axis Range

  @override
  void initState() {
    super.initState();
    _startRecording();
  }

  @override
  void dispose() {
    // Cancel timer without calling setState (widget is being disposed)
    _recordTimer?.cancel();
    _recordTimer = null;
    super.dispose();
  }

  void _startRecording() {
    if (_isRecording) return;

    if (!mounted) return;
    setState(() {
      _isRecording = true;
    });

    _recordDataPoint();

    _recordTimer = Timer.periodic(Duration(seconds: _intervalSeconds), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _recordDataPoint();
    });
  }

  void _stopRecording() {
    _recordTimer?.cancel();
    _recordTimer = null;
    if (mounted) {
      setState(() {
        _isRecording = false;
      });
    }
  }

  void _recordDataPoint() {
    if (!mounted) return;

    final deviceData = DeviceStore.I.device.value;
    final now = DateTime.now();

    final phValue = double.tryParse(deviceData.pH) ?? 0.0;
    final tempValue = double.tryParse(deviceData.temp) ?? 0.0;

    final timeInSeconds = _dataPoints.isEmpty
        ? 0.0
        : now.difference(_dataPoints.first.timestamp).inMilliseconds / 1000.0;

    setState(() {
      _dataPoints.add(PhDataPoint(
        timestamp: now,
        ph: phValue,
        temperature: tempValue,
        timeInSeconds: timeInSeconds,
      ));

      // UPDATED: Keep enough points to fill the 30-second window
      // (buffer size = window duration / interval)
      if (_dataPoints.length > (_windowDurationSeconds / _intervalSeconds)) {
        _dataPoints.removeAt(0);
        final firstTime = _dataPoints.first.timestamp;
        for (var i = 0; i < _dataPoints.length; i++) {
          _dataPoints[i] = PhDataPoint(
            timestamp: _dataPoints[i].timestamp,
            ph: _dataPoints[i].ph,
            temperature: _dataPoints[i].temperature,
            timeInSeconds: _dataPoints[i].timestamp.difference(firstTime).inMilliseconds / 1000.0,
          );
        }
      }
    });
  }

  void _onModeChanged(String mode) {
    setState(() {
      _selectedMode = mode;
    });

    if (mode == 'Live' && !_isRecording) {
      _startRecording();
    } else if (mode == 'Historical') {
      _stopRecording();
    }
  }

  void _exportData() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Export functionality coming soon'),
        backgroundColor: Colors.blue,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          const SizedBox(height: 16),

          Expanded(
            child: _buildGraph(),
          ),

          const SizedBox(height: 16),

          _buildStatsCards(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'Real-Time Graph',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        Row(
          children: [
            _buildModeButton('Live', _selectedMode == 'Live'),
            const SizedBox(width: 8),
            _buildModeButton('Historical', _selectedMode == 'Historical'),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _exportData,
              icon: const Icon(Icons.download, size: 16),
              label: const Text('Export'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.black87,
                side: BorderSide(color: Colors.grey.shade300),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildModeButton(String label, bool isSelected) {
    return ElevatedButton(
      onPressed: () => _onModeChanged(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: isSelected ? Colors.blue : Colors.white,
        foregroundColor: isSelected ? Colors.white : Colors.black87,
        elevation: 0,
        side: BorderSide(
          color: isSelected ? Colors.blue : Colors.grey.shade300,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildGraph() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: _dataPoints.isEmpty
          ? _buildEmptyState()
          : SfCartesianChart(
        primaryXAxis: NumericAxis(
          // UPDATED: Fixed X-Axis range 0 to 30 seconds
          minimum: 0,
          maximum: 30,
          interval: 5, // Marks every 5 seconds
          title: AxisTitle(
            text: 'Time (seconds)',
            textStyle: const TextStyle(
              fontSize: 12,
              color: Colors.black54,
            ),
          ),
          majorGridLines: MajorGridLines(
            width: 1,
            color: Colors.grey.shade100,
          ),
          minorGridLines: const MinorGridLines(width: 0),
          axisLine: AxisLine(color: Colors.grey.shade300, width: 1),
          labelStyle: const TextStyle(
            fontSize: 11,
            color: Colors.black54,
          ),
          edgeLabelPlacement: EdgeLabelPlacement.shift,
          labelFormat: '{value}s',
        ),
        primaryYAxis: NumericAxis(
          // UPDATED: Fixed Y-Axis range 0 to 14 pH
          minimum: 0,
          maximum: 14,
          interval: 2,
          majorGridLines: MajorGridLines(
            width: 1,
            color: Colors.grey.shade100,
          ),
          minorGridLines: const MinorGridLines(width: 0),
          axisLine: AxisLine(color: Colors.grey.shade300, width: 1),
          labelStyle: const TextStyle(
            fontSize: 11,
            color: Colors.black54,
          ),
          title: AxisTitle(
            text: 'pH Level',
            textStyle: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
        plotAreaBorderWidth: 0,
        series: <CartesianSeries<PhDataPoint, double>>[
          SplineSeries<PhDataPoint, double>(
            dataSource: _dataPoints,
            xValueMapper: (PhDataPoint point, _) => point.timeInSeconds,
            yValueMapper: (PhDataPoint point, _) => point.ph,
            color: Colors.blue,
            width: 3,
            splineType: SplineType.natural,
            animationDuration: 0,
          ),
        ],
        trackballBehavior: TrackballBehavior(
          enable: true,
          activationMode: ActivationMode.singleTap,
          tooltipSettings: InteractiveTooltip(
            enable: true,
            color: Colors.white,
            borderColor: Colors.grey.shade300,
            borderWidth: 1,
            textStyle: const TextStyle(
              color: Colors.black87,
              fontSize: 11,
            ),
            format: 'point.xs\nvalue: point.y',
          ),
          lineColor: Colors.grey.shade400,
          lineWidth: 1,
          lineDashArray: const [5, 5],
          markerSettings: const TrackballMarkerSettings(
            markerVisibility: TrackballVisibilityMode.visible,
            height: 8,
            width: 8,
            color: Colors.blue,
            borderWidth: 2,
            borderColor: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.show_chart,
            size: 64,
            color: Colors.grey.shade300,
          ),
          const SizedBox(height: 16),
          Text(
            'No data yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Graph will start recording automatically',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsCards() {
    if (_dataPoints.isEmpty) {
      return Row(
        children: [
          Expanded(child: _buildStatCard('Average', '-- pH', Colors.blue.shade50)),
          const SizedBox(width: 16),
          Expanded(child: _buildStatCard('Range', '-- - --', Colors.blue.shade50)),
        ],
      );
    }

    final phValues = _dataPoints.map((p) => p.ph).toList();
    final minPh = phValues.reduce((a, b) => a < b ? a : b);
    final maxPh = phValues.reduce((a, b) => a > b ? a : b);
    final avgPh = phValues.reduce((a, b) => a + b) / phValues.length;

    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'Average',
            '${avgPh.toStringAsFixed(2)} pH',
            Colors.blue.shade50,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatCard(
            'Range',
            '${minPh.toStringAsFixed(2)} - ${maxPh.toStringAsFixed(2)}',
            Colors.blue.shade50,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, Color backgroundColor) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: Colors.blue,
            ),
          ),
        ],
      ),
    );
  }
}

class PhDataPoint {
  final DateTime timestamp;
  final double ph;
  final double temperature;
  double timeInSeconds;

  PhDataPoint({
    required this.timestamp,
    required this.ph,
    required this.temperature,
    required this.timeInSeconds,
  });
}