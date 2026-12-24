import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../models/probe.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/records_service.dart';
import '../../state/device_store.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';
import 'probe_forms.dart';
import 'probe_profile_view.dart';
import 'probe_widgets.dart';

/// Probe management: every probe (electrode) with its lifecycle status,
/// expiry, calibration state and slope trend; a tap opens its profile. Needs
/// `view_device_status`; changes need `manage_probes`, retiring needs
/// `retire_probes`. Shown inside the dashboard shell (no Scaffold of its own),
/// opened from the devices page.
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
  final _search = TextEditingController();
  List<Probe> _probes = const [];
  List<ProbeStatusInfo> _statuses = const [];
  ProbeFilter _filter = ProbeFilter.all;
  String? _openProbeId;
  bool _loading = true;
  String? _error;

  bool get _canManage => AuthService.can('manage_probes');

  @override
  void initState() {
    super.initState();
    // The on-screen keyboard writes to the controller, so listen to it.
    _search.addListener(_onSearch);
    if (AuthService.can('view_device_status')) _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _onSearch() => setState(() {});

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
  List<String> get _sensorIds => <String>{
        ...DeviceStore.I.sensors.value.keys,
        for (final probe in _probes)
          if (probe.sensorId != null) probe.sensorId!,
      }.toList()
        ..sort();

  /// Shows a form; its message means something was saved.
  Future<bool> _change(Widget form) async {
    final message = await showDialog<String>(
        context: context, barrierDismissible: false, builder: (_) => form);
    if (message == null || !mounted) return false;
    AppSnack.success(context, message);
    await _load(quiet: true);
    return true;
  }

  Future<void> _register() => _change(ProbeDetailsDialog(sensorIds: _sensorIds));

  Future<bool> _edit(Probe probe) => _change(ProbeDetailsDialog(probe: probe));

  Future<bool> _changeStatus(Probe probe) =>
      _change(ProbeStatusDialog(probe: probe, statuses: _statuses));

  Future<bool> _assign(Probe probe) =>
      _change(ProbeAssignDialog(probe: probe, sensorIds: _sensorIds));

  @override
  Widget build(BuildContext context) {
    if (!AuthService.can('view_device_status')) {
      return const NoAccess(what: 'viewing probes');
    }
    final open = _openProbeId;
    if (open != null) {
      return ProbeProfileView(
        key: ValueKey(open),
        probeId: open,
        onBack: () => setState(() => _openProbeId = null),
        onEdit: _edit,
        onChangeStatus: _changeStatus,
        onAssign: _assign,
        onPhotoSaved: () => _load(quiet: true),
      );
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
    final shown = [
      for (final probe in _probes)
        if (_filter.accepts(probe) && probe.matches(_search.text)) probe,
    ];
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
          )
        else ...[
          OnscreenKeyboardTextField(
            controller: _search,
            style: const TextStyle(fontSize: 14, color: AppColors.textDark),
            decoration: appInputDecoration(
              'Search by ID, name, serial number, type, make or sensor',
              icon: Icons.search_rounded,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear the search',
                      onPressed: _search.clear,
                      icon: const Icon(Icons.clear_rounded, size: 18),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          _buildFilters(),
          const SizedBox(height: 10),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: EmptyState(
                icon: Icons.search_off_rounded,
                message: 'No probe matches the search and filter.',
              ),
            ),
        ],
        for (final probe in shown) ...[
          _ProbeCard(
            probe: probe,
            onOpen: () => setState(() => _openProbeId = probe.probeId),
            onStatus: allowedProbeTargets(probe).isEmpty ? null : () => _changeStatus(probe),
            onAssign: _canManage && probe.canAssign ? () => _assign(probe) : null,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  /// The summary: how many probes are in each group; a tap filters the list.
  Widget _buildFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filter in ProbeFilter.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text('${filter.label} (${_probes.where(filter.accepts).length})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                showCheckmark: false,
                selected: _filter == filter,
                selectedColor: AppColors.selected,
                onSelected: (_) => setState(() => _filter = filter),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProbeCard extends StatelessWidget {
  const _ProbeCard({
    required this.probe,
    required this.onOpen,
    required this.onStatus,
    required this.onAssign,
  });

  final Probe probe;
  final VoidCallback onOpen;
  final VoidCallback? onStatus;
  final VoidCallback? onAssign;

  @override
  Widget build(BuildContext context) {
    final facts = [
      'S/N ${probe.serialNumber.isEmpty ? '--' : probe.serialNumber}',
      if (probe.makeAndModel != null) probe.makeAndModel!,
      probe.sensorId == null ? 'Not assigned to a sensor' : 'Sensor ${probe.sensorId}',
    ].join('  •  ');
    final health = [
      if (probe.expiryText != null) probe.expiryText!,
      if (probe.calibration.label != null) probe.calibration.label!,
      if (probe.trend.latestSlope != null)
        'Slope ${probe.trend.latestSlope!.toStringAsFixed(1)}% (${probe.trend.label})',
    ].join('  •  ');

    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(14),
      child: GlassContainer(
        padding: const EdgeInsets.all(12),
        borderRadius: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                ProbePhoto(probe: probe),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        probe.probeId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                      ),
                      if (probe.name != null)
                        Text(
                          probe.name!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(label: probe.condition, color: ProbeStatus.colorOf(probe.condition)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              facts,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
              ),
            ),
            if (health.isNotEmpty)
              Text(health, style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
            if (!probe.usable && (probe.blockReason ?? probe.statusMeaning) != null)
              Text(
                probe.blockReason ?? probe.statusMeaning!,
                style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              alignment: WrapAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.article_outlined, size: 16),
                  label: const Text('Details', style: TextStyle(fontSize: 12)),
                ),
                if (onAssign != null)
                  TextButton.icon(
                    onPressed: onAssign,
                    icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                    label: const Text('Assign to sensor', style: TextStyle(fontSize: 12)),
                  ),
                if (onStatus != null)
                  TextButton.icon(
                    onPressed: onStatus,
                    icon: const Icon(Icons.published_with_changes_rounded, size: 16),
                    label: const Text('Change status', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
