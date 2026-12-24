import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../models/probe.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/records_service.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_feedback.dart';
import 'probe_widgets.dart';

/// Names the probe connected to a sensor, before a calibration or to switch
/// probes. Pops with the backend's message once the choice is recorded.
class ProbePickerDialog extends StatefulWidget {
  const ProbePickerDialog({super.key, required this.sensorId, required this.forCalibration});

  final String sensorId;

  /// True when a calibration starts next: the fitted probe can then be
  /// confirmed, and the choice itself is recorded.
  final bool forCalibration;

  static Future<String?> show(BuildContext context, String sensorId,
          {required bool forCalibration}) =>
      showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ProbePickerDialog(sensorId: sensorId, forCalibration: forCalibration),
      );

  @override
  State<ProbePickerDialog> createState() => _ProbePickerDialogState();
}

class _ProbePickerDialogState extends State<ProbePickerDialog> {
  List<Probe>? _probes;
  Probe? _selected;
  String? _loadError;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final probes = await ProbeService.selectable(widget.sensorId);
      if (!mounted) return;
      setState(() {
        _probes = probes;
        // The fitted probe comes first.
        _selected = probes.where((p) => p.isCurrent).firstOrNull;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.userMessage);
    }
  }

  /// Why the chosen probe cannot be used; null when it can.
  String? get _blocked {
    final probe = _selected;
    if (probe == null || probe.usable) return null;
    return probe.blockReason ?? 'This probe cannot be used.';
  }

  bool get _canOverride =>
      (_selected?.overridable ?? false) && AuthService.can('override_probe_restriction');

  bool get _canConfirm {
    final probe = _selected;
    if (_busy || probe == null) return false;
    if (!widget.forCalibration && probe.isCurrent) return false;
    return _blocked == null || _canOverride;
  }

  Future<void> _confirm() async {
    final probe = _selected!;
    final blocked = _blocked;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (blocked != null) {
        final message = await overrideProbeUse(context, widget.sensorId, blocked);
        if (!mounted) return;
        if (message == null) {
          setState(() => _busy = false);
          return;
        }
      }
      final message = await ProbeService.select(widget.sensorId, probe.probeId,
          forCalibration: widget.forCalibration);
      if (mounted) Navigator.of(context).pop(message);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.userMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final probes = _probes;
    final Widget content;
    if (_loadError != null) {
      content = SizedBox(height: 160, child: ErrorRetry(message: _loadError!, onRetry: _load));
    } else if (probes == null) {
      content = const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    } else if (probes.isEmpty) {
      content = const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: EmptyState(
          icon: Icons.science_outlined,
          message: 'No probe is ready for use. Register and activate one under Devices > Probes.',
        ),
      );
    } else {
      final switching = _selected != null && !_selected!.isCurrent;
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final probe in probes) _tile(probe),
          if (_blocked != null)
            InfoNote(_blocked!, icon: Icons.block_rounded, color: AppColors.error)
          else if (switching)
            InfoNote(
              '${_selected!.probeId} will be fitted to ${widget.sensorId}. The sensor needs a '
              'calibration with this probe before it can measure.',
            ),
        ],
      );
    }
    return PopScope(
      canPop: !_busy,
      child: AppDialog(
        title: widget.forCalibration
            ? 'Select the pH probe connected for this calibration'
            : 'Change the probe of ${widget.sensorId}',
        closeEnabled: !_busy,
        actions: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                _error!,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.error),
              ),
            ),
          PrimaryActionButton(
            label: _blocked != null && _canOverride
                ? 'Override and continue'
                : widget.forCalibration
                    ? 'Continue'
                    : 'Fit this probe',
            icon: Icons.check_rounded,
            busy: _busy,
            onPressed: _canConfirm ? _confirm : null,
          ),
        ],
        child: content,
      ),
    );
  }

  Widget _tile(Probe probe) {
    final selected = _selected?.probeId == probe.probeId;
    final facts = [
      if (probe.name != null) probe.name!,
      'S/N ${probe.serialNumber}',
      if (probe.makeAndModel != null) probe.makeAndModel!,
      if (probe.expiryText != null) probe.expiryText!,
    ].join('  •  ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.selected : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? AppColors.accent : AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _busy ? null : () => setState(() => _selected = probe),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ProbePhoto(probe: probe),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        probe.isCurrent ? '${probe.probeId} (fitted now)' : probe.probeId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textDark),
                      ),
                      Text(
                        facts,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(label: probe.condition, color: ProbeStatus.colorOf(probe.condition)),
                const SizedBox(width: 6),
                Icon(
                  selected ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 20,
                  color: selected ? AppColors.accent : AppColors.textLight,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
