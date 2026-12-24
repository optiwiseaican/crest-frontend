import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../models/probe.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/records_service.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/reason_dialog.dart';

/// Frame of the probe forms: sits high so the on-screen keyboard has room.
class _FormDialog extends StatelessWidget {
  const _FormDialog({
    required this.title,
    required this.children,
    required this.confirmLabel,
    required this.onConfirm,
    required this.busy,
    this.error,
  });

  final String title;
  final List<Widget> children;
  final String confirmLabel;
  final VoidCallback onConfirm;
  final bool busy;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !busy,
      child: Dialog(
        alignment: const Alignment(0, -0.7),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 12),
                ...children,
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      error!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: busy ? null : onConfirm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                        ),
                        child: busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : Text(confirmLabel),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const String _noSensor = '';

/// "No sensor" plus one entry per sensor id.
Widget _sensorDropdown({
  required String value,
  required List<String> sensorIds,
  required bool enabled,
  required ValueChanged<String> onChanged,
  String label = 'Sensor',
}) {
  final ids = {...sensorIds, if (value != _noSensor) value}.toList()..sort();
  return DropdownButtonFormField<String>(
    key: ValueKey('sensor-$value'),
    initialValue: value,
    isDense: true,
    isExpanded: true,
    decoration: appInputDecoration(label, icon: Icons.sensors_rounded),
    items: [
      const DropdownMenuItem(value: _noSensor, child: Text('No sensor')),
      for (final id in ids) DropdownMenuItem(value: id, child: Text(id)),
    ],
    onChanged: enabled ? (v) => onChanged(v ?? _noSensor) : null,
  );
}

/// Registers a probe, or edits the master data of [probe].
class ProbeDetailsDialog extends StatefulWidget {
  const ProbeDetailsDialog({super.key, this.probe, this.sensorIds = const []});

  final Probe? probe;
  final List<String> sensorIds;

  @override
  State<ProbeDetailsDialog> createState() => _ProbeDetailsDialogState();
}

class _ProbeDetailsDialogState extends State<ProbeDetailsDialog> {
  /// Text columns: label, icon, longest value, and what to enter if required.
  static const _texts = <String, (String, IconData, int, String?)>{
    'name': ('Probe name', Icons.label_outline_rounded, 80, 'the probe name'),
    'serial_number': ('Serial number', Icons.qr_code_2_rounded, 80, 'the serial number'),
    'probe_type': ('Probe type', Icons.science_outlined, 40, 'the probe type'),
    'manufacturer': ('Make', Icons.factory_outlined, 80, 'the make'),
    'model': ('Model (optional)', Icons.category_outlined, 80, null),
    'measurement_range': ('Measurement range (optional)', Icons.straighten_rounded, 60, null),
    'temperature_range': ('Temperature range (optional)', Icons.thermostat_rounded, 60, null),
    'notes': ('Remarks (optional)', Icons.notes_rounded, ProbeValidation.maxNotesLength, null),
  };
  static const _numbers = <String, (String, IconData, int)>{
    'operational_life_months': (
      'Operational life in months (0 = no limit)',
      Icons.hourglass_bottom_rounded,
      ProbeValidation.maxLifeMonths
    ),
    'calibration_interval_days': (
      'Calibration interval in days (0 = instrument setting)',
      Icons.event_repeat_rounded,
      ProbeValidation.maxIntervalDays
    ),
  };
  static const _dates = <String, String>{
    'manufacturing_date': 'Manufacturing date (optional)',
    'purchase_date': 'Purchase date (optional)',
    'activation_date': 'Activation date',
    'manufacturer_expiry_date': 'Manufacturer expiry date (optional)',
  };

  late final Map<String, TextEditingController> _fields = {
    'probe_id': TextEditingController(),
    for (final key in _texts.keys) key: TextEditingController(text: _stored(key) ?? ''),
    for (final key in _numbers.keys) key: TextEditingController(text: _stored(key) ?? '0'),
  };
  late final Map<String, String?> _days = {for (final key in _dates.keys) key: _stored(key)};
  late String? _technology = _stored('technology');
  late String _measures = _stored('measurement_type') ?? 'PH';
  String _sensorId = _noSensor;
  final _reason = TextEditingController();
  final Map<String, String?> _errors = {};
  bool _busy = false;
  String? _submitError;

  bool get _editing => widget.probe != null;

  String? _stored(String key) => widget.probe?.field(key);

  @override
  void dispose() {
    for (final controller in [..._fields.values, _reason]) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, String?> _check() => {
        if (!_editing) 'probe_id': ProbeValidation.probeId(_fields['probe_id']!.text),
        for (final MapEntry(:key, value: (_, _, max, what)) in _texts.entries)
          key: what == null
              ? ProbeValidation.optional(_fields[key]!.text, max)
              : ProbeValidation.required(_fields[key]!.text, what, max),
        for (final MapEntry(:key, value: (_, _, max)) in _numbers.entries)
          key: ProbeValidation.number(_fields[key]!.text, max),
        if (_editing) 'reason': ReasonRules.validate(_reason.text),
      };

  /// The form's values as the backend stores them; blank text is null.
  Map<String, Object?> get _values => {
        for (final key in _texts.keys)
          key: _fields[key]!.text.trim().isEmpty ? null : _fields[key]!.text.trim(),
        for (final key in _numbers.keys) key: int.tryParse(_fields[key]!.text.trim()) ?? 0,
        'technology': _technology,
        'measurement_type': _measures,
        ..._days,
      };

  Future<void> _submit() async {
    if (_busy) return;
    final errors = _check();
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
      _submitError = errors.values.any((e) => e != null) ? 'Check the marked fields.' : null;
    });
    if (_submitError != null) return;

    final values = _values;
    if (_editing) {
      values.removeWhere((key, value) => (value == 0 ? null : value?.toString()) ==
          (_stored(key) == '0' ? null : _stored(key)));
      if (values.isEmpty) {
        setState(() => _submitError = 'Nothing was changed.');
        return;
      }
    }
    setState(() => _busy = true);
    try {
      final String message;
      if (_editing) {
        message = await ProbeService.update(widget.probe!.probeId, values, _reason.text);
      } else {
        final probe = await ProbeService.register({
          'probe_id': _fields['probe_id']!.text.trim(),
          'sensor_id': _sensorId,
          ...values,
        });
        message = 'Probe ${probe.probeId} registered';
      }
      if (mounted) Navigator.of(context).pop(message);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _submitError = e.userMessage;
      });
    }
  }

  Widget _padded(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 10), child: child);

  Widget _field(String key, String label, IconData icon, {bool number = false}) =>
      _padded(OnscreenKeyboardTextField(
        controller: _fields[key],
        enabled: !_busy,
        keyboardType: number ? TextInputType.number : null,
        style: const TextStyle(fontSize: 14, color: AppColors.textDark),
        decoration: appInputDecoration(label, icon: icon, errorText: _errors[key]),
      ));

  Widget _text(String key) => _field(key, _texts[key]!.$1, _texts[key]!.$2);

  Widget _number(String key) => _field(key, _numbers[key]!.$1, _numbers[key]!.$2, number: true);

  Widget _choice<T>(String label, IconData icon, T value, Map<T, String> options,
          ValueChanged<T?> onChanged) =>
      _padded(DropdownButtonFormField<T>(
        initialValue: value,
        isDense: true,
        isExpanded: true,
        decoration: appInputDecoration(label, icon: icon),
        items: [
          for (final MapEntry(:key, value: text) in options.entries)
            DropdownMenuItem(value: key, child: Text(text)),
        ],
        onChanged: _busy ? null : (v) => setState(() => onChanged(v)),
      ));

  Widget _date(String key, {bool clearable = true}) {
    final value = _days[key];
    return _padded(InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: _busy ? null : () => _pickDate(key),
      child: InputDecorator(
        isEmpty: value == null,
        decoration: appInputDecoration(
          _dates[key]!,
          icon: Icons.event_outlined,
          suffixIcon: value == null || !clearable
              ? null
              : IconButton(
                  tooltip: 'Clear the date',
                  onPressed: _busy ? null : () => setState(() => _days[key] = null),
                  icon: const Icon(Icons.clear_rounded, size: 18),
                ),
        ),
        child: value == null
            ? null
            : Text(value, style: const TextStyle(fontSize: 14, color: AppColors.textDark)),
      ),
    ));
  }

  Future<void> _pickDate(String key) async {
    final now = DateTime.now();
    final past = key != 'manufacturer_expiry_date';
    final first = DateTime(2000), last = past ? now : DateTime(now.year + 50);
    var initial = DateTime.tryParse(_days[key] ?? '') ?? now;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final day = await showDatePicker(
        context: context, initialDate: initial, firstDate: first, lastDate: last);
    if (day == null || !mounted) return;
    setState(() => _days[key] = day.toIso8601String().substring(0, 10));
  }

  @override
  Widget build(BuildContext context) {
    final activated = widget.probe?.field('activated_at') != null;
    return _FormDialog(
      title: _editing ? 'Edit ${widget.probe!.probeId}' : 'Register Probe',
      confirmLabel: _editing ? 'Save' : 'Register',
      onConfirm: _submit,
      busy: _busy,
      error: _submitError,
      children: [
        if (!_editing) ...[
          const Text(
            'A new probe starts as Registered. Activate it before it is used.',
            style: TextStyle(fontSize: 12, color: AppColors.textMedium),
          ),
          const SizedBox(height: 12),
          _field('probe_id', 'Probe ID (blank = next number)', Icons.tag_rounded),
        ],
        for (final key in ['name', 'serial_number', 'probe_type', 'manufacturer', 'model'])
          _text(key),
        if (!_editing && _measures == 'PH')
          _padded(_sensorDropdown(
            value: _sensorId,
            sensorIds: widget.sensorIds,
            enabled: !_busy,
            onChanged: (v) => setState(() => _sensorId = v),
            label: 'Sensor (optional)',
          )),
        _choice<String?>(
          'Technology (optional)',
          Icons.settings_input_antenna_rounded,
          _technology,
          {
            null: 'Not stated',
            for (final t in {'Wired', 'Wireless', if (_technology != null) _technology!}) t: t,
          },
          (v) => _technology = v,
        ),
        // What a fitted probe measures cannot change.
        if (widget.probe?.sensorId == null)
          _choice<String>('Measures', Icons.speed_rounded, _measures, const {'PH': 'pH', 'EC': 'EC'},
              (v) {
            _measures = v ?? 'PH';
            if (_measures != 'PH') _sensorId = _noSensor;
          }),
        _text('measurement_range'),
        _text('temperature_range'),
        _date('manufacturing_date'),
        _date('purchase_date'),
        if (activated) _date('activation_date', clearable: false),
        _date('manufacturer_expiry_date'),
        _number('operational_life_months'),
        _number('calibration_interval_days'),
        _text('notes'),
        if (_editing) ...[
          const SizedBox(height: 4),
          ReasonField(controller: _reason, enabled: !_busy, errorText: _errors['reason']),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// The statuses this user may move [probe] to: retiring has its own permission.
List<String> allowedProbeTargets(Probe probe) => [
      for (final status in probe.allowedTransitions)
        if (AuthService.can(status == ProbeStatus.retired ? 'retire_probes' : 'manage_probes'))
          status,
    ];

class ProbeStatusDialog extends StatefulWidget {
  const ProbeStatusDialog({super.key, required this.probe, required this.statuses});

  final Probe probe;
  final List<ProbeStatusInfo> statuses;

  @override
  State<ProbeStatusDialog> createState() => _ProbeStatusDialogState();
}

class _ProbeStatusDialogState extends State<ProbeStatusDialog> {
  final _reason = TextEditingController();
  late final List<String> _targets = allowedProbeTargets(widget.probe);
  late String _target = _targets.first;
  String? _reasonError;
  String? _submitError;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String? _meaningOf(String status) {
    for (final info in widget.statuses) {
      if (info.key == status && info.meaning.isNotEmpty) return info.meaning;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final reasonError = ReasonRules.validate(_reason.text);
    setState(() {
      _reasonError = reasonError;
      _submitError = null;
    });
    if (reasonError != null) return;

    setState(() => _busy = true);
    try {
      final message =
          await ProbeService.changeStatus(widget.probe.probeId, _target, _reason.text);
      if (mounted) Navigator.of(context).pop(message);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _submitError = e.userMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final meaning = _meaningOf(_target);
    final color = ProbeStatus.colorOf(_target);
    return _FormDialog(
      title: 'Change Status of ${widget.probe.probeId}',
      confirmLabel: 'Set $_target',
      onConfirm: _submit,
      busy: _busy,
      error: _submitError,
      children: [
        Text(
          'Current status: ${widget.probe.status}',
          style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: ValueKey('status-$_target'),
          initialValue: _target,
          isDense: true,
          isExpanded: true,
          decoration: appInputDecoration('New status', icon: Icons.published_with_changes_rounded),
          items: [
            for (final status in _targets)
              DropdownMenuItem(value: status, child: Text(status)),
          ],
          onChanged: _busy ? null : (v) => setState(() => _target = v ?? _target),
        ),
        if (meaning != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$_target: $meaning',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        ReasonField(
          controller: _reason,
          enabled: !_busy,
          label: 'Reason',
          errorText: _reasonError,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class ProbeAssignDialog extends StatefulWidget {
  const ProbeAssignDialog({super.key, required this.probe, required this.sensorIds});

  final Probe probe;
  final List<String> sensorIds;

  @override
  State<ProbeAssignDialog> createState() => _ProbeAssignDialogState();
}

class _ProbeAssignDialogState extends State<ProbeAssignDialog> {
  final _reason = TextEditingController();
  late String _sensorId = widget.probe.sensorId ?? _noSensor;
  String? _reasonError;
  String? _submitError;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final current = widget.probe.sensorId ?? _noSensor;
    if (_sensorId == current) {
      setState(() => _submitError = 'The probe is already assigned there.');
      return;
    }
    final reasonError = ReasonRules.validate(_reason.text);
    setState(() {
      _reasonError = reasonError;
      _submitError = null;
    });
    if (reasonError != null) return;

    setState(() => _busy = true);
    try {
      final message = await ProbeService.assign(
        widget.probe.probeId,
        _sensorId == _noSensor ? null : _sensorId,
        _reason.text,
      );
      if (mounted) Navigator.of(context).pop(message);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _submitError = e.userMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormDialog(
      title: 'Assign ${widget.probe.probeId}',
      confirmLabel: 'Assign',
      onConfirm: _submit,
      busy: _busy,
      error: _submitError,
      children: [
        const Text(
          'Choose the sensor this probe is fitted to. The sensor must be calibrated '
          'again with this probe before it can measure.',
          style: TextStyle(fontSize: 12, color: AppColors.textMedium),
        ),
        const SizedBox(height: 12),
        _sensorDropdown(
          value: _sensorId,
          sensorIds: widget.sensorIds,
          enabled: !_busy,
          onChanged: (v) => setState(() => _sensorId = v),
        ),
        const SizedBox(height: 12),
        ReasonField(
          controller: _reason,
          enabled: !_busy,
          label: 'Reason',
          errorText: _reasonError,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
