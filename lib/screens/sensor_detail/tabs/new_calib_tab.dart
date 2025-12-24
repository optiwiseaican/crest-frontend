import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../services/api_service.dart';
import '../../../services/websocket_service_new.dart';

class CalibrationTab extends StatefulWidget {
  final String sensorId;

  const CalibrationTab({
    Key? key,
    required this.sensorId,
  }) : super(key: key);

  @override
  State<CalibrationTab> createState() => _CalibrationTabState();
}

class _CalibrationTabState extends State<CalibrationTab> with TickerProviderStateMixin {
  // Calibration state
  bool isCalibrating = false;
  int currentStep = 0;
  String selectedMode = '5_point';
  List<double> bufferValues = [4.01, 6.86, 7.00, 9.18, 10.01];
  List<String> bufferNames = ['pH 4.01', 'pH 6.86', 'pH 7.00', 'pH 9.18', 'pH 10.01'];
  List<double> capturedVoltages = [];
  List<DateTime> capturedTimestamps = [];

  // Real-time data
  double currentVoltage = 0.0;
  double currentTemperature = 25.0;
  String currentPh = '--';

  // Countdown
  int captureCountdown = 0;
  Timer? _countdownTimer;

  // Calibration history
  List<Map<String, dynamic>> calibrationHistory = [];
  bool isLoadingHistory = false;

  // WebSocket
  StreamSubscription? _wsSubscription;

  // Animation
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _connectWebSocket();
    _loadCalibrationHistory();
    _loadCalibrationStatus();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _countdownTimer?.cancel();
    _wsSubscription?.cancel();
    super.dispose();
  }

  void _setupAnimations() {
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  void _connectWebSocket() {
    _wsSubscription = WebSocketService().stream.listen((data) {
      if (data['sensors'] != null) {
        final sensorsData = data['sensors'] as Map<String, dynamic>;

        if (sensorsData.containsKey(widget.sensorId)) {
          final sensorData = sensorsData[widget.sensorId];

          if (mounted) {
            setState(() {
              currentVoltage = sensorData['voltage_mv']?.toDouble() ?? 0.0;
              currentTemperature = double.tryParse(sensorData['temp'] ?? '0') ?? 25.0;
              currentPh = sensorData['pH'] ?? '--';
              isCalibrating = sensorData['calibration_active'] ?? false;
            });
          }
        }
      }
    });
  }

  Future<void> _loadCalibrationStatus() async {
    try {
      final response = await ApiService.getCalibrationStatus();

      if (mounted) {
        setState(() {
          isCalibrating = response['calibration_active'] ?? false;
          currentStep = response['current_buffer_index'] ?? 0;
        });
      }
    } catch (e) {
      // Silently fail
    }
  }

  Future<void> _loadCalibrationHistory() async {
    setState(() => isLoadingHistory = true);

    try {
      final response = await ApiService.getCalibrationHistory(
        sensorId: widget.sensorId,
        limit: 10,
      );

      setState(() {
        calibrationHistory = List<Map<String, dynamic>>.from(
            response['calibrations'] ?? []
        );
        isLoadingHistory = false;
      });
    } catch (e) {
      setState(() => isLoadingHistory = false);
      _showError('Failed to load calibration history: $e');
    }
  }

  Future<void> _startCalibration() async {
    final confirmed = await _showConfirmDialog(
      'Start Calibration',
      'This will start a ${selectedMode.replaceAll('_', '-')} calibration process. Make sure you have all buffer solutions ready.',
    );

    if (!confirmed) return;

    try {
      await ApiService.startCalibration(selectedMode, widget.sensorId);

      setState(() {
        isCalibrating = true;
        currentStep = 0;
        capturedVoltages.clear();
        capturedTimestamps.clear();
      });

      _showSuccess('Calibration started');
    } catch (e) {
      _showError('Failed to start calibration: $e');
    }
  }

  Future<void> _captureBuffer() async {
    if (captureCountdown > 0) return;

    setState(() {
      captureCountdown = 15;
    });

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        captureCountdown--;
      });

      if (captureCountdown <= 0) {
        timer.cancel();
        _performCapture();
      }
    });
  }

  Future<void> _performCapture() async {
    try {
      final expectedPh = bufferValues[currentStep];

      await ApiService.captureBuffer(
        currentStep,
        expectedPh,
        widget.sensorId,
      );

      setState(() {
        capturedVoltages.add(currentVoltage);
        capturedTimestamps.add(DateTime.now());
        currentStep++;
      });

      if (currentStep >= bufferValues.length) {
        await _finalizeCalibration();
      } else {
        _showSuccess('Buffer ${currentStep} captured successfully');
      }
    } catch (e) {
      _showError('Failed to capture buffer: $e');
      setState(() {
        captureCountdown = 0;
      });
    }
  }

  Future<void> _finalizeCalibration() async {
    try {
      final response = await ApiService.finalizeCalibration(widget.sensorId);

      setState(() {
        isCalibrating = false;
        currentStep = 0;
        capturedVoltages.clear();
        capturedTimestamps.clear();
      });

      _showSuccess(
          'Calibration completed! Slope: ${response['slope_average']?.toStringAsFixed(1) ?? '--'}%'
      );

      await _loadCalibrationHistory();

      // Show results dialog
      _showCalibrationResults(response);
    } catch (e) {
      _showError('Failed to finalize calibration: $e');
    }
  }

  void _showCalibrationResults(Map<String, dynamic> results) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade600, size: 28),
            const SizedBox(width: 12),
            const Text('Calibration Complete'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildResultRow('Slope', '${results['slope_average']?.toStringAsFixed(1) ?? '--'}%'),
            const SizedBox(height: 8),
            _buildResultRow('Status', _getSlopeStatus(results['slope_average'])),
            const SizedBox(height: 16),
            const Text(
              'The sensor is now calibrated and ready for measurements.',
              style: TextStyle(fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _printCalibration();
            },
            icon: const Icon(Icons.print, size: 18),
            label: const Text('Print Report'),
          ),
        ],
      ),
    );
  }

  Widget _buildResultRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey.shade700,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  String _getSlopeStatus(double? slope) {
    if (slope == null) return 'Unknown';
    if (slope >= 90 && slope <= 110) return 'Excellent';
    if (slope >= 85 && slope <= 115) return 'Good';
    return 'Needs Attention';
  }

  Future<void> _printCalibration() async {
    if (calibrationHistory.isEmpty) return;

    try {
      final lastCal = calibrationHistory.first;
      // Implement print functionality
      _showSuccess('Print functionality coming soon');
    } catch (e) {
      _showError('Failed to print: $e');
    }
  }

  Future<void> _cancelCalibration() async {
    final confirmed = await _showConfirmDialog(
      'Cancel Calibration',
      'Are you sure you want to cancel the current calibration? All progress will be lost.',
    );

    if (!confirmed) return;

    try {
      await ApiService.resetCalibration();

      setState(() {
        isCalibrating = false;
        currentStep = 0;
        captureCountdown = 0;
        capturedVoltages.clear();
        capturedTimestamps.clear();
      });

      _countdownTimer?.cancel();
      _showSuccess('Calibration cancelled');
    } catch (e) {
      _showError('Failed to cancel calibration: $e');
    }
  }

  Future<bool> _showConfirmDialog(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 24),

            if (!isCalibrating) ...[
              _buildModeSelection(),
              const SizedBox(height: 24),
            ] else ...[
              _buildCalibrationProgress(),
              const SizedBox(height: 24),
            ],

            _buildVoltageDisplay(),

            const SizedBox(height: 24),

            if (!isCalibrating)
              _buildStartButton()
            else
              _buildCalibrationControls(),

            const SizedBox(height: 32),

            _buildCalibrationHistory(),
          ],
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
              'Sensor Calibration',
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
        if (isCalibrating)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.orange),
            ),
            child: Row(
              children: [
                ScaleTransition(
                  scale: _pulseAnimation,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.orange,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Calibrating',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildModeSelection() {
    return Container(
      padding: const EdgeInsets.all(24),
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
              Icon(Icons.tune, color: Colors.blue.shade700, size: 24),
              const SizedBox(width: 12),
              const Text(
                'Calibration Mode',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _buildModeCard(
                  '3_point',
                  '3-Point Calibration',
                  'pH 4.01, 7.00, 10.01',
                  'Standard calibration for general use',
                  Icons.looks_3,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildModeCard(
                  '5_point',
                  '5-Point Calibration',
                  'pH 4.01, 6.86, 7.00, 9.18, 10.01',
                  'Enhanced accuracy across full pH range',
                  Icons.looks_5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModeCard(
      String mode,
      String title,
      String buffers,
      String description,
      IconData icon,
      ) {
    final isSelected = selectedMode == mode;

    return GestureDetector(
      onTap: () {
        setState(() {
          selectedMode = mode;
          if (mode == '3_point') {
            bufferValues = [4.01, 7.00, 10.01];
            bufferNames = ['pH 4.01', 'pH 7.00', 'pH 10.01'];
          } else {
            bufferValues = [4.01, 6.86, 7.00, 9.18, 10.01];
            bufferNames = ['pH 4.01', 'pH 6.86', 'pH 7.00', 'pH 9.18', 'pH 10.01'];
          }
        });
      },
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue.shade50 : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? Colors.blue : Colors.grey.shade300,
            width: isSelected ? 3 : 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.blue : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    color: isSelected ? Colors.white : Colors.grey.shade600,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.blue.shade700 : Colors.black87,
                    ),
                  ),
                ),
                Icon(
                  isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: isSelected ? Colors.blue : Colors.grey,
                  size: 24,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              buffers,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalibrationProgress() {
    final progress = currentStep / bufferValues.length;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Step ${currentStep + 1} of ${bufferValues.length}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${(progress * 100).toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 12,
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.blue.shade600),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.science, color: Colors.blue.shade700, size: 32),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Current Buffer',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        bufferNames[currentStep],
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade900,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (capturedVoltages.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Captured Points:',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(
                capturedVoltages.length,
                    (index) => _buildCapturedPointChip(index),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCapturedPointChip(int index) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.green.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle, color: Colors.green.shade700, size: 16),
          const SizedBox(width: 6),
          Text(
            '${bufferNames[index]}: ${capturedVoltages[index].toStringAsFixed(2)} mV',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.green.shade900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoltageDisplay() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.purple.shade400, Colors.purple.shade600],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.purple.withOpacity(0.4),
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
                Icons.bolt,
                color: Colors.white.withOpacity(0.9),
                size: 24,
              ),
              const SizedBox(width: 12),
              const Text(
                'Current Voltage',
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            currentVoltage.toStringAsFixed(2),
            style: const TextStyle(
              fontSize: 64,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              height: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'mV',
            style: TextStyle(
              fontSize: 20,
              color: Colors.white.withOpacity(0.9),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'Temperature: ${currentTemperature.toStringAsFixed(1)}°C',
              style: const TextStyle(
                fontSize: 14,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStartButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: _startCalibration,
        icon: const Icon(Icons.play_arrow, size: 24),
        label: const Text(
          'Start Calibration',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.blue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildCalibrationControls() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton.icon(
            onPressed: captureCountdown > 0 ? null : _captureBuffer,
            icon: captureCountdown > 0
                ? SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: Colors.white,
                value: captureCountdown / 15,
              ),
            )
                : const Icon(Icons.camera_alt, size: 24),
            label: Text(
              captureCountdown > 0
                  ? 'Stabilizing... ${captureCountdown}s'
                  : 'Capture Buffer ${currentStep + 1}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: OutlinedButton.icon(
            onPressed: _cancelCalibration,
            icon: const Icon(Icons.close, size: 24),
            label: const Text(
              'Cancel Calibration',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red, width: 2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCalibrationHistory() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.history, color: Colors.blue.shade700, size: 24),
                  const SizedBox(width: 12),
                  const Text(
                    'Calibration History',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: _loadCalibrationHistory,
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isLoadingHistory)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          else if (calibrationHistory.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    Icon(
                      Icons.history_outlined,
                      size: 64,
                      color: Colors.grey.shade300,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No calibration history',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: calibrationHistory.length,
              separatorBuilder: (context, index) => const Divider(height: 24),
              itemBuilder: (context, index) {
                final cal = calibrationHistory[index];
                return _buildHistoryItem(cal);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildHistoryItem(Map<String, dynamic> cal) {
    final timestamp = DateTime.tryParse(cal['timestamp'] ?? '') ?? DateTime.now();
    final formattedDate = DateFormat('MMM dd, yyyy HH:mm').format(timestamp);
    final slope = cal['slope_average']?.toDouble() ?? 0.0;
    final slopeStatus = _getSlopeStatus(slope);

    Color statusColor = Colors.green;
    if (slopeStatus == 'Good') {
      statusColor = Colors.orange;
    } else if (slopeStatus == 'Needs Attention') {
      statusColor = Colors.red;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formattedDate,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusColor),
                ),
                child: Text(
                  slopeStatus,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildHistoryDetail(
                'Mode',
                cal['mode']?.toString().replaceAll('_', '-').toUpperCase() ?? '--',
                Icons.tune,
              ),
              const SizedBox(width: 24),
              _buildHistoryDetail(
                'Slope',
                '${slope.toStringAsFixed(1)}%',
                Icons.trending_up,
              ),
              const SizedBox(width: 24),
              _buildHistoryDetail(
                'Temp',
                '${cal['temperature']?.toStringAsFixed(1) ?? '--'}°C',
                Icons.thermostat,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryDetail(String label, String value, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey.shade600),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ],
    );
  }
}