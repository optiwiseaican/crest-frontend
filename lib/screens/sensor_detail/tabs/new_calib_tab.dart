// frontend/lib/screens/sensor_detail/tabs/new_calib_tab.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart'; // Added for persistence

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
  late Future<Map<String, dynamic>> _configFuture;

  bool _isCalibrating = false;
  bool _isCompleted = false;
  int _currentStep = 0;
  bool _isLoading = false;
  bool _isCapturing = false;
  bool _isLoadingHistory = false;

  // UPDATED: Default is now 30 seconds
  int _captureDelaySeconds = 30;
  int _captureCountdown = 30;

  Timer? _captureTimer;
  bool _timerRunning = false;
  DateTime? _stepStartTime;

  String _selectedMode = '5_point';

  // NO DEFAULT VALUES - will be loaded from API
  Map<String, List<double>>? _bufferConfig;

  List<bool> _completedSteps = [];
  double _currentVoltage = 0.0;
  double _currentTemperature = 0.0;

  List<double> _capturedVoltages = [];
  List<String> _capturedTimestamps = [];

  double _slope = 98.2;
  double _offset = 0.03;
  String _status = 'Excellent';

  List<CalibrationData> _calibrationHistory = [];

  Timer? _voltageTimer;

  @override
  void initState() {
    super.initState();
    _loadCaptureTimerPreference(); // Load saved timer value
    _configFuture = _loadCalibrationConfig();
    _loadCalibrationHistory();
  }

  @override
  void dispose() {
    _voltageTimer?.cancel();
    _captureTimer?.cancel();
    super.dispose();
  }

  // NEW: Load timer preference
  Future<void> _loadCaptureTimerPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          // Default to 30 if not found
          _captureDelaySeconds = prefs.getInt('calibration_capture_timer') ?? 30;
        });
      }
    } catch (e) {
      print('Error loading timer preference: $e');
    }
  }

  Future<Map<String, dynamic>> _loadCalibrationConfig() async {
    print('\n🔄 Loading calibration config from backend...');

    try {
      final token = await AuthService.getToken();
      if (token == null) {
        throw Exception('No auth token');
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final response = await http.get(
        Uri.parse(
          '${AppConstants.baseUrl}/api/calibration/status?t=$timestamp',
        ),
        headers: {
          'Authorization': 'Bearer $token',
          'Cache-Control': 'no-cache',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        final buffer3pt = (data['buffer_values_3pt'] as List?)
            ?.map((e) => (e as num).toDouble())
            .toList() ??
            [4.01, 7.00, 10.01];

        final buffer5pt = (data['buffer_values_5pt'] as List?)
            ?.map((e) => (e as num).toDouble())
            .toList() ??
            [4.01, 6.86, 7.00, 9.18, 10.01];

        print('✅ Loaded config:');
        print('   3pt: $buffer3pt');
        print('   5pt: $buffer5pt');

        return {
          '3_point': buffer3pt,
          '5_point': buffer5pt,
          'calibration_active': data['calibration_active'] ?? false,
        };
      }

      throw Exception('Failed: ${response.statusCode}');
    } catch (e) {
      print('❌ Error loading config: $e');
      rethrow;
    }
  }

  List<double> _getCurrentBuffers() {
    if (_bufferConfig == null) return [];
    return _bufferConfig![_selectedMode] ?? [];
  }

  Future<void> _saveBufferValues(List<double> values) async {
    print('\n💾 Saving buffer values: $values');

    try {
      final token = await AuthService.getToken();
      if (token == null) throw Exception('No auth token');

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/calibration/buffers'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'mode': _selectedMode,
          'buffers': values,
        }),
      );

      if (response.statusCode == 200) {
        print('✅ Saved successfully');

        // ✅ FIX: Reload the entire config to refresh UI
        setState(() {
          _configFuture = _loadCalibrationConfig();
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Buffer values saved'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        throw Exception('Save failed: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ Save error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showEditBufferDialog() {
    final currentBuffers = _getCurrentBuffers();
    if (currentBuffers.isEmpty) return;

    final controllers = currentBuffers
        .map((v) => TextEditingController(text: v.toString()))
        .toList();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Edit ${_selectedMode == '3_point' ? '3' : '5'}-Point Buffers',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(currentBuffers.length, (i) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: controllers[i],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Buffer ${i + 1} (pH)',
                    border: const OutlineInputBorder(),
                  ),
                ),
              );
            }),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final newValues = controllers
                  .map((c) => double.tryParse(c.text) ?? 0.0)
                  .toList();

              Navigator.pop(context);
              _saveBufferValues(newValues);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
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
    final currentBuffers = _getCurrentBuffers();
    if (currentBuffers.isEmpty) {
      _showError('Buffer configuration not loaded');
      return;
    }

    print('🚀 Starting calibration...');
    print('   Mode: $_selectedMode');
    print('   Buffers: $currentBuffers');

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
        body: jsonEncode({'mode': _selectedMode}),
      );

      print('📡 Response status: ${response.statusCode}');
      print('📄 Response body: ${response.body}');

      if (response.statusCode == 200) {
        setState(() {
          _isCalibrating = true;
          _currentStep = 0;
          _completedSteps = List.filled(currentBuffers.length, false);
          _timerRunning = false;
          _stepStartTime = null;
          _isLoading = false;
          _capturedVoltages = List.filled(currentBuffers.length, 0.0);
          _capturedTimestamps = List.filled(currentBuffers.length, '');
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
          _currentVoltage =
              double.tryParse(widget.deviceData.voltageDisplay) ?? 0.0;
          _currentTemperature = double.tryParse(widget.deviceData.temp) ?? 0.0;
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
    final currentBuffers = _getCurrentBuffers();

    if (_currentStep >= currentBuffers.length) return;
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
          'buffer_ph': currentBuffers[_currentStep],
        }),
      );

      print('📡 Capture response: ${response.statusCode}');
      print('📄 Capture body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        setState(() {
          _completedSteps[_currentStep] = true;
          _isCapturing = false;
          _capturedVoltages[_currentStep] =
              (data['captured_voltage'] ?? _currentVoltage).toDouble();
          _capturedTimestamps[_currentStep] =
              DateTime.now().toString().substring(0, 19);
        });

        if (_currentStep < currentBuffers.length - 1) {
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
        final slopeValue = (data['slope_average'] ?? 98.2).toDouble();

        // ✅ NEW: Get status from API or calculate based on slope
        String calculatedStatus;
        if (data.containsKey('slope_status')) {
          calculatedStatus = data['slope_status'];
        } else {
          // Fallback: Calculate status if backend doesn't provide it
          if (slopeValue >= 90 && slopeValue <= 110) {
            calculatedStatus = 'Excellent';
          } else if (slopeValue < 90) {
            calculatedStatus = 'Below Standard';
          } else {
            calculatedStatus = 'Above Standard';
          }
        }

        setState(() {
          _completedSteps[_currentStep] = true;
          _isCalibrating = false;
          _isCompleted = true;
          _slope = slopeValue;
          _offset = (data['offset'] ?? 0.03).toDouble();
          _status = calculatedStatus;  // ✅ NEW: Use calculated/API status
        });
        _voltageTimer?.cancel();
        print('✅ Calibration completed successfully! Status: $calculatedStatus');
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
      _completedSteps = [];
      _timerRunning = false;
      _stepStartTime = null;
    });
    _voltageTimer?.cancel();
    print('⏹️ Calibration cancelled');
  }

  Future<void> _finishAndSave() async {
    final currentBuffers = _getCurrentBuffers();

    setState(() => _isLoading = true);

    try {
      await CalibrationHistoryService.saveCalibration(
        deviceId: widget.deviceData.device,
        mode: _selectedMode,
        temperature: _currentTemperature,
        slopeAverage: _slope,
        points: List.generate(currentBuffers.length, (index) {
          return CalibrationRow(
            index: index,
            bufferPh: currentBuffers[index],
            capturedVoltage: _capturedVoltages[index],
            dateTime: _capturedTimestamps[index],
            phAfterCal: _capturedVoltages[index],
          );
        }),
      );

      print('✅ Calibration saved to history');
      await _loadCalibrationHistory();

      setState(() {
        _isCompleted = false;
        _isLoading = false;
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
    final controller = TextEditingController(
      text: _captureDelaySeconds.toString(),
    );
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
            onPressed: () async {
              final value = int.tryParse(controller.text);
              if (value != null && value > 0 && value <= 300) {
                // UPDATED: Save to SharedPreferences
                try {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setInt('calibration_capture_timer', value);
                } catch (e) {
                  print('Error saving timer preference: $e');
                }

                setState(() => _captureDelaySeconds = value);
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Timer set to $_captureDelaySeconds s'),
                    ),
                  );
                }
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
        title: const Text(
          'Calibration Details',
          style: TextStyle(fontSize: 14),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _detailRow('Device', cal.deviceId),
              _detailRow('Mode', cal.mode == '5_point' ? '5-Point' : '3-Point'),
              _detailRow('Date', cal.timestamp.substring(0, 16)),
              _detailRow(
                'Temperature',
                '${cal.temperature.toStringAsFixed(1)}°C',
              ),
              Row(
                children: [
                  const Text('Slope: ', style: TextStyle(fontSize: 11)),
                  Text(
                    '${cal.slopeAverage.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _getSlopeColor(cal.slopeAverage),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Calibration Points:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
              ),
              const SizedBox(height: 4),
              ...cal.points.map(
                    (p) => Padding(
                  padding: const EdgeInsets.only(left: 6, top: 2),
                  child: Text(
                    'Step ${p.step + 1}: ${p.bufferName}\n  → ${p.capturedVoltage.toStringAsFixed(2)} mV at ${p.datetime.substring(11, 19)}',
                    style: const TextStyle(fontSize: 10),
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
          ElevatedButton.icon(
            onPressed: () async {
              await _printCalibration(cal);
            },
            icon: const Icon(Icons.print, size: 16),
            label: const Text('Print'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade600,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _printCalibration(CalibrationData cal) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) throw Exception('Not authenticated');

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/calibration/print'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'device_id': cal.deviceId,
          'mode': cal.mode,
          'timestamp': cal.timestamp,
          'temperature': cal.temperature,
          'slope_average': cal.slopeAverage,
          'points': cal.points.map((p) => {
            'step': p.step,
            'buffer_name': p.bufferName,
            'captured_voltage': p.capturedVoltage,
            'datetime': p.datetime,
          }).toList(),
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final printed = data['printed'] ?? false;
        final message = data['message'] ?? '';

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(printed ? '✅ Printed successfully' : '⚠️ $message'),
              backgroundColor: printed ? Colors.green : Colors.orange,
            ),
          );
        }
      } else {
        throw Exception('Print failed: ${response.body}');
      }
    } catch (e) {
      print('❌ Error printing calibration: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Print error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            child: Text('$label:', style: const TextStyle(fontSize: 11)),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 11))),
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

    return FutureBuilder<Map<String, dynamic>>(
      future: _configFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text('Error: ${snapshot.error}'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _configFuture = _loadCalibrationConfig();
                    });
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        // Config loaded successfully
        _bufferConfig = {
          '3_point': snapshot.data!['3_point'] as List<double>,
          '5_point': snapshot.data!['5_point'] as List<double>,
        };

        // ✅ FIX: Reset calibration if it was left active from backend
        // final calibrationActive = snapshot.data!['calibration_active'] as bool;
        // if (calibrationActive && !_isCalibrating) {
        //   // Reset on backend
        //   _resetCalibrationOnBackend();
        // }
        // _isCalibrating = false;


        return _buildCalibrationSetupScreen();
      },
    );
  }

  Future<void> _resetCalibrationOnBackend() async {
    try {
      final token = await AuthService.getToken();
      if (token != null) {
        await http.post(
          Uri.parse('${AppConstants.baseUrl}/api/calibration/reset'),
          headers: {'Authorization': 'Bearer $token'},
        );
        print('🔄 Reset calibration state on backend');
      }
    } catch (e) {
      print('Failed to reset calibration: $e');
    }
  }

  Widget _buildCalibrationSetupScreen() {
    final currentBuffers = _getCurrentBuffers();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCalibrationStatusCard(),
                  const SizedBox(height: 16),
                  _buildStartCalibrationSection(currentBuffers),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(flex: 1, child: _buildCalibrationHistoryCompact()),
        ],
      ),
    );
  }

  Widget _buildCalibrationStatusCard() {
    final lastCalibration =
    _calibrationHistory.isNotEmpty ? _calibrationHistory.first : null;

    DateTime? nextDue;
    String nextDueText = 'Not set';
    Color nextDueColor = Colors.grey.shade700;

    if (lastCalibration != null) {
      try {
        final lastCalDate = DateTime.parse(lastCalibration.timestamp);
        nextDue = lastCalDate.add(const Duration(days: 30));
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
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
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: statusColor),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildInfoColumn(
                  'Last Calibration',
                  lastCalibration != null
                      ? DateFormat('MMM dd, HH:mm')
                      .format(DateTime.parse(lastCalibration.timestamp))
                      : 'Never',
                ),
              ),
              Expanded(
                child: _buildInfoColumn(
                  'Points',
                  lastCalibration != null
                      ? (lastCalibration.mode == '5_point'
                      ? '5-Point'
                      : '3-Point')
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

  Widget _buildInfoColumn(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color ?? const Color(0xFF1F2937),
          ),
        ),
      ],
    );
  }

  Widget _buildStartCalibrationSection(List<double> currentBuffers) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Start New Calibration',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const Text(
            'Calibration Type',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 5),
          DropdownButtonFormField<String>(
            value: _selectedMode,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
              ),
            ),
            items: const [
              DropdownMenuItem(
                value: '3_point',
                child: Text('3-Point Calibration'),
              ),
              DropdownMenuItem(
                value: '5_point',
                child: Text('5-Point Calibration'),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _selectedMode = value;
                });
              }
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                'Buffer Values:',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _showEditBufferDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    border: Border.all(color: Colors.blue.shade300),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.edit, size: 12, color: Colors.blue.shade700),
                      const SizedBox(width: 4),
                      Text(
                        currentBuffers
                            .map((v) => v.toStringAsFixed(2))
                            .join(', '),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                'Auto-capture Timer:',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _showEditTimerDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    border: Border.all(color: Colors.blue.shade300),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.timer, size: 12, color: Colors.blue.shade700),
                      const SizedBox(width: 4),
                      Text(
                        '$_captureDelaySeconds seconds',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.blue.shade700,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(Icons.edit, size: 10, color: Colors.blue.shade700),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _startCalibration,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                disabledBackgroundColor: Colors.grey.shade300,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
                  : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.play_arrow, size: 16),
                  SizedBox(width: 5),
                  Text(
                    'Start Calibration',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: Colors.blue.shade700, size: 14),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Preparation: Ensure electrode is clean and buffers are at room temperature (25°C). Rinse electrode with DI water between each buffer.',
                    style: TextStyle(fontSize: 10, color: Colors.blue.shade900),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalibrationHistoryCompact() {
    return Container(
      height: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'History',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              if (_calibrationHistory.isNotEmpty)
                IconButton(
                  onPressed: _loadCalibrationHistory,
                  icon: const Icon(Icons.refresh, size: 14),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _isLoadingHistory
                ? const Center(child: CircularProgressIndicator())
                : _calibrationHistory.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.history,
                    size: 32,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No history',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            )
                : ListView.builder(
              itemCount: _calibrationHistory.length,
              itemBuilder: (context, index) {
                final cal = _calibrationHistory[index];
                final dateTime = DateFormat('MMM dd, HH:mm')
                    .format(DateTime.parse(cal.timestamp));
                return InkWell(
                  onTap: () => _showCalibrationDetails(cal),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment:
                          MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              dateTime,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${cal.slopeAverage.toStringAsFixed(1)}%',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: _getSlopeColor(
                                  cal.slopeAverage,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${cal.mode == '5_point' ? '5-Point' : '3-Point'} • ${cal.temperature.toStringAsFixed(1)}°C',
                          style: TextStyle(
                            fontSize: 9,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalibrationProgressScreen() {
    final currentBuffers = _getCurrentBuffers();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _buildProgressSection(currentBuffers),
          const SizedBox(height: 16),
          _buildCurrentStepDetails(currentBuffers),
          const SizedBox(height: 16),
          _buildActionButtons(),
        ],
      ),
    );
  }

  Widget _buildProgressSection(List<double> currentBuffers) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Calibration in Progress (${_selectedMode == '3_point' ? '3' : '5'}-Point)',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              currentBuffers.length,
                  (index) => _buildStepIndicator(index, currentBuffers),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepIndicator(int index, List<double> currentBuffers) {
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
                width: 32,
                height: 32,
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
                    width: 2,
                  ),
                ),
                child: Center(
                  child: isCompleted
                      ? const Icon(Icons.check, color: Colors.white, size: 16)
                      : null,
                ),
              ),
              if (index < currentBuffers.length - 1)
                Expanded(
                  child: Container(
                    height: 2,
                    color: isCompleted ? Colors.green : Colors.grey.shade300,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Buffer ${index + 1}',
            style: TextStyle(
              fontSize: 9,
              fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
              color: isCurrent
                  ? const Color(0xFF2563EB)
                  : Colors.grey.shade700,
            ),
          ),
          Text(
            'pH ${currentBuffers[index].toStringAsFixed(2)}',
            style: TextStyle(fontSize: 8, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentStepDetails(List<double> currentBuffers) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${_currentStep + 1}: Immerse in Buffer pH ${currentBuffers[_currentStep].toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildValueBox(
                  'Target pH',
                  currentBuffers[_currentStep].toStringAsFixed(2),
                  const Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildValueBox(
                  'Voltage',
                  '${_currentVoltage.toStringAsFixed(2)} mV',
                  null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildValueBox(
                  'Temp',
                  '${_currentTemperature.toStringAsFixed(1)}°C',
                  null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_timerRunning)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                border: Border.all(color: Colors.orange),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer, color: Colors.orange, size: 24),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_captureCountdown seconds',
                        style: TextStyle(
                          color: Colors.orange.shade800,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Auto-capturing...',
                        style: TextStyle(
                          color: Colors.orange.shade700,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue.shade700, size: 16),
                const SizedBox(width: 5),
                Text(
                  'Click "Calibration Start" to begin this step',
                  style: TextStyle(
                    fontSize: 11,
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

  Widget _buildValueBox(String label, String value, Color? color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color ?? const Color(0xFF1F2937),
            ),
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
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.play_arrow, size: 16),
                  SizedBox(width: 5),
                  Text(
                    'Calibration Start',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_timerRunning) ...[
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'Capturing...',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else ...[
                    const Icon(Icons.check, size: 16),
                    const SizedBox(width: 5),
                    const Text(
                      'Captured',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(width: 10),
        OutlinedButton(
          onPressed: _cancelCalibration,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
            side: BorderSide(color: Colors.grey.shade300),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
            ),
          ),
          child: Text(
            'Cancel',
            style: TextStyle(
              fontSize: 12,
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
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.green.shade200, width: 2),
            ),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.green.shade500,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check, color: Colors.white, size: 32),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Calibration Complete!',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'All calibration points passed successfully',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _buildResultCard(
                        'Slope',
                        '${_slope.toStringAsFixed(1)}%',
                        Colors.green,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildResultCard(
                        'Offset',
                        '${_offset.toStringAsFixed(2)} mV',
                        Colors.blue,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildResultCard(
                        'Status',
                        _status,
                        _getStatusColor(_status),  // ✅ NEW: Dynamic color
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _finishAndSave,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green.shade600,
                          disabledBackgroundColor: Colors.grey.shade300,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        )
                            : const Text(
                          'Finish & Save',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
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
                          vertical: 10,
                          horizontal: 14,
                        ),
                        side: BorderSide(color: Colors.grey.shade300),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.refresh,
                            size: 16,
                            color: Colors.grey.shade700,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Recalibrate',
                            style: TextStyle(
                              fontSize: 12,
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
        ],
      ),
    );
  }

  // ✅ NEW: Get color based on calibration status
  Color _getStatusColor(String status) {
    switch (status) {
      case 'Excellent':
        return Colors.green;
      case 'Below Standard':
        return Colors.orange.shade700;
      case 'Above Standard':
        return Colors.blue.shade700;
      default:
        return Colors.grey;
    }
  }

  Widget _buildResultCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}