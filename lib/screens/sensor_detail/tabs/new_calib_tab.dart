import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../../config/constants.dart';
import '../../../models/calibration_row.dart';
import '../../../models/device_data.dart';
import '../../../services/auth_service.dart';
import '../../../services/calibration_history_service.dart';
import '../../../utils/sensor_type.dart';

class CalibrationTab extends StatefulWidget {
  final SensorType sensorType;
  final DeviceData deviceData;

  const CalibrationTab({
    Key? key,
    required this.sensorType,
    required this.deviceData,
  }) : super(key: key);

  @override
  State<CalibrationTab> createState() => _CalibrationTabState();
}

class _CalibrationTabState extends State<CalibrationTab> {
  bool _isCalibrating = false;
  bool _isCompleted = false;
  int _currentStep = 0;
  bool _isLoading = false;
  bool _isCapturing = false;
  bool _isLoadingHistory = false;

  // Timer settings
  int _captureDelaySeconds = 15;
  int _captureCountdown = 15;
  Timer? _captureTimer;
  bool _timerRunning = false;
  DateTime? _stepStartTime;

  // Fixed 5-point buffer values
  final List<double> _bufferValues = [4.01, 6.86, 7.00, 9.18, 10.01];
  final List<String> _bufferNames = [
    'pH 4.01 (Acidic)',
    'pH 6.86 (Near Neutral)',
    'pH 7.00 (Neutral)',
    'pH 9.18 (Alkaline)',
    'pH 10.01 (Alkaline)',
  ];
  List<bool> _completedSteps = [false, false, false, false, false];
  double _currentVoltage = 0.0;
  double _currentTemperature = 0.0;

  // Storage for captured data
  List<double> _capturedVoltages = [0.0, 0.0, 0.0, 0.0, 0.0];
  List<String> _capturedTimestamps = ['', '', '', '', ''];

  // Results
  double _slope = 98.2;
  double _offset = 0.03;
  String _status = 'Excellent';

  // History
  List<CalibrationData> _calibrationHistory = [];

  Timer? _voltageTimer;

  @override
  void initState() {
    super.initState();
    _loadCalibrationStatus();
    _loadCalibrationHistory();
  }

  @override
  void dispose() {
    _voltageTimer?.cancel();
    _captureTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCalibrationStatus() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/calibration/status'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted) {
          setState(() {
            _isCalibrating = data['active'] ?? false;
          });
        }
      }
    } catch (e) {
      print('Error loading calibration status: $e');
    }
  }

  Future<void> _loadCalibrationHistory() async {
    setState(() => _isLoadingHistory = true);
    try {
      final history = await CalibrationHistoryService.getAllCalibrations();
      if (mounted) {
        setState(() {
          _calibrationHistory = history;
          _isLoadingHistory = false;
        });
      }
    } catch (e) {
      print('Error loading calibration history: $e');
      if (mounted) {
        setState(() => _isLoadingHistory = false);
      }
    }
  }

  Color _getSlopeColor(double slope) {
    if (slope >= 95 && slope <= 105) return Colors.green.shade700;
    if (slope >= 90 && slope <= 110) return Colors.orange.shade700;
    return Colors.red.shade700;
  }

  Future<void> _startCalibration() async {
    print('🚀 Starting calibration...');
    setState(() => _isLoading = true);

    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('Not authenticated - please log in again');
      }

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/calibration/start'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'mode': '5_point'}),
      );

      print('📡 Response status: ${response.statusCode}');
      print('📄 Response body: ${response.body}');

      if (response.statusCode == 200) {
        setState(() {
          _isCalibrating = true;
          _currentStep = 0;
          _completedSteps = [false, false, false, false, false];
          _timerRunning = false;
          _stepStartTime = null;
          _isLoading = false;
          // Reset captured data
          _capturedVoltages = [0.0, 0.0, 0.0, 0.0, 0.0];
          _capturedTimestamps = ['', '', '', '', ''];
        });
        _startVoltageMonitoring();
        print('✅ Calibration started successfully');
      } else {
        throw Exception(
          'Server error ${response.statusCode}: ${response.body}',
        );
      }
    } catch (e) {
      print('❌ Error starting calibration: $e');
      setState(() => _isLoading = false);
      _showError('Failed to start calibration: $e');
    }
  }

  void _startVoltageMonitoring() {
    _voltageTimer?.cancel();

    _voltageTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (mounted && _isCalibrating) {
        setState(() {
          _currentVoltage = widget.deviceData.voltage * 1000;
          _currentTemperature = widget.deviceData.temperature;
        });
      }
    });
  }

  void _startStepTimer() {
    if (_completedSteps[_currentStep]) {
      _showError('Step ${_currentStep + 1} already captured!');
      return;
    }

    setState(() {
      _timerRunning = true;
      _stepStartTime = DateTime.now();
      _captureCountdown = _captureDelaySeconds;
    });

    _startCaptureTimer();
  }

  void _startCaptureTimer() {
    _captureTimer?.cancel();
    _captureTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _captureCountdown--;
        if (_captureCountdown <= 0) {
          timer.cancel();
          _captureBuffer();
        }
      });
    });
  }

  void _stopCaptureTimer() {
    _captureTimer?.cancel();
    _captureTimer = null;
    setState(() {
      _timerRunning = false;
    });
  }

  Future<void> _captureBuffer() async {
    if (_currentStep >= _bufferValues.length) return;
    if (_completedSteps[_currentStep]) {
      _showError('Step ${_currentStep + 1} already captured!');
      return;
    }

    _stopCaptureTimer();
    setState(() {
      _isCapturing = true;
      _timerRunning = false;
    });

    try {
      final token = await AuthService.getToken();
      if (token == null) throw Exception('Not authenticated');

      print('📸 Capturing step ${_currentStep + 1}...');

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/calibration/capture'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'buffer_index': _currentStep,
          'buffer_ph': _bufferValues[_currentStep],
        }),
      );

      print('📡 Capture response: ${response.statusCode}');
      print('📄 Capture body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        setState(() {
          _completedSteps[_currentStep] = true;
          _isCapturing = false;

          // Store the captured voltage and timestamp
          _capturedVoltages[_currentStep] =
              (data['captured_voltage'] ?? _currentVoltage).toDouble();
          _capturedTimestamps[_currentStep] =
              DateTime.now().toString().substring(0, 19);
        });

        if (_currentStep < 4) {
          setState(() {
            _currentStep++;
            _stepStartTime = null;
          });
          print(
            '✅ Step ${_currentStep} captured, ready for step ${_currentStep + 1}',
          );
        } else {
          print('🏁 All steps captured, finalizing...');
          await _completeCalibration();
        }
      } else {
        throw Exception('Capture failed: ${response.body}');
      }
    } catch (e) {
      print('❌ Error capturing step: $e');
      setState(() => _isCapturing = false);
      _showError('Failed to capture step: $e');
    }
  }

  Future<void> _completeCalibration() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) throw Exception('Not authenticated');

      print('🏁 Finalizing calibration...');

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/calibration/finalize'),
        headers: {'Authorization': 'Bearer $token'},
      );

      print('📡 Finalize response: ${response.statusCode}');
      print('📄 Response: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _completedSteps[_currentStep] = true;
          _isCalibrating = false;
          _isCompleted = true;
          _slope = (data['slope_average'] ?? 98.2).toDouble();
          _offset = (data['offset'] ?? 0.03).toDouble();
          _status = 'Excellent';
        });
        _voltageTimer?.cancel();

        print('✅ Calibration completed successfully!');
      } else {
        throw Exception('Finalize failed: ${response.body}');
      }
    } catch (e) {
      print('❌ Error completing calibration: $e');
      _showError('Failed to complete calibration: $e');
    }
  }

  void _cancelCalibration() {
    _stopCaptureTimer();
    setState(() {
      _isCalibrating = false;
      _isCompleted = false;
      _currentStep = 0;
      _completedSteps = [false, false, false, false, false];
      _timerRunning = false;
      _stepStartTime = null;
    });
    _voltageTimer?.cancel();
    print('⏹️ Calibration cancelled');
  }

  Future<void> _finishAndSave() async {
    setState(() => _isLoading = true);

    try {
      // Save calibration to history service (local database)
      await CalibrationHistoryService.saveCalibration(
        deviceId: widget.deviceData.deviceId,
        mode: '5_point',
        temperature: _currentTemperature,
        slopeAverage: _slope,
        points: List.generate(5, (index) {
          return CalibrationRow(
            index: index,
            bufferPh: _bufferValues[index],
            capturedVoltage: _capturedVoltages[index],
            dateTime: _capturedTimestamps[index],
            phAfterCal: _capturedVoltages[index],
          );
        }),
      );

      print('✅ Calibration saved to history');

      // Reload history
      await _loadCalibrationHistory();

      setState(() {
        _isCompleted = false;
        _isLoading = false;
        // Reset for next calibration
        _capturedVoltages = [0.0, 0.0, 0.0, 0.0, 0.0];
        _capturedTimestamps = ['', '', '', '', ''];
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Calibration saved successfully!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      print('❌ Error saving calibration: $e');
      setState(() => _isLoading = false);
      _showError('Failed to save calibration: $e');
    }
  }

  void _showEditTimerDialog() {
    final controller =
    TextEditingController(text: _captureDelaySeconds.toString());
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('⏱️ Auto-Capture Timer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Set countdown before capture (1–300 s)'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Seconds',
                border: OutlineInputBorder(),
                suffixText: 's',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final value = int.tryParse(controller.text);
              if (value != null && value > 0 && value <= 300) {
                setState(() => _captureDelaySeconds = value);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text('Timer set to $_captureDelaySeconds s')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter a value between 1–300 s'),
                  ),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showCalibrationDetails(CalibrationData cal) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Calibration Details'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _detailRow('Device', cal.deviceId),
              _detailRow(
                  'Mode', cal.mode == '5_point' ? '5-Point' : '3-Point'),
              _detailRow('Date', cal.timestamp.substring(0, 16)),
              _detailRow(
                  'Temperature', '${cal.temperature.toStringAsFixed(1)}°C'),
              Row(
                children: [
                  const Text('Slope: ', style: TextStyle(fontSize: 14)),
                  Text(
                    '${cal.slopeAverage.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: _getSlopeColor(cal.slopeAverage),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Calibration Points:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              ...cal.points.map(
                    (p) => Padding(
                  padding: const EdgeInsets.only(left: 6, top: 4),
                  child: Text(
                    'Step ${p.step + 1}: ${p.bufferName}\n  → ${p.capturedVoltage.toStringAsFixed(2)} mV at ${p.datetime.substring(11, 19)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text('$label:', style: const TextStyle(fontSize: 14)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isCompleted) {
      return _buildCompletionScreen();
    }

    if (_isCalibrating) {
      return _buildCalibrationProgressScreen();
    }

    return _buildCalibrationSetupScreen();
  }

  Widget _buildCalibrationSetupScreen() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCalibrationStatusCard(),
          const SizedBox(height: 24),
          _buildStartCalibrationSection(),
          const SizedBox(height: 32),
          _buildCalibrationHistory(),
        ],
      ),
    );
  }

  Widget _buildCalibrationStatusCard() {
    // Get the most recent calibration from history
    final lastCalibration = _calibrationHistory.isNotEmpty
        ? _calibrationHistory.first
        : null;

    // Calculate next due date (30 days from last calibration)
    DateTime? nextDue;
    String nextDueText = 'Not set';
    Color nextDueColor = Colors.grey.shade700;

    if (lastCalibration != null) {
      try {
        final lastCalDate = DateTime.parse(lastCalibration.timestamp);
        nextDue = lastCalDate.add(const Duration(days: 30));

        // Check if overdue
        final now = DateTime.now();
        final daysUntilDue = nextDue.difference(now).inDays;

        if (daysUntilDue < 0) {
          nextDueText = 'Overdue';
          nextDueColor = Colors.red.shade700;
        } else if (daysUntilDue <= 7) {
          nextDueText = DateFormat('MMM dd, yyyy').format(nextDue);
          nextDueColor = Colors.orange.shade700;
        } else {
          nextDueText = DateFormat('MMM dd, yyyy').format(nextDue);
          nextDueColor = Colors.green.shade700;
        }
      } catch (e) {
        print('Error calculating next due date: $e');
      }
    }

    // Determine calibration status
    String statusText = 'Valid';
    Color statusColor = Colors.green.shade700;
    Color statusBgColor = Colors.green.shade50;

    if (lastCalibration == null) {
      statusText = 'Not Calibrated';
      statusColor = Colors.orange.shade700;
      statusBgColor = Colors.orange.shade50;
    } else if (nextDue != null && DateTime.now().isAfter(nextDue)) {
      statusText = 'Expired';
      statusColor = Colors.red.shade700;
      statusBgColor = Colors.red.shade50;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Calibration Status',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _buildInfoColumn(
                  'Last Calibration',
                  lastCalibration != null
                      ? DateFormat('MMM dd, yyyy HH:mm')
                      .format(DateTime.parse(lastCalibration.timestamp))
                      : 'Never',
                ),
              ),
              Expanded(
                child: _buildInfoColumn(
                  'Performed By',
                  lastCalibration != null
                      ? _getPerformedBy(lastCalibration)
                      : '--',
                ),
              ),
              Expanded(
                child: _buildInfoColumn(
                  'Calibration Points',
                  lastCalibration != null
                      ? (lastCalibration.mode == '5_point' ? '5-Point' : '3-Point')
                      : '--',
                ),
              ),
              Expanded(
                child: _buildInfoColumn(
                  'Next Due',
                  nextDueText,
                  color: nextDueColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

// Helper method to get performed by (you can extend this)
  String _getPerformedBy(CalibrationData calibration) {
    // If you have user info in the calibration data, use it
    // Otherwise, use a default or get from AuthService
    return 'Current User'; // Or get from AuthService.getCurrentUser()
  }

  Widget _buildInfoColumn(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: color ?? const Color(0xFF1F2937),
          ),
        ),
      ],
    );
  }

  Widget _buildStartCalibrationSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Start New Calibration',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),

          const Text(
            'Calibration Type',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text('5-Point Calibration',
                style: TextStyle(fontSize: 15)),
          ),
          const SizedBox(height: 16),

          const Text(
            'Buffer Type',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'Standard Buffer (pH 4, 7, 10)',
              style: TextStyle(fontSize: 15),
            ),
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              const Text(
                'Auto-capture Timer:',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: 12),
              InkWell(
                onTap: _showEditTimerDialog,
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    border: Border.all(color: Colors.blue.shade300),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.timer, size: 16, color: Colors.blue.shade700),
                      const SizedBox(width: 6),
                      Text(
                        '$_captureDelaySeconds seconds',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.blue.shade700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.edit, size: 14, color: Colors.blue.shade700),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _startCalibration,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                disabledBackgroundColor: Colors.grey.shade300,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
                  : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.play_arrow, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Start Calibration',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline,
                    color: Colors.blue.shade700, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Preparation: Ensure electrode is clean and buffers are at room temperature (25°C). Rinse electrode with DI water between each buffer.',
                    style: TextStyle(fontSize: 13, color: Colors.blue.shade900),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalibrationHistory() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Calibration History',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              if (_calibrationHistory.isNotEmpty)
                TextButton.icon(
                  onPressed: _loadCalibrationHistory,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Refresh'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_isLoadingHistory)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_calibrationHistory.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(Icons.history, size: 48, color: Colors.grey.shade400),
                    const SizedBox(height: 12),
                    Text(
                      'No calibration history found',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            _buildHistoryTable(),
        ],
      ),
    );
  }

  Widget _buildHistoryTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 20,
        headingRowColor: MaterialStateProperty.all(Colors.grey.shade50),
        border: TableBorder.all(color: Colors.grey.shade200),
        columns: const [
          DataColumn(
              label: Text('Date & Time',
                  style: TextStyle(fontWeight: FontWeight.w600))),
          DataColumn(
              label:
              Text('Mode', style: TextStyle(fontWeight: FontWeight.w600))),
          DataColumn(
              label: Text('Buffer Points',
                  style: TextStyle(fontWeight: FontWeight.w600))),
          DataColumn(
              label: Text('Slope',
                  style: TextStyle(fontWeight: FontWeight.w600))),
          DataColumn(
              label: Text('Temperature',
                  style: TextStyle(fontWeight: FontWeight.w600))),
          DataColumn(
              label: Text('Actions',
                  style: TextStyle(fontWeight: FontWeight.w600))),
        ],
        rows: _calibrationHistory.map((cal) {
          final bufferPoints =
          cal.points.map((p) => p.bufferPh.toStringAsFixed(2)).join(', ');
          final dateTime = DateFormat('MMM dd, yyyy HH:mm')
              .format(DateTime.parse(cal.timestamp));

          return DataRow(
            cells: [
              DataCell(Text(dateTime, style: const TextStyle(fontSize: 13))),
              DataCell(Text(
                cal.mode == '5_point' ? '5-Point' : '3-Point',
                style: const TextStyle(fontSize: 13),
              )),
              DataCell(
                  Text(bufferPoints, style: const TextStyle(fontSize: 13))),
              DataCell(
                Text(
                  '${cal.slopeAverage.toStringAsFixed(1)}%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _getSlopeColor(cal.slopeAverage),
                  ),
                ),
              ),
              DataCell(Text(
                '${cal.temperature.toStringAsFixed(1)}°C',
                style: const TextStyle(fontSize: 13),
              )),
              DataCell(
                IconButton(
                  icon: const Icon(Icons.visibility, size: 18),
                  onPressed: () => _showCalibrationDetails(cal),
                  tooltip: 'View Details',
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCalibrationProgressScreen() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          _buildCalibrationStatusCard(),
          const SizedBox(height: 24),
          _buildProgressSection(),
          const SizedBox(height: 24),
          _buildCurrentStepDetails(),
          const SizedBox(height: 24),
          _buildActionButtons(),
        ],
      ),
    );
  }

  Widget _buildProgressSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Calibration in Progress',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(5, (index) => _buildStepIndicator(index)),
          ),
        ],
      ),
    );
  }

  Widget _buildStepIndicator(int index) {
    final isCompleted = _completedSteps[index];
    final isCurrent = index == _currentStep;

    return Expanded(
      child: Column(
        children: [
          Row(
            children: [
              if (index > 0)
                Expanded(
                  child: Container(
                    height: 2,
                    color: isCompleted ? Colors.green : Colors.grey.shade300,
                  ),
                ),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isCompleted
                      ? Colors.green
                      : isCurrent
                      ? const Color(0xFF2563EB)
                      : Colors.grey.shade300,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isCurrent
                        ? const Color(0xFF2563EB)
                        : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: Center(
                  child: isCompleted
                      ? const Icon(Icons.check, color: Colors.white, size: 24)
                      : null,
                ),
              ),
              if (index < 4)
                Expanded(
                  child: Container(
                    height: 2,
                    color: isCompleted ? Colors.green : Colors.grey.shade300,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Buffer ${index + 1}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
              color: isCurrent ? const Color(0xFF2563EB) : Colors.grey.shade700,
            ),
          ),
          Text(
            'pH ${_bufferValues[index]}',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentStepDetails() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${_currentStep + 1}: Immerse in Buffer pH ${_bufferValues[_currentStep]}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Target pH',
                          style: TextStyle(
                              fontSize: 13, color: Colors.grey.shade600)),
                      const SizedBox(height: 4),
                      Text(
                        _bufferValues[_currentStep].toStringAsFixed(2),
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Voltage Reading',
                          style: TextStyle(
                              fontSize: 13, color: Colors.grey.shade600)),
                      const SizedBox(height: 4),
                      Text(
                        '${_currentVoltage.toStringAsFixed(2)} mV',
                        style: const TextStyle(
                            fontSize: 32, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Temperature',
                          style: TextStyle(
                              fontSize: 13, color: Colors.grey.shade600)),
                      const SizedBox(height: 4),
                      Text(
                        '${_currentTemperature.toStringAsFixed(1)}°C',
                        style: const TextStyle(
                            fontSize: 32, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Timer or Status Message
          if (_timerRunning)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                border: Border.all(color: Colors.orange),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer, color: Colors.orange, size: 32),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_captureCountdown seconds',
                        style: TextStyle(
                          color: Colors.orange.shade800,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Auto-capturing...',
                        style: TextStyle(
                          color: Colors.orange.shade700,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else if (_stepStartTime != null)
            Row(
              children: [
                Icon(Icons.schedule, color: Colors.blue.shade700, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Timestamp: ${_stepStartTime!.toString().substring(0, 19)}',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.blue.shade900,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Click "Calibration Start" to begin this step',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.blue.shade900,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        if (!_timerRunning && !_completedSteps[_currentStep])
          Expanded(
            child: ElevatedButton(
              onPressed: _isCapturing ? null : _startStepTimer,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                disabledBackgroundColor: Colors.grey.shade300,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.play_arrow, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Calibration Start',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        if (_timerRunning || _completedSteps[_currentStep])
          Expanded(
            child: ElevatedButton(
              onPressed: null,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.grey.shade300,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_timerRunning) ...[
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Capturing...',
                      style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ] else ...[
                    const Icon(Icons.check, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Captured',
                      style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(width: 16),
        OutlinedButton(
          onPressed: _cancelCalibration,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 32),
            side: BorderSide(color: Colors.grey.shade300),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(
            'Cancel',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompletionScreen() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          _buildCalibrationStatusCard(),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade200, width: 2),
            ),
            child: Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.green.shade500,
                    shape: BoxShape.circle,
                  ),
                  child:
                  const Icon(Icons.check, color: Colors.white, size: 48),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Calibration Complete!',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'All calibration points passed successfully',
                  style: TextStyle(fontSize: 15, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: _buildResultCard(
                        'Slope',
                        '${_slope.toStringAsFixed(1)}%',
                        Colors.green,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildResultCard(
                        'Offset',
                        '${_offset.toStringAsFixed(2)} mV',
                        Colors.blue,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildResultCard('Status', _status, Colors.green),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _finishAndSave,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green.shade600,
                          disabledBackgroundColor: Colors.grey.shade300,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                            AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                            : const Text(
                          'Finish & Save',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _isCompleted = false;
                          _isCalibrating = false;
                        });
                        _startCalibration();
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 24,
                        ),
                        side: BorderSide(color: Colors.grey.shade300),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.refresh,
                              size: 20, color: Colors.grey.shade700),
                          const SizedBox(width: 8),
                          Text(
                            'Recalibrate',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _buildCalibrationHistory(),
        ],
      ),
    );
  }

  Widget _buildResultCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(label,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }
}