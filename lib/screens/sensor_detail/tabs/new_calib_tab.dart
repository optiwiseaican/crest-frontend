import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/calibration_compliance.dart';
import '../../../models/device_data.dart';
import '../../../services/auth_service.dart';
import '../../../state/device_store.dart';
import '../../../utils/display_format.dart';
import '../../../utils/json_parse.dart';
import '../../../widgets/calibration_status_chip.dart';
import '../../../widgets/probe_chip.dart';
import '../../probes/probe_picker_dialog.dart';
import '../calibration/buffer_edit_dialog.dart';
import '../calibration/calibration_controller.dart';
import '../calibration/calibration_history_panel.dart';
import '../widgets/ui_kit.dart';

/// Calibration of one sensor. All state lives in [controller] (owned by the
/// sensor page), and everything shown is what the instrument reported.
class CalibrationTab extends StatefulWidget {
  const CalibrationTab({super.key, required this.sensorId, required this.controller});

  final String sensorId;
  final CalibrationController controller;

  @override
  State<CalibrationTab> createState() => _CalibrationTabState();
}

class _CalibrationTabState extends State<CalibrationTab> with AutomaticKeepAliveClientMixin {
  /// The last failed action, kept on screen until the next action.
  String? _actionError;

  CalibrationController get _c => widget.controller;

  @override
  bool get wantKeepAlive => true;

  Future<void> _do(Future<String?> Function() action, {String? successMessage}) async {
    setState(() => _actionError = null);
    final error = await action();
    if (!mounted) return;
    if (error != null) {
      setState(() => _actionError = error);
    } else if (successMessage != null) {
      AppSnack.success(context, successMessage);
    }
  }

  Future<void> _cancel() async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel calibration?',
      message: 'The ${_c.capturedCount} captured point(s) will be discarded and the sensor '
          'keeps its previous calibration.',
      confirmLabel: 'Cancel calibration',
      cancelLabel: 'Keep going',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _do(_c.cancel, successMessage: 'Calibration cancelled.');
  }

  /// The operator names the connected probe first: the calibration belongs to it.
  Future<void> _start() async {
    setState(() => _actionError = null);
    final chosen = await ProbePickerDialog.show(context, widget.sensorId, forCalibration: true);
    if (chosen == null || !mounted) return;
    await _do(_c.start);
  }

  Future<void> _changeProbe() async {
    final message = await ProbePickerDialog.show(context, widget.sensorId, forCalibration: false);
    if (message == null || !mounted) return;
    AppSnack.success(context, message);
    await _c.loadDueStatus();
  }

  Future<void> _editBuffers() async {
    final saved = await showBufferEditDialog(context, _c, _c.mode);
    if (saved && mounted) AppSnack.success(context, 'Buffers saved on the instrument.');
  }

  Future<void> _printResult(String calibrationId) async {
    final (printed, message) = await _c.printCalibration(calibrationId);
    if (!mounted) return;
    if (printed) {
      AppSnack.success(context, message);
    } else {
      AppSnack.error(context, message);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(
      color: AppColors.surfaceVariant,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) => LayoutBuilder(
            builder: (context, constraints) {
              final main = _buildMain();
              final history = CalibrationHistoryPanel(controller: _c);
              if (constraints.maxWidth < 640) {
                return ListView(
                  children: [
                    main,
                    const SizedBox(height: 10),
                    SizedBox(height: 300, child: history),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: SingleChildScrollView(child: main)),
                  const SizedBox(width: 10),
                  Expanded(flex: 4, child: history),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMain() {
    switch (_c.phase) {
      case CalibrationPhase.loading:
        return const SizedBox(
          height: 160,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      case CalibrationPhase.unavailable:
        return SizedBox(
          height: 200,
          child: InlineMessage.error(
            message: _c.loadError ?? 'The calibration state could not be read.',
            onRetry: _c.refreshStatus,
          ),
        );
      case CalibrationPhase.idle:
        return _buildIdle();
      case CalibrationPhase.active:
        return _buildActive();
      case CalibrationPhase.completed:
        return _buildResult();
    }
  }

  Widget _errorBox() {
    final message = _actionError;
    if (message == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: const TextStyle(fontSize: 12, color: AppColors.error)),
          ),
        ],
      ),
    );
  }

  // ---- idle ----------------------------------------------------------------

  Widget _buildIdle() {
    final other = _c.otherActiveSensorId;
    final buffers = _c.buffers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (other != null)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.warning),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 18, color: AppColors.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sensor $other is being calibrated'
                    '${_c.startedBy == null ? '' : ' by ${_c.startedBy}'}. '
                    'Finish or cancel that calibration before starting one here.',
                    style: const TextStyle(fontSize: 12, color: AppColors.textDark),
                  ),
                ),
                IconButton(
                  tooltip: 'Check again',
                  visualDensity: VisualDensity.compact,
                  onPressed: _c.refreshStatus,
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ],
            ),
          ),
        if (_c.loadError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'The calibration state could not be refreshed: ${_c.loadError}',
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ),
        _errorBox(),
        _CurrentCalibrationCard(controller: _c),
        const SizedBox(height: 10),
        SectionCard(
          title: 'New calibration',
          icon: Icons.science_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: '3_point', label: Text('3-point')),
                  ButtonSegment(value: '5_point', label: Text('5-point')),
                ],
                selected: {_c.mode},
                onSelectionChanged: _c.isBusy ? null : (s) => _c.selectMode(s.first),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: buffers.isEmpty
                        ? const Text(
                            'No buffers are configured for this mode.',
                            style: TextStyle(fontSize: 12, color: AppColors.textMedium),
                          )
                        : Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final b in buffers)
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text('pH ${b.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 12)),
                                ),
                            ],
                          ),
                  ),
                  if (_c.canCalibrate)
                    TextButton.icon(
                      onPressed: _c.isBusy ? null : _editBuffers,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<DeviceData?>(
                valueListenable: DeviceStore.I.sensorListenable(widget.sensorId),
                builder: (_, data, __) {
                  final online = data?.isOnline ?? false;
                  String? blocked;
                  if (!_c.canCalibrate) {
                    blocked = 'Your role cannot perform calibrations.';
                  } else if (other != null) {
                    blocked = 'Another sensor is being calibrated.';
                  } else if (!online) {
                    blocked = 'The sensor is offline.';
                  } else if (buffers.isEmpty) {
                    blocked = 'Configure the buffers first.';
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: ProbeChip(
                                probeId: data?.probeId,
                                status: data?.probeStatus,
                                blockReason: data?.probeBlockReason,
                                maxWidth: 220,
                              ),
                            ),
                          ),
                          if (_c.canCalibrate)
                            TextButton.icon(
                              onPressed: other != null || _c.isBusy ? null : _changeProbe,
                              icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                              label: const Text('Change probe', style: TextStyle(fontSize: 12)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ElevatedButton.icon(
                        onPressed:
                            (blocked != null || _c.isBusy) ? null : _start,
                        icon: const Icon(Icons.play_arrow, size: 18),
                        label: Text(_c.busy == 'start' ? 'Starting...' : 'Start calibration'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      if (blocked != null) ...[
                        const SizedBox(height: 6),
                        Text(blocked,
                            style: const TextStyle(fontSize: 11, color: AppColors.warning)),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- active --------------------------------------------------------------

  Widget _buildActive() {
    final buffers = _c.buffers;
    final captured = _c.captured;
    final index = _c.currentIndex;
    final currentBuffer = index < buffers.length ? buffers[index] : null;
    final recapture = index < captured.length && captured[index] != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _errorBox(),
        SectionCard(
          title: 'Calibration in progress - ${_c.capturedCount} of ${buffers.length} captured',
          icon: Icons.science_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_c.startedBy != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('Started by ${_c.startedBy}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
                ),
              for (var i = 0; i < buffers.length; i++)
                _StepRow(
                  number: i + 1,
                  bufferPh: buffers[i],
                  capturedMv: i < captured.length ? captured[i] : null,
                  selected: i == index,
                  onTap: _c.isBusy ? null : () => _c.selectStep(i),
                ),
              const SizedBox(height: 8),
              ValueListenableBuilder<DeviceData?>(
                valueListenable: DeviceStore.I.sensorListenable(widget.sensorId),
                builder: (_, data, __) {
                  final online = data?.isOnline ?? false;
                  final stable = data?.isStable ?? false;
                  String? wait;
                  if (!online) {
                    wait = 'The sensor is offline.';
                  } else if (_c.soakRemaining > 0) {
                    wait = 'Let the electrode settle: ${_c.soakRemaining} s';
                  } else if (!stable) {
                    wait = 'Waiting for a stable reading'
                        '${data?.stabilityMv == null ? '' : ' (varying by ${data!.stabilityMv!.toStringAsFixed(1)} mV)'}';
                  }
                  final canCapture =
                      wait == null && !_c.isBusy && currentBuffer != null && _c.canCalibrate;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Live: ${DisplayFormat.number(data?.voltageMv, digits: 1)} mV',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                          ),
                          StatusChip(
                            label: !online ? 'Offline' : (stable ? 'Stable' : 'Settling'),
                            color: !online
                                ? AppColors.error
                                : (stable ? AppColors.success : AppColors.warning),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        onPressed: canCapture ? () => _do(_c.capture) : null,
                        icon: const Icon(Icons.colorize, size: 18),
                        label: Text(
                          _c.busy == 'capture'
                              ? 'Capturing...'
                              : currentBuffer == null
                                  ? 'Capture'
                                  : '${recapture ? 'Recapture' : 'Capture'} buffer ${index + 1} '
                                      '(pH ${currentBuffer.toStringAsFixed(2)})',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      if (wait != null) ...[
                        const SizedBox(height: 4),
                        Text(wait,
                            style: const TextStyle(fontSize: 11, color: AppColors.warning)),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _c.isBusy ? null : _cancel,
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                      child: Text(_c.busy == 'cancel' ? 'Cancelling...' : 'Cancel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: (_c.allCaptured && !_c.isBusy) ? () => _do(_c.finalize) : null,
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(
                          _c.busy == 'finalize' ? 'Calculating...' : 'Complete calibration'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Tap a buffer to capture it again. The calibration stays open if you '
                'switch tabs; leaving the sensor page asks before cancelling it.',
                style: TextStyle(fontSize: 11, color: AppColors.textMedium),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- result --------------------------------------------------------------

  Widget _buildResult() {
    final result = _c.result;
    if (result == null) return const SizedBox.shrink();
    final statusColor = slopeStatusColor(result.slopeStatus);
    final accepted = result.accepted;
    final verdictColor = accepted ? AppColors.success : AppColors.error;
    final limits = result.acceptanceSummary;
    final deviationLimit = parseDoubleOrNull(result.acceptance['max_deviation_ph']);
    return SectionCard(
      title: accepted ? 'Calibration passed' : 'Calibration failed',
      icon: accepted ? Icons.check_circle_outline : Icons.error_outline,
      trailing: StatusChip(
        label: result.result,
        color: verdictColor,
        icon: accepted ? Icons.check_circle_outline : Icons.cancel_outlined,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: verdictColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: verdictColor.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  accepted
                      ? 'PASS - the calibration met the acceptance limits and is now in use.'
                      : 'FAIL - the calibration was recorded but NOT applied to the sensor.',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800, color: verdictColor),
                ),
                if (accepted)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Next calibration due: ${DisplayFormat.dateTime(result.nextDue)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textDark),
                    ),
                  )
                else ...[
                  for (final reason in result.failureReasons)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('• $reason',
                          style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
                    ),
                  // No reasons listed: the backend's sentence says why.
                  if (result.failureReasons.isEmpty && result.message != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(result.message!,
                          style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'The sensor keeps its previous calibration. Check the buffers and '
                      'the electrode, then calibrate again.',
                      style: TextStyle(fontSize: 11, color: AppColors.textMedium),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ResultValue(
                label: 'Slope',
                value: result.slopeAverage == null
                    ? DisplayFormat.missing
                    : '${result.slopeAverage!.toStringAsFixed(1)} %',
              ),
              if (result.slopeStatus != null)
                StatusChip(label: result.slopeStatus!, color: statusColor),
              if (result.offsetMv != null)
                _ResultValue(
                    label: 'Offset', value: '${result.offsetMv!.toStringAsFixed(1)} mV'),
              if (result.maxDeviationPh != null)
                _ResultValue(
                    label: 'Max deviation',
                    value: '${result.maxDeviationPh!.toStringAsFixed(3)} pH'),
              if (result.temperature != null)
                _ResultValue(
                    label: 'Temperature',
                    value: '${result.temperature!.toStringAsFixed(1)} °C'),
            ],
          ),
          if (limits.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Acceptance limits: $limits',
                style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
          ],
          if (_c.slopeBands.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              [
                for (final band in _c.slopeBands)
                  '${band.name}: ${band.min.toStringAsFixed(0)}-${band.max.toStringAsFixed(0)} %'
              ].join('   '),
              style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
            ),
          ],
          const SizedBox(height: 10),
          for (final p in result.points)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Buffer ${p.step} - pH ${DisplayFormat.number(p.bufferPh)}',
                        style: const TextStyle(fontSize: 12)),
                  ),
                  Text('${DisplayFormat.number(p.capturedVoltage, digits: 1)} mV',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  if (p.deviationPh != null) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 78,
                      child: Text(
                        'Δ ${p.deviationPh!.toStringAsFixed(3)} pH',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: (deviationLimit != null && p.deviationPh! > deviationLimit)
                              ? AppColors.error
                              : AppColors.textMedium,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (result.calibrationId != null && AuthService.can('print_reports')) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _printResult(result.calibrationId!),
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: const Text('Print report'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: ElevatedButton(
                  onPressed: _c.acknowledgeResult,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What the sensor is using right now: the due status (valid / due soon /
/// overdue / failed) plus the newest usable record.
class _CurrentCalibrationCard extends StatelessWidget {
  const _CurrentCalibrationCard({required this.controller});

  final CalibrationController controller;

  static const TextStyle _muted = TextStyle(fontSize: 12, color: AppColors.textMedium);

  @override
  Widget build(BuildContext context) {
    final last = controller.lastCalibration;
    final due = controller.dueStatus;
    return ValueListenableBuilder<DeviceData?>(
      valueListenable: DeviceStore.I.sensorListenable(controller.sensorId),
      builder: (_, data, __) {
        // The live frame is the newest; the due-status answer has the message.
        final status = data?.calibrationStatus ?? due?.status;
        final label = data?.calibrationStatus != null
            ? data?.calibrationStatusLabel
            : due?.label;
        final Widget chip;
        if (status != null) {
          chip = CalibrationStatusChip(status: status, label: label);
        } else if (data == null) {
          chip = const StatusChip(label: 'Unknown', color: AppColors.textMedium);
        } else {
          chip = data.isCalibrated
              ? const StatusChip(label: 'Calibrated', color: AppColors.success)
              : const StatusChip(label: 'Not calibrated', color: AppColors.error);
        }

        // Explain the state the chip shows; a stale answer is not shown.
        final sameState = due != null && (status == null || due.status == status);
        final message = (sameState ? due.message : null) ?? data?.calibrationBlockReason;
        final blocked =
            (sameState ? due.blockReason : null) ?? data?.calibrationBlockReason;
        final level = CalibrationDueStatus.levelOf(status);
        final dueAt = data?.calibrationDueAt ?? (sameState ? due.dueAt : null);

        return SectionCard(
          title: 'Current calibration',
          icon: Icons.verified_outlined,
          trailing: chip,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    message,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          level == CalibrationLevel.ok ? FontWeight.w500 : FontWeight.w700,
                      color: level == CalibrationLevel.ok
                          ? AppColors.textMedium
                          : calibrationLevelColor(level),
                    ),
                  ),
                ),
              if (blocked != null && blocked != message)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(blocked,
                      style: const TextStyle(fontSize: 12, color: AppColors.error)),
                ),
              if (controller.historyLoading && last == null)
                const Text('Loading...', style: _muted)
              else if (controller.historyError != null && last == null)
                Text('Last calibration unavailable: ${controller.historyError}', style: _muted)
              else if (last == null)
                const Text('No accepted calibration is stored for this sensor.', style: _muted)
              else
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _ResultValue(
                      label: 'Last calibration',
                      value: '${DisplayFormat.dateTime(last.performedAt)} '
                          '(${DisplayFormat.ago(last.performedAt)})',
                    ),
                    _ResultValue(
                      label: 'Slope',
                      value: '${DisplayFormat.number(last.slopeAverage, digits: 1)} %',
                    ),
                    if (last.slopeStatus != null && last.slopeStatus!.isNotEmpty)
                      StatusChip(
                        label: last.slopeStatus!,
                        color: slopeStatusColor(last.slopeStatus),
                      ),
                    if (last.offsetMv != null)
                      _ResultValue(
                        label: 'Offset',
                        value: '${last.offsetMv!.toStringAsFixed(1)} mV',
                      ),
                    if (dueAt != null || last.nextDueAt != null)
                      _ResultValue(
                        label: 'Next due',
                        value: DisplayFormat.dateTime(dueAt ?? last.nextDueAt),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ResultValue extends StatelessWidget {
  const _ResultValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.bufferPh,
    required this.capturedMv,
    required this.selected,
    required this.onTap,
  });

  final int number;
  final double bufferPh;
  final double? capturedMv;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final done = capturedMv != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.accent.withValues(alpha: 0.08) : AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? AppColors.accent : AppColors.border),
          ),
          child: Row(
            children: [
              Icon(
                done ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 18,
                color: done ? AppColors.success : AppColors.textLight,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Buffer $number - pH ${bufferPh.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                done ? '${capturedMv!.toStringAsFixed(1)} mV' : 'not captured',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: done ? FontWeight.w800 : FontWeight.w500,
                  color: done ? AppColors.textDark : AppColors.textLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
