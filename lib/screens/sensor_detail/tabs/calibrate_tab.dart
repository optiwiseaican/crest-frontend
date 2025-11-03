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
  int _captureDelaySeconds = 30;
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
          rows = lastCal.points
              .map((point) => CalibrationRow(
            index: point.step,
            bufferPh: point.bufferPh,
            capturedVoltage: point.capturedVoltage,
            dateTime: point.datetime,
            phAfterCal: point.capturedVoltage,
          ))
              .toList();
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
              Text('Slope: ${cal.slopeAverage.toStringAsFixed(1)}%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _getSlopeColor(cal.slopeAverage))),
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
      statusMessage = 'Calibration started. Click "Start Step 1"';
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
      statusMessage = 'Timer started for ${bufferNames5Point[stepIndex]}';
    });

    _startCaptureTimer();
  }

  Future<void> _captureBuffer() async {
    if (currentStep >= rows.length) return;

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

      if (currentStep == rows.length - 1) {
        await Future.delayed(const Duration(milliseconds: 500));
        await _finalizeCalibration();
      } else {
        setState(() {
          statusMessage = 'Step ${currentStep + 1} captured! Click "Start Step ${currentStep + 2}"';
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
      statusMessage = 'Finalizing calibration...';
    });

    try {
      final response = await ApiService.finalizeCalibration();

      if (response['error'] != null) {
        throw Exception(response['error']);
      }

      final slopeAverage = response['slope_average']?.toDouble() ?? 0.0;

      final saved = await CalibrationHistoryService.saveCalibration(
        deviceId: widget.data.deviceId,
        mode: calibrationMode,
        temperature: widget.data.temperature,
        slopeAverage: slopeAverage,
        points: rows,
      );

      setState(() {
        isCalibrating = false;
        currentStep = 0;
        statusMessage = 'Calibration complete! Slope: ${slopeAverage.toStringAsFixed(1)}%';
      });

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
      setState(() {
        statusMessage = 'Error finalizing: $e';
        isCalibrating = false;
      });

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
            content: Text('$e'),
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
      padding: const EdgeInsets.all(10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left Side - Readings & Controls
          SizedBox(
            width: 320,
            child: Column(
              children: [
                // Live Reading Card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      if (isCalibrating) ...[
                        Row(
                          children: [
                            const Icon(Icons.bolt, color: Colors.blue, size: 24),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Live Voltage',
                                  style: TextStyle(fontSize: 11, color: Colors.black54),
                                ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      widget.data.voltageMv.toStringAsFixed(1),
                                      style: const TextStyle(
                                        fontSize: 32,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.only(bottom: 4),
                                      child: Text(
                                        ' mV',
                                        style: TextStyle(fontSize: 14, color: Colors.black54),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ] else ...[
                        Row(
                          children: [
                            const Icon(Icons.science, color: Colors.blue, size: 24),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Current pH',
                                  style: TextStyle(fontSize: 11, color: Colors.black54),
                                ),
                                Text(
                                  widget.data.ph.toStringAsFixed(2),
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                      if (isCalibrating && currentStep < rows.length) ...[
                        const Divider(height: 16),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Step ${currentStep + 1}/5',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.orange,
                                ),
                              ),
                              Text(
                                'pH ${rows[currentStep].bufferPh.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange,
                                ),
                              ),
                              Text(
                                bufferNames5Point[currentStep],
                                style: TextStyle(fontSize: 9, color: Colors.grey.shade600),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_timerRunning && !isCapturing) ...[
                        const Divider(height: 16),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.orange, width: 2),
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.timer, color: Colors.orange, size: 20),
                              const SizedBox(height: 4),
                              Text(
                                '$_captureCountdown',
                                style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange,
                                ),
                              ),
                              const Text(
                                'seconds',
                                style: TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Info Cards
                Row(
                  children: [
                    Expanded(
                      child: _infoCard('Temp', '${widget.data.temperature.toStringAsFixed(0)}°C', Icons.thermostat, Colors.orange),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _infoCard('Battery', '${widget.data.battery.toStringAsFixed(0)}%', Icons.battery_full, Colors.green),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Status Message
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isCalibrating ? Colors.blue.shade50 : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isCalibrating ? Icons.info_outline : Icons.check_circle_outline,
                        color: isCalibrating ? Colors.blue : Colors.grey.shade700,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          statusMessage,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: isCalibrating ? Colors.blue.shade900 : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Action Buttons
                Row(
                  children: [
                    if (!isCalibrating)
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _startCalibration,
                          icon: const Icon(Icons.play_arrow, size: 16),
                          label: const Text('Start', style: TextStyle(fontSize: 13)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                    if (!isCalibrating) const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _resetCalibration,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Reset', style: TextStyle(fontSize: 13)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: _showEditTimerDialog,
                          icon: const Icon(Icons.edit, size: 18),
                          tooltip: 'Edit Timer',
                          color: Colors.blue.shade700,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '⏱️ ${_captureDelaySeconds}s',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.blue.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        IconButton(
                          onPressed: _viewCalibrationHistory,
                          icon: const Icon(Icons.history, size: 18),
                          tooltip: 'History',
                          color: Colors.purple.shade700,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '5-Point',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.purple.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Progress Indicator
                if (isCalibrating)
                  Row(
                    children: List.generate(
                      rows.length,
                          (index) => Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          height: 6,
                          decoration: BoxDecoration(
                            color: rows[index].isCaptured
                                ? Colors.green
                                : (index == currentStep && _timerRunning ? Colors.orange : Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Right Side - Calibration Table
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Table Header
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                    ),
                    child: Row(
                      children: [
                        _tableHeader('Step', flex: 1),
                        _tableHeader('pH', flex: 1),
                        _tableHeader('Live (mV)', flex: 2),
                        _tableHeader('Buffer', flex: 2),
                        _tableHeader('Captured', flex: 2),
                        _tableHeader('Date/Time', flex: 2),
                        _tableHeader('Action', flex: 2),
                      ],
                    ),
                  ),
                  // Table Body
                  Expanded(
                    child: ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final isCurrentStep = index == currentStep && _timerRunning;
                        final isCaptured = row.isCaptured;
                        final canStart = isCalibrating && !isCaptured && !_timerRunning && !isCapturing;

                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isCurrentStep ? Colors.orange.shade50 : (isCaptured ? Colors.green.shade50 : Colors.white),
                            border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                          ),
                          child: Row(
                            children: [
                              _tableCell('${index + 1}', flex: 1),
                              _tableCell(row.bufferPh.toStringAsFixed(2), flex: 1),
                              _tableCell(
                                isCaptured ? (row.phAfterCal?.toStringAsFixed(1) ?? '--') : (isCurrentStep && row.livePhReading != null ? row.livePhReading!.toStringAsFixed(1) : '--'),
                                flex: 2,
                                isLive: isCurrentStep && !isCaptured,
                              ),
                              _tableCell(bufferNames5Point[index], flex: 2, small: true),
                              _tableCell(row.capturedVoltage?.toStringAsFixed(1) ?? '--', flex: 2),
                              _tableCell(row.dateTime?.substring(11, 16) ?? '--', flex: 2, small: true),
                              _tableAction(isCaptured, isCurrentStep, canStart, index, flex: 2),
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

  Widget _infoCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 9, color: Colors.grey.shade700)),
              Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ],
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
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 10),
      ),
    );
  }

  Widget _tableCell(String text, {int flex = 1, bool isLive = false, bool small = false}) {
    return Expanded(
      flex: flex,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (isLive)
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(right: 4),
              decoration: const BoxDecoration(
                color: Colors.orange,
                shape: BoxShape.circle,
              ),
            ),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: small ? 9 : 11,
                fontWeight: isLive ? FontWeight.bold : FontWeight.normal,
                color: isLive ? Colors.orange.shade700 : Colors.black87,
              ),
              overflow: TextOverflow.ellipsis,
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
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.green),
          ),
          child: const Text(
            '✓',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Colors.green,
            ),
          ),
        )
            : isCurrentStep
            ? Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.orange.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.orange),
          ),
          child: const Text(
            '⏱️',
            style: TextStyle(
              fontSize: 10,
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
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text('Start ${stepIndex + 1}', style: const TextStyle(fontSize: 10)),
        )
            : Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.grey.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey),
          ),
          child: const Text(
            '--',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
        ),
      ),
    );
  }
}