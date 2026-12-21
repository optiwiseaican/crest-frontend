import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../models/probe.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/records_service.dart';
import '../../state/device_store.dart';
import '../../utils/display_format.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';
import '../../widgets/reason_dialog.dart';

/// The probe (electrode) registry: every probe with its lifecycle status and
/// the sensor it is fitted to. Needs `view_device_status`; registering and
/// changing probes needs `manage_probes`. Shown inside the dashboard shell
/// (no Scaffold of its own), opened from the devices page.
class ProbesScreen extends StatefulWidget {
  /// Returns to the devices page; null when the screen is a page of its own.
  final VoidCallback? onBack;

  const ProbesScreen({super.key, this.onBack});

  static const String explanation =
      'A sensor needs an Active probe before it can be calibrated or measured. '
      'A calibration belongs to the probe it was made with: fitting a different probe '
      'requires a new calibration.';

  @override
  State<ProbesScreen> createState() => _ProbesScreenState();
}

class _ProbesScreenState extends State<ProbesScreen> {
  List<Probe> _probes = const [];
  List<ProbeStatusInfo> _statuses = const [];
  bool _loading = true;
  String? _error;

  bool get _canManage => AuthService.can('manage_probes');

  @override
  void initState() {
    super.initState();
    if (AuthService.can('view_device_status')) _load();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final (probes, statuses) = await ProbeService.list();
      if (!mounted) return;
      setState(() {
        _probes = probes;
        _statuses = statuses;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!quiet || _probes.isEmpty) _error = e.userMessage;
      });
      if (quiet) AppSnack.error(context, e.userMessage);
    }
  }

  /// Sensor ids to offer: the live ones plus any a probe already names.
  List<String> get _sensorIds {
    final ids = <String>{
      ...DeviceStore.I.sensors.value.keys,
      for (final probe in _probes)
        if (probe.sensorId != null) probe.sensorId!,
    }.toList()
      ..sort();
    return ids;
  }

  Future<void> _afterChange(String? message) async {
    if (message == null || !mounted) return;
    AppSnack.success(context, message);
    await _load(quiet: true);
  }

  Future<void> _register() async => _afterChange(await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _RegisterProbeDialog(sensorIds: _sensorIds),
      ));

  Future<void> _changeStatus(Probe probe) async => _afterChange(await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ProbeStatusDialog(probe: probe, statuses: _statuses),
      ));

  Future<void> _assign(Probe probe) async => _afterChange(await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ProbeAssignDialog(probe: probe, sensorIds: _sensorIds),
      ));

  void _history(Probe probe) => showDialog<void>(
        context: context,
        builder: (_) => _ProbeHistoryDialog(probeId: probe.probeId),
      );

  @override
  Widget build(BuildContext context) {
    if (!AuthService.can('view_device_status')) {
      return const NoAccess(what: 'viewing probes');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Probes',
          onBack: widget.onBack,
          backTooltip: 'Back to devices',
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
            ),
            if (_canManage)
              PrimaryActionButton(
                label: 'Register probe',
                icon: Icons.add_rounded,
                onPressed: _loading || _error != null ? null : _register,
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _load);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const InfoNote(ProbesScreen.explanation),
        if (_probes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: EmptyState(
              icon: Icons.science_outlined,
              message: _canManage
                  ? 'No probe is registered yet. Register the probe fitted to each sensor.'
                  : 'No probe is registered yet.',
            ),
          ),
        for (final probe in _probes) ...[
          _ProbeCard(
            probe: probe,
            canManage: _canManage,
            onHistory: () => _history(probe),
            onStatus: () => _changeStatus(probe),
            onAssign: () => _assign(probe),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ProbeCard extends StatelessWidget {
  const _ProbeCard({
    required this.probe,
    required this.canManage,
    required this.onHistory,
    required this.onStatus,
    required this.onAssign,
  });

  final Probe probe;
  final bool canManage;
  final VoidCallback onHistory;
  final VoidCallback onStatus;
  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    final color = ProbeStatus.colorOf(probe.status);
    final facts = [
      'S/N ${probe.serialNumber.isEmpty ? '--' : probe.serialNumber}',
      if (probe.makeAndModel != null) probe.makeAndModel!,
      probe.sensorId == null ? 'Not assigned to a sensor' : 'Sensor ${probe.sensorId}',
    ].join('  •  ');

    return GlassContainer(
      padding: const EdgeInsets.all(12),
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.science_outlined, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  probe.probeId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(label: probe.status, color: color),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            facts,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textDark,
            ),
          ),
          if (probe.statusMeaning != null)
            Text(
              probe.statusMeaning!,
              style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            alignment: WrapAlignment.end,
            children: [
              TextButton.icon(
                onPressed: onHistory,
                icon: const Icon(Icons.history_rounded, size: 16),
                label: const Text('History', style: TextStyle(fontSize: 12)),
              ),
              if (canManage && probe.canAssign)
                TextButton.icon(
                  onPressed: onAssign,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: const Text('Assign to sensor', style: TextStyle(fontSize: 12)),
                ),
              if (canManage && probe.canChangeStatus)
                TextButton.icon(
                  onPressed: onStatus,
                  icon: const Icon(Icons.published_with_changes_rounded, size: 16),
                  label: const Text('Change status', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dialogs
// ---------------------------------------------------------------------------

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

class _RegisterProbeDialog extends StatefulWidget {
  const _RegisterProbeDialog({required this.sensorIds});

  final List<String> sensorIds;

  @override
  State<_RegisterProbeDialog> createState() => _RegisterProbeDialogState();
}

class _RegisterProbeDialogState extends State<_RegisterProbeDialog> {
  final _probeId = TextEditingController();
  final _serial = TextEditingController();
  final _manufacturer = TextEditingController();
  final _model = TextEditingController();
  final _notes = TextEditingController();
  String _sensorId = _noSensor;
  final Map<String, String?> _errors = {};
  bool _busy = false;
  String? _submitError;

  @override
  void dispose() {
    for (final c in [_probeId, _serial, _manufacturer, _model, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final errors = <String, String?>{
      'probe_id': ProbeValidation.probeId(_probeId.text),
      'serial': ProbeValidation.serialNumber(_serial.text),
      'manufacturer': ProbeValidation.optional(_manufacturer.text, ProbeValidation.maxMakeLength),
      'model': ProbeValidation.optional(_model.text, ProbeValidation.maxMakeLength),
      'notes': ProbeValidation.optional(_notes.text, ProbeValidation.maxNotesLength),
    };
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
      _submitError = null;
    });
    if (errors.values.any((e) => e != null)) return;

    setState(() => _busy = true);
    try {
      final probe = await ProbeService.register(
        probeId: _probeId.text,
        serialNumber: _serial.text,
        manufacturer: _manufacturer.text,
        model: _model.text,
        sensorId: _sensorId == _noSensor ? null : _sensorId,
        notes: _notes.text,
      );
      if (mounted) Navigator.of(context).pop('Probe ${probe.probeId} registered');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _submitError = e.userMessage;
      });
    }
  }

  Widget _field(TextEditingController controller, String key, String label, IconData icon) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: OnscreenKeyboardTextField(
          controller: controller,
          enabled: !_busy,
          style: const TextStyle(fontSize: 14, color: AppColors.textDark),
          decoration: appInputDecoration(label, icon: icon, errorText: _errors[key]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return _FormDialog(
      title: 'Register Probe',
      confirmLabel: 'Register',
      onConfirm: _submit,
      busy: _busy,
      error: _submitError,
      children: [
        const Text(
          'A new probe starts as Registered and is not in service yet. '
          'Activate it once it is fitted to its sensor.',
          style: TextStyle(fontSize: 12, color: AppColors.textMedium),
        ),
        const SizedBox(height: 12),
        _field(_probeId, 'probe_id', 'Probe ID', Icons.tag_rounded),
        _field(_serial, 'serial', 'Serial number', Icons.qr_code_2_rounded),
        _field(_manufacturer, 'manufacturer', 'Manufacturer (optional)', Icons.factory_outlined),
        _field(_model, 'model', 'Model (optional)', Icons.category_outlined),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _sensorDropdown(
            value: _sensorId,
            sensorIds: widget.sensorIds,
            enabled: !_busy,
            onChanged: (v) => setState(() => _sensorId = v),
            label: 'Sensor (optional)',
          ),
        ),
        _field(_notes, 'notes', 'Notes (optional)', Icons.notes_rounded),
      ],
    );
  }
}

class _ProbeStatusDialog extends StatefulWidget {
  const _ProbeStatusDialog({required this.probe, required this.statuses});

  final Probe probe;
  final List<ProbeStatusInfo> statuses;

  @override
  State<_ProbeStatusDialog> createState() => _ProbeStatusDialogState();
}

class _ProbeStatusDialogState extends State<_ProbeStatusDialog> {
  final _reason = TextEditingController();
  late String _target = widget.probe.allowedTransitions.first;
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
            for (final status in widget.probe.allowedTransitions)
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

class _ProbeAssignDialog extends StatefulWidget {
  const _ProbeAssignDialog({required this.probe, required this.sensorIds});

  final Probe probe;
  final List<String> sensorIds;

  @override
  State<_ProbeAssignDialog> createState() => _ProbeAssignDialogState();
}

class _ProbeAssignDialogState extends State<_ProbeAssignDialog> {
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

class _ProbeHistoryDialog extends StatefulWidget {
  const _ProbeHistoryDialog({required this.probeId});

  final String probeId;

  @override
  State<_ProbeHistoryDialog> createState() => _ProbeHistoryDialogState();
}

class _ProbeHistoryDialogState extends State<_ProbeHistoryDialog> {
  Probe? _probe;
  List<ProbeEvent> _events = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final (probe, events) = await ProbeService.get(widget.probeId);
      if (!mounted) return;
      setState(() {
        _probe = probe;
        _events = events;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final probe = _probe;
    final Widget content;
    if (_error != null) {
      content = SizedBox(height: 160, child: ErrorRetry(message: _error!, onRetry: _load));
    } else if (probe == null) {
      content = const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailLine('Status', probe.status),
          DetailLine('Serial number', probe.serialNumber),
          DetailLine('Manufacturer', probe.manufacturer),
          DetailLine('Model', probe.model),
          DetailLine('Sensor', probe.sensorId ?? 'Not assigned'),
          DetailLine(
            'Registered',
            [
              DisplayFormat.dateTime(probe.registeredAt),
              if (probe.registeredBy != null) 'by ${probe.registeredBy}',
            ].join(' '),
          ),
          if (probe.activatedAt != null)
            DetailLine('Activated', DisplayFormat.dateTime(probe.activatedAt)),
          if (probe.retiredAt != null)
            DetailLine('Retired', DisplayFormat.dateTime(probe.retiredAt)),
          if (probe.notes != null) DetailLine('Notes', probe.notes),
          const Divider(height: 20, color: AppColors.border),
          const Text(
            'History',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textDark),
          ),
          const SizedBox(height: 4),
          if (_events.isEmpty)
            const Text(
              'No events recorded.',
              style: TextStyle(fontSize: 12, color: AppColors.textMedium),
            ),
          for (final event in _events) _eventTile(event),
        ],
      );
    }
    return AppDialog(title: 'Probe ${widget.probeId}', child: content);
  }

  Widget _eventTile(ProbeEvent event) {
    final headline = [
      event.label,
      if (event.transition != null) event.transition!,
      if (event.sensorId != null) 'sensor ${event.sensorId}',
    ].join('  •  ');
    final who = [
      DisplayFormat.dateTime(event.createdAt, seconds: true),
      if (event.performedBy != null) 'by ${event.performedBy}',
    ].join(' ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            headline,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
            ),
          ),
          Text(who, style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
          if (event.detail != null)
            Text(event.detail!, style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
          if (event.reason != null)
            Text(
              'Reason: ${event.reason}',
              style: const TextStyle(fontSize: 12, color: AppColors.textDark),
            ),
        ],
      ),
    );
  }
}
