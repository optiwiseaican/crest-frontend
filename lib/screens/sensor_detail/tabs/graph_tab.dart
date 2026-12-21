import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/log_entry.dart';
import '../../../services/api_client.dart';
import '../../../services/auth_service.dart';
import '../../../services/log_service.dart';
import '../../../utils/app_log.dart';
import '../../../utils/display_format.dart';
import '../widgets/ph_charts.dart';
import '../widgets/ui_kit.dart';

/// Graph of one sensor: the live trace, or the recorded logs of a period.
class GraphTab extends StatefulWidget {
  const GraphTab({super.key, required this.sensorId});

  final String sensorId;

  @override
  State<GraphTab> createState() => _GraphTabState();
}

class _GraphTabState extends State<GraphTab> with AutomaticKeepAliveClientMixin {
  bool _historical = false;
  Duration _window = const Duration(minutes: 1);

  late DateTimeRange _range;
  List<LogEntry> _logs = const [];
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  int _requestId = 0;

  bool get _canViewHistory => AuthService.can('view_historical_data');

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _range = DateTimeRange(start: today, end: today);
  }

  Future<void> _loadHistory() async {
    final request = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final logs = await LogService.getLogsByDateRange(
        _range.start,
        _range.end,
        sensorId: widget.sensorId,
      );
      if (!mounted || request != _requestId) return;
      setState(() {
        _logs = logs;
        _loading = false;
        _loaded = true;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _error = e.userMessage;
      });
    } catch (e) {
      AppLog.e('Loading graph history failed', e);
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _error = 'The recorded logs could not be loaded.';
      });
    }
  }

  void _setPreset(int days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _range = DateTimeRange(start: today.subtract(Duration(days: days - 1)), end: today);
    _loadHistory();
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
    await _loadHistory();
  }

  void _setHistorical(bool value) {
    if (value == _historical) return;
    setState(() => _historical = value);
    if (value && !_loaded && !_loading) _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(
      color: AppColors.surfaceVariant,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildToolbar(),
              const SizedBox(height: 6),
              Expanded(child: _historical ? _buildHistorical() : _buildLive()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar() {
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: const [
            ButtonSegment(value: false, label: Text('Live', style: TextStyle(fontSize: 12))),
            ButtonSegment(value: true, label: Text('Recorded', style: TextStyle(fontSize: 12))),
          ],
          selected: {_historical},
          onSelectionChanged: (s) => _setHistorical(s.first),
        ),
        if (!_historical)
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: 1, label: Text('1 min', style: TextStyle(fontSize: 12))),
              ButtonSegment(value: 5, label: Text('5 min', style: TextStyle(fontSize: 12))),
              ButtonSegment(value: 10, label: Text('10 min', style: TextStyle(fontSize: 12))),
            ],
            selected: {_window.inMinutes},
            onSelectionChanged: (s) => setState(() => _window = Duration(minutes: s.first)),
          )
        else if (_canViewHistory) ...[
          OutlinedButton(
            onPressed: _loading ? null : () => _setPreset(1),
            child: const Text('Today', style: TextStyle(fontSize: 12)),
          ),
          OutlinedButton(
            onPressed: _loading ? null : () => _setPreset(7),
            child: const Text('7 days', style: TextStyle(fontSize: 12)),
          ),
          OutlinedButton(
            onPressed: _loading ? null : () => _setPreset(30),
            child: const Text('30 days', style: TextStyle(fontSize: 12)),
          ),
          OutlinedButton.icon(
            onPressed: _loading ? null : _pickRange,
            icon: const Icon(Icons.date_range, size: 16),
            label: Text(
              '${DisplayFormat.date(_range.start)} - ${DisplayFormat.date(_range.end)}',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          if (_loaded && !_loading && _error == null)
            Text(
              '${_logs.length} log(s)',
              style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
            ),
        ],
      ],
    );
  }

  Widget _buildLive() => LivePhChart(sensorId: widget.sensorId, window: _window);

  Widget _buildHistorical() {
    if (!_canViewHistory) {
      return const InlineMessage(
        icon: Icons.lock_outline,
        message: 'Your role cannot view recorded data.',
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    if (_error != null) return InlineMessage.error(message: _error!, onRetry: _loadHistory);
    return LogHistoryChart(logs: _logs);
  }
}
