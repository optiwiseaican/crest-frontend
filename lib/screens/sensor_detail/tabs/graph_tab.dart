import 'dart:async';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import '../../../models/device_data.dart';
import '../../../state/device_store.dart';

class GraphTab extends StatefulWidget {
  final DeviceData data;

  const GraphTab({super.key, required this.data});

  @override
  State<GraphTab> createState() => _GraphTabState();
}

class _GraphTabState extends State<GraphTab> {
  // Data storage
  final List<PhDataPoint> _dataPoints = [];

  // Settings
  int _intervalSeconds = 5;
  Timer? _recordTimer;
  bool _isRecording = false;

  // Available intervals
  final List<int> _availableIntervals = [1, 5, 10, 20];

  @override
  void initState() {
    super.initState();
    // Don't start automatically - wait for user to click Start button
  }

  @override
  void dispose() {
    _stopRecording();
    super.dispose();
  }

  void _startRecording() {
    if (_isRecording) return;

    setState(() {
      _isRecording = true;
      _dataPoints.clear(); // Clear old data
    });

    // Record first point immediately
    _recordDataPoint();

    // Set up periodic recording
    _recordTimer = Timer.periodic(Duration(seconds: _intervalSeconds), (timer) {
      _recordDataPoint();
    });
  }

  void _stopRecording() {
    _recordTimer?.cancel();
    _recordTimer = null;
    setState(() {
      _isRecording = false;
    });
  }

  void _recordDataPoint() {
    if (!mounted) return;

    final deviceData = DeviceStore.I.device.value;
    final now = DateTime.now();

    // Calculate time in seconds from start
    final timeInSeconds = _dataPoints.isEmpty
        ? 0.0
        : now.difference(_dataPoints.first.timestamp).inMilliseconds / 1000.0;

    setState(() {
      _dataPoints.add(PhDataPoint(
        timestamp: now,
        ph: deviceData.ph,
        temperature: deviceData.temperature,
        timeInSeconds: timeInSeconds,
      ));
    });
  }

  void _clearData() {
    setState(() {
      _dataPoints.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Graph data cleared'),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _changeInterval(int? newInterval) {
    if (newInterval == null || newInterval == _intervalSeconds) return;

    setState(() {
      _intervalSeconds = newInterval;
    });

    // Restart recording with new interval
    if (_isRecording) {
      _stopRecording();
      _startRecording();
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Interval changed to $_intervalSeconds seconds'),
        backgroundColor: Colors.blue,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Header controls
          _buildControlBar(),
          const SizedBox(height: 16),

          // Graph
          Expanded(
            child: _buildGraph(),
          ),

          const SizedBox(height: 16),

          // Stats footer
          _buildStatsFooter(),
        ],
      ),
    );
  }

  Widget _buildControlBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Status indicator
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _isRecording ? Colors.green.shade50 : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _isRecording ? Colors.green : Colors.grey.shade300,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _isRecording ? Colors.green : Colors.grey,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _isRecording ? 'Recording' : 'Stopped',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _isRecording ? Colors.green.shade900 : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 16),

          // Interval selector
          const Text(
            'Select Interval',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(width: 12),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: DropdownButton<int>(
              value: _intervalSeconds,
              underline: const SizedBox(),
              icon: const Icon(Icons.arrow_drop_down, size: 20),
              items: _availableIntervals.map((interval) {
                return DropdownMenuItem<int>(
                  value: interval,
                  child: Text(
                    '$interval sec',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
              onChanged: _changeInterval,
            ),
          ),

          const Spacer(),

          // Data points counter
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.show_chart, size: 16, color: Colors.blue.shade700),
                const SizedBox(width: 6),
                Text(
                  '${_dataPoints.length} points',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.blue.shade900,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // Start/Stop button
          ElevatedButton.icon(
            onPressed: _isRecording ? _stopRecording : _startRecording,
            icon: Icon(
              _isRecording ? Icons.stop : Icons.play_arrow,
              size: 18,
            ),
            label: Text(_isRecording ? 'Stop' : 'Start'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _isRecording ? Colors.red : Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Clear button
          OutlinedButton.icon(
            onPressed: _dataPoints.isEmpty ? null : _clearData,
            icon: const Icon(Icons.clear_all, size: 18),
            label: const Text('Clear'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.orange,
              side: BorderSide(
                color: _dataPoints.isEmpty
                    ? Colors.grey.shade300
                    : Colors.orange.withOpacity(0.5),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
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
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: _dataPoints.isEmpty
          ? _buildEmptyState()
          : SfCartesianChart(
        title: ChartTitle(
          text: 'Real-Time pH Monitoring',
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
        ),
        primaryXAxis: NumericAxis(
          title: AxisTitle(
            text: 'Time (seconds)',
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          majorGridLines: MajorGridLines(
            width: 1,
            color: Colors.grey.shade200,
            dashArray: const [5, 5],
          ),
          minorGridLines: MinorGridLines(
            width: 0.5,
            color: Colors.grey.shade100,
            dashArray: const [3, 3],
          ),
          edgeLabelPlacement: EdgeLabelPlacement.shift,
        ),
        primaryYAxis: NumericAxis(
          title: AxisTitle(
            text: 'pH Value',
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          minimum: 0,
          maximum: 14,
          interval: 1,
          majorGridLines: MajorGridLines(
            width: 1,
            color: Colors.grey.shade200,
            dashArray: const [5, 5],
          ),
          minorGridLines: MinorGridLines(
            width: 0.5,
            color: Colors.grey.shade100,
            dashArray: const [3, 3],
          ),
          minorTicksPerInterval: 1,
        ),
        tooltipBehavior: TooltipBehavior(
          enable: true,
          color: Colors.black87,
          textStyle: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
          format: 'Time: point.xs\npH: point.y\nTemp: point.temp°C',
          activationMode: ActivationMode.singleTap,
        ),
        zoomPanBehavior: ZoomPanBehavior(
          enablePinching: true,
          enablePanning: true,
          enableDoubleTapZooming: true,
          zoomMode: ZoomMode.x,
        ),
        trackballBehavior: TrackballBehavior(
          enable: true,
          activationMode: ActivationMode.singleTap,
          tooltipSettings: const InteractiveTooltip(
            enable: true,
            color: Colors.black87,
            textStyle: TextStyle(
              color: Colors.white,
              fontSize: 11,
            ),
          ),
          lineColor: Colors.blue,
          lineWidth: 1,
          lineDashArray: const [5, 5],
        ),
        series: <CartesianSeries<PhDataPoint, double>>[
          // Main pH line with area
          SplineAreaSeries<PhDataPoint, double>(
            dataSource: _dataPoints,
            xValueMapper: (PhDataPoint point, _) => point.timeInSeconds,
            yValueMapper: (PhDataPoint point, _) => point.ph,
            name: 'pH',
            color: Colors.blue.withValues(alpha: 0.3),
            borderColor: Colors.black,
            borderWidth: 3,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.blue.withValues(alpha: 0.4),
                Colors.blue.withValues(alpha: 0.05),
              ],
            ),
            markerSettings: const MarkerSettings(
              isVisible: true,
              height: 8,
              width: 8,
              color: Colors.white,
              borderColor: Colors.black,
              borderWidth: 2,
              shape: DataMarkerType.circle,
            ),
            splineType: SplineType.natural,
            animationDuration: 250,
          ),
        ],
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
            'Click "Start" to begin recording pH data',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsFooter() {
    if (_dataPoints.isEmpty) {
      return const SizedBox();
    }

    final phValues = _dataPoints.map((p) => p.ph).toList();
    final minPh = phValues.reduce((a, b) => a < b ? a : b);
    final maxPh = phValues.reduce((a, b) => a > b ? a : b);
    final avgPh = phValues.reduce((a, b) => a + b) / phValues.length;
    final currentPh = phValues.last;
    final duration = _dataPoints.last.timeInSeconds;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(
            'Current pH',
            currentPh.toStringAsFixed(2),
            Icons.circle,
            Colors.blue,
          ),
          _buildStatItem(
            'Average pH',
            avgPh.toStringAsFixed(2),
            Icons.show_chart,
            Colors.purple,
          ),
          _buildStatItem(
            'Min pH',
            minPh.toStringAsFixed(2),
            Icons.arrow_downward,
            Colors.orange,
          ),
          _buildStatItem(
            'Max pH',
            maxPh.toStringAsFixed(2),
            Icons.arrow_upward,
            Colors.green,
          ),
          _buildStatItem(
            'Duration',
            _formatTime(duration),
            Icons.timer,
            Colors.red,
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, IconData icon, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }

  String _formatTime(double seconds) {
    final duration = Duration(seconds: seconds.toInt());
    if (duration.inHours > 0) {
      return '${duration.inHours}h ${duration.inMinutes.remainder(60)}m';
    } else if (duration.inMinutes > 0) {
      return '${duration.inMinutes}m ${duration.inSeconds.remainder(60)}s';
    } else {
      return '${duration.inSeconds}s';
    }
  }
}

class PhDataPoint {
  final DateTime timestamp;
  final double ph;
  final double temperature;
  final double timeInSeconds;

  PhDataPoint({
    required this.timestamp,
    required this.ph,
    required this.temperature,
    required this.timeInSeconds,
  });
}