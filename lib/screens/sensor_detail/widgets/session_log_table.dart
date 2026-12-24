import 'dart:async';

import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/log_entry.dart';
import '../../../services/api_client.dart';
import '../../../services/auth_service.dart';
import '../../../services/interval_logger.dart';
import '../../../services/log_service.dart';
import '../../../utils/app_log.dart';
import '../../../utils/display_format.dart';
import 'log_detail_dialog.dart';
import 'ui_kit.dart';

/// The on-screen ("session") log table, paged by the server.
///
/// With a [sensorId] it lists that sensor only; with null it lists every
/// sensor and shows a Sensor column. It reloads itself when a log is recorded
/// anywhere in the app.
class SessionLogTable extends StatefulWidget {
  const SessionLogTable({
    super.key,
    required this.sensorId,
    this.title = 'Recent logs',
    this.pageSize = 8,
  });

  final String? sensorId;
  final String title;
  final int pageSize;

  @override
  State<SessionLogTable> createState() => _SessionLogTableState();
}

class _SessionLogTableState extends State<SessionLogTable> {
  List<LogEntry> _logs = const [];
  int _total = 0;
  int _page = 0;
  bool _loading = true;
  bool _clearing = false;
  String? _error;
  int _requestId = 0;
  Timer? _reloadTimer;

  bool get _canView => AuthService.can('view_historical_data');
  bool get _canClear => AuthService.canAny(const ['create_manual_logs', 'delete_logs']);

  @override
  void initState() {
    super.initState();
    LogEvents.revision.addListener(_onLogsChanged);
    _load();
  }

  @override
  void didUpdateWidget(SessionLogTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sensorId != widget.sensorId || oldWidget.pageSize != widget.pageSize) {
      _page = 0;
      _load();
    }
  }

  @override
  void dispose() {
    LogEvents.revision.removeListener(_onLogsChanged);
    _reloadTimer?.cancel();
    super.dispose();
  }

  /// Several logs in quick succession (1 s interval logging) cause one reload.
  void _onLogsChanged() {
    if (_reloadTimer?.isActive ?? false) return;
    _reloadTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) _load(silent: true);
    });
  }

  Future<void> _load({bool silent = false}) async {
    if (!_canView) {
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }
    final request = ++_requestId;
    if (!silent) setState(() => _loading = true);
    try {
      final page = await LogService.getTemporaryLogsPage(
        sensorId: widget.sensorId,
        limit: widget.pageSize,
        offset: _page * widget.pageSize,
      );
      if (!mounted || request != _requestId) return;
      final logs = page['logs'] as List<LogEntry>;
      final total = page['total'] as int;
      // The page may have emptied (table cleared elsewhere): go back to the start.
      if (logs.isEmpty && _page > 0) {
        _page = 0;
        unawaited(_load(silent: silent));
        return;
      }
      setState(() {
        _logs = logs;
        _total = total;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _error = e.userMessage;
      });
    } catch (e) {
      AppLog.e('Loading session logs failed', e);
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _error = 'The logs could not be loaded.';
      });
    }
  }

  Future<void> _clear() async {
    if (_clearing) return;
    final scope = widget.sensorId == null ? 'all sensors' : widget.sensorId!;
    final ok = await confirmDialog(
      context,
      title: 'Clear this table?',
      message: 'The on-screen list for $scope will be emptied. '
          'The permanent records in Data Log are kept.'
          '${AuthService.can('delete_logs') ? '' : ' Only your own rows are cleared.'}',
      confirmLabel: 'Clear',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _clearing = true);
    try {
      await LogService.clearTemporaryLogs(sensorId: widget.sensorId);
      LogEvents.notifyChanged();
      if (!mounted) return;
      _page = 0;
      await _load();
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (e) {
      AppLog.e('Clearing session logs failed', e);
      if (mounted) AppSnack.error(context, 'The table could not be cleared.');
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  void _goTo(int page) {
    setState(() => _page = page);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final pages = _total == 0 ? 1 : ((_total - 1) ~/ widget.pageSize) + 1;
    final first = _total == 0 ? 0 : _page * widget.pageSize + 1;
    final last = _page * widget.pageSize + _logs.length;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            child: Row(
              children: [
                const Icon(Icons.history, size: 18, color: AppColors.textMedium),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh, size: 18),
                ),
                if (_canClear)
                  IconButton(
                    tooltip: 'Clear table',
                    visualDensity: VisualDensity.compact,
                    onPressed: (_clearing || _total == 0) ? null : _clear,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildBody()),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _total == 0 ? 'No rows' : '$first-$last of $_total',
                    style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: (_page > 0 && !_loading) ? () => _goTo(_page - 1) : null,
                  icon: const Icon(Icons.chevron_left, size: 20),
                ),
                Text('${_page + 1} / $pages', style: const TextStyle(fontSize: 11)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: (_page + 1 < pages && !_loading) ? () => _goTo(_page + 1) : null,
                  icon: const Icon(Icons.chevron_right, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (!_canView) {
      return const InlineMessage(
        icon: Icons.lock_outline,
        message: 'Your role cannot view recorded logs.',
      );
    }
    if (_loading && _logs.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_error != null) {
      return InlineMessage.error(message: _error!, onRetry: _load);
    }
    if (_logs.isEmpty) {
      return const InlineMessage(message: 'No logs recorded in this session yet.');
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final showSensor = widget.sensorId == null;
        final wide = constraints.maxWidth >= 430;
        return Column(
          children: [
            _LogRow(
              header: true,
              cells: _cells(null, showSensor: showSensor, wide: wide),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                itemCount: _logs.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                // Tap a row for everything stored with the record.
                itemBuilder: (_, i) => InkWell(
                  onTap: () => showLogDetailDialog(context, _logs[i]),
                  child: _LogRow(
                    cells: _cells(_logs[i], showSensor: showSensor, wide: wide),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// (flex, text) pairs of one row; a null [log] gives the header row.
  List<(int, String)> _cells(LogEntry? log, {required bool showSensor, required bool wide}) {
    final temp = log == null
        ? 'Temp'
        : '${log.formattedTemp} °C${log.tempIsFallback ? '*' : ''}';
    return [
      (4, log == null ? 'Time' : '${log.formattedDate}\n${log.formattedTime}'),
      if (showSensor) (3, log == null ? 'Sensor' : DisplayFormat.text(log.sensorId)),
      (2, log == null ? 'pH' : log.formattedPh),
      (3, temp),
      if (wide) (3, log == null ? 'Batch' : DisplayFormat.text(log.field1)),
      (3, log == null ? 'Mode' : DisplayFormat.text(log.mode)),
      if (wide) (3, log == null ? 'User' : DisplayFormat.text(log.userName)),
    ];
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.cells, this.header = false});

  final List<(int, String)> cells;
  final bool header;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: header ? AppColors.surfaceVariant : null,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          for (final (flex, text) in cells)
            Expanded(
              flex: flex,
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: header ? FontWeight.w800 : FontWeight.w600,
                  color: header ? AppColors.textMedium : AppColors.textDark,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
