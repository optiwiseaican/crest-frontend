import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';

// NOTE: These imports are required for the code to run.
// Ensure the corresponding mock files are available in your project structure.
import '../../../models/device_data.dart';
import '../../../models/log_entry.dart';
import '../../../services/log_service.dart';
import '../../../state/device_store.dart';

class MeasurementTab extends StatefulWidget {
  final DeviceData deviceData;

  const MeasurementTab({Key? key, required this.deviceData}) : super(key: key);

  @override
  State<MeasurementTab> createState() => _MeasurementTabState();
}

class _MeasurementTabState extends State<MeasurementTab> {
  // Batch info
  String _batchNumber = '';
  String _productName = '';
  String _plantCompany = '';

  // Logging
  bool _isManualMode = true; // True when Manual Log tab is selected
  int _intervalSeconds = 60;
  Timer? _intervalTimer;
  bool _isIntervalLogging = false; // True when interval timer is running

  // Logs
  List<LogEntry> _logs = [];
  bool _isLoadingLogs = false;
  final ScrollController _logsScrollController = ScrollController();

  // Controllers
  final TextEditingController _intervalController = TextEditingController(
    text: '60',
  );

  // Placeholder for device notifier (assuming it exists in the actual project)
  late ValueNotifier<DeviceData> _deviceNotifier;

  @override
  void initState() {
    super.initState();
    // Initialize device notifier with passed data if necessary
    _deviceNotifier = ValueNotifier(widget.deviceData);
    _loadBatchInfo();
    _loadLogs();
  }

  @override
  void dispose() {
    _intervalTimer?.cancel();
    _intervalController.dispose();
    _logsScrollController.dispose();
    _deviceNotifier.dispose(); // Dispose notifier
    super.dispose();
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
      final logs = await LogService.getTemporaryLogs();
      if (mounted) {
        setState(() {
          _logs = logs;
          _isLoadingLogs = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingLogs = false);
        _showError('Error loading logs: $e');
      }
    }
  }

  // ✅ Manual logging - sets mode to 'Manual'
  Future<void> _createManualLog() async {
    final deviceData = DeviceStore.I.device.value;
    try {
      final log = await LogService.createLog(
        ph: deviceData.ph,
        temperature: deviceData.temperature,
        field1: _batchNumber,
        field2: _productName,
        field3: _plantCompany,
        customField1: '',
        customField2: '',
        mode: 'Manual', // ✅ Explicitly set mode to Manual
      );

      if (mounted) {
        // Add log entry at the beginning of the list
        setState(() => _logs.insert(0, log));
        if (_logsScrollController.hasClients) {
          _logsScrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Manual log entry created'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      _showError('Error creating log: $e');
    }
  }

  // ✅ Interval logging - sets mode to 'Interval'
  Future<void> _createIntervalLog() async {
    final deviceData = DeviceStore.I.device.value;
    try {
      final log = await LogService.createLog(
        ph: deviceData.ph,
        temperature: deviceData.temperature,
        field1: _batchNumber,
        field2: _productName,
        field3: _plantCompany,
        customField1: '',
        customField2: '',
        mode: 'Interval', // ✅ Explicitly set mode to Interval
      );

      if (mounted) {
        // Add log entry at the beginning of the list
        setState(() => _logs.insert(0, log));
        if (_logsScrollController.hasClients) {
          _logsScrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      }
    } catch (e) {
      _showError('Error creating interval log: $e');
    }
  }

  void _startIntervalLogging() {
    if (_isIntervalLogging) return;

    // Validate interval input
    final interval = int.tryParse(_intervalController.text);
    if (interval == null || interval <= 0) {
      _showError('Invalid interval. Please enter a positive number.');
      return;
    }
    setState(() => _intervalSeconds = interval);

    setState(() => _isIntervalLogging = true);

    _intervalTimer = Timer.periodic(
      Duration(seconds: _intervalSeconds),
          (_) => _createIntervalLog(), // ✅ Use interval-specific method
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
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        TextField(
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

  Color _getLogModeColor(String? mode) {
    if (mode == null) return Colors.blue;
    if (mode.toLowerCase().contains('manual')) return Colors.teal;
    if (mode.toLowerCase().contains('interval')) return Colors.blue;
    return Colors.purple;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade100,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left Panel - Ambient Sensor & Sensor Details
          SizedBox(
            width: 300,
            child: Column(
              children: [
                _buildAmbientSensorCard(),
                const SizedBox(height: 12),
                _buildSensorDetailsCard(),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Right Panel - Log System
          Expanded(
            child: Column(
              children: [
                _buildLogSystemHeader(),
                const SizedBox(height: 12),
                Expanded(child: _buildLogsTable()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmbientSensorCard() {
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Ambient Temperature Sensor',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.green),
                ),
                child: const Text(
                  'Active',
                  style: TextStyle(
                    fontSize: 9,
                    color: Colors.green,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                widget.deviceData.temperature.toStringAsFixed(1),
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue.shade700,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '°C',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildAmbientRow(
            Icons.thermostat,
            'Temperature',
            '${widget.deviceData.temperature.toStringAsFixed(1)} °C',
          ),
          _buildAmbientRow(Icons.water_drop, 'Humidity', '58% RH'),
          _buildAmbientRow(Icons.speed, 'Pressure', '1012 hPa'),
          const SizedBox(height: 8),
          _buildAmbientRow(Icons.trending_up, 'Range', '-10°C to 50°C'),
          _buildAmbientRow(Icons.update, 'Last Updated', '5 seconds ago'),
          const SizedBox(height: 12),
          const Text(
            'Recent Trend',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          _buildMiniTrendGraph(),
        ],
      ),
    );
  }

  Widget _buildAmbientRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 12, color: Colors.grey.shade600),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniTrendGraph() {
    // Placeholder for the graph based on the screenshot image
    return Container(
      height: 60,
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Center(
        child: Text(
          '📈 Trend Graph',
          style: TextStyle(fontSize: 10, color: Colors.blue.shade700),
        ),
      ),
    );
  }

  Widget _buildSensorDetailsCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      width: 300,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sensor Details',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          _buildDetailRow('Model', 'DHT22 v1.2'),
          _buildDetailRow('Accuracy', 'Temperature: ±0.5°C, Humidity: ±2% RH'),
          _buildDetailRow('Last Calibration', '2023-10-26 14:30 UTC'),
          _buildDetailRow('Calibration Status', 'Calibrated'),
          _buildDetailRow('Location', 'Server Room A, Rack 5'),
          _buildDetailRow('Firmware Version', 'FW: 1.0.3'),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 9, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildLogSystemHeader() {
    const Color primaryColor = Color(0xFF2563EB);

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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Log System',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              OutlinedButton(
                onPressed: _showSetupDialog,
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryColor,
                  side: const BorderSide(color: primaryColor, width: 1),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 16,
                  ),
                  minimumSize: const Size(0, 0),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Setup project',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Logging Controls
          const Text(
            'Logging Controls',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),

          // 1. Segmented Button Bar for Manual/Interval Mode Selection
          Container(
            height: 36,
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                // Manual Log Button
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: ElevatedButton(
                      onPressed: () {
                        if (!_isManualMode) {
                          setState(() => _isManualMode = true);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isManualMode
                            ? Colors.white
                            : Colors.transparent,
                        foregroundColor: _isManualMode
                            ? Colors.black87
                            : Colors.grey.shade600,
                        elevation: _isManualMode ? 1 : 0,
                        shadowColor: Colors.black12,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      child: const Text(
                        'Manual Log',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                // Interval Log Button
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: ElevatedButton(
                      onPressed: () {
                        if (_isManualMode) {
                          setState(() => _isManualMode = false);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: !_isManualMode
                            ? Colors.white
                            : Colors.transparent,
                        foregroundColor: !_isManualMode
                            ? Colors.black87
                            : Colors.grey.shade600,
                        elevation: !_isManualMode ? 1 : 0,
                        shadowColor: Colors.black12,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      child: const Text(
                        'Interval Log',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Conditional Control Panel (Manual or Interval)
          SizedBox(
            width: 300,
            child: _isManualMode
                ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Start Logging Button (Primary Action)
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isIntervalLogging
                            ? null
                            : _createManualLog,
                        icon: const Icon(Icons.circle, size: 10),
                        label: const Text(
                          'Start Logging',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          padding:
                          const EdgeInsets.symmetric(vertical: 8),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Logging Status (Fixed Position)
                    Row(
                      children: [
                        Icon(
                          _isIntervalLogging
                              ? Icons.circle
                              : Icons.circle_outlined,
                          size: 10,
                          color: _isIntervalLogging
                              ? Colors.green
                              : Colors.grey.shade500,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Logging Inactive',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Click to record a single log entry immediately',
                  style: TextStyle(
                    fontSize: 9,
                    color: Colors.grey.shade500,
                  ),
                ),
              ],
            )
                : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Interval Input and Start/Stop Button
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _intervalController,
                        keyboardType: TextInputType.number,
                        enabled: !_isIntervalLogging,
                        style: const TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          labelText: 'Interval (seconds)',
                          labelStyle: TextStyle(
                            fontSize: 10,
                            color: Colors.grey.shade600,
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(
                              color: Colors.grey.shade300,
                            ),
                          ),
                        ),
                        onChanged: (value) {
                          final interval = int.tryParse(value);
                          if (interval != null && interval > 0) {
                            setState(() => _intervalSeconds = interval);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _isIntervalLogging
                          ? _stopIntervalLogging
                          : _startIntervalLogging,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isIntervalLogging
                            ? Colors.red
                            : Colors.orange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        _isIntervalLogging
                            ? 'Stop Logging'
                            : 'Start Interval',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Interval Status Indicator
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _isIntervalLogging
                        ? Colors.orange.shade50
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _isIntervalLogging
                          ? Colors.orange.shade300
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isIntervalLogging
                            ? Icons.pending
                            : Icons.radio_button_unchecked,
                        color: _isIntervalLogging
                            ? Colors.orange.shade700
                            : Colors.grey.shade600,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isIntervalLogging
                            ? 'Logging Active - Interval: ${_intervalSeconds}s'
                            : 'Logging Inactive (Ready for interval)',
                        style: TextStyle(
                          fontSize: 10,
                          color: _isIntervalLogging
                              ? Colors.orange.shade900
                              : Colors.grey.shade700,
                          fontWeight: _isIntervalLogging
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogsTable() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          // Table Header with Batch Info
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(10),
                topRight: Radius.circular(10),
              ),
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Logs',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
                if (_batchNumber.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade300),
                    ),
                    child: Text(
                      'Batch: $_batchNumber',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Table Content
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
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No logs yet',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Click "Manual Log" or start interval logging',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            )
                : Scrollbar(
              controller: _logsScrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _logsScrollController,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 20,
                    headingRowHeight: 36,
                    dataRowMinHeight: 32,
                    dataRowMaxHeight: 32,
                    headingRowColor: MaterialStateProperty.all(
                      Colors.grey.shade50,
                    ),
                    columns: const [
                      DataColumn(
                        label: Text(
                          'Timestamp',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      DataColumn(
                        label: Text(
                          'Value',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      DataColumn(
                        label: Text(
                          'Temperature',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      DataColumn(
                        label: Text(
                          'Mode',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      DataColumn(
                        label: Text(
                          'User',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    rows: _logs.map((log) {
                      final timestamp = DateFormat(
                        'yyyy-MM-dd HH:mm:ss',
                      ).format(DateTime.parse(log.dateTime));
                      final mode = log.mode ?? 'Manual';
                      // ✅ Get userName directly from log entry - no mapping needed!
                      final userName = log.userName ?? 'Unknown User';

                      return DataRow(
                        cells: [
                          DataCell(
                            Text(
                              timestamp,
                              style: const TextStyle(fontSize: 10),
                            ),
                          ),
                          DataCell(
                            Text(
                              '${log.ph.toStringAsFixed(2)} pH',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              '${log.temperature.toStringAsFixed(1)} °C',
                              style: const TextStyle(fontSize: 10),
                            ),
                          ),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _getLogModeColor(mode)
                                    .withOpacity(0.1),
                                borderRadius:
                                BorderRadius.circular(10),
                              ),
                              child: Text(
                                mode,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  color: _getLogModeColor(mode),
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              userName,  // ✅ Display username directly
                              style: const TextStyle(fontSize: 10),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}