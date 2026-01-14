import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:file_saver/file_saver.dart';

import '../../../config/constants.dart';
import '../../../models/log_entry.dart';
import '../../../services/auth_service.dart';

class DataLogTab extends StatefulWidget {
  final String sensorId; // NEW: Multi-sensor support

  const DataLogTab({Key? key, required this.sensorId}) : super(key: key);

  @override
  State<DataLogTab> createState() => _DataLogTabState();
}

class _DataLogTabState extends State<DataLogTab> {
  // Data
  List<LogEntry> _logs = [];
  List<LogEntry> _filteredLogs = [];
  bool _isLoading = false;

  // Pagination
  int _currentPage = 1;
  int _rowsPerPage = 10;
  int _totalLogs = 0;

  // Search and filter
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Set<int> _selectedRows = {};

  // Stats
  double _averageValue = 0.0;
  double _minValue = 0.0;
  double _maxValue = 0.0;
  String _userRole = '';
  bool _canExportData = false; // Permission flag

  @override
  void initState() {
    super.initState();
    _loadUserRole();
    _loadPermissions();
    _loadLogs();
  }

  Future<void> _loadUserRole() async {
    final user = await AuthService.getCurrentUser();
    if (user != null && mounted) {
      setState(() {
        _userRole = user['role'] ?? '';
      });
    }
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
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadLogs() async {
    setState(() => _isLoading = true);

    try {
      final token = await AuthService.getToken();
      if (token == null) {
        setState(() => _isLoading = false);
        return;
      }

      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/logs/all?sensor_id=${widget.sensorId}&limit=1000'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final logsList = (data['logs'] as List)
            .map((log) => LogEntry.fromJson(log))
            .toList();

        if (mounted) {
          setState(() {
            _logs = logsList;
            _applySearchFilter(); // Filter and update stats internally
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// REFINED SEARCH LOGIC
  void _applySearchFilter() {
    setState(() {
      if (_searchQuery.trim().isEmpty) {
        _filteredLogs = _logs;
      } else {
        final query = _searchQuery.toLowerCase().trim();
        _filteredLogs = _logs.where((log) {
          // Check ID (both raw int and formatted displayId)
          final matchesId = log.id.toString().contains(query) ||
              log.displayId.toLowerCase().contains(query);

          // Check Date (formatted timestamp)
          final timestamp = DateFormat('M/d/yyyy, h:mm:ss a')
              .format(DateTime.parse(log.dateTime)).toLowerCase();
          final matchesDate = timestamp.contains(query);

          // Check Mode, User, and Batch (field1)
          final matchesMode = (log.mode ?? 'Manual').toLowerCase().contains(query);
          final matchesUser = (log.userName ?? 'Unknown').toLowerCase().contains(query);
          final matchesBatch = log.field1.toLowerCase().contains(query);

          // Check Numeric Values (pH and Temp)
          final matchesPh = log.ph.toStringAsFixed(2).contains(query);
          final matchesTemp = log.temperature.toStringAsFixed(1).contains(query);

          return matchesId || matchesDate || matchesMode || matchesUser || matchesBatch || matchesPh || matchesTemp;
        }).toList();
      }
      _totalLogs = _filteredLogs.length;
      _currentPage = 1; // Reset to page 1 on new search
      _calculateStats();
    });
  }

  void _calculateStats() {
    if (_filteredLogs.isEmpty) {
      _averageValue = 0.0;
      _minValue = 0.0;
      _maxValue = 0.0;
      return;
    }

    final phValues = _filteredLogs.map((log) => log.ph).toList();
    _averageValue = phValues.reduce((a, b) => a + b) / phValues.length;
    _minValue = phValues.reduce((a, b) => a < b ? a : b);
    _maxValue = phValues.reduce((a, b) => a > b ? a : b);
  }

  List<LogEntry> _getPaginatedLogs() {
    final startIndex = (_currentPage - 1) * _rowsPerPage;
    final endIndex = startIndex + _rowsPerPage;

    if (startIndex >= _filteredLogs.length) return [];

    return _filteredLogs.sublist(
      startIndex,
      endIndex > _filteredLogs.length ? _filteredLogs.length : endIndex,
    );
  }

  int get _totalPages => _totalLogs == 0 ? 1 : (_totalLogs / _rowsPerPage).ceil();

  void _onSearchChanged(String query) {
    _searchQuery = query;
    _applySearchFilter();
  }

  // --- UI Build Methods ---

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _buildSearchBar(),
          const SizedBox(height: 16),
          Expanded(child: _buildDataTable()),
          const SizedBox(height: 16),
          _buildStatsCards(),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Expanded(
            child: OnscreenKeyboardTextFormField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search by ID, Batch, Date, User...',
                hintStyle: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                prefixIcon: Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _buildActionButton(Icons.filter_alt, 'Filter', () => _showFilterDialog()),
          const SizedBox(width: 8),
          _buildActionButton(
            Icons.download,
            _canExportData ? 'Export CSV' : 'Restricted',
            _canExportData ? () => _exportCSV() : null,
          ),
          const SizedBox(width: 8),
          _buildActionButton(
            Icons.picture_as_pdf,
            _canExportData ? 'Export PDF' : 'Restricted',
            _canExportData ? () => _exportPDF() : null,
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(IconData icon, String label, VoidCallback? onPressed) {
    final isDisabled = onPressed == null;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 13)),
      style: OutlinedButton.styleFrom(
        foregroundColor: isDisabled ? Colors.grey.shade500 : Colors.black87,
        side: BorderSide(color: isDisabled ? Colors.grey.shade200 : Colors.grey.shade300),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(0, 32),
      ),
    );
  }

  Widget _buildDataTable() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredLogs.isEmpty
                ? _buildEmptyState()
                : LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: constraints.maxWidth),
                      child: _buildTable(),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_filteredLogs.isNotEmpty) _buildPagination(),
        ],
      ),
    );
  }

  Widget _buildTable() {
    final paginatedLogs = _getPaginatedLogs();

    return DataTable(
      columnSpacing: 30,
      headingRowHeight: 50,
      dataRowHeight: 48,
      headingRowColor: MaterialStateProperty.all(Colors.grey.shade50),
      columns: [
        DataColumn(
          label: Checkbox(
            value: _selectedRows.isNotEmpty &&
                paginatedLogs.every((log) => _selectedRows.contains(log.id)),
            onChanged: (value) {
              setState(() {
                if (value == true) {
                  _selectedRows.addAll(paginatedLogs.map((log) => log.id!));
                } else {
                  for (var log in paginatedLogs) {
                    _selectedRows.remove(log.id);
                  }
                }
              });
            },
          ),
        ),
        const DataColumn(label: Text('ID', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
        const DataColumn(label: Text('Timestamp', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
        const DataColumn(label: Text('Batch', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
        const DataColumn(label: Text('Value', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
        const DataColumn(label: Text('Temperature', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
        const DataColumn(label: Text('Mode', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
        const DataColumn(label: Text('User', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
        const DataColumn(label: Text('Notes', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
      ],
      rows: paginatedLogs.map((log) {
        final isSelected = _selectedRows.contains(log.id);
        final timestamp = DateFormat('M/d/yyyy, h:mm:ss a').format(DateTime.parse(log.dateTime));

        return DataRow(
          selected: isSelected,
          cells: [
            DataCell(
              Checkbox(
                value: isSelected,
                onChanged: (value) {
                  setState(() {
                    if (value == true) {
                      _selectedRows.add(log.id!);
                    } else {
                      _selectedRows.remove(log.id);
                    }
                  });
                },
              ),
            ),
            DataCell(Text(log.displayId, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
            DataCell(Text(timestamp, style: const TextStyle(fontSize: 12))),
            DataCell(Text(log.field1.isNotEmpty ? log.field1 : '-', style: const TextStyle(fontSize: 12))),
            DataCell(Text(log.ph.toStringAsFixed(2), style: const TextStyle(fontSize: 12, color: Colors.blue, fontWeight: FontWeight.w800))),
            DataCell(Text('${log.temperature.toStringAsFixed(1)} °C', style: const TextStyle(fontSize: 12))),
            DataCell(_buildModeBadge(log.mode)),
            DataCell(Text(log.userName ?? 'Unknown', style: const TextStyle(fontSize: 12))),
            DataCell(Text(log.customField1.isNotEmpty ? log.customField1 : '-', style: TextStyle(fontSize: 12, color: Color(0xFF475569)))),
          ],
        );
      }).toList(),
    );
  }

  Widget _buildModeBadge(String? mode) {
    Color color = _getModeColor(mode);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        mode ?? 'Manual',
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w800),
      ),
    );
  }

  Color _getModeColor(String? mode) {
    switch (mode?.toLowerCase()) {
      case 'manual': return Colors.blue;
      case 'interval': return Colors.orange;
      case 'on stable': return Colors.green;
      default: return Colors.grey;
    }
  }

  Widget _buildPagination() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade200))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Showing ${(_currentPage - 1) * _rowsPerPage + 1} to ${(_currentPage * _rowsPerPage) > _totalLogs ? _totalLogs : _currentPage * _rowsPerPage} of $_totalLogs logs',
            style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
          ),
          Row(
            children: [
              TextButton(
                onPressed: _currentPage > 1 ? () => setState(() => _currentPage--) : null,
                child: Text('Previous', style: TextStyle(color: _currentPage > 1 ? Colors.blue : Colors.grey)),
              ),
              const SizedBox(width: 8),
              ..._buildPageButtons(),
              const SizedBox(width: 8),
              TextButton(
                onPressed: _currentPage < _totalPages ? () => setState(() => _currentPage++) : null,
                child: Text('Next', style: TextStyle(color: _currentPage < _totalPages ? Colors.blue : Colors.grey)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildPageButtons() {
    List<Widget> buttons = [];
    int startPage = (_currentPage - 2).clamp(1, _totalPages);
    int endPage = (startPage + 4).clamp(1, _totalPages);

    // Adjust start if end is at the limit
    if (endPage - startPage < 4) startPage = (endPage - 4).clamp(1, _totalPages);

    for (int i = startPage; i <= endPage; i++) {
      buttons.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SizedBox(
            width: 36,
            height: 36,
            child: ElevatedButton(
              onPressed: () => setState(() => _currentPage = i),
              style: ElevatedButton.styleFrom(
                backgroundColor: i == _currentPage ? Colors.blue : Colors.white,
                foregroundColor: i == _currentPage ? Colors.white : Colors.black87,
                padding: EdgeInsets.zero,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                  side: BorderSide(color: i == _currentPage ? Colors.blue : Colors.grey.shade300),
                ),
              ),
              child: Text(i.toString(), style: const TextStyle(fontSize: 12)),
            ),
          ),
        ),
      );
    }
    return buttons;
  }

  Widget _buildStatsCards() {
    return Row(
      children: [
        Expanded(child: _buildStatCard('Total Logs', _totalLogs.toString(), Colors.blue)),
        const SizedBox(width: 16),
        Expanded(child: _buildStatCard('Average Value', _averageValue.toStringAsFixed(2), Colors.blue)),
        const SizedBox(width: 16),
        Expanded(child: _buildStatCard('Min Value', _minValue.toStringAsFixed(2), Colors.green)),
        const SizedBox(width: 16),
        Expanded(child: _buildStatCard('Max Value', _maxValue.toStringAsFixed(2), Colors.orange)),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off, size: 48, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text('No results found', style: TextStyle(fontSize: 16, color: Color(0xFF475569))),
        ],
      ),
    );
  }

  void _showFilterDialog() {
    // TODO: Implement filter dialog
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Filter functionality coming soon')),
    );
  }

  Future<void> _exportCSV() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Not authenticated'), backgroundColor: Colors.red),
          );
        }
        return;
      }

      // Show loading indicator
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Generating CSV export...')),
        );
      }

      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/logs/export?sensor_id=${widget.sensorId}'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final csvContent = data['csv'] as String;
        final count = data['count'] as int;

        // Create download for web platform
        _downloadFile(csvContent, 'logs_${widget.sensorId}_${DateTime.now().millisecondsSinceEpoch}.csv', 'text/csv');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✅ Exported $count logs successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Export failed'), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _exportPDF() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Not authenticated'), backgroundColor: Colors.red),
          );
        }
        return;
      }

      // Show loading indicator
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Generating PDF export...')),
        );
      }

      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/logs/export-pdf?sensor_id=${widget.sensorId}'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        // Save PDF file
        final bytes = Uint8List.fromList(response.bodyBytes);
        await FileSaver.instance.saveFile(
          name: 'logs_${widget.sensorId}_${DateTime.now().millisecondsSinceEpoch}',
          bytes: bytes,
          ext: 'pdf',
          mimeType: MimeType.pdf,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ PDF exported successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('PDF export failed'), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // Helper function to download files (works on web, desktop, and mobile)
  Future<void> _downloadFile(String content, String filename, String mimeType) async {
    try {
      final bytes = Uint8List.fromList(utf8.encode(content));
      await FileSaver.instance.saveFile(
        name: filename.replaceAll('.csv', ''), // Remove extension, FileSaver adds it
        bytes: bytes,
        ext: 'csv',
        mimeType: MimeType.csv,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Download failed: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}