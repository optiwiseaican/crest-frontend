import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../services/api_client.dart';
import '../../../services/api_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/calibration_history_service.dart';
import '../../../services/records_service.dart';
import '../../../utils/app_log.dart';
import '../../../utils/display_format.dart';
import '../../../utils/file_export.dart';
import '../../../utils/json_parse.dart';
import '../../../widgets/esign_dialog.dart';
import '../../../widgets/reason_dialog.dart';
import '../../../widgets/reauth_dialog.dart';
import '../widgets/ui_kit.dart';
import 'calibration_controller.dart';

/// Colour of a slope quality name as sent by the instrument.
Color slopeStatusColor(String? status) {
  switch (status?.toLowerCase()) {
    case 'excellent':
      return AppColors.success;
    case 'good':
      return AppColors.accent;
    case 'poor':
      return AppColors.error;
    default:
      return AppColors.textMedium;
  }
}

/// Colour of an acceptance verdict: PASS green, FAIL red, none grey.
Color calibrationResultColor(String? result) {
  switch (result?.toUpperCase()) {
    case 'PASS':
      return AppColors.success;
    case 'FAIL':
      return AppColors.error;
    default:
      return AppColors.textMedium;
  }
}

/// The pills of one record: Result, review stage, Invalidated, Imported.
class CalibrationRecordPills extends StatelessWidget {
  const CalibrationRecordPills({super.key, required this.calibration});

  final CalibrationData calibration;

  @override
  Widget build(BuildContext context) {
    final cal = calibration;
    final label = cal.resultLabel;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Tooltip(
          message: 'Acceptance result',
          child: StatusChip(
            label: label,
            color: calibrationResultColor(label),
            icon: label == 'PASS'
                ? Icons.check_circle_outline
                : (label == 'FAIL' ? Icons.cancel_outlined : null),
          ),
        ),
        if (cal.reviewStage != null)
          Tooltip(
            message: 'Review stage',
            child: SignatureStagePill(stage: cal.reviewStage, label: cal.reviewStageLabel),
          ),
        if (cal.invalidated)
          const StatusChip(label: 'Invalidated', color: AppColors.error, icon: Icons.block),
        if (cal.recordStatus == 'imported')
          const StatusChip(label: 'Imported', color: AppColors.textMedium),
      ],
    );
  }
}

/// Asks for the reason, confirms the password when the backend wants it and
/// takes [cal] out of use. Returns true when the record was invalidated,
/// false when the backend refused (the message is shown here) and null when
/// the user cancelled.
Future<bool?> invalidateCalibrationRecord(BuildContext context, CalibrationData cal) async {
  final reason = await ReasonDialog.show(
    context,
    title: 'Invalidate Calibration',
    message: 'Record ${cal.calibrationId} of ${DisplayFormat.dateTime(cal.performedAt)} will be '
        'taken out of use and the sensor falls back to its previous accepted calibration. '
        'The record itself is kept. Explain why it is invalid.',
    confirmLabel: 'Invalidate',
  );
  if (reason == null || !context.mounted) return null;
  final id = cal.calibrationId.isEmpty ? cal.id.toString() : cal.calibrationId;
  try {
    await Reauth.run(
      context,
      () => CalibrationHistoryService.invalidateCalibration(id, reason),
    );
    if (context.mounted) AppSnack.success(context, 'Calibration invalidated.');
    return true;
  } on ReauthCancelled {
    return null;
  } on ApiException catch (e) {
    if (context.mounted) AppSnack.error(context, e.userMessage);
    return false;
  } catch (e) {
    AppLog.e('Invalidating calibration failed', e);
    if (context.mounted) AppSnack.error(context, 'The record could not be invalidated.');
    return false;
  }
}

/// Stored calibrations of the sensor: view, sign, print, export, invalidate.
/// Calibration records are permanent - there is no delete.
class CalibrationHistoryPanel extends StatefulWidget {
  const CalibrationHistoryPanel({super.key, required this.controller});

  final CalibrationController controller;

  @override
  State<CalibrationHistoryPanel> createState() => _CalibrationHistoryPanelState();
}

class _CalibrationHistoryPanelState extends State<CalibrationHistoryPanel> {
  bool _exporting = false;
  final Set<int> _working = <int>{};

  CalibrationController get _c => widget.controller;

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final response =
          await ApiService.exportCalibrationHistory(format: 'csv', sensorId: _c.sensorId);
      final path = await FileExport.save(
        name: FileExport.stampedName('calibrations_${_c.sensorId}'),
        bytes: response.bodyBytes,
        ext: 'csv',
        mimeType: MimeType.csv,
      );
      if (mounted) AppSnack.success(context, 'Calibration history saved to $path');
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (e) {
      AppLog.e('Calibration export failed', e);
      if (mounted) AppSnack.error(context, 'The export failed.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _print(CalibrationData cal) async {
    if (_working.contains(cal.id)) return;
    setState(() => _working.add(cal.id));
    final (printed, message) = await _c.printCalibration(cal.calibrationId);
    if (!mounted) return;
    setState(() => _working.remove(cal.id));
    if (printed) {
      AppSnack.success(context, message);
    } else {
      AppSnack.error(context, message);
    }
  }

  Future<void> _invalidate(CalibrationData cal) async {
    if (_working.contains(cal.id)) return;
    setState(() => _working.add(cal.id));
    final done = await invalidateCalibrationRecord(context, cal);
    // Also after a refusal: "already invalidated" means the list is stale.
    if (done != null) await _c.refreshRecords();
    if (mounted) setState(() => _working.remove(cal.id));
  }

  void _showDetails(CalibrationData cal) {
    showDialog<void>(
      context: context,
      builder: (_) => CalibrationDetailDialog(calibration: cal, controller: _c),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canExport = AuthService.can('export_data');
    final canPrint = AuthService.can('print_reports');
    final canInvalidate = AuthService.can('delete_logs');

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            child: Row(
              children: [
                const Icon(Icons.history, size: 18, color: AppColors.textMedium),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Calibration history',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                  onPressed: _c.historyLoading ? null : _c.refreshRecords,
                  icon: const Icon(Icons.refresh, size: 18),
                ),
                if (canExport)
                  IconButton(
                    tooltip: 'Export CSV',
                    visualDensity: VisualDensity.compact,
                    onPressed: (_exporting || _c.history.isEmpty) ? null : _export,
                    icon: const Icon(Icons.download_outlined, size: 18),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _body(canPrint: canPrint, canInvalidate: canInvalidate)),
        ],
      ),
    );
  }

  Widget _body({required bool canPrint, required bool canInvalidate}) {
    if (_c.historyLoading && _c.history.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_c.historyError != null) {
      return InlineMessage.error(message: _c.historyError!, onRetry: _c.loadHistory);
    }
    if (_c.history.isEmpty) {
      return const InlineMessage(message: 'No calibration has been stored for this sensor.');
    }
    return ListView.separated(
      itemCount: _c.history.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final cal = _c.history[i];
        final working = _working.contains(cal.id);
        return InkWell(
          onTap: () => _showDetails(cal),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        DisplayFormat.dateTime(cal.performedAt),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cal.invalidated ? AppColors.textMedium : AppColors.textDark,
                          decoration: cal.invalidated ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${cal.mode.isEmpty ? '--' : cal.mode} - slope '
                        '${DisplayFormat.number(cal.slopeAverage, digits: 1)} %'
                        '${cal.performedBy == null ? '' : ' - ${cal.performedBy}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                      ),
                      const SizedBox(height: 4),
                      CalibrationRecordPills(calibration: cal),
                    ],
                  ),
                ),
                if (canPrint)
                  IconButton(
                    tooltip: 'Print',
                    visualDensity: VisualDensity.compact,
                    onPressed: working ? null : () => _print(cal),
                    icon: const Icon(Icons.print_outlined, size: 18),
                  ),
                if (canInvalidate && !cal.invalidated)
                  IconButton(
                    tooltip: 'Invalidate',
                    visualDensity: VisualDensity.compact,
                    onPressed: working ? null : () => _invalidate(cal),
                    icon: const Icon(Icons.block, size: 18, color: AppColors.error),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One record in full: read fresh from the instrument, with its verdict, the
/// acceptance profile it was judged against, the points and the electronic
/// signatures. Users with `delete_logs` can invalidate it from here.
class CalibrationDetailDialog extends StatefulWidget {
  const CalibrationDetailDialog({super.key, required this.calibration, this.controller});

  /// The record as listed; shown until the fresh copy arrived.
  final CalibrationData calibration;

  /// Refreshed after a signature or an invalidation, when given.
  final CalibrationController? controller;

  @override
  State<CalibrationDetailDialog> createState() => _CalibrationDetailDialogState();
}

class _CalibrationDetailDialogState extends State<CalibrationDetailDialog> {
  late CalibrationData _cal = widget.calibration;
  bool _loading = false;
  bool _working = false;
  bool _reporting = false;
  String? _loadError;

  /// The id the backend finds the record by.
  String get _id => widget.calibration.calibrationId.isEmpty
      ? widget.calibration.id.toString()
      : widget.calibration.calibrationId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final fresh = await CalibrationHistoryService.getCalibration(_id);
      if (!mounted) return;
      setState(() {
        _cal = fresh;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.userMessage;
      });
    } catch (e) {
      AppLog.e('Loading calibration record failed', e);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'The record could not be refreshed.';
      });
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait<void>([
      _load(),
      if (widget.controller != null) widget.controller!.refreshRecords(),
    ]);
  }

  Future<void> _invalidate() async {
    if (_working) return;
    setState(() => _working = true);
    final done = await invalidateCalibrationRecord(context, _cal);
    if (!mounted) return;
    if (done != null) await _refreshAll();
    if (mounted) setState(() => _working = false);
  }

  /// The signed PDF report of this record. Every generation is also kept
  /// in the file manager as a new version.
  Future<void> _generateReport() async {
    if (_working) return;
    setState(() {
      _working = true;
      _reporting = true;
    });
    try {
      final response = await FileService.calibrationReport(_id);
      final reportId = response.headers['x-report-id'];
      final fileId = response.headers['x-file-id'];
      final path = await FileExport.save(
        name: reportId == null || reportId.isEmpty
            ? FileExport.stampedName('calibration_report_$_id')
            : 'calibration_report_$reportId',
        bytes: response.bodyBytes,
        ext: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (!mounted) return;
      AppSnack.success(
        context,
        'Report ${reportId ?? ''} saved to $path. A copy is stored in the file manager'
        '${fileId == null || fileId.isEmpty ? '' : ' as $fileId'}.',
      );
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      // The report exists on the instrument even when this copy was not saved.
      if (mounted) {
        AppSnack.error(context, '${e.message} The report is stored in the file manager.');
      }
    } catch (e) {
      AppLog.e('Calibration report failed', e);
      if (mounted) AppSnack.error(context, 'The report could not be generated.');
    } finally {
      if (mounted) {
        setState(() {
          _working = false;
          _reporting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cal = _cal;
    final canInvalidate = AuthService.can('delete_logs') && !cal.invalidated;
    final canReport = AuthService.can('export_data') && cal.calibrationId.isNotEmpty;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Calibration ${cal.calibrationId.isEmpty ? '#${cal.id}' : cal.calibrationId}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  if (_loading)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              CalibrationRecordPills(calibration: cal),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_loadError != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Showing the listed values - $_loadError',
                            style: const TextStyle(fontSize: 11, color: AppColors.error),
                          ),
                        ),
                      CalibrationRecordDetails(calibration: cal),
                      if (cal.calibrationId.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SignaturePanel(
                          recordType: 'calibration',
                          recordId: cal.calibrationId,
                          onChanged: (_) => _refreshAll(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    children: [
                      if (canInvalidate)
                        TextButton.icon(
                          onPressed: _working ? null : _invalidate,
                          icon: const Icon(Icons.block, size: 16),
                          label: const Text('Invalidate'),
                          style: TextButton.styleFrom(foregroundColor: AppColors.error),
                        ),
                      if (canReport)
                        TextButton.icon(
                          onPressed: _working ? null : _generateReport,
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                          label: Text(_reporting ? 'Generating...' : 'Generate report (PDF)'),
                        ),
                    ],
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// All stored values of one calibration record.
class CalibrationRecordDetails extends StatelessWidget {
  const CalibrationRecordDetails({super.key, required this.calibration});

  final CalibrationData calibration;

  static const TextStyle _heading =
      TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.textDark);
  static const TextStyle _muted = TextStyle(fontSize: 12, color: AppColors.textMedium);

  static String _plain(double? value) {
    if (value == null) return DisplayFormat.missing;
    return value == value.roundToDouble() ? value.toInt().toString() : value.toString();
  }

  Widget _row(String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 118, child: Text(label, style: _muted)),
            Expanded(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color ?? AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _box({required Color color, required List<Widget> children}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );

  static String _statusText(String? status) {
    switch (status) {
      case 'completed':
        return 'Completed (accepted)';
      case 'failed':
        return 'Failed (recorded, not applied)';
      case 'imported':
        return 'Imported (record only)';
      default:
        return DisplayFormat.text(status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cal = calibration;
    final profile = cal.acceptanceProfile;
    final limit = parseDoubleOrNull(profile?['max_deviation_ph']);
    final resultColor = calibrationResultColor(cal.resultLabel);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cal.invalidated)
          _box(color: AppColors.error, children: [
            const Text('This record was invalidated and is not in use.',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.error)),
            _row('Reason', DisplayFormat.text(cal.invalidationReason)),
            _row('Invalidated', DisplayFormat.dateTime(cal.invalidatedAt, seconds: true)),
            _row('By', DisplayFormat.text(cal.invalidatedByUsername)),
          ]),
        if (cal.failureReasons.isNotEmpty)
          _box(color: AppColors.error, children: [
            const Text('Failed acceptance - recorded, not applied to the sensor',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.error)),
            for (final reason in cal.failureReasons)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('• $reason',
                    style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
              ),
          ]),
        _row('Result', cal.resultLabel, color: resultColor),
        _row('Status', _statusText(cal.recordStatus)),
        _row('In use', cal.usable ? 'Yes' : 'No'),
        _row('Review stage',
            cal.reviewStage == null
                ? DisplayFormat.missing
                : (cal.reviewStageLabel ?? cal.reviewStage!)),
        _row('Performed', DisplayFormat.dateTime(cal.performedAt, seconds: true)),
        _row('By', DisplayFormat.text(cal.performedBy)),
        _row('Sensor', DisplayFormat.text(cal.sensorId)),
        _row('Device ID', DisplayFormat.text(cal.deviceId)),
        _row('Mode', DisplayFormat.text(cal.mode)),
        _row('Slope', '${DisplayFormat.number(cal.slopeAverage, digits: 1)} %'
            '${cal.slopeStatus == null ? '' : ' (${cal.slopeStatus})'}'),
        if (cal.offsetMv != null) _row('Offset', '${DisplayFormat.number(cal.offsetMv, digits: 1)} mV'),
        _row('Max deviation',
            cal.maxDeviationPh == null
                ? DisplayFormat.missing
                : '${DisplayFormat.number(cal.maxDeviationPh, digits: 3)} pH'),
        _row('Next due', DisplayFormat.dateTime(cal.nextDueAt)),
        if (cal.temperatureOrNull != null)
          _row('Temperature', '${DisplayFormat.number(cal.temperatureOrNull, digits: 1)} °C'),
        if (cal.notes != null && cal.notes!.isNotEmpty) _row('Notes', cal.notes!),
        const SizedBox(height: 8),
        const Text('Acceptance profile', style: _heading),
        const SizedBox(height: 4),
        if (profile == null || profile.isEmpty)
          const Text('No acceptance profile is stored with this record.', style: _muted)
        else ...[
          _row('Slope window',
              '${_plain(parseDoubleOrNull(profile['slope_min_pct']))}–'
              '${_plain(parseDoubleOrNull(profile['slope_max_pct']))} %'),
          _row('Offset limit', '±${_plain(parseDoubleOrNull(profile['offset_limit_mv']))} mV'),
          _row('Max deviation', '${_plain(limit)} pH'),
          _row('Frequency', '${_plain(parseDoubleOrNull(profile['frequency_days']))} days'),
          _row('Due warning', '${_plain(parseDoubleOrNull(profile['due_warning_days']))} days'),
          if (profile['block_measurement_when_invalid'] != null)
            _row('Block measuring',
                parseBool(profile['block_measurement_when_invalid']) ? 'Yes' : 'No'),
        ],
        const SizedBox(height: 8),
        const Text('Captured points', style: _heading),
        const SizedBox(height: 4),
        if (cal.points.isEmpty)
          const Text('No points are stored with this record.', style: _muted)
        else
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.1),
              1: FlexColumnWidth(1.3),
              2: FlexColumnWidth(1),
              3: FlexColumnWidth(1.2),
            },
            children: [
              const TableRow(children: [
                _Cell('Buffer', header: true),
                _Cell('Captured', header: true),
                _Cell('Reads', header: true),
                _Cell('Deviation', header: true),
              ]),
              for (final p in cal.points)
                TableRow(children: [
                  _Cell('pH ${DisplayFormat.number(p.bufferPh)}'),
                  _Cell('${DisplayFormat.number(p.capturedVoltage, digits: 1)} mV'),
                  _Cell(p.backCalculatedPh == null
                      ? DisplayFormat.missing
                      : 'pH ${DisplayFormat.number(p.backCalculatedPh, digits: 3)}'),
                  _Cell(
                    p.deviationPh == null
                        ? DisplayFormat.missing
                        : '${DisplayFormat.number(p.deviationPh, digits: 3)} pH',
                    color: (p.deviationPh != null && limit != null && p.deviationPh! > limit)
                        ? AppColors.error
                        : null,
                  ),
                ]),
            ],
          ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.header = false, this.color});

  final String text;
  final bool header;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          text,
          style: TextStyle(
            fontSize: header ? 11 : 12,
            fontWeight: header ? FontWeight.w600 : FontWeight.w700,
            color: color ?? (header ? AppColors.textMedium : AppColors.textDark),
          ),
        ),
      );
}
