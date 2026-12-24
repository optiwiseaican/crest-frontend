import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../models/device_data.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/log_service.dart';
import '../../state/device_store.dart';
import '../../state/reading_history.dart';
import '../../utils/app_log.dart';
import '../../utils/file_export.dart';
import '../sensor_detail/widgets/logging_controls_card.dart';
import '../sensor_detail/widgets/ph_charts.dart';
import '../sensor_detail/widgets/session_log_table.dart';
import '../sensor_detail/widgets/ui_kit.dart';

/// Live graph, logging and this session's logs for ONE selected sensor.
///
/// The sensor chosen at the top drives everything on the page: the chart, the
/// logging controls, the table and the export.
class GraphAndLogPage extends StatefulWidget {
  const GraphAndLogPage({super.key});

  @override
  State<GraphAndLogPage> createState() => _GraphAndLogPageState();
}

class _GraphAndLogPageState extends State<GraphAndLogPage> {
  String? _sensorId;
  List<String> _sensorIds = const [];
  Duration _window = const Duration(minutes: 1);
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    ReadingHistory.I.ensureRunning();
    _sensorIds = _sortedIds();
    _sensorId = DeviceStore.I.selectedOrFirstSensorId;
    DeviceStore.I.sensors.addListener(_onSensorsChanged);
  }

  @override
  void dispose() {
    DeviceStore.I.sensors.removeListener(_onSensorsChanged);
    super.dispose();
  }

  static List<String> _sortedIds() => DeviceStore.I.getSensorIds().toList()..sort();

  /// Rebuilds the page only when the SET of sensors changes, not per frame.
  void _onSensorsChanged() {
    final ids = _sortedIds();
    final same = ids.length == _sensorIds.length &&
        List.generate(ids.length, (i) => ids[i] == _sensorIds[i]).every((e) => e);
    if (same) return;
    if (!mounted) return;
    setState(() {
      _sensorIds = ids;
      if (_sensorId == null || !ids.contains(_sensorId)) {
        _sensorId = ids.isEmpty ? null : ids.first;
      }
    });
  }

  String _label(String id) {
    final name = DeviceStore.I.getSensor(id)?.friendlyName?.trim();
    return (name == null || name.isEmpty || name == id) ? id : '$name ($id)';
  }

  /// CSV of the session table of the selected sensor, produced by the server.
  Future<void> _export() async {
    final sensorId = _sensorId;
    if (sensorId == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final response =
          await LogService.exportLogs(format: 'csv', sensorId: sensorId, temporaryOnly: true);
      final path = await FileExport.save(
        name: FileExport.stampedName('session_logs_$sensorId'),
        bytes: response.bodyBytes,
        ext: 'csv',
        mimeType: MimeType.csv,
      );
      if (mounted) AppSnack.success(context, 'Session logs of $sensorId saved to $path');
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (e) {
      AppLog.e('Session log export failed', e);
      if (mounted) AppSnack.error(context, 'The export failed.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sensorId = _sensorId;
    return ColoredBox(
      color: AppColors.surfaceVariant,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildToolbar(sensorId),
            const SizedBox(height: 8),
            Expanded(
              child: sensorId == null
                  ? const InlineMessage(
                      icon: Icons.sensors_off,
                      message: 'No sensor is reporting data yet.',
                    )
                  : _buildContent(sensorId),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(String? sensorId) {
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          'Graph & Log',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textDark),
        ),
        if (_sensorIds.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: sensorId,
                isDense: true,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textDark),
                items: [
                  for (final id in _sensorIds)
                    DropdownMenuItem(value: id, child: Text(_label(id))),
                ],
                onChanged: (value) {
                  if (value != null && value != _sensorId) setState(() => _sensorId = value);
                },
              ),
            ),
          ),
        if (sensorId != null)
          ValueListenableBuilder<DeviceData?>(
            valueListenable: DeviceStore.I.sensorListenable(sensorId),
            builder: (_, data, __) => _LiveSummary(data: data),
          ),
        if (sensorId != null && AuthService.can('export_data'))
          OutlinedButton.icon(
            onPressed: _exporting ? null : _export,
            icon: const Icon(Icons.download_outlined, size: 16),
            label: Text(
              _exporting ? 'Exporting...' : 'Export session CSV',
              style: const TextStyle(fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _buildContent(String sensorId) {
    final chart = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Live pH - $sensorId',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
              SegmentedButton<int>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: 1, label: Text('1 min', style: TextStyle(fontSize: 11))),
                  ButtonSegment(value: 5, label: Text('5 min', style: TextStyle(fontSize: 11))),
                  ButtonSegment(value: 10, label: Text('10 min', style: TextStyle(fontSize: 11))),
                ],
                selected: {_window.inMinutes},
                onSelectionChanged: (s) => setState(() => _window = Duration(minutes: s.first)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: LivePhChart(key: ValueKey(sensorId), sensorId: sensorId, window: _window),
          ),
        ],
      ),
    );
    final logging = LoggingControlsCard(sensorId: sensorId);
    final table = SessionLogTable(sensorId: sensorId, title: 'Session logs - $sensorId');

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return ListView(
            children: [
              SizedBox(height: 280, child: chart),
              const SizedBox(height: 10),
              logging,
              const SizedBox(height: 10),
              SizedBox(height: 300, child: table),
            ],
          );
        }
        final tall = constraints.maxHeight >= 470;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 5, child: chart),
            const SizedBox(width: 10),
            Expanded(
              flex: 4,
              child: tall
                  ? Column(
                      children: [logging, const SizedBox(height: 10), Expanded(child: table)],
                    )
                  : ListView(
                      children: [
                        logging,
                        const SizedBox(height: 10),
                        SizedBox(height: 280, child: table),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Current reading of the selected sensor; text states are shown as text.
class _LiveSummary extends StatelessWidget {
  const _LiveSummary({required this.data});

  final DeviceData? data;

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null) return const StatusChip(label: 'No data', color: AppColors.textMedium);
    if (d.isOffline) return const StatusChip(label: 'Offline', color: AppColors.error);
    final ph = d.phValue;
    final String phText;
    if (ph != null) {
      phText = 'pH ${ph.toStringAsFixed(2)}';
    } else {
      switch (d.pH) {
        case 'CAL':
          phText = 'Calibrating';
        case 'NOT_CAL':
          phText = 'Not calibrated';
        default:
          phText = 'No valid pH';
      }
    }
    final temp = d.tempValue;
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(phText, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        if (temp != null)
          Text(
            '${temp.toStringAsFixed(1)} °C${d.tempIsFallback ? ' (not measured)' : ''}',
            style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
          ),
        if (ph != null)
          StatusChip(
            label: d.isStable ? 'Stable' : 'Settling',
            color: d.isStable ? AppColors.success : AppColors.warning,
          ),
      ],
    );
  }
}
