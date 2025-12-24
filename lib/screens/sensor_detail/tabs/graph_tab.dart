import 'dart:async';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../../../services/websocket_service_new.dart';

class GraphTab extends StatefulWidget {
  final String sensorId;

  const GraphTab({
    Key? key,
    required this.sensorId,
  }) : super(key: key);

  @override
  State<GraphTab> createState() => _GraphTabState();
}

class _GraphTabState extends State<GraphTab> {
  final List<PhDataPoint> _dataPoints = [];

  final int _intervalSeconds = 1;
  Timer? _recordTimer;
  bool _isRecording = false;
  String _selectedMode = 'Live';

  static const int _windowDurationSeconds = 30;
  static const double _yAxisMax = 14.0;

  StreamSubscription? _wsSubscription;

  @override
  void initState() {
    super.initState();
    _startRecording();
    _connectWebSocket();
  }

  @override
  void dispose() {
    _stopRecording();
    _wsSubscription?.cancel();
    super.dispose();
  }

  void _connectWebSocket() {
    _wsSubscription = WebSocketService().stream.listen((data) {
      if (data['sensors'] != null && _isRecording) {
        final sensorsData = data['sensors'] as Map<String, dynamic>;

        if (sensorsData.containsKey(widget.sensorId)) {
          final sensorData = sensorsData[widget.sensorId];
          _recordDataPointFromWebSocket(sensorData);
        }
      }
    });
  }

  void _startRecording() {
    if (_isRecording) return;

    setState(() {
      _isRecording = true;
    });
  }

  void _stopRecording() {
    _recordTimer?.cancel();
    _recordTimer = null;
    setState(() {
      _isRecording = false;
    });
  }

  void _recordDataPointFromWebSocket(Map<String, dynamic> sensorData) {
    if (!mounted || !_isRecording) return;

    final now = DateTime.now();
    final phValue = double.tryParse(sensorData['pH'] ?? '0') ?? 0.0;
    final tempValue = double.tryParse(sensorData['temp'] ?? '0') ?? 0.0;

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
          minimum: 0,
          maximum: 30,
          interval: 5,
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