import 'dart:async';
import 'package:flutter/material.dart';

import '../../../models/calibration_row.dart';
import '../../../models/device_data.dart';
import '../../../services/api_service.dart';
import '../../../services/calibration_history_service.dart';

class CalibrateTab extends StatefulWidget {
  final DeviceData data;

  const CalibrateTab({super.key, required this.data});

  @override
  State<CalibrateTab> createState() => _CalibrateTabState();
}

class _CalibrateTabState extends State<CalibrateTab> {
  String calibrationMode = '5_point';
  bool isCalibrating = false;
  int currentStep = 0;
  List<CalibrationRow> rows = [];
  String statusMessage = 'Ready to start calibration';
  bool isCapturing = false;

  Timer? _captureTimer;
  int _captureCountdown = 30;
  int _captureDelaySeconds = 30; // Default 30 seconds, can be edited
  bool _timerRunning = false;

  final List<double> buffers5Point = [4.01, 6.86, 7.00, 9.18, 10.01];
  final List<String> bufferNames5Point = [
    'pH 4.01 (Acidic)',
    'pH 6.86 (Near Neutral)',
    'pH 7.00 (Neutral)',
    'pH 9.18 (Alkaline)',
    'pH 10.01 (Alkaline)',
  ];

  @override
  void initState() {
    super.initState();
    _initializeRows();
    _loadLastCalibration();
  }

  void _initializeRows() {
    rows = List.generate(
      5,
          (index) => CalibrationRow(index: index, bufferPh: buffers5Point[index]),
    );
  }

  Future<void> _loadLastCalibration() async {
    try {
      final lastCal = await CalibrationHistoryService.getLastCalibration();

      if (lastCal != null && lastCal.points.length == 5 && mounted) {
        setState(() {
          rows = lastCal.points.map((point) =>
              CalibrationRow(
                index: point.step,
                bufferPh: point.bufferPh,
                capturedVoltage: point.capturedVoltage,
                dateTime: point.datetime,
                phAfterCal: point.capturedVoltage,
              )
          ).toList();
          statusMessage = 'Previous calibration loaded from ${lastCal.timestamp.substring(0, 16)}';
        });

        _showCalibrationLoadedDialog(lastCal);
      }
    } catch (e) {
      print('Error loading last calibration: $e');
    }
  }

  void _showCalibrationLoadedDialog(CalibrationData data) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('📋 Previous Calibration Found'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mode: ${data.mode == "5_point" ? "5-Point" : "3-Point"}'),
            Text('Device: ${data.deviceId}'),
            Text('Date: ${data.timestamp.substring(0, 16)}'),
            const SizedBox(height: 8),
            Text(
              'Slope: ${data.slopeAverage.toStringAsFixed(1)}%',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: _getSlopeColor(data.slopeAverage),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'This calibration is still active.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _viewCalibrationHistory();
            },
            child: const Text('View History'),
          ),
        ],
      ),
    );
  }

  void _showEditTimerDialog() {
    final controller = TextEditingController(text: _captureDelaySeconds.toString());

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('⏱️ Edit Timer Duration'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Set auto-capture countdown (seconds):'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Seconds',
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
                setState(() {
                  _captureDelaySeconds = value;
                });
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Timer set to $_captureDelaySeconds seconds')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a value between 1-300 seconds')),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _viewCalibrationHistory() async {
    try {
      final history = await CalibrationHistoryService.getAllCalibrations();

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('📚 Calibration History'),
          content: SizedBox(
            width: double.maxFinite,
            height: 400,
            child: history.isEmpty
                ? const Center(child: Text('No calibration history found.'))
                : ListView.builder(
              itemCount: history.length,
              itemBuilder: (context, index) {
                final cal = history[index];
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    leading: Icon(
                      Icons.science,
                      color: _getSlopeColor(cal.slopeAverage),
                    ),
                    title: Text('${cal.mode == "5_point" ? "5-Point" : "3-Point"} Calibration'),
                    subtitle: Text(
                      '${cal.timestamp.substring(0, 16)}\n'
                          'Slope: ${cal.slopeAverage.toStringAsFixed(1)}%',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                      onPressed: () async {
                        await CalibrationHistoryService.deleteCalibration(cal.id);
                        Navigator.pop(context);
                        _viewCalibrationHistory();
                      },
                    ),
                    isThreeLine: true,
                    onTap: () => _showCalibrationDetails(cal),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            TextButton(
              onPressed: () async {
                await CalibrationHistoryService.clearAllHistory();
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('All history cleared')),
                );
              },
              child: const Text('Clear History', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading history: $e')),
      );
    }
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
              Text('Device: ${cal.deviceId}', style: const TextStyle(fontSize: 14)),
              Text('Mode: ${cal.mode}', style: const TextStyle(fontSize: 14)),
              Text('Timestamp: ${cal.timestamp}', style: const TextStyle(fontSize: 14)),
              Text('Temperature: ${cal.temperature.toStringAsFixed(1)}°C', style: const TextStyle(fontSize: 14)),
              Text('Slope: ${cal.slopeAverage.toStringAsFixed(1)}%',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _getSlopeColor(cal.slopeAverage))),
              const SizedBox(height: 16),
              const Text('Calibration Points:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 8),
              ...cal.points.map((point) => Padding(
                padding: const EdgeInsets.only(left: 8, top: 4),
                child: Text(
                  'Step ${point.step + 1}: ${point.bufferName}\n'
                      '  → ${point.capturedVoltage.toStringAsFixed(2)} mV at ${point.datetime}',
                  style: const TextStyle(fontSize: 12),
                ),
              )),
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

  @override
  void didUpdateWidget(CalibrateTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (isCalibrating && currentStep < rows.length && !isCapturing) {
      setState(() {
        rows[currentStep].livePhReading = widget.data.voltageMv;
      });
    }
  }

  @override
  void dispose() {
    _stopCaptureTimer();
    super.dispose();
  }

  Future<void> _startCalibration() async {
    setState(() {
      isCalibrating = true;
      currentStep = 0;
      _initializeRows();
      statusMessage = 'Calibration started. Click "Start Step 1" to begin capturing ${bufferNames5Point[0]}';
    });

    try {
      final response = await ApiService.startCalibration(calibrationMode);
      print('Calibration started: $response');
    } catch (e) {
      setState(() {
        statusMessage = 'Error starting calibration: $e';
        isCalibrating = false;
      });
    }
  }

  void _startStepTimer(int stepIndex) {
    if (stepIndex >= rows.length || rows[stepIndex].isCaptured) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Step ${stepIndex + 1} already captured or invalid')),
      );
      return;
    }

    setState(() {
      currentStep = stepIndex;
      _timerRunning = true;
      statusMessage = 'Timer started for ${bufferNames5Point[stepIndex]}. Immerse probe now!';
    });

    _startCaptureTimer();
  }

  Future<void> _captureBuffer() async {
    if (currentStep >= rows.length) return;

    // Check if already captured
    if (rows[currentStep].isCaptured) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Step ${currentStep + 1} already captured!')),
      );
      return;
    }

    _stopCaptureTimer();

    setState(() {
      isCapturing = true;
      _timerRunning = false;
      statusMessage = 'Capturing ${bufferNames5Point[currentStep]}...';
    });

    try {
      final response = await ApiService.captureBuffer(
        currentStep,
        rows[currentStep].bufferPh,
      );

      // Check for error
      if (response['error'] != null) {
        throw Exception(response['error']);
      }

      setState(() {
        rows[currentStep].capturedVoltage = response['captured_voltage'];
        rows[currentStep].dateTime = DateTime.now().toString().substring(0, 19);
        rows[currentStep].phAfterCal = widget.data.voltageMv;
        rows[currentStep].livePhReading = null;
        isCapturing = false;
      });

      // Check if last step
      if (currentStep == rows.length - 1) {
        await Future.delayed(const Duration(milliseconds: 500));
        await _finalizeCalibration();
      } else {
        setState(() {
          statusMessage = 'Step ${currentStep + 1} captured! Click "Start Step ${currentStep + 2}" to continue.';
        });
      }
    } catch (e) {
      setState(() {
        statusMessage = 'Error: $e';
        isCapturing = false;
        _timerRunning = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to capture: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  Future<void> _finalizeCalibration() async {
    setState(() {
      statusMessage = 'Auto-finalizing calibration...';
    });

    try {
      print('📤 Calling finalize calibration...');
      final response = await ApiService.finalizeCalibration();

      print('📥 Finalize response: $response');

      // Check if finalize returned an error
      if (response['error'] != null) {
        throw Exception(response['error']);
      }

      final slopeAverage = response['slope_average']?.toDouble() ?? 0.0;

      print('✅ Slope average: $slopeAverage%');

      // Save to backend history
      print('💾 Saving to calibration history...');
      final saved = await CalibrationHistoryService.saveCalibration(
        deviceId: widget.data.deviceId,
        mode: calibrationMode,
        temperature: widget.data.temperature,
        slopeAverage: slopeAverage,
        points: rows,
      );

      if (!saved) {
        print('⚠️ Warning: Failed to save calibration history');
      }

      setState(() {
        isCalibrating = false;
        currentStep = 0;
        statusMessage = 'Calibration complete! Slope: ${slopeAverage.toStringAsFixed(1)}%';
      });

      print('✅ Calibration finalized successfully!');

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('✅ Calibration Complete'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Average Slope: ${slopeAverage.toStringAsFixed(1)}%',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Coefficients saved successfully!'),
                const SizedBox(height: 8),
                Text(
                  'Saved to backend database.',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  _viewCalibrationHistory();
                },
                child: const Text('View History'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      print('❌ Finalize error: $e');

      setState(() {
        statusMessage = 'Error finalizing: $e';
        isCalibrating = false;  // CRITICAL: Still exit calibration mode even on error
      });

      // Show error dialog to user
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.warning_amber, color: Colors.orange.shade700),
                const SizedBox(width: 8),
                const Text('Finalization Error'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Calibration could not be finalized properly:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  '$e',
                  style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                ),
                const SizedBox(height: 16),
                Text(
                  'Calibration data may not be saved. You may need to restart calibration.',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  _resetCalibration();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Reset & Try Again'),
              ),
            ],
          ),
        );
      }
    }
  }

  void _resetCalibration() {
    _stopCaptureTimer();

    setState(() {
      isCalibrating = false;
      currentStep = 0;
      _timerRunning = false;
      _initializeRows();
      statusMessage = 'Calibration reset. Ready to start.';
    });
  }

  void _startCaptureTimer() {
    _stopCaptureTimer();
    _captureCountdown = _captureDelaySeconds;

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
  }

  Color _getSlopeColor(double slope) {
    if (slope >= 95 && slope <= 105) return Colors.green;
    if (slope >= 90 && slope <= 110) return Colors.orange;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Header with VOLTAGE display
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    if (isCalibrating) ...[
                      const Icon(Icons.bolt, color: Colors.blue, size: 32),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Live Voltage',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                            ),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                widget.data.voltageMv.toStringAsFixed(2),
                                style: const TextStyle(
                                  fontSize: 48,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Padding(
                                padding: EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'mV',
                                  style: TextStyle(
                                    fontSize: 20,
                                    color: Colors.black54,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: Colors.orange,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.orange.withOpacity(0.5),
                                      blurRadius: 8,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'LIVE',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.orange,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ] else ...[
                      const Icon(Icons.science, color: Colors.blue, size: 32),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Current pH',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                            ),
                          ),
                          Text(
                            widget.data.ph.toStringAsFixed(2),
                            style: const TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(width: 32),

                    if (isCalibrating && currentStep < rows.length)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Current Step',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'pH ${rows[currentStep].bufferPh.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.orange,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              bufferNames5Point[currentStep],
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    // ADD THIS CODE - Place it after line 654 (after the Current Step container closes)
// Right before the closing bracket ] at line 656

                    // Timer Countdown Display
                    if (_timerRunning && !isCapturing)
                      Container(
                        margin: const EdgeInsets.only(left: 16),
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.orange, width: 2),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.timer,
                              color: Colors.orange,
                              size: 28,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '$_captureCountdown',
                              style: const TextStyle(
                                fontSize: 42,
                                fontWeight: FontWeight.bold,
                                color: Colors.orange,
                              ),
                            ),
                            const Text(
                              'seconds',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.orange,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              const Spacer(),

              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.thermostat,
                          size: 20,
                          color: Colors.orange,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${widget.data.temperature.toStringAsFixed(1)} °C',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.battery_full,
                          size: 20,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${widget.data.battery.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Status Message & Countdown
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isCalibrating ? Colors.blue.shade50 : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  isCalibrating ? Icons.info_outline : Icons.check_circle_outline,
                  color: isCalibrating ? Colors.blue : Colors.grey.shade700,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    statusMessage,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isCalibrating ? Colors.blue.shade900 : Colors.grey.shade700,
                    ),
                  ),
                ),
                if (_timerRunning && !isCapturing)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.timer,
                          size: 16,
                          color: Colors.orange,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Auto-capture in ${_captureCountdown}s',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.orange,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Action Buttons
          Row(
            children: [
              if (!isCalibrating)
                ElevatedButton.icon(
                  onPressed: _startCalibration,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text(
                    'Start Calibration',
                    style: TextStyle(fontSize: 16),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              const SizedBox(width: 16),
              ElevatedButton.icon(
                onPressed: _resetCalibration,
                icon: const Icon(Icons.refresh),
                label: const Text('Reset', style: TextStyle(fontSize: 16)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
              const Spacer(),

              // Timer edit button
              IconButton(
                onPressed: _showEditTimerDialog,
                icon: const Icon(Icons.edit),
                tooltip: 'Edit Timer ($_captureDelaySeconds s)',
                iconSize: 28,
                color: Colors.blue.shade700,
              ),
              const SizedBox(width: 8),
              Text(
                '⏱️ ${_captureDelaySeconds}s',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.blue.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 24),

              IconButton(
                onPressed: _viewCalibrationHistory,
                icon: const Icon(Icons.history),
                tooltip: 'View Calibration History',
                iconSize: 28,
                color: Colors.purple.shade700,
              ),
              const SizedBox(width: 16),

              Text(
                'Mode: ${calibrationMode == "5_point" ? "5 Point" : "3 Point"}',
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.purple.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Progress Indicator
          if (isCalibrating)
            Row(
              children: List.generate(
                rows.length,
                    (index) => Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    height: 8,
                    decoration: BoxDecoration(
                      color: rows[index].isCaptured
                          ? Colors.green
                          : (index == currentStep && _timerRunning
                          ? Colors.orange
                          : Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),

          if (isCalibrating) const SizedBox(height: 16),

          // Calibration Table
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                    ),
                    child: Row(
                      children: [
                        _tableHeader('Step', flex: 1),
                        _tableHeader('Expected pH', flex: 2),
                        _tableHeader('Live Voltage (mV)', flex: 2),
                        _tableHeader('Buffer Name', flex: 3),
                        _tableHeader('Captured Voltage (mV)', flex: 2),
                        _tableHeader('Date & Time', flex: 3),
                        _tableHeader('Action', flex: 2),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final isCurrentStep = index == currentStep && _timerRunning;
                        final isCaptured = row.isCaptured;
                        final canStart = isCalibrating && !isCaptured && !_timerRunning && !isCapturing;

                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          decoration: BoxDecoration(
                            color: isCurrentStep
                                ? Colors.orange.shade50
                                : (isCaptured
                                ? Colors.green.shade50
                                : Colors.white),
                            border: Border(
                              bottom: BorderSide(color: Colors.grey.shade200),
                            ),
                          ),
                          child: Row(
                            children: [
                              _tableCell('${index + 1}', flex: 1),
                              _tableCell(
                                row.bufferPh.toStringAsFixed(2),
                                flex: 2,
                              ),
                              _tableCell(
                                isCaptured
                                    ? (row.phAfterCal?.toStringAsFixed(2) ?? '--')
                                    : (isCurrentStep && row.livePhReading != null
                                    ? row.livePhReading!.toStringAsFixed(2)
                                    : '--'),
                                flex: 2,
                                isLive: isCurrentStep && !isCaptured,
                              ),
                              _tableCell(bufferNames5Point[index], flex: 3),
                              _tableCell(
                                row.capturedVoltage?.toStringAsFixed(2) ?? '--',
                                flex: 2,
                              ),
                              _tableCell(row.dateTime ?? '--', flex: 3),
                              _tableAction(
                                isCaptured,
                                isCurrentStep,
                                canStart,
                                index,
                                flex: 2,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableHeader(String text, {int flex = 1}) {
    return Expanded(
      flex: flex,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    );
  }

  Widget _tableCell(String text, {int flex = 1, bool isLive = false}) {
    return Expanded(
      flex: flex,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (isLive)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 6),
              decoration: const BoxDecoration(
                color: Colors.orange,
                shape: BoxShape.circle,
              ),
            ),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isLive ? FontWeight.bold : FontWeight.normal,
              color: isLive ? Colors.orange.shade700 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableAction(bool isCaptured, bool isCurrentStep, bool canStart, int stepIndex, {int flex = 1}) {
    return Expanded(
      flex: flex,
      child: Center(
        child: isCaptured
            ? Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green),
          ),
          child: const Text(
            '✓ Captured',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.green,
            ),
          ),
        )
            : isCurrentStep
            ? Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.orange.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange),
          ),
          child: const Text(
            '⏱️ Timer Running',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.orange,
            ),
          ),
        )
            : canStart
            ? ElevatedButton(
          onPressed: () => _startStepTimer(stepIndex),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text('Start Step ${stepIndex + 1}'),
        )
            : Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.grey.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey),
          ),
          child: const Text(
            'Pending',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
        ),
      ),
    );
  }

}