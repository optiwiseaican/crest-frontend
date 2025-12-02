// graph_nd_log_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../models/device_data.dart';
import '../../../models/log_entry.dart';
import '../../../services/log_service.dart';
import '../../../state/device_store.dart';

class ChartData {
  ChartData(this.x, this.y);
  final double x;
  final double y;
}

class GraphAndLogPage extends StatefulWidget {
  const GraphAndLogPage({Key? key}) : super(key: key);

  @override
  State<GraphAndLogPage> createState() => _GraphAndLogPageState();
}

class _GraphAndLogPageState extends State<GraphAndLogPage> {
  // Graph data - stores pH readings over time
  final List<ChartData> _phDataPoints = [];
  final int _maxDataPoints = 50; // Show last 50 readings

  // Current sensor values
  double _currentPH = 7.0;
  double _currentEC = 1.8;
  double _currentORP = 320.0;
  double _currentDO = 8.1;
  double _currentTurbidity = 12.5;

  // Logging controls
  String _selectedMode = 'Manual Log'; // 'Manual Log', 'Interval Log', 'Log on stable'
  bool _isIntervalLogging = false;
  int _intervalSeconds = 60;
  Timer? _intervalTimer;
  Timer? _graphUpdateTimer;

  // Batch info
  String _batchNumber = '';
  String _productName = '';
  String _plantCompany = '';

  // Logs table
  List<LogEntry> _logs = [];
  bool _isLoadingLogs = false;
  final ScrollController _logsScrollController = ScrollController();

  // Pagination
  int _currentPage = 0;
  final int _logsPerPage = 10;

  @override
  void initState() {
    super.initState();
    _loadBatchInfo();
    _loadLogs();
    _startGraphUpdates();
  }

  @override
  void dispose() {
    _intervalTimer?.cancel();
    _graphUpdateTimer?.cancel();
    _logsScrollController.dispose();
    super.dispose();
  }

  void _startGraphUpdates() {
    // Update graph every 1 second with live data
    _graphUpdateTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        final deviceData = DeviceStore.I.device.value;
        final phValue = double.tryParse(deviceData.pH) ?? 0.0;

        setState(() {
          _currentPH = phValue;

          // Add new data point (x = time in seconds, y = pH value)
          final x = _phDataPoints.isEmpty ? 0.0 : _phDataPoints.last.x + 1;
          _phDataPoints.add(ChartData(x, phValue));

          // Remove old data points to maintain max size
          if (_phDataPoints.length > _maxDataPoints) {
            _phDataPoints.removeAt(0);
            // Shift all x values back
            for (int i = 0; i < _phDataPoints.length; i++) {
              _phDataPoints[i] = ChartData(i.toDouble(), _phDataPoints[i].y);
            }
          }
        });
      }
    });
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
          mode: _selectedMode,
        );

        if (mounted) {
          final log = result['log'] as LogEntry;
          final printed = result['printed'] as bool;

          setState(() => _logs.insert(0, log));

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  printed
                      ? '✓ Log saved and receipt printed'
                      : '✓ Log saved (printer unavailable)'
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
          mode: _selectedMode,
        );

        if (mounted) {
          setState(() => _logs.insert(0, log));
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✓ Log entry created'),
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
      Duration(seconds: _intervalSeconds),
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
        title: const Text('Setup Project', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDialogField('Batch Number', batchController, Icons.qr_code),
              const SizedBox(height: 12),
              _buildDialogField('Product Name', productController, Icons.science),
              const SizedBox(height: 12),
              _buildDialogField('Plant / Company', plantController, Icons.factory),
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

  Widget _buildDialogField(String label, TextEditingController controller, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, size: 18),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Page Header
            _buildPageHeader(),
            const SizedBox(height: 24),

            // Two-column layout: Left (pH Card + Logging Controls) | Right (Table)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: pH Card + Logging Controls
                SizedBox(
                  width: 450,
                  child: Column(
                    children: [
                      _buildSensorCardsRow(),
                      const SizedBox(height: 16),
                      _buildLoggingControls(),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                // Right Column: Logs Table
                Expanded(
                  child: _buildLogsSection(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'pH Graph View',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1E293B),
          ),
        ),
        ElevatedButton.icon(
          onPressed: () {
            // Export functionality
          },
          icon: const Icon(Icons.download, size: 18),
          label: const Text('Export Data'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSensorCardsRow() {
    return _buildSensorCard('pH', _currentPH, 'pH', Colors.blue, 6.5, 7.9);
  }

  Widget _buildSensorCard(String label, double value, String unit, Color color, double minY, double maxY) {
    // Generate mini chart data
    final List<ChartData> miniData = label == 'pH' && _phDataPoints.isNotEmpty
        ? _phDataPoints.sublist(_phDataPoints.length > 20 ? _phDataPoints.length - 20 : 0)
        : List.generate(20, (i) => ChartData(i.toDouble(), value + (i % 3 - 1) * 0.05));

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Row(
                  children: [
                    Icon(Icons.circle, size: 6, color: Colors.green.shade700),
                    const SizedBox(width: 4),
                    Text('Live', style: TextStyle(fontSize: 9, color: Colors.green.shade800, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Value
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value.toStringAsFixed(label == 'pH' ? 2 : 1),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: color,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  unit,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Mini Chart
          SizedBox(
            height: 60,
            child: SfCartesianChart(
              plotAreaBorderWidth: 0,
              primaryXAxis: NumericAxis(
                isVisible: false,
                minimum: 0,
                maximum: miniData.length.toDouble() - 1,
              ),
              primaryYAxis: NumericAxis(
                isVisible: false,
                minimum: minY,
                maximum: maxY,
              ),
              series: <CartesianSeries<ChartData, double>>[
                SplineAreaSeries<ChartData, double>(
                  dataSource: miniData,
                  xValueMapper: (ChartData data, _) => data.x,
                  yValueMapper: (ChartData data, _) => data.y,
                  color: color.withOpacity(0.3),
                  borderColor: color,
                  borderWidth: 2,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoggingControls() {
    return Container(
      padding: const EdgeInsets.all(24),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Logging Controls',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _showSetupDialog,
                icon: const Icon(Icons.settings, size: 16),
                label: const Text('Setup project'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Mode Selector
          Row(
            children: [
              _buildModeButton('Manual Log'),
              const SizedBox(width: 12),
              _buildModeButton('Interval Log'),
              const SizedBox(width: 12),
              _buildModeButton('Log on stable'),
            ],
          ),
          const SizedBox(height: 20),

          // Logging Action Button
          if (_selectedMode == 'Manual Log')
            _buildManualLogSection()
          else if (_selectedMode == 'Interval Log')
            _buildIntervalLogSection()
          else
            _buildStableLogSection(),
        ],
      ),
    );
  }

  Widget _buildModeButton(String mode) {
    final isSelected = _selectedMode == mode;
    return Expanded(
      child: ElevatedButton(
        onPressed: () => setState(() => _selectedMode = mode),
        style: ElevatedButton.styleFrom(
          backgroundColor: isSelected ? const Color(0xFF2563EB) : Colors.white,
          foregroundColor: isSelected ? Colors.white : Colors.grey.shade700,
          padding: const EdgeInsets.symmetric(vertical: 16),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300,
            ),
          ),
        ),
        child: Text(
          mode,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _buildManualLogSection() {
    return SizedBox(
      width: 600,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ElevatedButton(
            onPressed: () => _createManualLog(shouldPrint: false),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 32),
              minimumSize: const Size(double.infinity, 0),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Start Logging',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Status: Ready for manual logging.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildIntervalLogSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 150,
              child: TextField(
                keyboardType: TextInputType.number,
                enabled: !_isIntervalLogging,
                decoration: InputDecoration(
                  labelText: 'Interval (seconds)',
                  labelStyle: const TextStyle(fontSize: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
                onChanged: (value) {
                  final interval = int.tryParse(value);
                  if (interval != null && interval > 0) {
                    setState(() => _intervalSeconds = interval);
                  }
                },
              ),
            ),
            const SizedBox(width: 16),
            ElevatedButton(
              onPressed: _isIntervalLogging ? _stopIntervalLogging : _startIntervalLogging,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isIntervalLogging ? Colors.red : Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                _isIntervalLogging ? 'Stop Logging' : 'Start Interval',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _isIntervalLogging
              ? 'Status: Logging every $_intervalSeconds seconds.'
              : 'Status: Interval logging not started.',
          style: TextStyle(
            fontSize: 12,
            color: _isIntervalLogging ? Colors.orange.shade700 : Colors.grey.shade600,
            fontWeight: _isIntervalLogging ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );
  }

  Widget _buildStableLogSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ElevatedButton(
          onPressed: () {
            // Stable logging logic
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.amber,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 32),
            minimumSize: const Size(600, 0),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: const Text(
            'Enable Stable Logging',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Status: Will log when readings stabilize.',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _buildLogsSection() {
    // Calculate pagination
    final totalLogs = _logs.length;
    final totalPages = (totalLogs / _logsPerPage).ceil();
    final startIndex = _currentPage * _logsPerPage;
    final endIndex = (startIndex + _logsPerPage > totalLogs) ? totalLogs : startIndex + _logsPerPage;
    final paginatedLogs = totalLogs > 0 ? _logs.sublist(startIndex, endIndex) : <LogEntry>[];

    return Container(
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
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'pH Logging Table',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                Text(
                  'Total Logs: $totalLogs',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),

          // Table
          _isLoadingLogs
              ? const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          )
              : _logs.isEmpty
              ? Padding(
            padding: const EdgeInsets.all(40),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.inbox, size: 48, color: Colors.grey.shade400),
                  const SizedBox(height: 12),
                  Text(
                    'No logs yet',
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          )
              : Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 30,
                  headingRowHeight: 50,
                  dataRowMinHeight: 48,
                  dataRowMaxHeight: 48,
                  headingRowColor: MaterialStateProperty.all(Colors.grey.shade50),
                  columns: const [
                    DataColumn(label: Text('ID', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))), // ✅ NEW
                    DataColumn(label: Text('Timestamp', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    DataColumn(label: Text('Batch', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    DataColumn(label: Text('pH Value', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    DataColumn(label: Text('Temperature', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    DataColumn(label: Text('Mode', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    DataColumn(label: Text('User', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                  ],
                  rows: paginatedLogs.map((log) {
                    final timestamp = DateFormat('yyyy-MM-dd\nHH:mm:ss').format(DateTime.parse(log.dateTime));
                    final mode = log.mode ?? 'Manual';

                    return DataRow(
                      cells: [
                        DataCell(Text(log.displayId, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))), // ✅ NEW
                        DataCell(Text(timestamp, style: const TextStyle(fontSize: 11))),
                        DataCell(Text(log.field1.isEmpty ? '-' : log.field1, style: const TextStyle(fontSize: 11))),
                        DataCell(_buildValueChip(log.ph.toStringAsFixed(2), Colors.blue)),
                        DataCell(Text('${log.temperature.toStringAsFixed(1)}°C', style: const TextStyle(fontSize: 11))),
                        DataCell(_buildModeChip(mode)),
                        DataCell(Text(log.userName ?? 'Unknown', style: const TextStyle(fontSize: 11))),
                      ],
                    );
                  }).toList(),
                ),
              ),
              // Pagination Controls
              if (totalPages > 1)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: Colors.grey.shade200)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Showing ${startIndex + 1}-$endIndex of $totalLogs',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                      Row(
                        children: [
                          IconButton(
                            onPressed: _currentPage > 0
                                ? () => setState(() => _currentPage--)
                                : null,
                            icon: const Icon(Icons.chevron_left),
                            tooltip: 'Previous',
                          ),
                          Text(
                            'Page ${_currentPage + 1} of $totalPages',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          IconButton(
                            onPressed: _currentPage < totalPages - 1
                                ? () => setState(() => _currentPage++)
                                : null,
                            icon: const Icon(Icons.chevron_right),
                            tooltip: 'Next',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildValueChip(String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        value,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildModeChip(String mode) {
    Color color;
    if (mode.toLowerCase().contains('interval')) {
      color = Colors.blue;
    } else if (mode.toLowerCase().contains('manual')) {
      color = Colors.grey.shade700;
      
    } else {
      color = Colors.amber;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        mode,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}