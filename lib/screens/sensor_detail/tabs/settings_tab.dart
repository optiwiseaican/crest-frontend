import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/device_data.dart';
import '../../../services/api_client.dart';
import '../../../services/api_service.dart';
import '../../../services/auth_service.dart';
import '../../../state/device_store.dart';
import '../../../utils/app_log.dart';
import '../../../utils/display_format.dart';
import '../../../utils/json_parse.dart';
import '../../../widgets/change_reason.dart';
import '../../../widgets/reason_dialog.dart';
import '../calibration/calibration_controller.dart';
import '../widgets/ui_kit.dart';

/// Checks of the settings form (unit tested).
class SensorSettingsValidation {
  const SensorSettingsValidation._();

  static const int minCaptureDelay = 1;
  static const int maxCaptureDelay = 300;
  static const int maxNameLength = 60;
  static const int maxDeviceIdLength = 50;

  /// The delay in seconds, or null when [text] is not a whole number in range.
  static int? parseCaptureDelay(String text) {
    final value = int.tryParse(text.trim());
    if (value == null || value < minCaptureDelay || value > maxCaptureDelay) return null;
    return value;
  }

  static String? deviceIdError(String text) {
    final value = text.trim();
    if (value.isEmpty) return 'The device ID cannot be empty.';
    if (value.length > maxDeviceIdLength) {
      return 'The device ID can have at most $maxDeviceIdLength characters.';
    }
    return null;
  }
}

/// Settings of one sensor. Every control here is stored on the instrument;
/// values the instrument decides itself are shown read-only.
///
/// The batch number is NOT here: it belongs to the project setup of the
/// logging card (see `ProjectSetupStore`).
class SettingsTab extends StatefulWidget {
  const SettingsTab({
    super.key,
    required this.sensorId,
    required this.calibration,
    this.onDeviceIdUpdated,
  });

  final String sensorId;
  final CalibrationController calibration;
  final ValueChanged<String>? onDeviceIdUpdated;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> with AutomaticKeepAliveClientMixin {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _deviceId = TextEditingController();
  final TextEditingController _captureDelay = TextEditingController();

  /// The values stored on the instrument, as last read.
  String _storedName = '';
  String _storedDeviceId = '';
  int? _storedCaptureDelay;
  String? _hardwarePort;

  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _formError;

  bool get _canEdit => AuthService.canAny(const ['edit_sensor_settings', 'configure_device']);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _deviceId.dispose();
    _captureDelay.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final sensor = await ApiService.getSensor(widget.sensorId);
      if (!mounted) return;
      if (sensor == null) {
        setState(() {
          _loading = false;
          _loadError = 'The instrument returned no settings for this sensor.';
        });
        return;
      }
      setState(() {
        _storedName = parseString(sensor['friendly_name']);
        _storedDeviceId = parseString(sensor['device_id']);
        _storedCaptureDelay = parseIntOrNull(sensor['capture_timer']);
        _hardwarePort = parseStringOrNull(sensor['hardware_port']);
        _loading = false;
        _fillForm();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.userMessage;
      });
    } catch (e) {
      AppLog.e('Loading sensor settings failed', e);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'The sensor settings could not be loaded.';
      });
    }
  }

  /// Puts the stored values back into the form.
  void _fillForm() {
    _name.text = _storedName;
    _deviceId.text = _storedDeviceId;
    _captureDelay.text = _storedCaptureDelay?.toString() ?? '';
    _formError = null;
  }

  bool get _dirty =>
      _name.text.trim() != _storedName ||
      _deviceId.text.trim() != _storedDeviceId ||
      _captureDelay.text.trim() != (_storedCaptureDelay?.toString() ?? '');

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    final deviceId = _deviceId.text.trim();
    final delay = SensorSettingsValidation.parseCaptureDelay(_captureDelay.text);

    final nameChanged = name != _storedName;
    final deviceChanged = deviceId != _storedDeviceId;
    final delayChanged = _captureDelay.text.trim() != (_storedCaptureDelay?.toString() ?? '');

    String? problem;
    if (name.length > SensorSettingsValidation.maxNameLength) {
      problem = 'The name can have at most ${SensorSettingsValidation.maxNameLength} characters.';
    } else if (deviceChanged && SensorSettingsValidation.deviceIdError(deviceId) != null) {
      problem = SensorSettingsValidation.deviceIdError(deviceId);
    } else if (delayChanged && delay == null) {
      problem = 'The capture delay must be a whole number from '
          '${SensorSettingsValidation.minCaptureDelay} to '
          '${SensorSettingsValidation.maxCaptureDelay} seconds.';
    }
    if (problem != null) {
      setState(() => _formError = problem);
      return;
    }

    final delayToSave = delayChanged ? delay : null;
    if (!nameChanged && !deviceChanged && delayToSave == null) {
      setState(() => _formError = null);
      AppSnack.info(context, 'Nothing has changed.');
      return;
    }
    // A controlled change: the instrument refuses it without a reason.
    final asked = await ReasonDialog.show(
      context,
      message: 'Explain why the settings of ${widget.sensorId} are being changed.',
    );
    if (asked == null || !mounted) return;
    var reason = asked;

    setState(() {
      _saving = true;
      _formError = null;
    });
    // Each part is its own request; report exactly which ones were stored.
    final saved = <String>[];
    String? failure;
    Future<void> send(Future<void> Function(String reason) call) async {
      if (!mounted) return;
      await ChangeReason.run(context, (r) {
        reason = r;
        return call(r);
      }, reason: reason);
    }

    try {
      if (nameChanged) {
        await send((r) => ApiService.updateSensorName(widget.sensorId, name, reason: r));
        _storedName = name;
        saved.add('name');
      }
      if (deviceChanged) {
        await send((r) => ApiService.updateSensorDeviceId(widget.sensorId, deviceId, reason: r));
        _storedDeviceId = deviceId;
        saved.add('device ID');
        widget.onDeviceIdUpdated?.call(deviceId);
      }
      if (delayToSave != null) {
        await send((r) => ApiService.updateSensorSettings(
            sensorId: widget.sensorId, captureTimer: delayToSave, reason: r));
        _storedCaptureDelay = delayToSave;
        saved.add('capture delay');
        widget.calibration.setCaptureDelay(delayToSave);
      }
    } on ApiException catch (e) {
      failure = e.userMessage;
    } catch (e) {
      AppLog.e('Saving sensor settings failed', e);
      failure = 'The settings could not be saved.';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (failure != null) {
        _formError = saved.isEmpty
            ? failure
            : 'Saved: ${saved.join(', ')}. Not saved: $failure';
      }
    });
    if (failure == null) {
      AppSnack.success(context, 'Saved on the instrument: ${saved.join(', ')}.');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(
      color: AppColors.surfaceVariant,
      child: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _loadError != null
              ? InlineMessage.error(message: _loadError!, onRetry: _load)
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final config = _buildConfiguration();
                    final info = _buildInformation();
                    if (constraints.maxWidth < 640) {
                      return ListView(
                        padding: const EdgeInsets.all(10),
                        children: [config, const SizedBox(height: 10), info],
                      );
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: config),
                          const SizedBox(width: 10),
                          Expanded(flex: 4, child: info),
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  Widget _buildConfiguration() {
    final canEdit = _canEdit;
    return SectionCard(
      title: 'Sensor configuration',
      icon: Icons.settings_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!canEdit)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Icon(Icons.lock_outline, size: 16, color: AppColors.textLight),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Your role can view these settings but not change them.',
                      style: TextStyle(fontSize: 12, color: AppColors.textMedium),
                    ),
                  ),
                ],
              ),
            ),
          KioskTextField(
            controller: _name,
            label: 'Sensor name',
            hint: widget.sensorId,
            icon: Icons.label_outline,
            enabled: canEdit && !_saving,
            maxLength: SensorSettingsValidation.maxNameLength,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          KioskTextField(
            controller: _deviceId,
            label: 'Device ID',
            icon: Icons.badge_outlined,
            enabled: canEdit && !_saving,
            maxLength: SensorSettingsValidation.maxDeviceIdLength,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          KioskTextField(
            controller: _captureDelay,
            label: 'Calibration capture delay (seconds, '
                '${SensorSettingsValidation.minCaptureDelay}-'
                '${SensorSettingsValidation.maxCaptureDelay})',
            icon: Icons.timer_outlined,
            enabled: canEdit && !_saving,
            maxLength: 3,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 4),
          const Text(
            'How long the electrode rests in each buffer before a capture is allowed.',
            style: TextStyle(fontSize: 11, color: AppColors.textMedium),
          ),
          if (_formError != null) ...[
            const SizedBox(height: 8),
            Text(_formError!, style: const TextStyle(fontSize: 12, color: AppColors.error)),
          ],
          if (canEdit) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: (_dirty && !_saving) ? () => setState(_fillForm) : null,
                    child: const Text('Discard changes'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: (_dirty && !_saving) ? _save : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(_saving ? 'Saving...' : 'Save'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInformation() {
    Widget row(String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Text(label,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMedium)),
              ),
              Expanded(
                flex: 6,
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

    return SectionCard(
      title: 'Sensor information',
      icon: Icons.info_outline,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row('Sensor ID', widget.sensorId),
          row('Type', 'pH electrode'),
          if (_hardwarePort != null) row('Hardware port', _hardwarePort!),
          // Decided by the instrument from the temperature probe: read-only.
          ValueListenableBuilder<DeviceData?>(
            valueListenable: DeviceStore.I.sensorListenable(widget.sensorId),
            builder: (_, data, __) {
              if (data == null || data.isOffline) {
                return row('Temperature compensation', DisplayFormat.missing);
              }
              if (data.tempIsFallback) {
                return row('Temperature compensation',
                    'Off - no temperature probe reading', color: AppColors.warning);
              }
              return row(
                'Temperature compensation',
                data.tempCompensated ? 'Active (automatic)' : 'Not applied',
              );
            },
          ),
          ListenableBuilder(
            listenable: widget.calibration,
            builder: (_, __) {
              final last = widget.calibration.lastCalibration;
              if (last == null) {
                return row(
                  'Last calibration',
                  widget.calibration.historyError != null
                      ? 'Unavailable'
                      : (widget.calibration.historyLoading ? 'Loading...' : 'None stored'),
                );
              }
              return row(
                'Last calibration',
                '${DisplayFormat.dateTime(last.performedAt)}\n'
                'slope ${DisplayFormat.number(last.slopeAverage, digits: 1)} %'
                '${last.slopeStatus == null ? '' : ' (${last.slopeStatus})'}',
              );
            },
          ),
        ],
      ),
    );
  }
}
