// new_measurement_tab.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'dart:math'; // Added for min function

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
  String _batchNumber = '';
  String _productName = '';
  String _plantCompany = '';

  bool _isManualMode = true;
  int _intervalSeconds = 60;
  Timer? _intervalTimer;
  bool _isIntervalLogging = false;

  List<LogEntry> _logs = [];
  bool _isLoadingLogs = false;
  final ScrollController _logsScrollController = ScrollController();

  final TextEditingController _intervalController = TextEditingController(text: '60');

  // --- PAGINATION VARIABLES ---
  int _currentPage = 0;
  final int _rowsPerPage = 7;

  @override
  void initState() {
    super.initState();
    _loadBatchInfo();
    _loadLogs();
  }

  @override
  void dispose() {
    _intervalTimer?.cancel();
    _intervalController.dispose();
    _logsScrollController.dispose();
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
          _currentPage = 0; // Reset to first page on load
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingLogs = false);
        _showError('Error loading logs: $e');
      }
    }
  }

  // --- PAGINATION LOGIC ---
  List<LogEntry> get _currentLogs {
    if (_logs.isEmpty) return [];
    final startIndex = _currentPage * _rowsPerPage;
    final endIndex = min(startIndex + _rowsPerPage, _logs.length);
    // Safety check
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
        );

        if (mounted) {
          final log = result['log'] as LogEntry;
          final printed = result['printed'] as bool;

          setState(() {
            _logs.insert(0, log);
            _currentPage = 0; // Go to first page to see new entry
          });

          // Animate scroll to top if needed, though pagination handles visibility usually
          if (_logsScrollController.hasClients) {
            _logsScrollController.jumpTo(0);
          }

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
          mode: 'Manual',
        );

        if (mounted) {
          setState(() {
            _logs.insert(0, log);
            _currentPage = 0; // Go to first page
          });
          if (_logsScrollController.hasClients) {
            _logsScrollController.jumpTo(0);
          }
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
      );

      if (mounted) {
        setState(() {
          _logs.insert(0, log);
          // Optional: Only force page 0 if user is currently looking at page 0
          if (_currentPage == 0) {
            _currentPage = 0;
          }
        });
      }
    } catch (e) {
      _showError('Error creating interval log: $e');
    }
  }

  void _startIntervalLogging() {
    if (_isIntervalLogging) return;

    final interval = int.tryParse(_intervalController.text);
    if (interval == null || interval <= 0) {
      _showError('Invalid interval. Please enter a positive number.');
      return;
    }
    setState(() => _intervalSeconds = interval);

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
          SizedBox(
            width: 300,
            child: Column(
              children: [
                _buildPHCard(),
                const SizedBox(height: 12),
                _buildAmbientSensorCard(),
                const SizedBox(height: 12),
                _buildVoltageCard(),
              ],
            ),
          ),
          const SizedBox(width: 12),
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

  Widget _buildPHCard() {
    final phString = widget.deviceData.pH;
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
              const Text('pH Level', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.teal.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.water_drop, size: 10, color: Colors.teal.shade700),
                    const SizedBox(width: 4),
                    Text('Live', style: TextStyle(fontSize: 9, color: Colors.teal.shade800, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                phString,
                style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.teal.shade700, height: 1.0),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('pH', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text('Acidity / Alkalinity Index', style: TextStyle(fontSize: 10, color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildVoltageCard() {
    final mvValue = widget.deviceData.voltageDisplay;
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
              const Text('Probe Potential', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.flash_on, size: 10, color: Colors.orange.shade800),
                    const SizedBox(width: 4),
                    Text('Live', style: TextStyle(fontSize: 9, color: Colors.orange.shade800, fontWeight: FontWeight.w600)),
                  ],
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
                style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.orange.shade800, height: 1.0),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('mV', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text('Raw Sensor Voltage', style: TextStyle(fontSize: 10, color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildAmbientSensorCard() {
    final tempValue = double.tryParse(widget.deviceData.temp) ?? 0.0;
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
              const Text('Ambient Temperature', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.green),
                ),
                child: const Text('Active', style: TextStyle(fontSize: 9, color: Colors.green, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                tempValue.toStringAsFixed(1),
                style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.blue.shade700, height: 1.0),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('°C', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildAmbientRow(Icons.thermostat, 'Temperature', '${tempValue.toStringAsFixed(1)} °C'),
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
          Expanded(child: Text(label, style: TextStyle(fontSize: 10, color: Colors.grey.shade600))),
          Text(value, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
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
              const Text('Log System', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              OutlinedButton(
                onPressed: _showSetupDialog,
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryColor,
                  side: const BorderSide(color: primaryColor, width: 1),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  minimumSize: const Size(0, 0),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Setup project', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 12),

          const Text('Logging Controls', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),

          Container(
            height: 36,
            decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(6)),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: ElevatedButton(
                      onPressed: () {
                        if (!_isManualMode) setState(() => _isManualMode = true);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isManualMode ? Colors.white : Colors.transparent,
                        foregroundColor: _isManualMode ? Colors.black87 : Colors.grey.shade600,
                        elevation: _isManualMode ? 1 : 0,
                        shadowColor: Colors.black12,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      ),
                      child: const Text('Manual Log', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: ElevatedButton(
                      onPressed: () {
                        if (_isManualMode) setState(() => _isManualMode = false);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: !_isManualMode ? Colors.white : Colors.transparent,
                        foregroundColor: !_isManualMode ? Colors.black87 : Colors.grey.shade600,
                        elevation: !_isManualMode ? 1 : 0,
                        shadowColor: Colors.black12,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                      ),
                      child: const Text('Interval Log', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          SizedBox(
            width: 300,
            child: _isManualMode
                ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isIntervalLogging ? null : () => _createManualLog(shouldPrint: false),
                        icon: const Icon(Icons.save, size: 16),
                        label: const Text('Save Log', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.grey.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isIntervalLogging ? null : () => _createManualLog(shouldPrint: true),
                        icon: const Icon(Icons.print, size: 16),
                        label: const Text('Save & Print', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      _isIntervalLogging ? Icons.circle : Icons.circle_outlined,
                      size: 10,
                      color: _isIntervalLogging ? Colors.green : Colors.grey.shade500,
                    ),
                    const SizedBox(width: 4),
                    Text('Logging Inactive', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Click "Save & Print" to record and print receipt', style: TextStyle(fontSize: 9, color: Colors.grey.shade500)),
              ],
            )
                : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                          labelStyle: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: Colors.grey.shade300)),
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
                      onPressed: _isIntervalLogging ? _stopIntervalLogging : _startIntervalLogging,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isIntervalLogging ? Colors.red : Colors.orange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        elevation: 0,
                      ),
                      child: Text(_isIntervalLogging ? 'Stop Logging' : 'Start Interval', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _isIntervalLogging ? Colors.orange.shade50 : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _isIntervalLogging ? Colors.orange.shade300 : Colors.transparent),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isIntervalLogging ? Icons.pending : Icons.radio_button_unchecked,
                        color: _isIntervalLogging ? Colors.orange.shade700 : Colors.grey.shade600,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isIntervalLogging
                            ? 'Logging Active - Interval: ${_intervalSeconds}s'
                            : 'Logging Inactive (Ready for interval)',
                        style: TextStyle(
                          fontSize: 10,
                          color: _isIntervalLogging ? Colors.orange.shade900 : Colors.grey.shade700,
                          fontWeight: _isIntervalLogging ? FontWeight.w600 : FontWeight.normal,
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
          // Table Header
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(10), topRight: Radius.circular(10)),
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Logs', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                if (_batchNumber.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade300),
                    ),
                    child: Text('Batch: $_batchNumber', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.blue.shade700)),
                  ),
              ],
            ),
          ),

          // Table Content with LayoutBuilder for full width
          Expanded(
            child: _isLoadingLogs
                ? const Center(child: CircularProgressIndicator())
                : _logs.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox, size: 48, color: Colors.grey.shade400),
                  const SizedBox(height: 12),
                  Text('No logs yet', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                  const SizedBox(height: 6),
                  Text('Click "Manual Log" or start interval logging', style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                ],
              ),
            )
                : LayoutBuilder(
              builder: (context, constraints) {
                return Scrollbar(
                  controller: _logsScrollController,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _logsScrollController,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minWidth: constraints.maxWidth),
                        child: DataTable(
                          columnSpacing: 20,
                          headingRowHeight: 36,
                          dataRowMinHeight: 32,
                          dataRowMaxHeight: 32,
                          headingRowColor: MaterialStateProperty.all(Colors.grey.shade50),
                          columns: const [
                            DataColumn(label: Text('ID', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                            DataColumn(label: Text('Timestamp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                            DataColumn(label: Text('Value', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                            DataColumn(label: Text('Temperature', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                            DataColumn(label: Text('Mode', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                            DataColumn(label: Text('User', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                          ],
                          rows: _currentLogs.map((log) {
                            final timestamp = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.parse(log.dateTime));
                            final mode = log.mode ?? 'Manual';
                            final userName = log.userName ?? 'Unknown User';

                            return DataRow(
                              cells: [
                                DataCell(Text(log.displayId, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600))),
                                DataCell(Text(timestamp, style: const TextStyle(fontSize: 10))),
                                DataCell(Text('${log.ph.toStringAsFixed(2)} pH', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600))),
                                DataCell(Text('${log.temperature.toStringAsFixed(1)} °C', style: const TextStyle(fontSize: 10))),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: _getLogModeColor(mode).withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(mode, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: _getLogModeColor(mode))),
                                  ),
                                ),
                                DataCell(Text(userName, style: const TextStyle(fontSize: 10))),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Pagination Footer
          if (_logs.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Text(
                    'Showing ${_currentPage * _rowsPerPage + 1}-${min((_currentPage + 1) * _rowsPerPage, _logs.length)} of ${_logs.length}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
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
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    iconSize: 20,
                    color: Colors.grey.shade700,
                    onPressed: ((_currentPage + 1) * _rowsPerPage < _logs.length) ? _nextPage : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}