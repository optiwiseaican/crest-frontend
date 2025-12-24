import 'dart:async';
import 'package:flutter/material.dart';

import '../../../services/api_service.dart';
import '../../../services/websocket_service_new.dart';

class DataLogTab extends StatefulWidget {
  final String sensorId;

  const DataLogTab({
    Key? key,
    required this.sensorId,
  }) : super(key: key);

  @override
  State<DataLogTab> createState() => _DataLogTabState();
}

class _DataLogTabState extends State<DataLogTab> {
  List<Map<String, dynamic>> logs = [];
  bool isLoading = false;
  bool isSaving = false;

  // Current sensor readings
  double currentPh = 0.0;
  double currentTemp = 0.0;

  // Form controllers
  final _field1Controller = TextEditingController();
  final _field2Controller = TextEditingController();
  final _field3Controller = TextEditingController();
  final _customField1Controller = TextEditingController();
  final _customField2Controller = TextEditingController();

  // Pagination
  int _currentPage = 0;
  final int _itemsPerPage = 50;
  int _totalLogs = 0;

  StreamSubscription? _wsSubscription;

  @override
  void initState() {
    super.initState();
    _loadLogs();
    _connectWebSocket();
  }

  @override
  void dispose() {
    _field1Controller.dispose();
    _field2Controller.dispose();
    _field3Controller.dispose();
    _customField1Controller.dispose();
    _customField2Controller.dispose();
    _wsSubscription?.cancel();
    super.dispose();
  }

  void _connectWebSocket() {
    _wsSubscription = WebSocketService().stream.listen((data) {
      if (data['sensors'] != null) {
        final sensorsData = data['sensors'] as Map<String, dynamic>;

        if (sensorsData.containsKey(widget.sensorId)) {
          final sensorData = sensorsData[widget.sensorId];

          if (mounted) {
            setState(() {
              currentPh = double.tryParse(sensorData['pH'] ?? '0') ?? 0.0;
              currentTemp = double.tryParse(sensorData['temp'] ?? '0') ?? 0.0;
            });
          }
        }
      }
    });
  }

  Future<void> _loadLogs() async {
    setState(() => isLoading = true);

    try {
      final response = await ApiService.getLogs(
        sensorId: widget.sensorId,
        limit: _itemsPerPage,
        offset: _currentPage * _itemsPerPage,
      );

      setState(() {
        logs = List<Map<String, dynamic>>.from(response['logs'] ?? []);
        _totalLogs = response['count'] ?? 0;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
      _showError('Failed to load logs: $e');
    }
  }

  Future<void> _saveLog({required bool print}) async {
    if (currentPh == 0.0) {
      _showError('No sensor data available. Please ensure sensor is connected.');
      return;
    }

    setState(() => isSaving = true);

    try {
      if (print) {
        await ApiService.createLogAndPrint(
          ph: currentPh,
          temperature: currentTemp,
          field1: _field1Controller.text,
          field2: _field2Controller.text,
          field3: _field3Controller.text,
          customField1: _customField1Controller.text,
          customField2: _customField2Controller.text,
          sensorId: widget.sensorId,
        );
        _showSuccess('Log saved and printed');
      } else {
        await ApiService.createLog(
          ph: currentPh,
          temperature: currentTemp,
          field1: _field1Controller.text,
          field2: _field2Controller.text,
          field3: _field3Controller.text,
          customField1: _customField1Controller.text,
          customField2: _customField2Controller.text,
          sensorId: widget.sensorId,
        );
        _showSuccess('Log saved');
      }

      _clearFields();
      await _loadLogs();
    } catch (e) {
      _showError('Failed to save log: $e');
    } finally {
      setState(() => isSaving = false);
    }
  }

  Future<void> _exportLogs() async {
    try {
      final response = await ApiService.exportLogs(
        temporary: false,
        sensorId: widget.sensorId,
      );

      _showSuccess('Exported ${response['count']} logs');
      // In a real implementation, you would save the CSV to file
    } catch (e) {
      _showError('Failed to export logs: $e');
    }
  }

  Future<void> _clearTemporaryLogs() async {
    final confirmed = await _showConfirmDialog(
      'Clear Temporary Logs',
      'Are you sure you want to clear all temporary logs for this sensor?',
    );

    if (!confirmed) return;

    try {
      await ApiService.clearTemporaryLogs(sensorId: widget.sensorId);
      _showSuccess('Temporary logs cleared');
      await _loadLogs();
    } catch (e) {
      _showError('Failed to clear logs: $e');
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
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  void _clearFields() {
    _field1Controller.clear();
    _field2Controller.clear();
    _field3Controller.clear();
    _customField1Controller.clear();
    _customField2Controller.clear();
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

  void _nextPage() {
    if ((_currentPage + 1) * _itemsPerPage < _totalLogs) {
      setState(() {
        _currentPage++;
      });
      _loadLogs();
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      setState(() {
        _currentPage--;
      });
      _loadLogs();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: _buildLogForm(),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 3,
                  child: _buildLogsList(),
                ),
              ],
            ),
          ),
        ],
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
              'Data Logging',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Sensor: ${widget.sensorId}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _exportLogs,
              icon: const Icon(Icons.download, size: 16),
              label: const Text('Export'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.blue,
                side: const BorderSide(color: Colors.blue),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _clearTemporaryLogs,
              icon: const Icon(Icons.delete_outline, size: 16),
              label: const Text('Clear Temp'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLogForm() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Create New Log',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 20),
            _buildCurrentReadingsCard(),
            const SizedBox(height: 20),
            _buildTextField('Project Name', _field1Controller, Icons.folder_outlined),
            const SizedBox(height: 12),
            _buildTextField('Sample ID', _field2Controller, Icons.science_outlined),
            const SizedBox(height: 12),
            _buildTextField('Batch Number', _field3Controller, Icons.numbers),
            const SizedBox(height: 12),
            _buildTextField('Custom Field 1', _customField1Controller, Icons.edit_outlined),
            const SizedBox(height: 12),
            _buildTextField('Custom Field 2', _customField2Controller, Icons.edit_outlined),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: isSaving ? null : () => _saveLog(print: false),
                    icon: isSaving
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                        : const Icon(Icons.save, size: 18),
                    label: Text(isSaving ? 'Saving...' : 'Save'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      backgroundColor: Colors.blue,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: isSaving ? null : () => _saveLog(print: true),
                    icon: isSaving
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                        : const Icon(Icons.print, size: 18),
                    label: Text(isSaving ? 'Printing...' : 'Print'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _clearFields,
                icon: const Icon(Icons.clear, size: 18),
                label: const Text('Clear Form'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentReadingsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blue.shade50, Colors.blue.shade100],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sensors, color: Colors.blue.shade700, size: 20),
              const SizedBox(width: 8),
              Text(
                'Current Readings',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.blue.shade900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Column(
                children: [
                  Text(
                    'pH',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    currentPh.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade700,
                    ),
                  ),
                ],
              ),
              Container(
                width: 1,
                height: 40,
                color: Colors.blue.shade300,
              ),
              Column(
                children: [
                  Text(
                    'Temperature',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${currentTemp.toStringAsFixed(1)}°C',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller, IconData icon) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
    );
  }

  Widget _buildLogsList() {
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Recent Logs',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Total: $_totalLogs logs',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: _loadLogs,
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : logs.isEmpty
                ? _buildEmptyState()
                : _buildLogsTable(),
          ),
          if (logs.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildPagination(),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.description_outlined, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'No logs yet',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create your first log to get started',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogsTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          columnSpacing: 20,
          headingRowHeight: 50,
          dataRowHeight: 60,
          headingRowColor: MaterialStateProperty.all(Colors.grey.shade100),
          border: TableBorder.all(color: Colors.grey.shade200, width: 1),
          columns: const [
            DataColumn(
              label: Text(
                'Date/Time',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'pH',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Temp (°C)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Project',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Sample ID',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Batch',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'User',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
          rows: logs.map((log) {
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    log['date_time']?.substring(0, 16).replaceAll('T', ' ') ?? '--',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      log['ph']?.toStringAsFixed(2) ?? '--',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    log['temperature']?.toStringAsFixed(1) ?? '--',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                DataCell(
                  Text(
                    log['field1'] ?? '--',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                DataCell(
                  Text(
                    log['field2'] ?? '--',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                DataCell(
                  Text(
                    log['field3'] ?? '--',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                DataCell(
                  Text(
                    log['user_name'] ?? '--',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildPagination() {
    final totalPages = (_totalLogs / _itemsPerPage).ceil();

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Page ${_currentPage + 1} of $totalPages',
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey.shade600,
          ),
        ),
        Row(
          children: [
            IconButton(
              onPressed: _currentPage > 0 ? _previousPage : null,
              icon: const Icon(Icons.chevron_left),
              tooltip: 'Previous Page',
            ),
            IconButton(
              onPressed: (_currentPage + 1) * _itemsPerPage < _totalLogs ? _nextPage : null,
              icon: const Icon(Icons.chevron_right),
              tooltip: 'Next Page',
            ),
          ],
        ),
      ],
    );
  }
}