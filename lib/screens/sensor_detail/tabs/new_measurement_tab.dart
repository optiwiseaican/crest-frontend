import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/device_data.dart';
import '../../../state/device_store.dart';
import '../../../utils/display_format.dart';
import '../calibration/calibration_controller.dart';
import '../widgets/logging_controls_card.dart';
import '../widgets/session_log_table.dart';
import '../widgets/ui_kit.dart';

/// Live reading of one sensor with logging controls and this session's logs.
class MeasurementTab extends StatefulWidget {
  const MeasurementTab({super.key, required this.sensorId, required this.calibration});

  final String sensorId;

  /// Source of the "last calibration" shown here (the real history).
  final CalibrationController calibration;

  @override
  State<MeasurementTab> createState() => _MeasurementTabState();
}

class _MeasurementTabState extends State<MeasurementTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final sensor = DeviceStore.I.sensorListenable(widget.sensorId);
    return ColoredBox(
      color: AppColors.surfaceVariant,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final readings = _ReadingsColumn(
              sensorId: widget.sensorId,
              sensor: sensor,
              calibration: widget.calibration,
            );
            final logging = LoggingControlsCard(sensorId: widget.sensorId);
            final table = SessionLogTable(sensorId: widget.sensorId, title: 'Recent logs');

            // Narrow or very low screens: one scrolling column.
            if (constraints.maxWidth < 620) {
              return ListView(
                children: [
                  SizedBox(height: 330, child: readings),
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
                Expanded(flex: 5, child: readings),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: tall
                      ? Column(
                          children: [
                            // The table always keeps a usable height; when
                            // the controls grow (a blocked-measurement
                            // notice), they scroll instead.
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: constraints.maxHeight - 10 - _minTableHeight,
                              ),
                              child: SingleChildScrollView(child: logging),
                            ),
                            const SizedBox(height: 10),
                            Expanded(child: table),
                          ],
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
        ),
      ),
    );
  }
}

/// The least height the recent-logs table needs beside the logging controls.
const double _minTableHeight = 200;

class _ReadingsColumn extends StatelessWidget {
  const _ReadingsColumn({required this.sensorId, required this.sensor, required this.calibration});

  final String sensorId;
  final ValueListenable<DeviceData?> sensor;
  final CalibrationController calibration;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(child: _PhCard(sensor: sensor)),
        const SizedBox(height: 8),
        // Only these small tiles rebuild when a frame arrives.
        ValueListenableBuilder<DeviceData?>(
          valueListenable: sensor,
          builder: (_, data, __) => Row(
            children: [
              Expanded(child: _temperatureTile(data)),
              const SizedBox(width: 8),
              Expanded(
                child: _InfoTile(
                  icon: Icons.bolt_outlined,
                  label: 'Sensor potential',
                  value: (data == null || data.isOffline || data.voltageMv == null)
                      ? DisplayFormat.missing
                      : '${data.voltageMv!.toStringAsFixed(1)} mV',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: calibration,
                builder: (_, __) => ValueListenableBuilder<DeviceData?>(
                  valueListenable: sensor,
                  builder: (_, data, __) => _calibrationTile(data),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ValueListenableBuilder<DeviceData?>(
                valueListenable: sensor,
                builder: (_, data, __) => _InfoTile(
                  icon: Icons.sensors,
                  label: 'Sensor status',
                  value: _statusText(data),
                  note: data?.phOutOfRange == true ? 'Outside the calibrated range' : null,
                  noteColor: AppColors.warning,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _temperatureTile(DeviceData? data) {
    final temp = data?.tempValue;
    if (data == null || data.isOffline || temp == null) {
      return const _InfoTile(
        icon: Icons.thermostat,
        label: 'Temperature',
        value: DisplayFormat.missing,
      );
    }
    return _InfoTile(
      icon: Icons.thermostat,
      label: 'Temperature',
      value: '${temp.toStringAsFixed(1)} °C',
      note: data.tempIsFallback
          ? 'Not measured - default value'
          : (data.tempCompensated ? 'pH is temperature compensated' : 'No compensation applied'),
      noteColor: data.tempIsFallback ? AppColors.warning : AppColors.textMedium,
    );
  }

  Widget _calibrationTile(DeviceData? data) {
    final last = calibration.lastCalibration;
    final String value;
    if (data == null) {
      value = DisplayFormat.missing;
    } else {
      value = data.isCalibrated ? 'Calibrated' : 'Not calibrated';
    }
    String? note;
    if (last != null) {
      note = 'Last: ${DisplayFormat.ago(last.performedAt)}'
          ' - slope ${DisplayFormat.number(last.slopeAverage, digits: 1)} %';
    } else if (calibration.historyError == null && !calibration.historyLoading) {
      note = 'No stored calibration';
    }
    return _InfoTile(
      icon: Icons.verified_outlined,
      label: 'Calibration',
      value: value,
      valueColor: data == null
          ? AppColors.textDark
          : (data.isCalibrated ? AppColors.success : AppColors.error),
      note: note,
    );
  }

  static String _statusText(DeviceData? data) {
    if (data == null) return 'No data';
    if (data.isOffline) return 'Offline';
    switch (data.status) {
      case 'RUN':
        return 'Measuring';
      case 'CALIBRATING':
        return 'Calibrating';
      case 'NOT_CALIBRATED':
        return 'Not calibrated';
      case 'OUT_OF_RANGE':
        return 'Out of range';
      case 'OFFLINE':
        return 'Offline';
      default:
        return DisplayFormat.text(data.status);
    }
  }
}

/// The large pH value with status chips built from the live data.
class _PhCard extends StatefulWidget {
  const _PhCard({required this.sensor});

  final ValueListenable<DeviceData?> sensor;

  @override
  State<_PhCard> createState() => _PhCardState();
}

class _PhCardState extends State<_PhCard> {
  /// When the reading of this sensor last changed on screen.
  DateTime? _lastChange;

  @override
  void initState() {
    super.initState();
    if (widget.sensor.value != null) _lastChange = DateTime.now();
    widget.sensor.addListener(_onChange);
  }

  @override
  void didUpdateWidget(_PhCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sensor != widget.sensor) {
      oldWidget.sensor.removeListener(_onChange);
      widget.sensor.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    widget.sensor.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() => _lastChange = DateTime.now());
  }

  /// (text, isNumber)
  static (String, bool) _phText(DeviceData? data) {
    if (data == null) return (DisplayFormat.missing, false);
    final ph = data.phValue;
    if (ph != null && data.isOnline) return (ph.toStringAsFixed(2), true);
    if (data.isOffline) return (DisplayFormat.missing, false);
    switch (data.pH) {
      case 'CAL':
        return ('Calibrating', false);
      case 'NOT_CAL':
        return ('Not calibrated', false);
      case 'ERR':
        return ('Sensor error', false);
      default:
        return (DisplayFormat.missing, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.sensor.value;
    final (text, isNumber) = _phText(data);
    final online = data?.isOnline ?? false;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'pH',
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textMedium),
              ),
              if (data == null)
                const StatusChip(label: 'No data', color: AppColors.textMedium)
              else if (!online)
                const StatusChip(label: 'Offline', color: AppColors.error)
              else ...[
                const StatusChip(label: 'Connected', color: AppColors.success),
                if (isNumber)
                  StatusChip(
                    label: data.isStable ? 'Stable' : 'Settling',
                    color: data.isStable ? AppColors.success : AppColors.warning,
                  ),
                if (data.phOutOfRange)
                  const StatusChip(label: 'Out of range', color: AppColors.warning),
              ],
              if (_lastChange != null && online)
                Text(
                  'Updated ${DisplayFormat.time(_lastChange)}',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                ),
            ],
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: isNumber ? 150 : 56,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                    color: isNumber ? AppColors.textDark : AppColors.textLight,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor = AppColors.textDark,
    this.note,
    this.noteColor = AppColors.textMedium,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color valueColor;
  final String? note;
  final Color noteColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textMedium),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: valueColor),
                  ),
                ),
                if (note != null)
                  Text(
                    note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: noteColor),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
