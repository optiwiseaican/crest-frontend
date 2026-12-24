import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../../config/app_theme.dart';
import '../../models/probe.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/records_service.dart';
import '../../utils/app_log.dart';
import '../../utils/display_format.dart';
import '../../utils/file_export.dart';
import '../../utils/json_parse.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_feedback.dart';
import 'probe_forms.dart';
import 'probe_widgets.dart';

/// Everything about one probe, in the six tabs of the LabApp: Overview, Usage,
/// Calibration History, Performance Trends, Lifecycle and Audit Trail.
class ProbeProfileView extends StatefulWidget {
  const ProbeProfileView({
    super.key,
    required this.probeId,
    required this.onBack,
    required this.onEdit,
    required this.onChangeStatus,
    required this.onAssign,
    required this.onPhotoSaved,
  });

  final String probeId;
  final VoidCallback onBack;

  /// Each shows its form and answers whether something was saved.
  final Future<bool> Function(Probe) onEdit;
  final Future<bool> Function(Probe) onChangeStatus;
  final Future<bool> Function(Probe) onAssign;
  final VoidCallback onPhotoSaved;

  @override
  State<ProbeProfileView> createState() => _ProbeProfileViewState();
}

class _ProbeProfileViewState extends State<ProbeProfileView> {
  static const _tabs = [
    'Overview',
    'Usage',
    'Calibration History',
    'Performance Trends',
    'Lifecycle',
    'Audit Trail',
  ];

  ProbeProfile? _profile;
  String? _error;
  bool _reporting = false;
  bool _savingPhoto = false;

  /// Reloads the audit tab after a change.
  int _revision = 0;

  bool get _canManage => AuthService.can('manage_probes');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final profile = await ProbeService.get(widget.probeId);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _revision++;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_profile == null) {
        setState(() => _error = e.userMessage);
      } else {
        AppSnack.error(context, e.userMessage);
      }
    }
  }

  Future<void> _then(Future<bool> Function(Probe) change) async {
    if (await change(_profile!.probe) && mounted) await _load();
  }

  Future<void> _choosePhoto() async {
    setState(() => _savingPhoto = true);
    try {
      final image = await ProbePhotoSource.choose();
      if (image == null) return;
      final message = await ProbeService.savePhoto(widget.probeId, image);
      if (!mounted) return;
      AppSnack.success(context, message);
      widget.onPhotoSaved();
      await _load();
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (e) {
      AppLog.e('Choosing a probe photo failed', e);
      if (mounted) AppSnack.error(context, 'The picture could not be opened.');
    } finally {
      if (mounted) setState(() => _savingPhoto = false);
    }
  }

  Future<void> _report() async {
    setState(() => _reporting = true);
    try {
      final response = await ProbeService.report(widget.probeId);
      final reportId = response.headers['x-report-id'];
      final path = await FileExport.save(
        name: reportId ?? FileExport.stampedName('probe_details_${widget.probeId}'),
        bytes: response.bodyBytes,
        ext: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (!mounted) return;
      AppSnack.success(
          context, 'Report saved to $path. A copy is stored in the file manager.');
      setState(() => _revision++);
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } finally {
      if (mounted) setState(() => _reporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final probe = profile?.probe;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: widget.probeId,
          onBack: widget.onBack,
          backTooltip: 'Back to probes',
          actions: [
            if (probe != null) ...[
              StatusPill(label: probe.condition, color: ProbeStatus.colorOf(probe.condition)),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
              ),
              if (AuthService.can('export_data') || _canManage)
                IconButton(
                  tooltip: 'PDF report',
                  onPressed: _reporting ? null : _report,
                  icon: _reporting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.picture_as_pdf_outlined,
                          size: 20, color: AppColors.textMedium),
                ),
              if (_canManage && probe.canEdit)
                PrimaryActionButton(
                  label: 'Edit',
                  icon: Icons.edit_outlined,
                  onPressed: () => _then(widget.onEdit),
                ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: _error != null
              ? ErrorRetry(message: _error!, onRetry: _load)
              : profile == null
                  ? const Center(child: CircularProgressIndicator())
                  : _buildTabs(profile),
        ),
      ],
    );
  }

  Widget _buildTabs(ProbeProfile profile) {
    return DefaultTabController(
      length: _tabs.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.accent,
            unselectedLabelColor: const Color(0xFF475569),
            indicatorColor: AppColors.accent,
            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            tabs: [for (final tab in _tabs) Tab(height: 34, text: tab)],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: TabBarView(
              children: [
                _overview(profile.probe),
                _usage(profile),
                _calibrations(profile),
                _trends(profile),
                _lifecycle(profile),
                _AuditTab(probeId: widget.probeId, revision: _revision),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- tabs -----------------------------------------------------------------

  Widget _overview(Probe probe) {
    return _TabList(children: [
      if (!probe.usable && probe.blockReason != null)
        InfoNote(probe.blockReason!, icon: Icons.block_rounded, color: AppColors.error)
      else if (probe.condition == ProbeStatus.expiringSoon)
        InfoNote(probe.expiryText!, icon: Icons.schedule_rounded, color: AppColors.warning),
      _Section('Identification', [
        Row(
          children: [
            ProbePhoto(probe: probe, size: 96),
            const SizedBox(width: 12),
            if (_canManage && probe.canEdit)
              Flexible(
                child: OutlinedButton.icon(
                  onPressed: _savingPhoto ? null : _choosePhoto,
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                  label: Text(_savingPhoto
                      ? 'Saving...'
                      : probe.hasPhoto
                          ? 'Replace photo'
                          : 'Choose photo'),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        DetailLine('Probe name', probe.name),
        DetailLine('Serial number', probe.serialNumber),
        DetailLine('Probe type', probe.field('probe_type')),
        DetailLine('Technology', probe.field('technology')),
        DetailLine('Make and model', probe.makeAndModel),
        DetailLine('Measures', probe.field('measurement_type') == 'EC' ? 'EC' : 'pH'),
        DetailLine('Measurement range', probe.field('measurement_range')),
        DetailLine('Temperature range', probe.field('temperature_range')),
        DetailLine('Sensor', probe.sensorId ?? 'Not assigned'),
        DetailLine('Remarks', probe.field('notes')),
      ]),
      _Section('Calibration', [
        DetailLine('Status', probe.calibration.label),
        DetailLine('Last calibration', DisplayFormat.dateTime(probe.calibration.lastAt)),
        DetailLine('Last result', probe.calibration.lastResult),
        DetailLine('Next due', DisplayFormat.dateTime(probe.calibration.dueAt)),
        DetailLine(
            'Interval',
            probe.calibration.intervalDays == null
                ? null
                : '${probe.calibration.intervalDays} days'),
        DetailLine('Slope trend', probe.trend.label),
      ]),
    ]);
  }

  Widget _usage(ProbeProfile profile) {
    final usage = profile.probe.usage;
    return _TabList(children: [
      _Section('Totals', [
        DetailLine('Sessions', '${usage.sessions}'),
        DetailLine('Usage time', ProbeUsage.duration(usage.durationSeconds)),
        DetailLine('Saved readings', '${usage.readings}'),
        DetailLine('First used', DisplayFormat.dateTime(usage.firstUsedAt)),
        DetailLine(
            'Last used',
            [
              DisplayFormat.dateTime(usage.lastUsedAt),
              if (usage.lastUsedBy != null) 'by ${usage.lastUsedBy}',
            ].join(' ')),
      ]),
      _Section('Sessions', [
        const _Hint('A session is the time a sensor page was open with this probe fitted.'),
        if (profile.sessions.isEmpty) const _Hint('No session has been recorded.'),
        for (final s in profile.sessions)
          _Entry(
            '${DisplayFormat.dateTime(s.startedAt)} - '
            '${s.inProgress ? 'in progress' : DisplayFormat.dateTime(s.endedAt)}',
            [
              '${s.sensorId}  •  ${ProbeUsage.duration(s.durationSeconds)}'
                  '${s.username == null ? '' : '  •  ${s.username}'}',
            ],
          ),
      ]),
      _Section('Sensors', [
        if (profile.assignments.isEmpty) const _Hint('The probe has not been in service yet.'),
        for (final a in profile.assignments)
          _Entry(
            '${a.sensorId}  •  ${DisplayFormat.dateTime(a.assignedAt)} - '
            '${a.unassignedAt == null ? 'now' : DisplayFormat.dateTime(a.unassignedAt)}',
            [
              'Fitted${a.assignedBy == null ? '' : ' by ${a.assignedBy}'}'
                  '${a.reason == null ? '' : ': ${a.reason}'}',
              if (a.unassignedAt != null)
                'Removed${a.unassignedBy == null ? '' : ' by ${a.unassignedBy}'}'
                    '${a.endReason == null ? '' : ': ${a.endReason}'}',
            ],
          ),
      ]),
    ]);
  }

  Widget _calibrations(ProbeProfile profile) {
    final state = profile.probe.calibration;
    return _TabList(children: [
      _Section('${state.count} calibrations, ${state.failedCount} not accepted', [
        if (profile.calibrations.isEmpty)
          const _Hint('No calibration has been made with this probe.'),
        for (final c in profile.calibrations)
          _Entry(
            '${DisplayFormat.dateTime(c.timestamp)}  •  ${c.sensorId ?? '--'}  •  '
            '${(c.mode ?? '--').replaceAll('_', '-')}',
            [
              'Slope ${DisplayFormat.number(c.slope, digits: 1)}%  •  '
                  'Offset ${DisplayFormat.number(c.offsetMv, digits: 1)} mV'
                  '${c.performedBy == null ? '' : '  •  ${c.performedBy}'}',
              if (c.remarks != null) c.remarks!,
              c.calibrationId,
            ],
            trailing: StatusPill(
              label: c.result,
              color: c.accepted ? AppColors.success : AppColors.error,
            ),
          ),
      ]),
    ]);
  }

  Widget _trends(ProbeProfile profile) {
    final trend = profile.probe.trend;
    final points = profile.trendPoints;
    final change = trend.changeFromPrevious;
    String percent(double? v) => v == null ? '--' : '${v.toStringAsFixed(1)}%';
    return _TabList(children: [
      _Section('Slope trend', trailing: StatusPill(label: trend.label, color: trend.color), [
        Text(trend.summary, style: const TextStyle(fontSize: 13, color: AppColors.textDark)),
        const SizedBox(height: 6),
        DetailLine('Latest slope', percent(trend.latestSlope)),
        DetailLine('Baseline slope', percent(trend.baselineSlope)),
        DetailLine(
            'Since previous',
            change == null
                ? null
                : '${change > 0 ? '+' : ''}${change.toStringAsFixed(1)} percentage points'),
        DetailLine('Fall from baseline', percent(trend.degradationPct)),
        DetailLine('Falls in a row', '${trend.consecutiveDeclines}'),
        DetailLine('Failures in a row', '${trend.consecutiveFailures}'),
      ]),
      if (points.isNotEmpty) ...[
        _Section('Slope (%)', [
          _TrendChart(points: points, valueOf: (c) => c.slope, unit: '%', baseline: trend.baselineSlope),
        ]),
        if (points.any((c) => c.offsetMv != null))
          _Section('Offset (mV)', [
            _TrendChart(
              points: points,
              valueOf: (c) => c.offsetMv,
              unit: ' mV',
              baseline: points.map((c) => c.offsetMv).nonNulls.first,
            ),
          ]),
        const _Hint('Accepted calibrations made with the same method as the latest one. The '
            'dashed line is the baseline: the first of them.'),
      ],
    ]);
  }

  Widget _lifecycle(ProbeProfile profile) {
    final probe = profile.probe;
    final months = parseInt(probe.json['operational_life_months']);
    return _TabList(children: [
      _Section('Status and expiry', [
        DetailLine('Status', probe.condition),
        DetailLine('Meaning', probe.statusMeaning),
        DetailLine('Status reason', probe.field('lifecycle_reason')),
        DetailLine('Manufactured', probe.field('manufacturing_date')),
        DetailLine('Purchased', probe.field('purchase_date')),
        DetailLine(
            'Registered',
            [
              DisplayFormat.dateTime(probe.field('registered_at')),
              if (probe.field('registered_by_username') != null)
                'by ${probe.field('registered_by_username')}',
            ].join(' ')),
        DetailLine('Activated', probe.field('activation_date')),
        DetailLine('Operational life', months == 0 ? 'No limit' : '$months months'),
        DetailLine('Operational expiry', probe.operationalExpiryDate),
        DetailLine('Manufacturer expiry', probe.field('manufacturer_expiry_date')),
        DetailLine('Usable until', probe.expiryText ?? 'No expiry date'),
        if (probe.field('retired_at') != null)
          DetailLine('Retired', DisplayFormat.dateTime(probe.field('retired_at'))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (allowedProbeTargets(probe).isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => _then(widget.onChangeStatus),
                icon: const Icon(Icons.published_with_changes_rounded, size: 16),
                label: const Text('Change status'),
              ),
            if (_canManage && probe.canAssign)
              OutlinedButton.icon(
                onPressed: () => _then(widget.onAssign),
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                label: const Text('Assign to sensor'),
              ),
          ],
        ),
      ]),
      _Section('History', [
        if (profile.events.isEmpty) const _Hint('No events recorded.'),
        for (final event in profile.events)
          _Entry(
            [
              event.label,
              if (event.transition != null) event.transition!,
              if (event.sensorId != null) 'sensor ${event.sensorId}',
            ].join('  •  '),
            [
              '${DisplayFormat.dateTime(event.createdAt, seconds: true)}'
                  '${event.performedBy == null ? '' : ' by ${event.performedBy}'}',
              if (event.detail != null) event.detail!,
              if (event.reason != null) 'Reason: ${event.reason}',
            ],
          ),
      ]),
    ]);
  }
}

/// The probe's entries of the audit trail, page by page.
class _AuditTab extends StatefulWidget {
  const _AuditTab({required this.probeId, required this.revision});

  final String probeId;
  final int revision;

  @override
  State<_AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends State<_AuditTab> with AutomaticKeepAliveClientMixin {
  ProbeAuditPage? _page;
  String? _error;
  bool _loading = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  @override
  void didUpdateWidget(_AuditTab old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) _load(0);
  }

  Future<void> _load(int page) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final answer = await ProbeService.auditTrail(widget.probeId, page: page);
      if (mounted) setState(() => _page = answer);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final page = _page;
    if (_error != null) return ErrorRetry(message: _error!, onRetry: () => _load(page?.page ?? 0));
    if (page == null) return const Center(child: CircularProgressIndicator());
    return _TabList(children: [
      _Section('${page.total} entries', [
        const _Hint('Measurements and calibrations are in the main audit trail.'),
        for (final entry in page.entries)
          _Entry(entry.action, [
            '${DisplayFormat.dateTime(entry.timestamp, seconds: true)} by ${entry.user ?? 'System'}',
            if (entry.oldValue != null) 'Before: ${entry.oldValue}',
            if (entry.newValue != null) 'After: ${entry.newValue}',
            if (entry.reason != null) 'Reason: ${entry.reason}',
          ]),
        if (page.pages > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Newer entries',
                onPressed: _loading || page.page == 0 ? null : () => _load(page.page - 1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text('Page ${page.page + 1} of ${page.pages}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
              IconButton(
                tooltip: 'Older entries',
                onPressed:
                    _loading || page.page + 1 >= page.pages ? null : () => _load(page.page + 1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
      ]),
    ]);
  }
}

// ---- building blocks --------------------------------------------------------

class _TabList extends StatelessWidget {
  const _TabList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(padding: EdgeInsets.zero, children: children);
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children, {this.trailing});

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textDark),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 12, color: AppColors.textMedium)),
      );
}

/// One row of a history: a headline with its details underneath.
class _Entry extends StatelessWidget {
  const _Entry(this.headline, this.lines, {this.trailing});

  final String headline;
  final List<String> lines;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textDark),
                ),
                for (final line in lines)
                  Text(line, style: const TextStyle(fontSize: 12, color: AppColors.textMedium)),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// One value per accepted calibration over time, with its baseline.
class _TrendChart extends StatefulWidget {
  const _TrendChart({
    required this.points,
    required this.valueOf,
    required this.unit,
    required this.baseline,
  });

  final List<ProbeCalibration> points;
  final double? Function(ProbeCalibration) valueOf;
  final String unit;
  final double? baseline;

  @override
  State<_TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<_TrendChart> {
  late final TrackballBehavior _trackball = TrackballBehavior(
    enable: true,
    activationMode: ActivationMode.singleTap,
    lineColor: AppColors.textLight,
    lineWidth: 1,
    tooltipSettings: InteractiveTooltip(
      decimalPlaces: 1,
      color: Colors.white,
      borderColor: AppColors.border,
      borderWidth: 1,
      textStyle: const TextStyle(color: AppColors.textDark, fontSize: 11),
      format: 'point.x: point.y${widget.unit}',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final baseline = widget.baseline;
    final values = [...widget.points.map(widget.valueOf).nonNulls, if (baseline != null) baseline];
    final low = values.reduce((a, b) => a < b ? a : b);
    final high = values.reduce((a, b) => a > b ? a : b);
    // Room above and below, so that small noise does not look like a trend.
    final pad = (high - low) * 0.2 < 2 ? 2.0 : (high - low) * 0.2;
    final sameDay = parseDateTime(widget.points.last.timestamp)!
            .difference(parseDateTime(widget.points.first.timestamp)!)
            .inDays <
        2;
    return SizedBox(
      height: 180,
      child: SfCartesianChart(
        plotAreaBorderWidth: 0,
        margin: const EdgeInsets.all(4),
        trackballBehavior: _trackball,
        primaryXAxis: DateTimeAxis(
          dateFormat: DateFormat(sameDay ? 'dd/MM HH:mm' : 'dd/MM/yy'),
          majorGridLines: const MajorGridLines(width: 0),
          axisLine: const AxisLine(color: AppColors.border, width: 1),
          labelStyle: const TextStyle(fontSize: 10, color: AppColors.textMedium),
          edgeLabelPlacement: EdgeLabelPlacement.shift,
          labelIntersectAction: AxisLabelIntersectAction.hide,
        ),
        primaryYAxis: NumericAxis(
          minimum: (low - pad).floorToDouble(),
          maximum: (high + pad).ceilToDouble(),
          majorGridLines: const MajorGridLines(width: 1, color: Color(0xFFF1F5F9)),
          axisLine: const AxisLine(width: 0),
          labelStyle: const TextStyle(fontSize: 10, color: AppColors.textMedium),
          plotBands: [
            if (baseline != null)
              PlotBand(
                start: baseline,
                end: baseline,
                borderColor: AppColors.textMedium,
                borderWidth: 1,
                dashArray: const [5, 5],
              ),
          ],
        ),
        series: [
          LineSeries<ProbeCalibration, DateTime>(
            dataSource: widget.points,
            xValueMapper: (c, _) => parseDateTime(c.timestamp)!,
            yValueMapper: (c, _) => widget.valueOf(c),
            color: AppColors.accent,
            width: 2,
            animationDuration: 0,
            markerSettings: const MarkerSettings(isVisible: true, height: 8, width: 8),
          ),
        ],
      ),
    );
  }
}
