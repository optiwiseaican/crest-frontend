import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../models/device_data.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../state/device_store.dart';
import '../../state/probe_usage_tracker.dart';
import '../../state/reading_history.dart';
import '../../utils/app_log.dart';
import '../../widgets/calibration_status_chip.dart';
import '../../widgets/probe_chip.dart';
import 'calibration/calibration_controller.dart';
import 'tabs/data_log.dart';
import 'tabs/graph_tab.dart';
import 'tabs/new_calib_tab.dart';
import 'tabs/new_measurement_tab.dart';
import 'tabs/settings_tab.dart';
import 'widgets/ui_kit.dart';

/// The page of ONE sensor: header plus Measurement / Graph / Data Log /
/// Calibration / Settings. Every tab works on [sensorId] and reads its live
/// data from `DeviceStore.I.sensorListenable(sensorId)`.
class SensorDetailWithTabs extends StatefulWidget {
  const SensorDetailWithTabs({
    super.key,
    required this.sensorId,
    required this.onBack,
  });

  final String sensorId;
  final VoidCallback onBack;

  @override
  State<SensorDetailWithTabs> createState() => _SensorDetailWithTabsState();
}

class _SensorDetailWithTabsState extends State<SensorDetailWithTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final CalibrationController _calibration;
  late final ProbeUsageTracker _usage;

  /// Null while loading or when the sensor has no device id.
  String? _deviceId;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _calibration = CalibrationController(widget.sensorId)..load();
    _usage = ProbeUsageTracker(widget.sensorId)..open();
    ReadingHistory.I.ensureRunning();
    _loadDeviceId();
  }

  Future<void> _loadDeviceId() async {
    try {
      final id = await ApiService.getSensorDeviceId(widget.sensorId);
      if (!mounted) return;
      setState(() => _deviceId = id);
    } on ApiException catch (e) {
      AppLog.w('Device id of ${widget.sensorId} not available: ${e.userMessage}');
    } catch (e) {
      AppLog.w('Device id of ${widget.sensorId} not available', e);
    }
  }

  @override
  void dispose() {
    _usage.close();
    _tabController.dispose();
    _calibration.dispose();
    super.dispose();
  }

  /// Leaving while a calibration is open: ask, then cancel it on the
  /// instrument so the sensor does not stay in calibration mode.
  Future<void> _handleBack() async {
    if (_leaving) return;
    if (!_calibration.isActive) {
      widget.onBack();
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'Leave during calibration?',
      message: 'A calibration is in progress on ${widget.sensorId}. Leaving cancels it and '
          'discards the captured points.',
      confirmLabel: 'Cancel calibration & leave',
      cancelLabel: 'Stay',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _leaving = true);
    final error = await _calibration.cancel();
    if (!mounted) return;
    setState(() => _leaving = false);
    if (error != null) {
      // Still active on the instrument: stay here and say why.
      AppSnack.error(context, 'The calibration could not be cancelled: $error');
      _tabController.animateTo(3);
      return;
    }
    widget.onBack();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: _leaving ? null : _handleBack,
                iconSize: 18,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ValueListenableBuilder<DeviceData?>(
                  valueListenable: DeviceStore.I.sensorListenable(widget.sensorId),
                  builder: (_, data, __) => _HeaderTitle(
                    sensorId: widget.sensorId,
                    friendlyName: data?.friendlyName,
                    deviceId: _deviceId,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<DeviceData?>(
                valueListenable: DeviceStore.I.sensorListenable(widget.sensorId),
                builder: (_, data, __) {
                  if (data == null) {
                    return const StatusChip(label: 'No data', color: AppColors.textMedium);
                  }
                  final connection = data.isOnline
                      ? const StatusChip(label: 'Connected', color: AppColors.success)
                      : const StatusChip(label: 'Offline', color: AppColors.error);
                  final calibrationStatus = data.calibrationStatus;
                  if (calibrationStatus == null) return connection;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ProbeChip(
                        probeId: data.probeId,
                        status: data.probeStatus,
                        blockReason: data.probeBlockReason,
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: data.calibrationBlockReason ??
                            data.calibrationStatusLabel ??
                            'Calibration status',
                        child: CalibrationStatusChip(
                          status: calibrationStatus,
                          label: data.calibrationStatusLabel,
                          short: true,
                        ),
                      ),
                      const SizedBox(width: 6),
                      connection,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: TabBar(
            controller: _tabController,
            labelColor: AppColors.accent,
            unselectedLabelColor: const Color(0xFF475569),
            indicatorColor: AppColors.accent,
            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            tabAlignment: TabAlignment.start,
            isScrollable: true,
            tabs: const [
              Tab(height: 32, text: 'Measurement'),
              Tab(height: 32, text: 'Graph'),
              Tab(height: 32, text: 'Data Log'),
              Tab(height: 32, text: 'Calibration'),
              Tab(height: 32, text: 'Settings'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              MeasurementTab(sensorId: widget.sensorId, calibration: _calibration),
              GraphTab(sensorId: widget.sensorId),
              DataLogTab(sensorId: widget.sensorId),
              CalibrationTab(sensorId: widget.sensorId, controller: _calibration),
              SettingsTab(
                sensorId: widget.sensorId,
                calibration: _calibration,
                onDeviceIdUpdated: (id) {
                  if (mounted) setState(() => _deviceId = id);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderTitle extends StatelessWidget {
  const _HeaderTitle({required this.sensorId, required this.friendlyName, required this.deviceId});

  final String sensorId;
  final String? friendlyName;
  final String? deviceId;

  @override
  Widget build(BuildContext context) {
    final friendly = friendlyName?.trim();
    final hasFriendly = friendly != null && friendly.isNotEmpty && friendly != sensorId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The device ID never pushes the row past its width: it takes at
        // most half and is cut with an ellipsis.
        LayoutBuilder(
          builder: (context, constraints) => Row(
          children: [
            Flexible(
              child: Text(
                hasFriendly ? friendly : sensorId,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
            ),
            if (deviceId != null && deviceId!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  deviceId!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hasFriendly ? 'pH Sensor - $sensorId' : 'pH Sensor',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: Color(0xFF475569), height: 1.0),
        ),
      ],
    );
  }
}
