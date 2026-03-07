import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'dart:math';

import '../../../models/device_data.dart';
import '../../../models/log_entry.dart';
import '../../../services/log_service.dart';
import '../../../services/auth_service.dart';
import '../../../state/device_store.dart';

class MeasurementTab extends StatefulWidget {
  final DeviceData deviceData;
  final String sensorId; // NEW: Multi-sensor support

  const MeasurementTab({Key? key, required this.deviceData, required this.sensorId}) : super(key: key);

  @override
  State<MeasurementTab> createState() => _MeasurementTabState();
}

class _MeasurementTabState extends State<MeasurementTab> {
  String _batchNumber = '';
  String _productName = '';
  String _plantCompany = '';

  bool _isManualMode = true;

  // Interval Logic Variables
  int _intervalValue = 30;
  String _intervalUnit = 'seconds'; // 'seconds', 'minutes', 'hours'
  Timer? _intervalTimer;
  bool _isIntervalLogging = false;

  List<LogEntry> _logs = [];
  bool _isLoadingLogs = false;

  // Pagination
  int _currentPage = 0;
  final int _rowsPerPage = 6;

  // Permissions
  bool _canAddSampleMetadata = false;
  bool _canCreateLogs = false;

  @override
  void initState() {
    super.initState();
    _loadPermissions();
    _loadBatchInfo();
    _loadLogs();
  }

  Future<void> _loadPermissions() async {
    final canAdd = await AuthService.hasSpecificPermission('add_sample_metadata');
    final canLog = await AuthService.hasSpecificPermission('create_manual_logs');
    if (mounted) {
      setState(() {
        _canAddSampleMetadata = canAdd;
        _canCreateLogs = canLog;
      });
    }
  }

  @override
  void dispose() {
    _intervalTimer?.cancel();
    super.dispose();
  }

  // Helper to calculate total duration based on unit selection
  Duration get _currentIntervalDuration {
    switch (_intervalUnit) {
      case 'minutes':
        return Duration(minutes: _intervalValue);
      case 'hours':
        return Duration(hours: _intervalValue);
      case 'seconds':
      default:
        return Duration(seconds: _intervalValue);
    }
  }

  Future<void> _loadBatchInfo() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _batchNumber = prefs.getString('batch_number') ?? '';
      _productName = prefs.getString('product_name') ?? '';
      _plantCompany = prefs.getString('plant_company') ?? '';
    });
  }

  Future<void> _saveBatchInfo() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('batch_number', _batchNumber);
    await prefs.setString('product_name', _productName);
    await prefs.setString('plant_company', _plantCompany);
  }

  Future<void> _loadLogs() async {
    setState(() => _isLoadingLogs = true);
    try {
      // Load logs filtered by sensor_id
      final logs = await LogService.getTemporaryLogs(sensorId: widget.sensorId);
      if (mounted) {
        setState(() {
          _logs = logs;
          _isLoadingLogs = false;
          _currentPage = 0;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingLogs = false);
        _showError('Error loading logs: $e');
      }
    }
  }

  List<LogEntry> get _currentLogs {
    if (_logs.isEmpty) return [];
    final startIndex = _currentPage * _rowsPerPage;
    final endIndex = min(startIndex + _rowsPerPage, _logs.length);
    if (startIndex >= _logs.length) return [];
    return _logs.sublist(startIndex, endIndex);
  }

  void _nextPage() {
    if ((_currentPage + 1) * _rowsPerPage < _logs.length) {
      setState(() => _currentPage++);
    }
  }

  void _prevPage() {
    if (_currentPage > 0) {
      setState(() => _currentPage--);
    }
  }

  Future<void> _createManualLog({bool shouldPrint = false}) async {
    final deviceData = DeviceStore.I.device.value;
    final phValue = double.tryParse(deviceData.pH) ?? 0.0;
    final tempValue = double.tryParse(deviceData.temp) ?? 0.0;

    try {
      if (shouldPrint) {
        final result = await LogService.createLogAndPrint(
          ph: phValue,
          temperature: tempValue,
          field1: _batchNumber,
          field2: _productName,
          field3: _plantCompany,
          customField1: '',
          customField2: '',
          mode: 'Manual',
          sensorId: widget.sensorId,  // NEW: Pass sensor_id
        );

        if (mounted) {
          final log = result['log'] as LogEntry;
          final printed = result['printed'] as bool;

          setState(() {
            _logs.insert(0, log);
            _currentPage = 0;
          });

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                printed
                    ? '✓ Log saved and receipt printed'
                    : '✓ Log saved (printer unavailable)',
              ),
              backgroundColor: printed ? Colors.green : Colors.orange,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } else {
        final log = await LogService.createLog(
          ph: phValue,
          temperature: tempValue,
          field1: _batchNumber,
          field2: _productName,
          field3: _plantCompany,
          customField1: '',
          customField2: '',
          mode: 'Manual',
          sensorId: widget.sensorId,  // NEW: Pass sensor_id
        );

        if (mounted) {
          setState(() {
            _logs.insert(0, log);
            _currentPage = 0;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✓ Manual log entry created'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 1),
            ),
          );
        }
      }
    } catch (e) {
      _showError('Error creating log: $e');
    }
  }

  Future<void> _createIntervalLog() async {
    final deviceData = DeviceStore.I.device.value;
    final phValue = double.tryParse(deviceData.pH) ?? 0.0;
    final tempValue = double.tryParse(deviceData.temp) ?? 0.0;

    try {
      final log = await LogService.createLog(
        ph: phValue,
        temperature: tempValue,
        field1: _batchNumber,
        field2: _productName,
        field3: _plantCompany,
        customField1: '',
        customField2: '',
        mode: 'Interval',
        sensorId: widget.sensorId,  // NEW: Pass sensor_id
      );

      if (mounted) {
        setState(() => _logs.insert(0, log));
      }
    } catch (e) {
      _showError('Error creating interval log: $e');
    }
  }

  void _startIntervalLogging() {
    if (_isIntervalLogging) return;
    setState(() => _isIntervalLogging = true);

    _intervalTimer = Timer.periodic(
      _currentIntervalDuration,
      (_) => _createIntervalLog(),
    );
  }

  void _stopIntervalLogging() {
    _intervalTimer?.cancel();
    _intervalTimer = null;
    setState(() => _isIntervalLogging = false);
  }

  void _showSetupDialog() {
    final batchController = TextEditingController(text: _batchNumber);
    final productController = TextEditingController(text: _productName);
    final plantController = TextEditingController(text: _plantCompany);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Setup Project',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDialogField('Batch Number', batchController, Icons.qr_code),
              const SizedBox(height: 12),
              _buildDialogField(
                'Product Name',
                productController,
                Icons.science,
              ),
              const SizedBox(height: 12),
              _buildDialogField(
                'Plant / Company',
                plantController,
                Icons.factory,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _batchNumber = batchController.text;
                _productName = productController.text;
                _plantCompany = plantController.text;
              });
              _saveBatchInfo();
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('✓ Project setup saved'),
                  backgroundColor: Colors.green,
                  duration: Duration(seconds: 2),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogField(
    String label,
    TextEditingController controller,
    IconData icon,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        OnscreenKeyboardTextFormField(
          controller: controller,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, size: 18),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
        ),
      ],
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  String _getCalibrationStatus() {
    final deviceData = widget.deviceData;
    if (deviceData.calibrationActive) return 'In Progress';

    final lastCalib = deviceData.lastCalibration;
    if (lastCalib == null ||
        lastCalib.isEmpty ||
        lastCalib.toLowerCase() == 'never') {
      return 'Not Calibrated';
    }

    final lastCalibTimestamp = deviceData.lastCalibrationTimestamp;
    if (lastCalibTimestamp != null && lastCalibTimestamp.isNotEmpty) {
      try {
        final calibDate = DateTime.parse(lastCalibTimestamp);
        final daysSince = DateTime.now().difference(calibDate).inDays;

        if (daysSince <= 3) return 'Excellent';
        if (daysSince <= 7) return 'Good';
        if (daysSince <= 14) return 'Fair';
        return 'Needs Calibration';
      } catch (e) {
        return 'Unknown';
      }
    }

    return 'Not Calibrated';
  }

  Color _getCalibrationStatusColor() {
    final status = _getCalibrationStatus();
    switch (status) {
      case 'Excellent':
        return Colors.green;
      case 'Good':
        return Colors.blue;
      case 'Fair':
        return Colors.orange;
      case 'In Progress':
        return Colors.purple;
      default:
        return Colors.red;
    }
  }

  String _getLastCalibrationText() {
    final lastCalib = widget.deviceData.lastCalibration;

    if (lastCalib == null ||
        lastCalib.isEmpty ||
        lastCalib.toLowerCase() == 'never') {
      return 'Never calibrated';
    }

    final lastCalibTimestamp = widget.deviceData.lastCalibrationTimestamp;
    if (lastCalibTimestamp != null && lastCalibTimestamp.isNotEmpty) {
      try {
        final calibDate = DateTime.parse(lastCalibTimestamp);
        final daysSince = DateTime.now().difference(calibDate).inDays;

        if (daysSince == 0) return 'Calibrated today';
        if (daysSince == 1) return 'Calibrated yesterday';
        if (daysSince < 0) return 'Never calibrated';
        return 'Last calibrate: $daysSince days ago';
      } catch (e) {
        return 'Never calibrated';
      }
    }

    return 'Never calibrated';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              children: [
                _buildPHCard(),
                const SizedBox(height: 12),
                _buildTempAndVoltageRow(),
                const SizedBox(height: 12),
                _buildCalibrationAndSensorRow(),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              children: [
                _buildLoggingControlsCard(),
                const SizedBox(height: 12),
                Expanded(child: _buildRecentLogsCard()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPHCard() {
    final phString = widget.deviceData.pH;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.science_outlined,
                    size: 18,
                    color: Colors.blue.shade700,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'pH Level',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Live',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.green.shade700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                phString,
                style: TextStyle(
                  fontSize: 180,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue.shade600,
                  height: 1.0,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 30, left: 8),
                child: Text(
                  'pH',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.check_circle, size: 16, color: Colors.green.shade600),
              const SizedBox(width: 8),
              const Text(
                'Status : ',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              Text(
                'Stable',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Colors.green.shade700,
                ),
              ),
              const Spacer(),
              Icon(Icons.calendar_today, size: 14, color: Color(0xFF475569)),
              const SizedBox(width: 6),
              Text(
                'Last Updated: Just now',
                style: TextStyle(fontSize: 11, color: Color(0xFF475569)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTempAndVoltageRow() {
    final tempValue = double.tryParse(widget.deviceData.temp) ?? 0.0;
    final mvValue = widget.deviceData.voltageDisplay;

    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.thermostat,
                      size: 30,
                      color: Colors.blue.shade600,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Temperature',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      tempValue.toStringAsFixed(1),
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade700,
                        height: 1.0,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, left: 4),
                      child: Text(
                        '°C',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.speed, size: 30, color: Colors.grey.shade700),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Sensor Potential:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      mvValue,
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                        height: 1.0,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10, left: 4),
                      child: Text(
                        'mv',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCalibrationAndSensorRow() {
    final status = _getCalibrationStatus();
    final statusColor = _getCalibrationStatusColor();
    final lastCalibText = _getLastCalibrationText();
    final isOnline = widget.deviceData.sensorsConnected.ph;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Row(
                  children: [
                    Icon(Icons.settings, size: 18, color: Colors.blue.shade600),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Calibrated Status',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text(
                      'Status :',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        status,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  lastCalibText,
                  style: TextStyle(fontSize: 11, color: Color(0xFF475569)),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.sensors,
                          size: 18,
                          color: Colors.blue.shade600,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Sensor Status',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isOnline
                            ? Colors.green.shade50
                            : Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        isOnline ? 'Online' : 'Offline',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: isOnline
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.wifi,
                      size: 14,
                      color: isOnline
                          ? Colors.green.shade600
                          : Color(0xFF475569),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Connectivity: ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        isOnline ? 'Connected' : 'Disconnected',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: isOnline
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        ],
      ),
    );
  }

  Widget _buildLoggingControlsCard() {
    // Show card if user has EITHER permission
    if (!_canAddSampleMetadata && !_canCreateLogs) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Column(
          children: [
            Icon(Icons.lock_outline, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(
              'Logging Controls',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'You don\'t have permission to create logs',
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    const Color primaryColor = Color(0xFF2563EB);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.analytics_outlined,
                    size: 20,
                    color: Colors.grey.shade700,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Logging Controls',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              // ADDED: Setup Project Button
              ElevatedButton.icon(
                onPressed: _canAddSampleMetadata ? _showSetupDialog : null,
                icon: const Icon(Icons.settings, size: 14),
                label: const Text(
                  'Setup project',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (!_isIntervalLogging) {
                        setState(() => _isManualMode = false);
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: !_isManualMode
                            ? primaryColor
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                        boxShadow: !_isManualMode
                            ? [
                                BoxShadow(
                                  color: primaryColor.withOpacity(0.3),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : [],
                      ),
                      child: Center(
                        child: Text(
                          'Interval',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: !_isManualMode
                                ? Colors.white
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (!_isIntervalLogging) {
                        setState(() => _isManualMode = true);
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: _isManualMode
                            ? primaryColor
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                        boxShadow: _isManualMode
                            ? [
                                BoxShadow(
                                  color: primaryColor.withOpacity(0.3),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : [],
                      ),
                      child: Center(
                        child: Text(
                          'Manual Log',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _isManualMode
                                ? Colors.white
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_isManualMode)
            _buildManualModeContent(primaryColor)
          else
            _buildIntervalModeContent(primaryColor),
        ],
      ),
    );
  }

  Widget _buildManualModeContent(Color primaryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton(
                onPressed: (_isIntervalLogging || !_canCreateLogs)
                    ? null
                    : () => _createManualLog(shouldPrint: false),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.grey.shade900,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Record Log',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: (_isIntervalLogging || !_canCreateLogs)
                    ? null
                    : () => _createManualLog(shouldPrint: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.grey.shade900,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Record & Print',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildIntervalModeContent(Color primaryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Interval Settings',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 1,
              child: DropdownButtonFormField<int>(
                value: _intervalValue,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                items: [1, 5, 10, 15, 30, 45, 60].map((val) {
                  return DropdownMenuItem(
                    value: val,
                    child: Text(
                      val.toString(),
                      style: const TextStyle(fontSize: 13),
                    ),
                  );
                }).toList(),
                onChanged: _isIntervalLogging
                    ? null
                    : (value) {
                        if (value != null)
                          setState(() => _intervalValue = value);
                      },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                value: _intervalUnit,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'seconds',
                    child: Text('Seconds', style: TextStyle(fontSize: 13)),
                  ),
                  DropdownMenuItem(
                    value: 'minutes',
                    child: Text('Minutes', style: TextStyle(fontSize: 13)),
                  ),
                  DropdownMenuItem(
                    value: 'hours',
                    child: Text('Hours', style: TextStyle(fontSize: 13)),
                  ),
                ],
                onChanged: _isIntervalLogging
                    ? null
                    : (value) {
                        if (value != null)
                          setState(() => _intervalUnit = value);
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: (_isIntervalLogging)
                ? _stopIntervalLogging
                : (_canCreateLogs ? _startIntervalLogging : null),
            style: ElevatedButton.styleFrom(
              backgroundColor: _isIntervalLogging
                  ? Colors.red.shade600
                  : primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _isIntervalLogging ? Icons.stop : Icons.play_arrow,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  _isIntervalLogging ? 'Stop Logging' : 'Start logging',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_isIntervalLogging) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.circle, size: 8, color: Colors.red.shade600),
                const SizedBox(width: 8),
                Text(
                  'Logging every $_intervalValue $_intervalUnit',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.red.shade900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRecentLogsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Icon(Icons.history, size: 18, color: Colors.grey.shade700),
                const SizedBox(width: 8),
                const Text(
                  'Recent Logs',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 70,
                  child: Text(
                    'ID',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
                const Expanded(
                  flex: 2,
                  child: Text(
                    'Time',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'pH',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'Temp',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'User',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoadingLogs
                ? const Center(child: CircularProgressIndicator())
                : _logs.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.inbox,
                          size: 48,
                          color: Color(0xFF94A3B8),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No logs yet',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: _currentLogs.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: Colors.grey.shade200),
                    itemBuilder: (context, index) {
                      final log = _currentLogs[index];
                      final timestamp = DateFormat(
                        'yyyy-MM-dd HH:mm:ss',
                      ).format(DateTime.parse(log.dateTime));
                      final userName = log.userName ?? 'admin';

                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 70,
                              child: Text(
                                log.displayId,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                timestamp,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                log.ph.toStringAsFixed(2),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${log.temperature.toStringAsFixed(1)}°C',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                userName,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          if (_logs.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Text(
                    'Showing ${_currentPage * _rowsPerPage + 1}-${min((_currentPage + 1) * _rowsPerPage, _logs.length)} of ${_logs.length}',
                    style: TextStyle(fontSize: 11, color: Color(0xFF475569)),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    iconSize: 20,
                    color: Colors.grey.shade700,
                    onPressed: _currentPage > 0 ? _prevPage : null,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Page ${_currentPage + 1}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    iconSize: 20,
                    color: Colors.grey.shade700,
                    onPressed:
                        ((_currentPage + 1) * _rowsPerPage < _logs.length)
                        ? _nextPage
                        : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
