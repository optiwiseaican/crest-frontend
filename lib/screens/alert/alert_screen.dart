import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../services/alert_service.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/websocket_service.dart';
import '../../state/device_store.dart';
import '../../utils/json_parse.dart';
import '../../utils/validators.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/change_reason.dart';
import '../../widgets/glass.dart';
import '../../widgets/reason_dialog.dart';

/// One alert as shown in the list.
class AlertItem {
  final String id;
  final String title;
  final String message;
  final String severity; // info | warning | critical
  final String? sensorId;
  final DateTime? createdAt;
  final bool isActive;
  final bool acknowledged;

  const AlertItem({
    required this.id,
    required this.title,
    required this.message,
    required this.severity,
    required this.sensorId,
    required this.createdAt,
    required this.isActive,
    required this.acknowledged,
  });

  factory AlertItem.fromJson(Map<String, dynamic> json) => AlertItem(
        id: parseString(json['id']),
        title: parseString(json['title'], fallback: 'Alert'),
        message: parseString(json['message']),
        severity: parseString(json['severity'], fallback: 'info').toLowerCase(),
        sensorId: parseStringOrNull(json['sensor_id']),
        createdAt: parseDateTime(json['created_at']),
        isActive: parseBool(json['is_active']),
        acknowledged: parseBool(json['acknowledged']),
      );

  Color get color => switch (severity) {
        'critical' => AppColors.error,
        'warning' => AppColors.warning,
        _ => AppColors.info,
      };

  IconData get icon => switch (severity) {
        'critical' => Icons.error_outline_rounded,
        'warning' => Icons.warning_amber_rounded,
        _ => Icons.info_outline_rounded,
      };

  String timeAgo({DateTime? now}) {
    final at = createdAt;
    if (at == null) return '';
    final diff = (now ?? DateTime.now()).difference(at);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

/// What a threshold form edits: a sensor type and, for pH, optionally one
/// sensor. Without a sensor it is the default row used by every sensor that
/// has no thresholds of its own.
class ThresholdTarget {
  final String sensorType; // ph | temperature
  final String? sensorId;

  const ThresholdTarget(this.sensorType, [this.sensorId]);

  bool get isTemperature => sensorType == 'temperature';

  String get label {
    if (isTemperature) return 'Temperature - all sensors';
    return sensorId == null ? 'pH - all sensors (default)' : 'pH - $sensorId';
  }

  double get lowest => isTemperature ? -20 : Validators.minPh;
  double get highest => isTemperature ? 150 : Validators.maxPh;
  String get unit => isTemperature ? '°C' : 'pH';

  @override
  bool operator ==(Object other) =>
      other is ThresholdTarget && other.sensorType == sensorType && other.sensorId == sensorId;

  @override
  int get hashCode => Object.hash(sensorType, sensorId);
}

/// Alerts and alert thresholds. Shown inside the dashboard shell (no
/// Scaffold of its own). Viewing needs `view_alert_history`.
class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key});

  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> {
  List<AlertItem> _alerts = const [];
  Map<String, dynamic> _summary = const {};
  bool _loading = true;
  String? _error;

  bool _activeOnly = true;
  String? _severity; // null = all
  bool _showThresholds = false; // narrow layout only

  final Set<String> _busyAlertIds = {};
  StreamSubscription<Map<String, dynamic>>? _liveAlerts;
  Timer? _reloadDebounce;
  int _requestId = 0;

  bool get _canAcknowledge => AuthService.can('acknowledge_alerts');

  @override
  void initState() {
    super.initState();
    _load();
    // New, acknowledged and resolved alerts arrive as events; a short delay
    // folds a burst of them into one reload.
    _liveAlerts = WSService.I.alerts.listen((_) {
      _reloadDebounce?.cancel();
      _reloadDebounce = Timer(const Duration(milliseconds: 400), () {
        if (mounted) _load(quiet: true);
      });
    });
  }

  @override
  void dispose() {
    _liveAlerts?.cancel();
    _reloadDebounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    final request = ++_requestId;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final result = await AlertService.getAlerts(
        activeOnly: _activeOnly ? true : null,
        severity: _severity,
        limit: 200,
      );
      final summary = await AlertService.getAlertSummary();
      if (!mounted || request != _requestId) return;
      setState(() {
        _alerts = [
          for (final alert in asJsonList(result['alerts']))
            if (alert is Map) AlertItem.fromJson(asJsonMap(alert)),
        ];
        _summary = asJsonMap(summary['summary']);
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        // A failed background refresh keeps the list that is on screen.
        if (!quiet || _alerts.isEmpty) _error = e.userMessage;
      });
    }
  }

  Future<void> _act(AlertItem alert, {required bool dismiss}) async {
    if (_busyAlertIds.contains(alert.id)) return;
    setState(() => _busyAlertIds.add(alert.id));
    try {
      if (dismiss) {
        await AlertService.dismissAlert(alert.id);
      } else {
        await AlertService.acknowledgeAlert(alert.id);
      }
      if (!mounted) return;
      AppSnack.success(context, dismiss ? 'Alert dismissed' : 'Alert acknowledged');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _busyAlertIds.remove(alert.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(wide),
            const SizedBox(height: 10),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 4, child: ThresholdPanel(onSaved: () => _load(quiet: true))),
                        const SizedBox(width: 12),
                        Expanded(flex: 6, child: _buildAlertsPanel()),
                      ],
                    )
                  : (_showThresholds
                      ? ThresholdPanel(onSaved: () => _load(quiet: true))
                      : _buildAlertsPanel()),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(bool wide) {
    final active = parseInt(_summary['total_active']);
    final unacknowledged = parseInt(_summary['unacknowledged']);
    return Row(
      children: [
        Expanded(
          child: Text(
            _summary.isEmpty ? '' : '$active active, $unacknowledged not acknowledged',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active > 0 ? AppColors.error : AppColors.textMedium,
            ),
          ),
        ),
        if (!wide)
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: false, label: Text('Alerts')),
              ButtonSegment(value: true, label: Text('Thresholds')),
            ],
            selected: {_showThresholds},
            onSelectionChanged: (s) => setState(() => _showThresholds = s.first),
          ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
        ),
      ],
    );
  }

  Widget _buildAlertsPanel() {
    final Widget body;
    if (_loading && _alerts.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = ErrorRetry(message: _error!, onRetry: _load);
    } else if (_alerts.isEmpty) {
      body = EmptyState(
        icon: Icons.check_circle_outline_rounded,
        message: _activeOnly ? 'No active alerts' : 'No alerts recorded',
      );
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.all(10),
        itemCount: _alerts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) => _buildAlertCard(_alerts[index]),
      );
    }

    return GlassContainer(
      padding: EdgeInsets.zero,
      borderRadius: 14,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Active only', style: TextStyle(fontSize: 12)),
                  selected: _activeOnly,
                  onSelected: (v) {
                    setState(() => _activeOnly = v);
                    _load();
                  },
                ),
                const Spacer(),
                DropdownButtonHideUnderline(
                  child: DropdownButton<String?>(
                    value: _severity,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('All severities')),
                      DropdownMenuItem(value: 'critical', child: Text('Critical')),
                      DropdownMenuItem(value: 'warning', child: Text('Warning')),
                      DropdownMenuItem(value: 'info', child: Text('Info')),
                    ],
                    onChanged: (v) {
                      setState(() => _severity = v);
                      _load();
                    },
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _buildAlertCard(AlertItem alert) {
    final busy = _busyAlertIds.contains(alert.id);
    final state = !alert.isActive
        ? 'Resolved'
        : (alert.acknowledged ? 'Acknowledged' : 'Needs attention');
    final meta = [
      if (alert.sensorId != null) alert.sensorId!,
      alert.timeAgo(),
      state,
    ].where((s) => s.isNotEmpty).join('  •  ');

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
      decoration: BoxDecoration(
        color: alert.color.withValues(alpha: alert.isActive ? 0.07 : 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: alert.color.withValues(alpha: alert.isActive ? 0.35 : 0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(alert.icon, color: alert.color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                if (alert.message.isNotEmpty)
                  Text(
                    alert.message,
                    style: const TextStyle(fontSize: 12, color: AppColors.textDark),
                  ),
                const SizedBox(height: 2),
                Text(meta, style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
              ],
            ),
          ),
          if (alert.isActive && _canAcknowledge)
            busy
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!alert.acknowledged)
                        IconButton(
                          tooltip: 'Acknowledge',
                          onPressed: () => _act(alert, dismiss: false),
                          icon: const Icon(Icons.done_rounded, color: AppColors.success),
                        ),
                      IconButton(
                        tooltip: 'Dismiss',
                        onPressed: () => _act(alert, dismiss: true),
                        icon: const Icon(Icons.close_rounded, color: AppColors.textMedium),
                      ),
                    ],
                  ),
        ],
      ),
    );
  }
}

/// The alert-threshold form. Editing needs `configure_alerts` or
/// `configure_device`; everyone else sees the values read-only.
class ThresholdPanel extends StatefulWidget {
  final VoidCallback? onSaved;

  const ThresholdPanel({super.key, this.onSaved});

  @override
  State<ThresholdPanel> createState() => _ThresholdPanelState();
}

class _ThresholdPanelState extends State<ThresholdPanel> {
  static const List<String> _severities = ['Info', 'Warning', 'Critical'];

  final _minController = TextEditingController();
  final _maxController = TextEditingController();

  ThresholdTarget _target = const ThresholdTarget('ph');
  String _mode = ThresholdMode.both;
  String _severity = 'Warning';
  bool _enabled = true;

  /// The selected sensor has no thresholds of its own; the values shown are
  /// the defaults it currently follows.
  bool _inherited = false;

  /// Nothing is stored for the target yet.
  bool _noSettings = false;

  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _minError;
  String? _maxError;
  int _requestId = 0;

  bool get _canConfigure => AuthService.canAny(const ['configure_alerts', 'configure_device']);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _minController.dispose();
    _maxController.dispose();
    super.dispose();
  }

  List<ThresholdTarget> get _targets => [
        const ThresholdTarget('ph'),
        for (final id in DeviceStore.I.getSensorIds()) ThresholdTarget('ph', id),
        const ThresholdTarget('temperature'),
      ];

  static String _format(dynamic value) {
    final number = parseDoubleOrNull(value);
    if (number == null) return '';
    final text = number.toStringAsFixed(2);
    return text.endsWith('.00')
        ? text.substring(0, text.length - 3)
        : (text.endsWith('0') ? text.substring(0, text.length - 1) : text);
  }

  Future<void> _loadSettings() async {
    final request = ++_requestId;
    final target = _target;
    setState(() {
      _loading = true;
      _loadError = null;
      _minError = null;
      _maxError = null;
    });

    try {
      Map<String, dynamic>? settings;
      final sensorId = target.sensorId;
      if (sensorId != null) {
        final result = await AlertService.getSensorAlertSettings(target.sensorType, sensorId);
        final raw = result['settings'];
        settings = raw is Map ? asJsonMap(raw) : null;
      } else {
        try {
          final data = await ApiClient.getMap('/api/alerts/settings/${target.sensorType}');
          final raw = data['settings'];
          settings = raw is Map ? asJsonMap(raw) : null;
        } on ApiException catch (e) {
          if (!e.isNotFound) rethrow;
        }
      }
      if (!mounted || request != _requestId) return;

      // Always replace every field, so nothing from the previously selected
      // sensor is left in the form.
      setState(() {
        _loading = false;
        _noSettings = settings == null;
        _inherited = settings != null && parseBool(settings['inherited']);
        final mode = parseString(settings?['mode'], fallback: ThresholdMode.both);
        _mode = ThresholdMode.all.contains(mode) ? mode : ThresholdMode.both;
        final severity = parseString(settings?['severity'], fallback: 'Warning');
        _severity = _severities.contains(severity) ? severity : 'Warning';
        _enabled = settings == null ? false : parseBool(settings['enabled']);
        _minController.text = _format(settings?['min_value']);
        _maxController.text = _format(settings?['max_value']);
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _loadError = e.userMessage;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final target = _target;
    final check = validateThresholds(
      mode: _mode,
      minText: _minController.text,
      maxText: _maxController.text,
      lowest: target.lowest,
      highest: target.highest,
    );
    setState(() {
      _minError = check.minError;
      _maxError = check.maxError;
    });
    if (!check.isValid) return;

    // A controlled change: the instrument refuses it without a reason.
    final reason = await ReasonDialog.show(
      context,
      message: 'Explain why the alert thresholds for ${target.label} are being changed.',
    );
    if (reason == null || !mounted) return;

    setState(() => _saving = true);
    // The backend stores both limits; the one the mode does not use is sent
    // as the end of the allowed range.
    final body = {
      'mode': _mode,
      'min_value': check.min ?? target.lowest,
      'max_value': check.max ?? target.highest,
      'enabled': _enabled,
      'severity': _severity,
    };

    try {
      await ChangeReason.run(
        context,
        (r) => AlertService.updateSensorAlertSettings(
            target.sensorType, target.sensorId, body, reason: r),
        reason: reason,
      );
      if (!mounted) return;
      AppSnack.success(context, 'Thresholds saved for ${target.label}');
      widget.onSaved?.call();
      await _loadSettings();
    } on ApiException catch (e) {
      if (mounted && e is! ChangeReasonCancelled) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: EdgeInsets.zero,
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, color: AppColors.primary, size: 18),
                SizedBox(width: 8),
                Text(
                  'Alert Thresholds',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textDark,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: ValueListenableBuilder(
              // Rebuilds the sensor list when sensors appear or disappear.
              valueListenable: DeviceStore.I.sensors,
              builder: (context, _, __) => SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: _buildForm(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    final targets = _targets;
    if (!targets.contains(_target)) targets.add(_target);
    final editable = _canConfigure && !_saving && !_loading && _loadError == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<ThresholdTarget>(
          key: ValueKey(_target),
          initialValue: _target,
          isExpanded: true,
          decoration: appInputDecoration('Applies to'),
          items: [
            for (final target in targets)
              DropdownMenuItem(value: target, child: Text(target.label)),
          ],
          onChanged: _saving
              ? null
              : (target) {
                  if (target == null || target == _target) return;
                  setState(() => _target = target);
                  _loadSettings();
                },
        ),
        const SizedBox(height: 10),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError != null)
          ErrorRetry(message: _loadError!, onRetry: _loadSettings)
        else ...[
          if (_inherited)
            _notice(
              '${_target.sensorId} has no thresholds of its own and follows the default '
              'shown here. Saving creates thresholds for this sensor only.',
            )
          else if (_noSettings)
            _notice('No thresholds are stored yet. Fill in the form and save.'),
          DropdownButtonFormField<String>(
            key: ValueKey('mode-$_mode'),
            initialValue: _mode,
            isExpanded: true,
            decoration: appInputDecoration('Alert when'),
            items: const [
              DropdownMenuItem(value: ThresholdMode.both, child: Text('Below min or above max')),
              DropdownMenuItem(value: ThresholdMode.minOnly, child: Text('Below min only')),
              DropdownMenuItem(value: ThresholdMode.maxOnly, child: Text('Above max only')),
            ],
            onChanged: editable
                ? (mode) => setState(() {
                      _mode = mode ?? _mode;
                      _minError = null;
                      _maxError = null;
                    })
                : null,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (ThresholdMode.usesMin(_mode))
                Expanded(child: _numberField(_minController, 'Min (${_target.unit})', _minError, editable)),
              if (_mode == ThresholdMode.both) const SizedBox(width: 10),
              if (ThresholdMode.usesMax(_mode))
                Expanded(child: _numberField(_maxController, 'Max (${_target.unit})', _maxError, editable)),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: ValueKey('severity-$_severity'),
            initialValue: _severity,
            isExpanded: true,
            decoration: appInputDecoration('Severity'),
            items: [
              for (final severity in _severities)
                DropdownMenuItem(value: severity, child: Text(severity)),
            ],
            onChanged: editable ? (v) => setState(() => _severity = v ?? _severity) : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              'Alerts enabled',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            value: _enabled,
            onChanged: editable ? (v) => setState(() => _enabled = v) : null,
          ),
          const SizedBox(height: 6),
          if (_canConfigure)
            ElevatedButton(
              onPressed: editable ? _save : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Save Thresholds'),
            )
          else
            const Text(
              'You can view these thresholds but do not have permission to change them.',
              style: TextStyle(fontSize: 12, color: AppColors.textMedium),
            ),
        ],
      ],
    );
  }

  Widget _notice(String text) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
    );
  }

  Widget _numberField(
    TextEditingController controller,
    String label,
    String? error,
    bool editable,
  ) {
    return OnscreenKeyboardTextField(
      controller: controller,
      enabled: editable,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      style: const TextStyle(fontSize: 14, color: AppColors.textDark),
      decoration: appInputDecoration(label, errorText: error),
    );
  }
}
