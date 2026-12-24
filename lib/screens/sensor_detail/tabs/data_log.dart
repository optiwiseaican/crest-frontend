import 'dart:convert';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/log_entry.dart';
import '../../../services/api_client.dart';
import '../../../services/auth_service.dart';
import '../../../services/interval_logger.dart';
import '../../../services/log_service.dart';
import '../../../utils/app_log.dart';
import '../../../utils/display_format.dart';
import '../../../utils/file_export.dart';
import '../widgets/log_detail_dialog.dart';
import '../widgets/ui_kit.dart';

/// Pure helpers of the data-log table (unit tested).
class DataLogFilter {
  const DataLogFilter._();

  /// Rows whose id, batch, product, plant, mode, user or values contain [query].
  static List<LogEntry> apply(List<LogEntry> logs, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return logs;
    bool has(String? text) => text != null && text.toLowerCase().contains(q);
    return [
      for (final log in logs)
        if (has(log.displayId) ||
            has(log.recordId) ||
            has(log.field1) ||
            has(log.field2) ||
            has(log.field3) ||
            has(log.mode) ||
            has(log.userName) ||
            has(log.formattedPh) ||
            has(log.formattedDate))
          log
    ];
  }

  /// Total page count for [total] rows; at least 1.
  static int pageCount(int total, int pageSize) =>
      total <= 0 ? 1 : ((total - 1) ~/ pageSize) + 1;

  /// "Showing 51-100 of 1234" / "No logs".
  static String rangeLabel({required int offset, required int shown, required int total}) {
    if (total <= 0 || shown <= 0) return 'No logs';
    return 'Showing ${offset + 1}-${offset + shown} of $total';
  }
}

/// The permanent log of one sensor.
///
/// * Without a date range the server pages the rows; the total is the server's.
/// * With a date range all rows of the period are loaded and paged here.
/// * The search box filters the rows that are loaded, and says so.
class DataLogTab extends StatefulWidget {
  const DataLogTab({super.key, required this.sensorId});

  final String sensorId;

  @override
  State<DataLogTab> createState() => _DataLogTabState();
}

class _DataLogTabState extends State<DataLogTab> with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 50;

  /// The backend returns at most this many rows for a date range.
  static const int _rangeLimit = 10000;

  final TextEditingController _search = TextEditingController();

  /// Rows of the current server page, or all rows of the date range.
  List<LogEntry> _loaded = const [];
  int _serverTotal = 0;
  int _page = 0;
  DateTimeRange? _range;
  bool _loading = true;
  String? _error;
  String? _exporting;
  int _requestId = 0;
  bool _stale = false;

  bool get _canView => AuthService.can('view_historical_data');
  bool get _canExport => AuthService.can('export_data');

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    LogEvents.revision.addListener(_onLogsChanged);
    _load();
  }

  @override
  void dispose() {
    LogEvents.revision.removeListener(_onLogsChanged);
    _search.dispose();
    super.dispose();
  }

  /// New logs were recorded: offer a refresh instead of reloading under the
  /// reader's finger.
  void _onLogsChanged() {
    if (mounted && !_stale) setState(() => _stale = true);
  }

  Future<void> _load() async {
    if (!_canView) {
      setState(() => _loading = false);
      return;
    }
    final request = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      List<LogEntry> logs;
      int total;
      final range = _range;
      if (range == null) {
        final page = await LogService.getLogsPage(
          sensorId: widget.sensorId,
          limit: _pageSize,
          offset: _page * _pageSize,
        );
        logs = page['logs'] as List<LogEntry>;
        total = page['total'] as int;
      } else {
        logs = await LogService.getLogsByDateRange(range.start, range.end,
            sensorId: widget.sensorId);
        total = logs.length;
      }
      if (!mounted || request != _requestId) return;
      setState(() {
        _loaded = logs;
        _serverTotal = total;
        _loading = false;
        _stale = false;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _error = e.userMessage;
      });
    } catch (e) {
      AppLog.e('Loading data log failed', e);
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _error = 'The logs could not be loaded.';
      });
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    _range = picked;
    _page = 0;
    await _load();
  }

  void _clearRange() {
    _range = null;
    _page = 0;
    _load();
  }

  void _goTo(int page) {
    setState(() => _page = page);
    // With a date range everything is already loaded.
    if (_range == null) _load();
  }

  List<LogEntry> get _filtered => DataLogFilter.apply(_loaded, _search.text);

  bool get _filterActive => _range != null || _search.text.trim().isNotEmpty;

  /// CSV of exactly what the current filter selects; without a filter, the
  /// server's CSV of every log of this sensor.
  Future<void> _exportCsv() async {
    if (_exporting != null) return;
    setState(() => _exporting = 'csv');
    try {
      final List<int> bytes;
      final String description;
      if (_filterActive) {
        final rows = _filtered;
        if (rows.isEmpty) {
          throw const FileExportException('The current filter matches no rows.');
        }
        final csv = FileExport.csv(
          const [
            'ID', 'Date', 'Time', 'Sensor', 'pH', 'Temperature (C)', 'Temperature measured',
            'Batch', 'Product', 'Plant', 'Mode', 'User',
          ],
          [
            for (final log in rows)
              [
                log.displayId, log.formattedDate, log.formattedTime, log.sensorId ?? '',
                log.formattedPh, log.formattedTemp, log.tempIsFallback ? 'no' : 'yes',
                log.field1, log.field2, log.field3, log.mode, log.userName ?? '',
              ]
          ],
        );
        bytes = utf8.encode(csv);
        description = '${rows.length} filtered row(s)';
      } else {
        final response = await LogService.exportLogs(format: 'csv', sensorId: widget.sensorId);
        bytes = response.bodyBytes;
        description = 'all logs of ${widget.sensorId}';
      }
      final path = await FileExport.save(
        name: FileExport.stampedName('logs_${widget.sensorId}'),
        bytes: bytes,
        ext: 'csv',
        mimeType: MimeType.csv,
      );
      if (mounted) AppSnack.success(context, 'Exported $description to $path');
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (e) {
      AppLog.e('CSV export failed', e);
      if (mounted) AppSnack.error(context, 'The export failed.');
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  /// The server's PDF report always covers every log of the sensor.
  /// Re-hashes every permanent record on the instrument and shows the verdict.
  Future<void> _verifyRecords() async {
    if (_exporting != null) return;
    setState(() => _exporting = 'verify');
    try {
      final result = await LogService.verifyRecords();
      if (mounted) await showLogVerificationDialog(context, result);
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  Future<void> _exportPdf() async {
    if (_exporting != null) return;
    setState(() => _exporting = 'pdf');
    try {
      final response = await LogService.exportLogs(format: 'pdf', sensorId: widget.sensorId);
      final path = await FileExport.save(
        name: FileExport.stampedName('logs_${widget.sensorId}'),
        bytes: response.bodyBytes,
        ext: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (mounted) {
        AppSnack.success(context, 'Exported all logs of ${widget.sensorId} to $path');
      }
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (e) {
      AppLog.e('PDF export failed', e);
      if (mounted) AppSnack.error(context, 'The export failed.');
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!_canView) {
      return const InlineMessage(
        icon: Icons.lock_outline,
        message: 'Your role cannot view recorded data.',
      );
    }

    final filtered = _filtered;
    final searching = _search.text.trim().isNotEmpty;
    final ranged = _range != null;

    // Rows on screen, and the numbers for the footer.
    final List<LogEntry> visible;
    final int pages;
    final String footer;
    if (ranged) {
      pages = DataLogFilter.pageCount(filtered.length, _pageSize);
      final page = _page.clamp(0, pages - 1);
      final start = page * _pageSize;
      final end = (start + _pageSize).clamp(0, filtered.length);
      visible = filtered.sublist(start.clamp(0, filtered.length), end);
      footer = '${DataLogFilter.rangeLabel(offset: start, shown: visible.length, total: filtered.length)}'
          '${searching ? ' matching (of $_serverTotal in the period)' : ' in the period'}'
          '${_serverTotal >= _rangeLimit ? ' - limited to the first $_rangeLimit' : ''}';
    } else {
      pages = DataLogFilter.pageCount(_serverTotal, _pageSize);
      visible = filtered;
      footer = searching
          ? '${filtered.length} match(es) on this page of ${_loaded.length} rows - $_serverTotal logs in total'
          : DataLogFilter.rangeLabel(
              offset: _page * _pageSize, shown: _loaded.length, total: _serverTotal);
    }
    final page = _page.clamp(0, pages - 1);

    return ColoredBox(
      color: AppColors.surfaceVariant,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildToolbar(searching: searching, ranged: ranged),
            if (_stale)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, size: 16, color: AppColors.info),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text('New logs were recorded.',
                          style: TextStyle(fontSize: 12, color: AppColors.textMedium)),
                    ),
                    TextButton(onPressed: _load, child: const Text('Refresh')),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    Expanded(child: _buildTable(visible, searching: searching, ranged: ranged)),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              footer,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontSize: 11, color: AppColors.textMedium),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: (page > 0 && !_loading) ? () => _goTo(page - 1) : null,
                            icon: const Icon(Icons.chevron_left, size: 20),
                          ),
                          Text('${page + 1} / $pages', style: const TextStyle(fontSize: 11)),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed:
                                (page + 1 < pages && !_loading) ? () => _goTo(page + 1) : null,
                            icon: const Icon(Icons.chevron_right, size: 20),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar({required bool searching, required bool ranged}) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 220,
          child: KioskTextField(
            controller: _search,
            hint: ranged ? 'Filter the period' : 'Filter this page',
            icon: Icons.search,
            maxLength: 60,
            onChanged: (_) => setState(() => _page = ranged ? 0 : _page),
            suffix: searching
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () => setState(() {
                      _search.clear();
                      if (ranged) _page = 0;
                    }),
                  )
                : null,
          ),
        ),
        OutlinedButton.icon(
          onPressed: _loading ? null : _pickRange,
          icon: const Icon(Icons.date_range, size: 16),
          label: Text(
            _range == null
                ? 'All dates'
                : '${DisplayFormat.date(_range!.start)} - ${DisplayFormat.date(_range!.end)}',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        if (ranged)
          IconButton(
            tooltip: 'Clear date range',
            visualDensity: VisualDensity.compact,
            onPressed: _loading ? null : _clearRange,
            icon: const Icon(Icons.close, size: 18),
          ),
        IconButton(
          tooltip: 'Refresh',
          visualDensity: VisualDensity.compact,
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh, size: 18),
        ),
        if (_canExport) ...[
          OutlinedButton.icon(
            onPressed: _exporting != null ? null : _exportCsv,
            icon: const Icon(Icons.table_view_outlined, size: 16),
            label: Text(
              _exporting == 'csv'
                  ? 'Exporting...'
                  : (_filterActive ? 'CSV (filtered rows)' : 'CSV (all logs)'),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _exporting != null ? null : _exportPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: Text(
              _exporting == 'pdf' ? 'Exporting...' : 'PDF (all logs)',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _exporting != null ? null : _verifyRecords,
            icon: const Icon(Icons.verified_outlined, size: 16),
            label: Text(
              _exporting == 'verify' ? 'Verifying...' : 'Verify records',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTable(List<LogEntry> rows, {required bool searching, required bool ranged}) {
    if (_loading) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    if (_error != null) return InlineMessage.error(message: _error!, onRetry: _load);
    if (rows.isEmpty) {
      return InlineMessage(
        message: searching
            ? (ranged
                ? 'No log in this period matches the filter.'
                : 'No row on this page matches the filter. The filter only looks at the '
                    'rows that are loaded; pick a date range to search a whole period.')
            : (ranged
                ? 'No logs were recorded in this period.'
                : 'No logs have been recorded for this sensor.'),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        List<(int, String)> cells(LogEntry? log) => [
              (3, log == null ? 'ID' : log.displayId),
              if (wide) (6, log == null ? 'Record ID' : DisplayFormat.text(log.recordId)),
              (4, log == null ? 'Date / time' : '${log.formattedDate} ${log.formattedTime}'),
              (2, log == null ? 'pH' : log.formattedPh),
              (
                3,
                log == null
                    ? 'Temp'
                    : '${log.formattedTemp} °C${log.tempIsFallback ? '*' : ''}'
              ),
              (3, log == null ? 'Batch' : DisplayFormat.text(log.field1)),
              if (wide) (3, log == null ? 'Product' : DisplayFormat.text(log.field2)),
              (2, log == null ? 'Mode' : DisplayFormat.text(log.mode)),
              (3, log == null ? 'User' : DisplayFormat.text(log.userName)),
            ];
        Widget line(List<(int, String)> values, {bool header = false}) => Container(
              color: header ? AppColors.surfaceVariant : null,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  for (final (flex, text) in values)
                    Expanded(
                      flex: flex,
                      child: Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: header ? FontWeight.w800 : FontWeight.w500,
                          color: header ? AppColors.textMedium : AppColors.textDark,
                        ),
                      ),
                    ),
                ],
              ),
            );
        final anyFallback = rows.any((log) => log.tempIsFallback);
        return Column(
          children: [
            line(cells(null), header: true),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                // Tap a row for everything stored with the record.
                itemBuilder: (_, i) => InkWell(
                  onTap: () => showLogDetailDialog(context, rows[i]),
                  child: line(cells(rows[i])),
                ),
              ),
            ),
            if (anyFallback)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '* temperature was not measured (instrument default)',
                    style: TextStyle(fontSize: 10, color: AppColors.textMedium),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
