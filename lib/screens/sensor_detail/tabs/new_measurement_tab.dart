import 'dart:async';
import 'package:crest_ui/services/websocket_service_new.dart';
import 'package:flutter/material.dart';

import '../../../services/api_service.dart';
import '../../../services/websocket_service.dart';

class MeasurementTab extends StatefulWidget {
  final String sensorId;

  const MeasurementTab({
    Key? key,
    required this.sensorId,
  }) : super(key: key);

  @override
  State<MeasurementTab> createState() => _MeasurementTabState();
}

class _MeasurementTabState extends State<MeasurementTab> with SingleTickerProviderStateMixin {
  // Real-time data
  String pH = '--';
  String temperature = '--';
  String voltage = '--';
  String status = 'UNKNOWN';
  bool isCalibrated = false;
  bool isConnected = false;
  String dataSource = 'unknown';

  // Battery & System
  String battery = '--';
  String deviceId = 'EPT2006';

  // Calibration info
  String lastCalibration = 'Never';
  double slopePercentage = 0.0;

  // Animation
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  StreamSubscription? _wsSubscription;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _connectWebSocket();
    _startRefreshTimer();
    _loadCalibrationInfo();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _wsSubscription?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _setupAnimations() {
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );

    _animationController.forward();
  }

  void _connectWebSocket() {
    _wsSubscription = WebSocketService().stream.listen((data) {
      if (data['sensors'] != null) {
        final sensorsData = data['sensors'] as Map<String, dynamic>;

        // Filter by sensorId
        if (sensorsData.containsKey(widget.sensorId)) {
          final sensorData = sensorsData[widget.sensorId];

          if (mounted) {
            setState(() {
              pH = sensorData['pH'] ?? '--';
              temperature = sensorData['temp'] ?? '--';
              voltage = sensorData['voltage_mv']?.toString() ?? '--';
              status = sensorData['status'] ?? 'UNKNOWN';
              isCalibrated = sensorData['is_calibrated'] ?? false;
              isConnected = sensorData['connection_status'] == 'connected';
              dataSource = sensorData['data_source'] ?? 'unknown';
              battery = sensorData['bat'] ?? '--';
            });
          }
        }
      }

      // Legacy support for old format
      if (data['device'] != null && !data.containsKey('sensors')) {
        if (mounted) {
          setState(() {
            deviceId = data['device'] ?? 'EPT2006';
            pH = data['pH'] ?? '--';
            temperature = data['temp'] ?? '--';
            voltage = data['voltage_mv']?.toString() ?? '--';
            status = data['status'] ?? 'UNKNOWN';
            isCalibrated = data['is_calibrated'] ?? false;
            battery = data['bat'] ?? '--';
          });
        }
      }
    });
  }

  void _startRefreshTimer() {
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (mounted) {
        _loadCalibrationInfo();
      }
    });
  }

  Future<void> _loadCalibrationInfo() async {
    try {
      final response = await ApiService.getCalibrationHistory(
        sensorId: widget.sensorId,
        limit: 1,
      );

      if (response['calibrations'] != null &&
          (response['calibrations'] as List).isNotEmpty) {
        final lastCal = response['calibrations'][0];

        if (mounted) {
          setState(() {
            lastCalibration = _formatLastCalibration(lastCal['timestamp']);
            slopePercentage = lastCal['slope_average']?.toDouble() ?? 0.0;
          });
        }
      }
    } catch (e) {
      // Silently fail - calibration info is not critical
    }
  }

  String _formatLastCalibration(String? timestamp) {
    if (timestamp == null) return 'Never';

    try {
      final calTime = DateTime.parse(timestamp);
      final now = DateTime.now();
      final difference = now.difference(calTime);

      if (difference.inDays > 0) {
        return '${difference.inDays}d ago';
      } else if (difference.inHours > 0) {
        return '${difference.inHours}h ago';
      } else if (difference.inMinutes > 0) {
        return '${difference.inMinutes}m ago';
      } else {
        return 'Just now';
      }
    } catch (e) {
      return 'Unknown';
    }
  }

  Color _getStatusColor() {
    switch (status) {
      case 'RUN':
        return Colors.green;
      case 'CALIBRATING':
        return Colors.orange;
      case 'NOT_CALIBRATED':
        return Colors.amber;
      case 'SENSOR_ERROR':
      case 'ADC_ERROR':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText() {
    switch (status) {
      case 'RUN':
        return 'Running';
      case 'CALIBRATING':
        return 'Calibrating';
      case 'NOT_CALIBRATED':
        return 'Not Calibrated';
      case 'SENSOR_ERROR':
        return 'Sensor Error';
      case 'ADC_ERROR':
        return 'ADC Error';
      default:
        return 'Unknown';
    }
  }

  IconData _getStatusIcon() {
    switch (status) {
      case 'RUN':
        return Icons.check_circle;
      case 'CALIBRATING':
        return Icons.settings;
      case 'NOT_CALIBRATED':
        return Icons.warning_amber;
      case 'SENSOR_ERROR':
      case 'ADC_ERROR':
        return Icons.error;
      default:
        return Icons.help;
    }
  }

  Color _getPhColor() {
    final phValue = double.tryParse(pH);
    if (phValue == null) return Colors.grey;

    if (phValue < 7) {
      return Colors.red; // Acidic
    } else if (phValue > 7) {
      return Colors.blue; // Basic
    } else {
      return Colors.green; // Neutral
    }
  }

  String _getPhDescription() {
    final phValue = double.tryParse(pH);
    if (phValue == null) return '';

    if (phValue < 3) {
      return 'Strongly Acidic';
    } else if (phValue < 7) {
      return 'Acidic';
    } else if (phValue == 7) {
      return 'Neutral';
    } else if (phValue < 11) {
      return 'Basic';
    } else {
      return 'Strongly Basic';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              _buildPhDisplayCard(),
              const SizedBox(height: 24),
              _buildInfoGrid(),
              const SizedBox(height: 24),
              _buildCalibrationInfoCard(),
              const SizedBox(height: 24),
              _buildSystemInfoCard(),
              if (!isCalibrated) ...[
                const SizedBox(height: 24),
                _buildWarningCard(),
              ],
              if (!isConnected) ...[
                const SizedBox(height: 24),
                _buildConnectionWarning(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Live Measurement',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Sensor: ${widget.sensorId}',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        _buildStatusBadge(),
      ],
    );
  }

  Widget _buildStatusBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: _getStatusColor().withOpacity(0.1),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _getStatusColor(), width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: _getStatusColor(),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _getStatusColor().withOpacity(0.5),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            _getStatusIcon(),
            color: _getStatusColor(),
            size: 18,
          ),
          const SizedBox(width: 8),
          Text(
            _getStatusText(),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _getStatusColor(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhDisplayCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _getPhColor().withOpacity(0.8),
            _getPhColor(),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: _getPhColor().withOpacity(0.4),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.science,
                color: Colors.white.withOpacity(0.9),
                size: 28,
              ),
              const SizedBox(width: 12),
              const Text(
                'pH Level',
                style: TextStyle(
                  fontSize: 20,
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            pH,
            style: const TextStyle(
              fontSize: 96,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              height: 1.0,
              letterSpacing: -2,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'pH',
            style: TextStyle(
              fontSize: 24,
              color: Colors.white.withOpacity(0.95),
              fontWeight: FontWeight.w600,
              letterSpacing: 2,
            ),
          ),
          if (_getPhDescription().isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _getPhDescription(),
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoGrid() {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      childAspectRatio: 1.5,
      children: [
        _buildInfoCard(
          'Temperature',
          '$temperature°C',
          Icons.thermostat,
          Colors.orange.shade50,
          Colors.orange,
          Colors.orange.shade100,
        ),
        _buildInfoCard(
          'Voltage',
          voltage == '--' ? '--' : '${double.tryParse(voltage)?.toStringAsFixed(1) ?? voltage} mV',
          Icons.bolt,
          Colors.purple.shade50,
          Colors.purple,
          Colors.purple.shade100,
        ),
        _buildInfoCard(
          'Battery',
          battery == '--' ? '--' : '${battery}V',
          Icons.battery_charging_full,
          Colors.green.shade50,
          Colors.green,
          Colors.green.shade100,
        ),
        _buildInfoCard(
          'Data Source',
          _getDataSourceLabel(),
          _getDataSourceIcon(),
          Colors.blue.shade50,
          Colors.blue,
          Colors.blue.shade100,
        ),
      ],
    );
  }

  String _getDataSourceLabel() {
    switch (dataSource) {
      case 'real_sensor':
        return 'Real Sensor';
      case 'dummy':
        return 'Dummy Data';
      case 'fallback_dummy':
        return 'Fallback';
      case 'sensor_disconnected':
        return 'Disconnected';
      default:
        return 'Unknown';
    }
  }

  IconData _getDataSourceIcon() {
    switch (dataSource) {
      case 'real_sensor':
        return Icons.sensors;
      case 'dummy':
        return Icons.science;
      case 'fallback_dummy':
        return Icons.refresh;
      case 'sensor_disconnected':
        return Icons.sensors_off;
      default:
        return Icons.help_outline;
    }
  }

  Widget _buildInfoCard(
      String label,
      String value,
      IconData icon,
      Color backgroundColor,
      Color iconColor,
      Color borderColor,
      ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: iconColor.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: iconColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildCalibrationInfoCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isCalibrated ? Colors.green.shade50 : Colors.amber.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCalibrated ? Colors.green.shade200 : Colors.amber.shade200,
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isCalibrated
                      ? Colors.green.withOpacity(0.2)
                      : Colors.amber.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isCalibrated ? Icons.check_circle : Icons.pending,
                  color: isCalibrated ? Colors.green : Colors.amber.shade700,
                  size: 32,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Calibration Status',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isCalibrated ? 'Calibrated' : 'Not Calibrated',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isCalibrated
                            ? Colors.green.shade700
                            : Colors.amber.shade900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isCalibrated) ...[
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildCalibrationDetail(
                  'Last Calibration',
                  lastCalibration,
                  Icons.history,
                ),
                _buildCalibrationDetail(
                  'Slope',
                  '${slopePercentage.toStringAsFixed(1)}%',
                  Icons.trending_up,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCalibrationDetail(String label, String value, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Colors.grey.shade600),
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
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildSystemInfoCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: Colors.blue.shade700, size: 24),
              const SizedBox(width: 12),
              const Text(
                'System Information',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 12),
          _buildSystemInfoRow('Device ID', deviceId),
          const SizedBox(height: 12),
          _buildSystemInfoRow('Sensor ID', widget.sensorId),
          const SizedBox(height: 12),
          _buildSystemInfoRow('Connection', isConnected ? 'Connected' : 'Disconnected'),
        ],
      ),
    );
  }

  Widget _buildSystemInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildWarningCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.amber.shade200, width: 2),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: Colors.amber.shade700,
            size: 32,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Calibration Required',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Sensor is not calibrated. Please calibrate for accurate readings.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.amber.shade800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionWarning() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.shade200, width: 2),
      ),
      child: Row(
        children: [
          Icon(
            Icons.sensors_off,
            color: Colors.red.shade700,
            size: 32,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sensor Disconnected',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'The sensor is not connected. Please check the hardware connection.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.red.shade800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}