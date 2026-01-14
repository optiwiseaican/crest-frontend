// graph_nd_log_page.dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math'; // For min function

import 'package:http/http.dart' as http;

import '../../../config/constants.dart';
import '../../../models/device_data.dart';
import '../../../models/log_entry.dart';
import '../../../services/auth_service.dart';
import '../../../services/log_service.dart';
import '../../../state/device_store.dart';

class ChartData {
  ChartData(this.x, this.y);
  final double x;
  final double y;
}

class SensorInfo {
  final String name;
  final String unit;
  final Color color;
  final IconData icon;
  final bool isAvailable;

  SensorInfo({
    required this.name,
    required this.unit,
    required this.color,
    required this.icon,
    this.isAvailable = false,
  });
}

class GraphAndLogPage extends StatefulWidget {
  const GraphAndLogPage({Key? key}) : super(key: key);

  @override
  State<GraphAndLogPage> createState() => _GraphAndLogPageState();
}

class _GraphAndLogPageState extends State<GraphAndLogPage> {
  // Graph data
  final List<ChartData> _phDataPoints = [];
  final int _maxDataPoints = 50;

  // Current sensor values
  double _currentPH = 7.0;
  double _currentTemp = 24.0;

  // Sensor Selection
  String _selectedSensor = 'pH';

  // Define sensors
  final Map<String, SensorInfo> _sensors = {
    'pH': SensorInfo(
      name: 'pH',
      unit: 'pH',
      color: const Color(0xFF3B82F6),
      icon: Icons.science_outlined,
      isAvailable: true,
    ),
    'EC': SensorInfo(
      name: 'EC',
      unit: 'mS/cm',
      color: const Color(0xFF10B981),
      icon: Icons.electric_bolt,
      isAvailable: false,
    ),
    'ORP': SensorInfo(
      name: 'ORP',
      unit: 'mV',
      color: const Color(0xFF06B6D4),
      icon: Icons.water_drop_outlined,
      isAvailable: false,
    ),
    'DO': SensorInfo(
      name: 'DO',
      unit: 'mg/L',
      color: const Color(0xFF6366F1),
      icon: Icons.air,
      isAvailable: false,
    ),
  };

  // Logging controls
  String _selectedMode = 'Manual';
  bool _isIntervalLogging = false;

  // --- UPDATED: Interval Settings State ---
  int _intervalValue = 30;
  String _intervalUnit = 'seconds'; // 'seconds', 'minutes', 'hours'

  Timer? _intervalTimer;
  Timer? _graphUpdateTimer;

  // Batch info
  String _batchNumber = '';
  String _productName = '';
  String _plantCompany = '';

  // Permissions
  bool _canExportData = false;

  // Logs table
  List<LogEntry> _logs = [];
  bool _isLoadingLogs = false;

  // Pagination
  int _currentPage = 0;
  final int _logsPerPage = 8;

  @override
  void initState() {
    super.initState();
    _loadPermissions();
    _loadBatchInfo();
    _loadLogs();
    _startGraphUpdates();
  }

  Future<void> _loadPermissions() async {
    final canExport = await AuthService.hasSpecificPermission('export_data');
    if (mounted) {
      setState(() {
        _canExportData = canExport;
      });
    }
  }

  @override
  void dispose() {
    _intervalTimer?.cancel();
    _graphUpdateTimer?.cancel();
    super.dispose();
  }

  // --- UPDATED: Helper for Duration ---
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

  void _startGraphUpdates() {
    _graphUpdateTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        // Get sensor data - use first available sensor or default
        final sensorIds = DeviceStore.I.getSensorIds();
        final sensorId = sensorIds.isNotEmpty ? sensorIds.first : 'PH-001';
        final deviceData = DeviceStore.I.getSensor(sensorId);
        
        if (deviceData == null) {
          return; // No sensor data available
        }
        final phValue = double.tryParse(deviceData.pH) ?? 0.0;
        final tempValue = double.tryParse(deviceData.temp) ?? 0.0;

        setState(() {
          _currentPH = phValue;
          _currentTemp = tempValue;

          if (_selectedSensor == 'pH') {
            final x = _phDataPoints.isEmpty ? 0.0 : _phDataPoints.last.x + 1;
            _phDataPoints.add(ChartData(x, phValue));

            if (_phDataPoints.length > _maxDataPoints) {
              _phDataPoints.removeAt(0);
              for (int i = 0; i < _phDataPoints.length; i++) {
                _phDataPoints[i] = ChartData(i.toDouble(), _phDataPoints[i].y);
              }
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

  Future<void> _createManualLog({bool shouldPrint = false}) async {
    // Get sensor data - use first available sensor or default
    final sensorIds = DeviceStore.I.getSensorIds();
    final sensorId = sensorIds.isNotEmpty ? sensorIds.first : 'PH-001';
    final sensorData = DeviceStore.I.getSensor(sensorId);
    
    if (sensorData == null) {
      _showError('No sensor data available');
      return;
    }
    
    final phValue = double.tryParse(sensorData.pH) ?? 0.0;
    final tempValue = double.tryParse(sensorData.temp) ?? 0.0;

    try {
      final log = await LogService.createLog(
        ph: phValue,
        temperature: tempValue,
        field1: _batchNumber,
        field2: _productName,
        field3: _plantCompany,
        customField1: '',
        customField2: '',
        mode: _selectedMode,
        sensorId: sensorId,  // NEW: Pass sensor_id
      );

      if (mounted) {
        setState(() {
          _logs.insert(0, log);
          _currentPage = 0;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Log entry created'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      _showError('Error creating log: $e');
    }
  }

  Future<void> _createIntervalLog() async {
    // Get sensor data - use first available sensor or default
    final sensorIds = DeviceStore.I.getSensorIds();
    final sensorId = sensorIds.isNotEmpty ? sensorIds.first : 'PH-001';
    final sensorData = DeviceStore.I.getSensor(sensorId);
    
    if (sensorData == null) {
      _showError('No sensor data available');
      return;
    }
    
    final phValue = double.tryParse(sensorData.pH) ?? 0.0;
    final tempValue = double.tryParse(sensorData.temp) ?? 0.0;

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
        sensorId: sensorId,  // NEW: Pass sensor_id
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

    // --- UPDATED: Use dynamic duration ---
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

  Future<void> _exportData() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        _showError('Not authenticated');
        return;
      }

      // Get first available sensor or default
      final sensorIds = DeviceStore.I.getSensorIds();
      final sensorId = sensorIds.isNotEmpty ? sensorIds.first : 'PH-001';

      // Show loading
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Generating CSV export...')),
      );

      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/logs/export?sensor_id=$sensorId'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final csvContent = data['csv'] as String;
        final count = data['count'] as int;

        // Save file using cross-platform file_saver
        final bytes = Uint8List.fromList(utf8.encode(csvContent));
        await FileSaver.instance.saveFile(
          name: 'logs_${sensorId}_${DateTime.now().millisecondsSinceEpoch}',
          bytes: bytes,
          ext: 'csv',
          mimeType: MimeType.csv,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✅ Exported $count logs successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        _showError('Export failed');
      }
    } catch (e) {
      _showError('Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPageHeader(),
            const SizedBox(height: 16),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left: Sensor Cards + Logging Controls (SCROLLABLE)
                  SizedBox(
                    width: 450,
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          _buildSensorCardsGrid(),
                          const SizedBox(height: 16),
                          _buildLoggingControls(),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Right: Logs Table
                  Expanded(
                    child: _buildLogsSection(),
                  ),
                ],
              ),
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
          'Graph View',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
        Row(
          children: [
            const Text(
              'Select Sensor',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(width: 12),
            // Sensor Pills
            ..._sensors.entries.map((entry) {
              final isSelected = _selectedSensor == entry.key;
              final sensor = entry.value;

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() => _selectedSensor = entry.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? sensor.color : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected ? sensor.color : Colors.grey.shade300,
                        width: 1.5,
                      ),
                      boxShadow: isSelected
                          ? [
                        BoxShadow(
                          color: sensor.color.withOpacity(0.3),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        )
                      ]
                          : null,
                    ),
                    child: Text(
                      entry.key,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? Colors.white : Colors.grey.shade700,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
            const SizedBox(width: 16),
            ElevatedButton.icon(
              onPressed: _canExportData ? _exportData : null,
              icon: Icon(_canExportData ? Icons.download : Icons.lock_outline, size: 16),
              label: Text(
                _canExportData ? 'Export Data' : 'Restricted',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSensorCardsGrid() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _buildSensorCard('pH')),
            const SizedBox(width: 12),
            Expanded(child: _buildSensorCard('EC')),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildSensorCard('ORP')),
            const SizedBox(width: 12),
            Expanded(child: _buildSensorCard('DO')),
          ],
        ),
      ],
    );
  }

  Widget _buildSensorCard(String sensorKey) {
    final sensor = _sensors[sensorKey]!;
    final isSelected = _selectedSensor == sensorKey;
    final isAvailable = sensor.isAvailable;

    // Get current value based on sensor
    String currentValue = '0.00';
    if (sensorKey == 'pH' && isAvailable) {
      currentValue = _currentPH.toStringAsFixed(2);
    } else if (sensorKey == 'EC') {
      currentValue = '1.8';
    } else if (sensorKey == 'ORP') {
      currentValue = '320';
    } else if (sensorKey == 'DO') {
      currentValue = '8.1';
    }

    // Mini chart data
    final List<ChartData> miniData = isAvailable && sensorKey == 'pH'
        ? (_phDataPoints.isNotEmpty
        ? _phDataPoints.sublist(
        _phDataPoints.length > 20 ? _phDataPoints.length - 20 : 0)
        : List.generate(20, (i) => ChartData(i.toDouble(), 7.0 + (i % 3 - 1) * 0.1)))
        : List.generate(20, (i) => ChartData(i.toDouble(), double.parse(currentValue) + (i % 3 - 1) * 0.1));

    return GestureDetector(
      onTap: () => setState(() => _selectedSensor = sensorKey),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 140,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? sensor.color : Colors.grey.shade200,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
            BoxShadow(
              color: sensor.color.withOpacity(0.2),
              blurRadius: 8,
              offset: const Offset(0, 2),
            )
          ]
              : [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 4,
              offset: const Offset(0, 1),
            )
          ],
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: sensor.color,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        sensorKey,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (isAvailable)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, size: 6, color: Colors.green.shade600),
                            const SizedBox(width: 4),
                            Text(
                              'Live',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: Colors.green.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      currentValue,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: sensor.color,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        sensor.unit,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                // Mini chart
                SizedBox(
                  height: 40,
                  child: SfCartesianChart(
                    plotAreaBorderWidth: 0,
                    margin: EdgeInsets.zero,
                    primaryXAxis: NumericAxis(isVisible: false),
                    primaryYAxis: NumericAxis(isVisible: false),
                    series: <CartesianSeries<ChartData, double>>[
                      SplineAreaSeries<ChartData, double>(
                        dataSource: miniData,
                        xValueMapper: (ChartData data, _) => data.x,
                        yValueMapper: (ChartData data, _) => data.y,
                        color: sensor.color.withOpacity(0.1),
                        borderColor: sensor.color,
                        borderWidth: 2,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // Coming Soon Overlay (only for non-available sensors)
            if (!isAvailable)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.85),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade100,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.orange.shade300, width: 2),
                      ),
                      child: Text(
                        'Coming Soon',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.orange.shade800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoggingControls() {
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
                'Logging Controls',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _showSetupDialog,
                icon: const Icon(Icons.settings, size: 14),
                label: const Text(
                  'Setup project',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Mode Selection
          Row(
            children: [
              Expanded(child: _buildModeButton('Manual')),
              const SizedBox(width: 8),
              Expanded(child: _buildModeButton('Interval')),
            ],
          ),
          const SizedBox(height: 16),

          // Mode Content
          if (_selectedMode == 'Manual')
            _buildManualLogSection()
          else
            _buildIntervalLogSection(),
        ],
      ),
    );
  }

  Widget _buildModeButton(String mode) {
    final isSelected = _selectedMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _selectedMode = mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2563EB) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300,
          ),
        ),
        child: Text(
          mode,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: isSelected ? Colors.white : Colors.grey.shade700,
          ),
        ),
      ),
    );
  }

  Widget _buildManualLogSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => _createManualLog(shouldPrint: false),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade600,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Start Logging',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Status: Ready for manual logging.',
          style: TextStyle(fontSize: 11, color: Color(0xFF475569)),
        ),
      ],
    );
  }

  // --- UPDATED: Interval Section with Dropdowns ---
  Widget _buildIntervalLogSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Interval Settings',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.black87),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            // VALUE DROPDOWN
            Expanded(
              flex: 1,
              child: DropdownButtonFormField<int>(
                value: _intervalValue,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                // Common intervals: 1, 5, 10, 15, 30, 45, 60
                items: [1, 5, 10, 15, 30, 45, 60].map((val) {
                  return DropdownMenuItem(value: val, child: Text(val.toString(), style: const TextStyle(fontSize: 13)));
                }).toList(),
                onChanged: _isIntervalLogging
                    ? null
                    : (value) {
                  if (value != null) setState(() => _intervalValue = value);
                },
              ),
            ),
            const SizedBox(width: 8),
            // UNIT DROPDOWN
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                value: _intervalUnit,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 'seconds', child: Text('Seconds', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: 'minutes', child: Text('Minutes', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: 'hours', child: Text('Hours', style: TextStyle(fontSize: 13))),
                ],
                onChanged: _isIntervalLogging
                    ? null
                    : (value) {
                  if (value != null) setState(() => _intervalUnit = value);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isIntervalLogging ? _stopIntervalLogging : _startIntervalLogging,
            style: ElevatedButton.styleFrom(
              backgroundColor: _isIntervalLogging ? Colors.red.shade600 : Colors.green.shade600,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              _isIntervalLogging ? 'Stop Logging' : 'Start Interval',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (_isIntervalLogging) ...[
          const SizedBox(height: 8),
          Text(
            'Logging every $_intervalValue $_intervalUnit',
            style: TextStyle(
              fontSize: 11,
              color: Colors.orange.shade800,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLogsSection() {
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
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, // Changed to stretch
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Multi-Sensor Logging Table',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                Text(
                  'Total Logs: $totalLogs',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF334155),
                  ),
                ),
              ],
            ),
          ),

          // Table Content with proper scrolling and layout
          Expanded(
            child: _isLoadingLogs
                ? const Center(child: CircularProgressIndicator())
                : _logs.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox, size: 48, color: Colors.grey.shade300),
                  const SizedBox(height: 12),
                  Text(
                    'No logs yet',
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
                  ),
                ],
              ),
            )
                : LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      // Ensure minimum width matches the container width for full span look
                      constraints: BoxConstraints(minWidth: constraints.maxWidth),
                      child: DataTable(
                        columnSpacing: 16,
                        headingRowHeight: 40,
                        dataRowMinHeight: 48,
                        dataRowMaxHeight: 48,
                        headingRowColor: MaterialStateProperty.all(Colors.grey.shade50),
                        columns: const [
                          DataColumn(label: Text('Timestamp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('Batch', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('pH Value', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('pH Temp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('EC Value', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('EC Temp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('DO Value', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('ORP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('Mode', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                          DataColumn(label: Text('User', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
                        ],
                        rows: paginatedLogs.map((log) {
                          final timestamp = DateFormat('023-10-26\n0:30:00').format(DateTime.parse(log.dateTime));
                          final mode = log.mode ?? 'Manual';

                          return DataRow(
                            cells: [
                              DataCell(Text(timestamp, style: const TextStyle(fontSize: 10))),
                              DataCell(Text(log.field1.isEmpty ? '' : log.field1, style: const TextStyle(fontSize: 11))),
                              DataCell(_buildValueChip(log.ph.toStringAsFixed(1), Colors.blue)),
                              DataCell(Text('${log.temperature.toStringAsFixed(1)}°C', style: const TextStyle(fontSize: 11))),
                              DataCell(_buildValueChip('N/A', Colors.green)),
                              DataCell(Text('N/A', style: const TextStyle(fontSize: 11))),
                              DataCell(_buildValueChip('N/A', Colors.indigo)),
                              DataCell(_buildValueChip('N/A', Colors.orange)),
                              DataCell(_buildModeChip(mode)),
                              DataCell(Text(log.userName ?? 'Alice P.', style: const TextStyle(fontSize: 11))),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Pagination
          if (totalPages > 1)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: _currentPage > 0 ? () => setState(() => _currentPage--) : null,
                    icon: const Icon(Icons.chevron_left, size: 20),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Page ${_currentPage + 1} of $totalPages',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _currentPage < totalPages - 1 ? () => setState(() => _currentPage++) : null,
                    icon: const Icon(Icons.chevron_right, size: 20),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildValueChip(String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        value,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildModeChip(String mode) {
    Color color = Colors.blue;
    if (mode.toLowerCase().contains('interval')) {
      color = Colors.blue;
    } else if (mode.toLowerCase().contains('manual')) {
      color: Colors.grey.shade700;
    } else {
      color = Colors.amber;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        mode,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }
}