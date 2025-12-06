// data_log_tab.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;

import '../../../config/constants.dart';
import '../../../models/log_entry.dart';
import '../../../services/auth_service.dart';

class DataLogTab extends StatefulWidget {
  const DataLogTab({Key? key}) : super(key: key);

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

  @override
  void initState() {
    super.initState();
    _loadLogs();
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
        Uri.parse('${AppConstants.baseUrl}/api/logs/all?limit=1000'),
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
            _totalLogs = logsList.length;
            _applySearchFilter();
            _calculateStats();
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    } catch (e) {
      print('Error loading logs: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _applySearchFilter() {
    if (_searchQuery.isEmpty) {
      _filteredLogs = _logs;
    } else {
      _filteredLogs = _logs.where((log) {
        final searchLower = _searchQuery.toLowerCase();
        return log.dateTime.toLowerCase().contains(searchLower) ||
            log.ph.toString().contains(searchLower) ||
            log.temperature.toString().contains(searchLower) ||
            (log.mode?.toLowerCase().contains(searchLower) ?? false) ||
            (log.userName?.toLowerCase().contains(searchLower) ?? false);
      }).toList();
    }
    _totalLogs = _filteredLogs.length;
    _currentPage = 1; // Reset to first page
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

  int get _totalPages => (_totalLogs / _rowsPerPage).ceil();

  void _onSearchChanged(String query) {
    setState(() {
      _searchQuery = query;
      _applySearchFilter();
      _calculateStats();
    });
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Filter Logs'),
        content: const Text('Filter options coming soon'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCSV() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('CSV export functionality coming soon'),
        backgroundColor: Colors.blue,
      ),
    );
  }

  Future<void> _exportPDF() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('PDF export functionality coming soon'),
        backgroundColor: Colors.blue,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Search and action bar
          _buildSearchBar(),
          const SizedBox(height: 16),

          // Data table
          Expanded(
            child: _buildDataTable(),
          ),

          const SizedBox(height: 16),

          // Stats cards
          _buildStatsCards(),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      // Reduced padding: horizontal 12, vertical 6 (was all 12)
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          // Search field
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              style: const TextStyle(fontSize: 13), // Slightly smaller font
              decoration: InputDecoration(
                hintText: 'Search logs...',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade400,
                ),
                // Reduced icon size
                prefixIcon: Icon(Icons.search, size: 18, color: Colors.grey.shade400),
                border: InputBorder.none,
                isDense: true, // IMPORTANT: Makes the text field more compact
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),

          const SizedBox(width: 16),

          // Filter button
          OutlinedButton.icon(
            onPressed: _showFilterDialog,
            icon: const Icon(Icons.filter_alt, size: 16), // Smaller icon
            label: const Text('Filter', style: TextStyle(fontSize: 13)), // Smaller text
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.black87,
              side: BorderSide(color: Colors.grey.shade300),
              // Reduced button padding
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 32), // Forces smaller height
            ),
          ),

          const SizedBox(width: 8),

          // Export CSV button
          OutlinedButton.icon(
            onPressed: _exportCSV,
            icon: const Icon(Icons.download, size: 16),
            label: const Text('Export CSV', style: TextStyle(fontSize: 13)),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.black87,
              side: BorderSide(color: Colors.grey.shade300),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 32),
            ),
          ),

          const SizedBox(width: 8),

          // Export PDF button
          OutlinedButton.icon(
            onPressed: _exportPDF,
            icon: const Icon(Icons.picture_as_pdf, size: 16),
            label: const Text('Export PDF', style: TextStyle(fontSize: 13)),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.black87,
              side: BorderSide(color: Colors.grey.shade300),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 32),
            ),
          ),
        ],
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
          // Table content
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

          // Pagination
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
      dataRowMinHeight: 48,
      dataRowMaxHeight: 48,
      headingRowColor: MaterialStateProperty.all(Colors.grey.shade50),
      columns: [
        DataColumn(
          label: Checkbox(
            value: _selectedRows.length == paginatedLogs.length && paginatedLogs.isNotEmpty,
            onChanged: (value) {
              setState(() {
                if (value == true) {
                  _selectedRows = paginatedLogs.map((log) => log.id!).toSet();
                } else {
                  _selectedRows.clear();
                }
              });
            },
          ),
        ),
        const DataColumn(label: Text('ID', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),

        const DataColumn(
          label: Text(
            'Timestamp',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        const DataColumn(
          label: Text(
            'Batch:',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        const DataColumn(
          label: Text(
            'Value',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        const DataColumn(
          label: Text(
            'Temperature',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        const DataColumn(
          label: Text(
            'Mode',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        const DataColumn(
          label: Text(
            'User',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        const DataColumn(
          label: Text(
            'Notes',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ],
      rows: paginatedLogs.map((log) {
        final isSelected = _selectedRows.contains(log.id);
        final timestamp = DateFormat('M/d/yyyy, h:mm:ss a')
            .format(DateTime.parse(log.dateTime));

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
            DataCell(Text(log.displayId, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),

            DataCell(
              Text(
                timestamp,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            DataCell(
              Text(
                log.field1.isNotEmpty ? log.field1 : '-',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            DataCell(
              Text(
                log.ph.toStringAsFixed(2),
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.blue,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            DataCell(
              Text(
                '${log.temperature.toStringAsFixed(1)} °C',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            DataCell(
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _getModeColor(log.mode).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  log.mode ?? 'Manual',
                  style: TextStyle(
                    fontSize: 11,
                    color: _getModeColor(log.mode),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            DataCell(
              Text(
                log.userName ?? 'Unknown',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            DataCell(
              Text(
                log.customField1.isNotEmpty ? log.customField1 : '-',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ),
          ],
        );
      }).toList(),
    );
  }

  Color _getModeColor(String? mode) {
    if (mode == null) return Colors.grey;
    switch (mode.toLowerCase()) {
      case 'manual':
        return Colors.blue;
      case 'interval':
        return Colors.orange;
      case 'on stable':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'No logs found',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty
                ? 'Try adjusting your search'
                : 'Start logging data to see entries here',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  Widget _buildPagination() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Showing info
          Text(
            'Showing ${(_currentPage - 1) * _rowsPerPage + 1} to ${(_currentPage * _rowsPerPage) > _totalLogs ? _totalLogs : _currentPage * _rowsPerPage} of $_totalLogs logs',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),

          // Page buttons
          Row(
            children: [
              // Previous button
              TextButton(
                onPressed: _currentPage > 1
                    ? () => setState(() => _currentPage--)
                    : null,
                child: Text(
                  'Previous',
                  style: TextStyle(
                    color: _currentPage > 1 ? Colors.blue : Colors.grey,
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // Page numbers
              ..._buildPageButtons(),

              const SizedBox(width: 8),

              // Next button
              TextButton(
                onPressed: _currentPage < _totalPages
                    ? () => setState(() => _currentPage++)
                    : null,
                child: Text(
                  'Next',
                  style: TextStyle(
                    color: _currentPage < _totalPages ? Colors.blue : Colors.grey,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildPageButtons() {
    List<Widget> buttons = [];
    int startPage = _currentPage - 2 > 0 ? _currentPage - 2 : 1;
    int endPage = startPage + 4 > _totalPages ? _totalPages : startPage + 4;

    for (int i = startPage; i <= endPage; i++) {
      buttons.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ElevatedButton(
            onPressed: () => setState(() => _currentPage = i),
            style: ElevatedButton.styleFrom(
              backgroundColor: i == _currentPage ? Colors.blue : Colors.white,
              foregroundColor: i == _currentPage ? Colors.white : Colors.black87,
              minimumSize: const Size(40, 40),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: i == _currentPage ? Colors.blue : Colors.grey.shade300,
                ),
              ),
              elevation: 0,
            ),
            child: Text(
              i.toString(),
              style: const TextStyle(fontWeight: FontWeight.w600),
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
        Expanded(
          child: _buildStatCard(
            'Total Logs',
            _totalLogs.toString(),
            Colors.blue,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatCard(
            'Average Value',
            _averageValue.toStringAsFixed(2),
            Colors.blue,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatCard(
            'Min Value',
            _minValue.toStringAsFixed(2),
            Colors.green,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatCard(
            'Max Value',
            _maxValue.toStringAsFixed(2),
            Colors.orange,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}