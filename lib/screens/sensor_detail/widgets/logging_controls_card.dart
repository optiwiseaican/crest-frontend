import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/device_data.dart';
import '../../../models/log_entry.dart';
import '../../../services/api_client.dart';
import '../../../services/auth_service.dart';
import '../../../services/interval_logger.dart';
import '../../../services/log_service.dart';
import '../../../state/device_store.dart';
import '../../../state/project_setup.dart';
import '../../../utils/app_log.dart';
import '../../../utils/display_format.dart';
import '../../probes/probe_widgets.dart';
import 'project_setup_dialog.dart';
import 'ui_kit.dart';

/// Manual and interval logging for ONE sensor. Used by the Measurement tab and
/// by the Graph & Log page, so the rules exist once:
///
/// * `add_sample_metadata` is needed to edit the project setup
/// * `create_manual_logs` is needed to record (manually or on an interval)
/// * the instrument records its own reading; this widget never sends values
class LoggingControlsCard extends StatefulWidget {
  const LoggingControlsCard({super.key, required this.sensorId});

  final String sensorId;

  @override
  State<LoggingControlsCard> createState() => _LoggingControlsCardState();
}

/// When a log may be recorded (unit tested).
class LoggingGuard {
  const LoggingGuard._();

  /// Why the instrument refuses measurements on this sensor (probe not in
  /// service, calibration overdue, failed or missing), or null when it does
  /// not. The backend answers `POST /api/logs` with 409 and the same text.
  static String? complianceBlock(DeviceData? data) => data?.calibrationBlockReason;

  /// Why a log cannot be recorded right now, or null when it can.
  static String? blockedReason(DeviceData? data) {
    if (data == null) return 'Waiting for data from this sensor.';
    if (data.isOffline) return 'The sensor is offline.';
    if (data.phValue == null) {
      switch (data.pH) {
        case 'CAL':
          return 'The sensor is being calibrated.';
        case 'NOT_CAL':
          return 'The sensor is not calibrated yet.';
        default:
          return 'The sensor has no valid pH reading.';
      }
    }
    return null;
  }
}

enum _IntervalUnit { seconds, minutes, hours }

class _LoggingControlsCardState extends State<LoggingControlsCard> {
  late IntervalLogger _logger;
  late final TextEditingController _intervalController;
  _IntervalUnit _unit = _IntervalUnit.seconds;
  bool _intervalMode = false;
  bool _recording = false;

  bool get _canEditSetup => AuthService.can('add_sample_metadata');
  bool get _canLog => AuthService.can('create_manual_logs');
  bool get _canPrint => AuthService.can('print_reports');

  @override
  void initState() {
    super.initState();
    _intervalController = TextEditingController();
    _attach();
  }

  @override
  void didUpdateWidget(LoggingControlsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sensorId != widget.sensorId) _attach();
  }

  void _attach() {
    _logger = IntervalLoggers.of(widget.sensorId);
    _intervalMode = _logger.isRunning;
    final interval = _logger.interval;
    if (interval.inSeconds % 3600 == 0 && interval.inSeconds > 0) {
      _unit = _IntervalUnit.hours;
      _intervalController.text = interval.inHours.toString();
    } else if (interval.inSeconds % 60 == 0 && interval.inSeconds > 0) {
      _unit = _IntervalUnit.minutes;
      _intervalController.text = interval.inMinutes.toString();
    } else {
      _unit = _IntervalUnit.seconds;
      _intervalController.text = interval.inSeconds.toString();
    }
    _loadSetup();
  }

  Future<void> _loadSetup() async {
    try {
      await ProjectSetupStore.load(widget.sensorId);
    } catch (e) {
      AppLog.w('Project setup of ${widget.sensorId} could not be loaded', e);
    }
  }

  @override
  void dispose() {
    _intervalController.dispose();
    super.dispose();
  }

  Duration? _parseInterval() {
    final value = int.tryParse(_intervalController.text.trim());
    if (value == null || value <= 0) return null;
    switch (_unit) {
      case _IntervalUnit.seconds:
        return Duration(seconds: value);
      case _IntervalUnit.minutes:
        return Duration(minutes: value);
      case _IntervalUnit.hours:
        return Duration(hours: value);
    }
  }

  Future<void> _recordManual({required bool printReceipt}) async {
    if (_recording) return;
    setState(() => _recording = true);
    final setup = ProjectSetupStore.current(widget.sensorId);
    try {
      late final LogEntry log;
      bool? printed;
      if (printReceipt) {
        final result = await LogService.createLogAndPrint(
          field1: setup.batchNumber,
          field2: setup.productName,
          field3: setup.plantCompany,
          mode: 'Manual',
          sensorId: widget.sensorId,
        );
        log = result['log'] as LogEntry;
        printed = result['printed'] == true;
      } else {
        log = await LogService.createLog(
          field1: setup.batchNumber,
          field2: setup.productName,
          field3: setup.plantCompany,
          mode: 'Manual',
          sensorId: widget.sensorId,
        );
      }
      LogEvents.notifyChanged();
      if (!mounted) return;
      final recorded = 'Recorded pH ${log.formattedPh} at ${log.formattedTemp} °C'
          '${log.tempIsFallback ? ' (temperature not measured)' : ''}';
      if (printed == false) {
        AppSnack.warning(context, '$recorded. The receipt could not be printed.');
      } else {
        AppSnack.success(context, printed == true ? '$recorded and printed.' : '$recorded.');
      }
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (e) {
      AppLog.e('Manual log failed', e);
      if (mounted) AppSnack.error(context, 'The log could not be recorded.');
    } finally {
      if (mounted) setState(() => _recording = false);
    }
  }

  void _startInterval() {
    final interval = _parseInterval();
    if (interval == null) {
      AppSnack.error(context, 'Enter a whole number greater than 0 for the interval.');
      return;
    }
    if (interval > IntervalLogger.maxInterval) {
      AppSnack.error(context, 'The interval cannot be longer than 24 hours.');
      return;
    }
    _logger.start(interval);
  }

  @override
  Widget build(BuildContext context) {
    if (!_canEditSetup && !_canLog) {
      return const SectionCard(
        title: 'Logging',
        icon: Icons.edit_note,
        child: Row(
          children: [
            Icon(Icons.lock_outline, size: 18, color: AppColors.textLight),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Your role cannot record logs.',
                style: TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
            ),
          ],
        ),
      );
    }

    return SectionCard(
      title: 'Logging',
      icon: Icons.edit_note,
      trailing: _canEditSetup
          ? TextButton.icon(
              onPressed: () async {
                final saved = await showProjectSetupDialog(context, widget.sensorId);
                if (saved && context.mounted) AppSnack.success(context, 'Project setup saved.');
              },
              icon: const Icon(Icons.tune, size: 16),
              label: const Text('Setup project', style: TextStyle(fontSize: 12)),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder<ProjectSetup>(
            valueListenable: ProjectSetupStore.listenable(widget.sensorId),
            builder: (_, setup, __) => _SetupSummary(setup: setup),
          ),
          if (_canLog) ...[
            ValueListenableBuilder<DeviceData?>(
              valueListenable: DeviceStore.I.sensorListenable(widget.sensorId),
              builder: (_, data, __) {
                final gate = LoggingGuard.complianceBlock(data);
                if (gate == null) return const SizedBox.shrink();
                final canOverride = data!.probeOverridable &&
                    AuthService.can('override_probe_restriction');
                return _MeasurementBlockedBanner(
                  gate,
                  onOverride: canOverride ? () => _overrideProbe(gate) : null,
                );
              },
            ),
            const SizedBox(height: 10),
            ListenableBuilder(
              listenable: _logger,
              builder: (_, __) => _buildModeSwitch(),
            ),
            const SizedBox(height: 10),
            ListenableBuilder(
              listenable: Listenable.merge(
                  [_logger, DeviceStore.I.sensorListenable(widget.sensorId)]),
              builder: (_, __) =>
                  (_intervalMode || _logger.isRunning) ? _buildInterval() : _buildManual(),
            ),
          ] else ...[
            const SizedBox(height: 8),
            const Text(
              'Your role cannot record logs.',
              style: TextStyle(fontSize: 12, color: AppColors.textMedium),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _overrideProbe(String blockReason) async {
    try {
      final message = await overrideProbeUse(context, widget.sensorId, blockReason);
      if (message != null && mounted) AppSnack.success(context, message);
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    }
  }

  Widget _buildModeSwitch() {
    final running = _logger.isRunning;
    final interval = _intervalMode || running;
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<bool>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const [
          ButtonSegment(value: false, label: Text('Manual', style: TextStyle(fontSize: 12))),
          ButtonSegment(value: true, label: Text('Interval', style: TextStyle(fontSize: 12))),
        ],
        selected: {interval},
        // The mode cannot be changed while interval logging is running.
        onSelectionChanged:
            running ? null : (selection) => setState(() => _intervalMode = selection.first),
      ),
    );
  }

  Widget _buildManual() {
    return ValueListenableBuilder<DeviceData?>(
      valueListenable: DeviceStore.I.sensorListenable(widget.sensorId),
      builder: (_, data, __) {
        // The compliance gate has its own red banner above the controls.
        final gate = LoggingGuard.complianceBlock(data);
        final blocked = gate == null ? LoggingGuard.blockedReason(data) : null;
        final enabled = gate == null && blocked == null && !_recording;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ElevatedButton.icon(
              onPressed: enabled ? () => _recordManual(printReceipt: false) : null,
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: Text(_recording ? 'Recording...' : 'Record log'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
              ),
            ),
            if (_canPrint) ...[
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: enabled ? () => _recordManual(printReceipt: true) : null,
                icon: const Icon(Icons.print_outlined, size: 18),
                label: const Text('Record & print'),
              ),
            ],
            if (blocked != null) ...[
              const SizedBox(height: 6),
              Text(blocked, style: const TextStyle(fontSize: 11, color: AppColors.warning)),
            ],
          ],
        );
      },
    );
  }

  Widget _buildInterval() {
    final running = _logger.isRunning;
    final error = _logger.lastError;
    final gated = LoggingGuard.complianceBlock(
            DeviceStore.I.sensorListenable(widget.sensorId).value) !=
        null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              flex: 2,
              child: KioskTextField(
                controller: _intervalController,
                hint: 'Every',
                enabled: !running,
                keyboardType: TextInputType.number,
                maxLength: 5,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: DropdownButtonFormField<_IntervalUnit>(
                key: ValueKey('${widget.sensorId}-$_unit'),
                initialValue: _unit,
                isDense: true,
                isExpanded: true,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                items: const [
                  DropdownMenuItem(value: _IntervalUnit.seconds, child: Text('seconds')),
                  DropdownMenuItem(value: _IntervalUnit.minutes, child: Text('minutes')),
                  DropdownMenuItem(value: _IntervalUnit.hours, child: Text('hours')),
                ],
                onChanged: running
                    ? null
                    : (value) {
                        if (value != null) setState(() => _unit = value);
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (running)
          ElevatedButton.icon(
            onPressed: () => _logger.stop(),
            icon: const Icon(Icons.stop_circle_outlined, size: 18),
            label: const Text('Stop interval logging'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
          )
        else
          ElevatedButton.icon(
            onPressed: gated ? null : _startInterval,
            icon: const Icon(Icons.play_circle_outline, size: 18),
            label: const Text('Start interval logging'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
            ),
          ),
        const SizedBox(height: 6),
        if (running)
          Text(
            '${_logger.successCount} recorded'
            '${_logger.nextRunAt == null ? '' : ' - next at ${DisplayFormat.time(_logger.nextRunAt)}'}',
            style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
          )
        else
          const Text(
            'The first log is recorded immediately. Logging continues when you '
            'open other tabs and stops when you log out.',
            style: TextStyle(fontSize: 11, color: AppColors.textMedium),
          ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
            ),
            child: Text(
              running
                  ? 'Last attempt failed: $error Retrying'
                      '${_logger.nextRunAt == null ? '' : ' at ${DisplayFormat.time(_logger.nextRunAt)}'}.'
                  : 'Interval logging stopped: $error',
              style: const TextStyle(fontSize: 11, color: AppColors.error),
            ),
          ),
        ],
      ],
    );
  }
}

/// Red banner: the instrument will not accept a measurement, and why.
class _MeasurementBlockedBanner extends StatelessWidget {
  const _MeasurementBlockedBanner(this.reason, {this.onOverride});

  final String reason;

  /// Goes on with an expired probe; null when this user may not.
  final VoidCallback? onOverride;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.block_rounded, size: 16, color: AppColors.error),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Measurements are blocked',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.error,
                  ),
                ),
                Text(
                  reason,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.error,
                  ),
                ),
              ],
            ),
          ),
          if (onOverride != null)
            TextButton(
              onPressed: onOverride,
              child: const Text('Override', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

class _SetupSummary extends StatelessWidget {
  const _SetupSummary({required this.setup});

  final ProjectSetup setup;

  @override
  Widget build(BuildContext context) {
    if (setup.isEmpty) {
      return const Text(
        'No batch, product or plant set for this sensor.',
        style: TextStyle(fontSize: 11, color: AppColors.textMedium),
      );
    }
    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            children: [
              SizedBox(
                width: 58,
                child: Text(label,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
              ),
              Expanded(
                child: Text(
                  DisplayFormat.text(value),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textDark),
                ),
              ),
            ],
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        line('Batch', setup.batchNumber),
        line('Product', setup.productName),
        line('Plant', setup.plantCompany),
      ],
    );
  }
}
