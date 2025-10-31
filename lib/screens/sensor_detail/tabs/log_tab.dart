import 'dart:async';
import 'package:flutter/material.dart';

import '../../../models/log_entry.dart';
import '../../../services/log_service.dart';
import '../../../state/device_store.dart';

class LogTab extends StatefulWidget {
  const LogTab({super.key});

  @override
  State<LogTab> createState() => _LogTabState();
}

class _LogTabState extends State<LogTab> {
  Map<String, LogFieldConfig> _fieldConfig = {};
  final Map<String, TextEditingController> _valueControllers = {};
  final Map<String, TextEditingController> _labelControllers = {};
  final TextEditingController _intervalController = TextEditingController(text: '0.1');
  double _logInterval = 0.1;
  Timer? _autoLogTimer;
  bool _isAutoLogging = false;
  bool _logOnStable = false;
  bool _logOnButton = false;
  List<LogEntry> _temporaryLogs = [];
  bool _isLoading = false;
  final ScrollController _scrollController = ScrollController();
  final ScrollController _horizontalScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadConfig();
    _loadLogs();
  }

  @override
  void dispose() {
    _autoLogTimer?.cancel();
    _valueControllers.values.forEach((c) => c.dispose());
    _labelControllers.values.forEach((c) => c.dispose());
    _intervalController.dispose();
    _scrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    final config = await LogService.loadFieldConfig();
    final interval = await LogService.loadLogInterval();

    setState(() {
      _fieldConfig = config;
      _logInterval = interval;
      _intervalController.text = interval.toString();
    });

    _fieldConfig.forEach((key, config) {
      _valueControllers[key] = TextEditingController(text: config.value);
      _labelControllers[key] = TextEditingController(text: config.label);
    });
  }

  Future<void> _saveConfig() async {
    _fieldConfig.forEach((key, _) {
      _fieldConfig[key] = LogFieldConfig(
        label: _labelControllers[key]?.text ?? '',
        value: _valueControllers[key]?.text ?? '',
      );
    });
    await LogService.saveFieldConfig(_fieldConfig);
  }

  Future<void> _loadLogs() async {
    setState(() => _isLoading = true);
    try {
      final logs = await LogService.getTemporaryLogs();
      if (mounted) {
        setState(() {
          _temporaryLogs = logs;
          _isLoading = false;
        });
        print('📊 Loaded ${logs.length} logs');
      }
    } catch (e) {
      print('❌ Error loading logs: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading logs: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _logSingleEntry() async {
    await _saveConfig();
    final deviceData = DeviceStore.I.device.value;

    print('📝 Creating log entry: pH=${deviceData.ph}, Temp=${deviceData.temperature}');

    try {
      final log = await LogService.createLog(
        ph: deviceData.ph,
        temperature: deviceData.temperature,
        field1: _valueControllers['field1']?.text ?? '',
        field2: _valueControllers['field2']?.text ?? '',
        field3: _valueControllers['field3']?.text ?? '',
        customField1: _valueControllers['customField1']?.text ?? '',
        customField2: _valueControllers['customField2']?.text ?? '',
      );

      print('✅ Log created successfully: ${log.id}');

      if (mounted) {
        setState(() => _temporaryLogs.insert(0, log));
        if (_scrollController.hasClients) {
          _scrollController.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Log entry created'), backgroundColor: Colors.green, duration: Duration(seconds: 1)),
        );
      }
    } catch (e) {
      print('❌ Error creating log: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error creating log: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _startAutoLogging() {
    if (_isAutoLogging) return;
    final interval = double.tryParse(_intervalController.text) ?? 0.1;
    if (interval <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid interval'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() {
      _isAutoLogging = true;
      _logInterval = interval;
    });
    LogService.saveLogInterval(interval);
    _autoLogTimer = Timer.periodic(Duration(milliseconds: (interval * 1000).toInt()), (_) => _logSingleEntry());
    print('▶️ Auto-logging started with interval: ${interval}s');
  }

  void _stopAutoLogging() {
    _autoLogTimer?.cancel();
    _autoLogTimer = null;
    setState(() => _isAutoLogging = false);
    print('⏹️ Auto-logging stopped');
  }

  Future<void> _clearLogs() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Temporary Logs'),
        content: const Text('Are you sure you want to clear all temporary logs? This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await LogService.clearTemporaryLogs();
        setState(() => _temporaryLogs.clear());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Temporary logs cleared'), backgroundColor: Colors.green),
          );
        }
        print('🗑️ Temporary logs cleared');
      } catch (e) {
        print('❌ Error clearing logs: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error clearing logs: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top section with inputs and buttons
        Container(
          padding: const EdgeInsets.all(16),
          color: Colors.white,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // pH Display (Left)
              ValueListenableBuilder(
                valueListenable: DeviceStore.I.device,
                builder: (context, deviceData, _) {
                  return Container(
                    width: 120,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.red,
                          Colors.orange,
                          Colors.yellow,
                          Colors.green,
                          Colors.blue,
                          Colors.indigo,
                          Colors.purple,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'pH',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          deviceData.ph.toStringAsFixed(2),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 16),
              // Field inputs
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    _buildFieldRow('field1'),
                    const SizedBox(height: 12),
                    _buildFieldRow('field2'),
                    const SizedBox(height: 12),
                    _buildFieldRow('field3'),
                    const SizedBox(height: 12),
                    _buildFieldRow('customField1'),
                    const SizedBox(height: 12),
                    _buildFieldRow('customField2'),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Action Buttons
              Column(
                children: [
                  SizedBox(
                    width: 120,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _logSingleEntry,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Log', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: 120,
                    height: 42,
                    child: ElevatedButton(
                      onPressed: () {},
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Export', style: TextStyle(fontSize: 14)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: 120,
                    height: 42,
                    child: ElevatedButton(
                      onPressed: () {},
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Print PDF', style: TextStyle(fontSize: 14)),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              // Controls
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Clear Logs
                    SizedBox(
                      height: 38,
                      child: ElevatedButton(
                        onPressed: _clearLogs,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        child: const Text('Clear Logs', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Log On Stable
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Log On Stable:', style: TextStyle(fontSize: 13)),
                        Switch(
                          value: _logOnStable,
                          onChanged: (val) => setState(() => _logOnStable = val),
                          activeColor: Colors.green,
                        ),
                      ],
                    ),
                    // Log on Button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Log on Button:', style: TextStyle(fontSize: 13)),
                        Switch(
                          value: _logOnButton,
                          onChanged: (val) => setState(() => _logOnButton = val),
                          activeColor: Colors.green,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Log at Interval
                    const Text('Log at Interval:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 36,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: TextField(
                              controller: _intervalController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                                suffixText: 's',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 36,
                          child: ElevatedButton.icon(
                            onPressed: _isAutoLogging ? _stopAutoLogging : _startAutoLogging,
                            icon: Icon(_isAutoLogging ? Icons.stop : Icons.play_arrow, size: 18),
                            label: Text(_isAutoLogging ? 'Stop' : 'Start', style: const TextStyle(fontSize: 13)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_isAutoLogging) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          _temporaryLogs.length.toString(),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.green),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        // Table
        Expanded(
          child: Container(
            color: Colors.grey.shade50,
            child: Column(
              children: [
                // Header
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    border: Border(bottom: BorderSide(color: Colors.grey.shade300, width: 2)),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    controller: _horizontalScrollController,
                    child: Row(
                      children: [
                        _buildTableHeader('S.No.', 80),
                        _buildTableHeader('Date', 110),
                        _buildTableHeader('Time', 100),
                        _buildTableHeader('pH', 90),
                        _buildTableHeader('Temp', 90),
                        _buildTableHeader(_fieldConfig['field1']?.label ?? 'Product', 140, showEdit: true),
                        _buildTableHeader(_fieldConfig['field2']?.label ?? 'Batch No', 140, showEdit: true),
                        _buildTableHeader(_fieldConfig['field3']?.label ?? 'Batch No', 140, showEdit: true),
                        _buildTableHeader(_fieldConfig['customField1']?.label ?? '', 140, showEdit: true),
                        _buildTableHeader(_fieldConfig['customField2']?.label ?? '', 140, showEdit: true),
                      ],
                    ),
                  ),
                ),
                // Body
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _temporaryLogs.isEmpty
                      ? const Center(
                    child: Text(
                      'No logs yet. Click "Log" to create an entry.',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  )
                      : ListView.builder(
                    controller: _scrollController,
                    itemCount: _temporaryLogs.length,
                    itemBuilder: (context, index) {
                      final log = _temporaryLogs[index];
                      return Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: index.isEven ? Colors.white : Colors.grey.shade50,
                          border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildTableCell((index + 1).toString(), 80),
                              _buildTableCell(log.formattedDate, 110),
                              _buildTableCell(log.formattedTime, 100),
                              _buildTableCell(log.formattedPh, 90),
                              _buildTableCell(log.formattedTemp, 90),
                              _buildTableCell(log.field1, 140),
                              _buildTableCell(log.field2, 140),
                              _buildTableCell(log.field3, 140),
                              _buildTableCell(log.customField1, 140),
                              _buildTableCell(log.customField2, 140),
                            ],
                          ),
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
    );
  }

  Widget _buildFieldRow(String key) {
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: TextField(
            controller: _labelControllers[key],
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              isDense: true,
            ),
            onChanged: (_) => _saveConfig(),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _valueControllers[key],
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              isDense: true,
              suffixIcon: Icon(Icons.edit, size: 16, color: Colors.grey.shade600),
            ),
            onChanged: (_) => _saveConfig(),
          ),
        ),
      ],
    );
  }

  Widget _buildTableHeader(String text, double width, {bool showEdit = false}) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (showEdit) Icon(Icons.edit, size: 16, color: Colors.grey.shade600),
        ],
      ),
    );
  }

  Widget _buildTableCell(String text, double width) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: const TextStyle(fontSize: 13),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}