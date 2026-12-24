import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../config/app_theme.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../utils/app_log.dart';
import '../../utils/file_export.dart';
import '../../utils/json_parse.dart';
import '../../utils/validators.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';
import 'audit_detail_dialog.dart';
import 'audit_models.dart';

/// Rows per page to choose from; the backend does the paging and filtering.
const List<int> kAuditPageSizes = [25, 50, 100];

/// The table never gets shorter than this: on a small panel with every filter
/// open the page scrolls instead.
const double kAuditMinTableHeight = 260;

/// Most records that can be ticked for one export (the backend's limit).
const int kAuditMaxSelected = 500;

/// Opens the system print dialog for a PDF; false when the user cancels.
/// Replaced in tests.
Future<bool> Function(Uint8List pdf, String name) auditPrinter =
    (pdf, name) => Printing.layoutPdf(onLayout: (_) async => pdf, name: name);

/// Pause after the last keystroke before the search is sent.
const Duration kAuditSearchDebounce = Duration(milliseconds: 300);

/// Periods offered for "My Activity": days back, or null for everything.
const Map<int?, String> kAuditPeriods = {
  1: 'Last 24 hours',
  7: 'Last 7 days',
  30: 'Last 30 days',
  90: 'Last 90 days',
  365: 'Last year',
  null: 'All time',
};

/// "login_failed" -> "Login failed".
String auditActionLabel(String action) {
  final words = action.trim().replaceAll('_', ' ');
  if (words.isEmpty) return 'Unknown';
  return words[0].toUpperCase() + words.substring(1);
}

/// Who an audit row is about. Failed logins have no user id; the name that
/// was typed is kept as the entity id.
String auditUserLabel(Map<String, dynamic> row) {
  final username = parseStringOrNull(row['username']);
  if (username != null) return username;
  final entityId = parseStringOrNull(row['entity_id']);
  if (parseStringOrNull(row['entity_type']) == 'user' &&
      entityId != null &&
      int.tryParse(entityId) == null) {
    return '$entityId (not signed in)';
  }
  final userId = parseIntOrNull(row['user_id']);
  return userId == null ? 'Unknown user' : 'Deleted user #$userId';
}

/// The audit trail: the user's own activity, and everyone's for users with
/// `manage_users` or `audit_trail_view_all`. Shown inside the dashboard shell (no Scaffold of its own).
class AuditTrailPage extends StatefulWidget {
  const AuditTrailPage({super.key});

  @override
  State<AuditTrailPage> createState() => _AuditTrailPageState();
}

class _AuditTrailPageState extends State<AuditTrailPage> {
  /// Opens on everyone's records, with their filters and exports, for those who may see them.
  bool _showAll = true;

  /// The export or print that is running.
  AuditFile? _exporting;
  bool _verifying = false;
  AuditVerifyResult? _verified;
  String? _verifyError;

  /// Filters of the "All Users" list as last sent; exports reuse them.
  Map<String, dynamic> _activeQuery = const {};

  /// Records ticked in the "All Users" list; an export then holds only these.
  Set<int> _selected = const {};

  // The same keys the backend accepts: administrators and independent auditors.
  bool get _canViewAll => AuthService.canAny(const ['manage_users', 'audit_trail_view_all']);
  bool get _canExport => AuthService.can('export_data');
  bool get _canPrint => AuthService.can('print_reports');

  Future<void> _export(AuditFile file) async {
    if (_exporting != null) return;
    setState(() => _exporting = file);
    try {
      final response =
          await ApiService.exportAudit(path: file.path, filters: _activeQuery, ids: _selected);
      final name = FileExport.stampedName('audit_trail');
      final String done;
      if (file == AuditFile.print) {
        if (!await auditPrinter(response.bodyBytes, name)) return;
        done = 'Audit trail sent to the printer';
      } else {
        final path = await FileExport.save(
          name: name,
          bytes: response.bodyBytes,
          ext: file.extension,
          mimeType: switch (file) {
            AuditFile.csv => MimeType.csv,
            AuditFile.excel => MimeType.microsoftExcel,
            _ => MimeType.pdf,
          },
        );
        done = 'Audit trail saved to $path';
      }
      if (!mounted) return;
      final omitted = int.tryParse(response.headers['x-omitted-count'] ?? '') ?? 0;
      if (omitted > 0) {
        AppSnack.error(context, '$done, but $omitted older records did not fit. Narrow the dates.');
      } else {
        AppSnack.success(context, done);
      }
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (e) {
      AppLog.e('Printing the audit trail failed', e);
      if (mounted) AppSnack.error(context, 'The audit trail could not be printed.');
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  Future<void> _verify() async {
    if (_verifying) return;
    setState(() {
      _verifying = true;
      _verified = null;
      _verifyError = null;
    });
    try {
      final result = AuditVerifyResult.fromJson(await ApiService.verifyAudit());
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _verified = result;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _verifyError = e.userMessage;
      });
    }
  }

  Widget _spinner() => const SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 2),
      );

  Widget _headerButton({
    required String label,
    required String tooltip,
    required IconData icon,
    required bool busy,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: busy ? _spinner() : Icon(icon, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _buildPage(narrow: box.maxWidth < 900));

  /// On a [narrow] panel the button labels are short, to keep them on one line.
  Widget _buildPage({required bool narrow}) {
    final showAll = _showAll && _canViewAll;
    final exportBusy = _exporting != null;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            // On a narrow panel the buttons wrap under each other, right-aligned.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (showAll)
                    _headerButton(
                      label: narrow ? 'Verify' : 'Verify integrity',
                      tooltip: 'Check every record against the hash chain',
                      icon: Icons.verified_user_outlined,
                      busy: _verifying,
                      onPressed: _verifying ? null : _verify,
                    ),
                  if (showAll)
                    for (final (file, label, icon) in [
                      if (_canExport) ...const [
                        (AuditFile.csv, 'Export CSV', Icons.download_rounded),
                        (AuditFile.pdf, 'Export PDF', Icons.picture_as_pdf_outlined),
                        (AuditFile.excel, 'Export Excel', Icons.table_view_outlined),
                      ],
                      if (_canPrint) const (AuditFile.print, 'Print', Icons.print_outlined),
                    ])
                      _headerButton(
                        label: narrow ? label.replaceFirst('Export ', '') : label,
                        tooltip: _selected.isEmpty
                            ? '$label: all filtered records'
                            : '$label: ${_selected.length} selected',
                        icon: icon,
                        busy: _exporting == file,
                        onPressed: exportBusy ? null : () => _export(file),
                      ),
                  if (_canViewAll)
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                      segments: const [
                        ButtonSegment(value: false, label: Text('My Activity')),
                        ButtonSegment(value: true, label: Text('All Users')),
                      ],
                      selected: {showAll},
                      onSelectionChanged: (s) => setState(() {
                        _showAll = s.first;
                        _selected = const {};
                      }),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (showAll && (_verified != null || _verifyError != null)) ...[
          const SizedBox(height: 8),
          _buildVerifyBanner(),
        ],
        const SizedBox(height: 10),
      ],
    );
    return AuditLogView(
      key: ValueKey(showAll),
      header: header,
      allUsers: showAll,
      onQueryChanged: (query) => _activeQuery = query,
      onSelected: (ids) => setState(() => _selected = ids),
    );
  }

  Widget _buildVerifyBanner() {
    final result = _verified;
    final ok = result != null && result.valid;
    final color = ok ? AppColors.success : AppColors.error;
    final message = result?.message ?? 'Integrity check could not be run: $_verifyError';
    final checkedAt = result?.checkedAt;

    return Container(
      padding: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(ok ? Icons.verified_rounded : Icons.gpp_bad_rounded, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              checkedAt == null
                  ? message
                  : '$message  •  checked ${DateFormat('dd MMM yyyy, HH:mm:ss').format(checkedAt)}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _verified = null;
              _verifyError = null;
            }),
            icon: Icon(Icons.close_rounded, size: 18, color: color),
          ),
        ],
      ),
    );
  }
}

/// One server-paged list of audit rows with its filters.
class AuditLogView extends StatefulWidget {
  /// Everyone's activity (needs `manage_users`) instead of the user's own.
  final bool allUsers;

  /// Told the query parameters of the "all users" list whenever they are
  /// sent, so an export can use exactly the same filters.
  final ValueChanged<Map<String, dynamic>>? onQueryChanged;

  /// Shown above the filters and scrolling with them.
  final Widget? header;

  /// Told the ids of the ticked rows, across pages ("all users" only).
  final ValueChanged<Set<int>>? onSelected;

  const AuditLogView({
    super.key,
    required this.allUsers,
    this.onQueryChanged,
    this.header,
    this.onSelected,
  });

  @override
  State<AuditLogView> createState() => _AuditLogViewState();
}

class _AuditLogViewState extends State<AuditLogView> {
  List<Map<String, dynamic>> _rows = const [];
  int _total = 0;
  int _page = 1;
  int _pageSize = kAuditPageSizes.first;
  AuditSort _sort = AuditSort.time;
  Map<String, int> _counts = const {};
  bool _showMore = false;

  /// Kept here, not in the parent, so two quick ticks never work from an old set.
  Set<int> _selected = const {};
  bool _loading = true;
  String? _error;

  /// Period of "My Activity" (that endpoint only filters by days back).
  int? _days = 7;

  /// Filters of the "All Users" list.
  AuditFilters _filters = const AuditFilters();

  final _search = TextEditingController();
  final _record = TextEditingController();
  final _sequence = TextEditingController();
  late final List<TextEditingController> _texts = [_search, _record, _sequence];
  Timer? _searchDebounce;

  Map<int, String> _users = const {};
  List<String> _actions = const [];
  List<String> _modules = const [];
  List<String> _results = const [];
  List<String> _roles = const [];
  List<String> _sensors = const [];
  List<String> _probes = const [];

  /// Guards against an older, slower request overwriting a newer one.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    for (final text in _texts) {
      text.addListener(_onFilterText);
    }
    _fetch();
    if (widget.allUsers) _loadFilterChoices();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    for (final text in _texts) {
      text.dispose();
    }
    super.dispose();
  }

  Future<void> _loadFilterChoices() async {
    try {
      final values = await ApiService.getAuditFilters();
      if (!mounted) return;
      setState(() {
        _modules = parseStringList(values['modules']);
        _results = parseStringList(values['results']);
        _actions = parseStringList(values['actions']);
        _roles = parseStringList(values['roles']);
        _sensors = parseStringList(values['sensors']);
        _probes = parseStringList(values['probes']);
        _users = {
          for (final user in asJsonList(values['users']))
            if (user is Map && parseIntOrNull(user['id']) != null)
              parseInt(user['id']): parseString(user['username'], fallback: 'User #${user['id']}'),
        };
      });
    } on ApiException catch (e) {
      // The audit list still works without the choices.
      AppLog.w('Could not load audit filter choices', e.statusCode);
    }
  }

  Future<void> _fetch({int? page}) async {
    final request = ++_requestId;
    final target = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final offset = Paging.offset(target, _pageSize);
      final Map<String, dynamic> data;
      if (widget.allUsers) {
        final query = _filters.toQuery();
        widget.onQueryChanged?.call(query);
        data = await ApiService.getAllActivity(
          limit: _pageSize,
          offset: offset,
          sort: _sort.key,
          filters: query,
        );
      } else {
        // The "my activity" endpoint always needs a period.
        data = await ApiService.getMyActivity(
          days: _days ?? 3650,
          limit: _pageSize,
          offset: offset,
        );
      }
      if (!mounted || request != _requestId) return;

      final rows = [
        for (final row in asJsonList(data['logs']))
          if (row is Map) asJsonMap(row),
      ];
      final total = parseInt(data['total'], fallback: rows.length);

      // The last page can disappear between requests; step back to a real one.
      final valid = Paging.clampPage(target, total, _pageSize);
      if (rows.isEmpty && total > 0 && valid != target) {
        await _fetch(page: valid);
        return;
      }

      setState(() {
        _rows = rows;
        _counts = {
          for (final entry in asJsonMap(data['category_counts']).entries)
            entry.key: parseInt(entry.value),
        };
        _total = total;
        _page = target;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _error = e.userMessage;
      });
    }
  }

  void _setDays(int? days) {
    setState(() => _days = days);
    _fetch(page: 1);
  }

  void _setFilters(AuditFilters filters) {
    // Ticked rows may no longer be in the list; never export what cannot be seen.
    if (_selected.isNotEmpty) _select(const {});
    setState(() => _filters = filters);
    _fetch(page: 1);
  }

  // The on-screen keyboard writes to the controllers, so listen there.
  void _onFilterText() {
    if (!mounted) return;
    setState(() {}); // shows or hides the clear buttons
    _searchDebounce?.cancel();
    _searchDebounce = Timer(kAuditSearchDebounce, () {
      if (!mounted) return;
      // Half-typed ("AU"): keep the last sequence until it is a number again.
      final sequence = _sequence.text.trim();
      final usable = sequence.isEmpty || auditSequence(sequence) != null;
      final next = _filters.copyWith(
        search: _search.text.trim(),
        recordId: _record.text.trim(),
        sequence: usable ? sequence : _filters.sequence,
      );
      if (next.search != _filters.search ||
          next.recordId != _filters.recordId ||
          next.sequence != _filters.sequence) {
        _setFilters(next);
      }
    });
  }

  void _reset() {
    if (widget.allUsers) {
      for (final text in _texts) {
        text.clear();
      }
      _searchDebounce?.cancel();
      _setFilters(const AuditFilters());
    } else {
      _setDays(7);
    }
  }

  void _toggleSequenceSort() {
    setState(() => _sort = _sort == AuditSort.sequenceAscending
        ? AuditSort.sequenceDescending
        : AuditSort.sequenceAscending);
    _fetch(page: 1);
  }

  void _toggleRow(int id) {
    final next = {..._selected};
    if (!next.remove(id)) next.add(id);
    _select(next);
  }

  void _togglePage(bool select) {
    final ids = [for (final row in _rows) ?parseIntOrNull(row['id'])];
    _select(select ? {..._selected, ...ids} : ({..._selected}..removeAll(ids)));
  }

  void _select(Set<int> ids) {
    if (ids.length > kAuditMaxSelected) {
      AppSnack.error(context, 'Select at most $kAuditMaxSelected records.');
      return;
    }
    setState(() => _selected = ids);
    widget.onSelected?.call(ids);
  }

  Future<void> _pickDay({required bool from}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final earliest = DateTime(2020);
    // Start from the days now in use, so changing one end keeps the other.
    final (currentFrom, currentTo) = _filters.days();
    final other = from ? currentTo : currentFrom;
    // Keep the range valid: "from" cannot pass "to" and the other way round.
    final first = from ? earliest : (other ?? earliest);
    final last = from ? (other ?? today) : today;
    var initial = (from ? currentFrom : currentTo) ?? last;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: from ? 'First day' : 'Last day',
    );
    if (picked == null || !mounted) return;
    _setFilters(_filters.copyWith(
      range: AuditRange.custom,
      customFrom: () => from ? picked : currentFrom,
      customTo: () => from ? currentTo : picked,
    ));
  }

  bool get _hasFilters => widget.allUsers
      ? !_filters.isDefault || _texts.any((text) => text.text.isNotEmpty)
      : _days != 7;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        if (widget.header != null) SliverToBoxAdapter(child: widget.header),
        SliverToBoxAdapter(child: _buildFilters()),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        // The table fills what is left of the panel, but keeps a usable height.
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final left = constraints.viewportMainAxisExtent - constraints.precedingScrollExtent;
            return SliverToBoxAdapter(
              child: SizedBox(
                height: math.max(left, kAuditMinTableHeight),
                // Too narrow for every column: the module stays in the detail dialog.
                child: _buildTable(showModule: constraints.crossAxisExtent >= 640),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildTable({required bool showModule}) {
              return GlassContainer(
                padding: EdgeInsets.zero,
                borderRadius: 14,
                child: Column(
                  children: [
                    _AuditHeaderRow(
                      showUser: widget.allUsers,
                      showModule: showModule,
                      sort: _sort,
                      onSort: widget.allUsers ? _toggleSequenceSort : null,
                      pageSelected: _rows.isNotEmpty &&
                          _rows.every((row) => _selected.contains(parseIntOrNull(row['id']))),
                      onSelectPage: widget.onSelected == null || !widget.allUsers || _rows.isEmpty
                          ? null
                          : _togglePage,
                    ),
                    Expanded(child: _buildList(showModule)),
                    _buildFooter(),
                  ],
                ),
              );
  }

  Widget _buildFilters() {
    final refresh = IconButton(
      tooltip: 'Refresh',
      onPressed: _loading ? null : _fetch,
      icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
    );
    final reset = TextButton(
      onPressed: _reset,
      child: const Text('Reset all', style: TextStyle(fontSize: 12)),
    );
    if (!widget.allUsers) {
      return Row(
        children: [
          _filter<int?>(
            width: 160,
            value: _days,
            items: {for (final e in kAuditPeriods.entries) e.key: e.value},
            onChanged: _setDays,
          ),
          if (_hasFilters) reset,
          refresh,
        ],
      );
    }

    final (from, to) = _filters.days();
    final more = _filters.moreCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _strip([for (final tab in AuditTab.values) _tab(tab)]),
        const SizedBox(height: 6),
        Row(
          children: [
            _textFilter(_search, 'Search action, user, reason', width: 210, icon: Icons.search_rounded),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => setState(() => _showMore = !_showMore),
              icon: Icon(_showMore ? Icons.expand_less_rounded : Icons.tune_rounded, size: 16),
              label: Text(more == 0 ? 'More filters' : 'More filters ($more)',
                  style: const TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _strip([
                _filter<AuditRange>(
                  width: 130,
                  value: _filters.range,
                  items: kAuditRangeLabels,
                  onChanged: (v) => _setFilters(_filters.copyWith(range: v)),
                ),
                _dayButton('From', from, () => _pickDay(from: true)),
                _dayButton('To', to, () => _pickDay(from: false)),
                if (from != null || to != null)
                  TextButton(
                    onPressed: () => _setFilters(_filters.copyWith(range: AuditRange.all)),
                    child: const Text('Clear dates', style: TextStyle(fontSize: 12)),
                  ),
              ]),
            ),
            if (_hasFilters) reset,
            refresh,
          ],
        ),
        if (_showMore) ...[
          const SizedBox(height: 6),
          _strip([
            _choice('All modules', _filters.module, _modules,
                (v) => _filters.copyWith(module: () => v),
                label: auditModuleLabel),
            _filter<int?>(
              width: 140,
              value: _users.containsKey(_filters.userId) ? _filters.userId : null,
              items: {null: 'All users', ..._users},
              onChanged: (v) => _setFilters(_filters.copyWith(userId: () => v)),
            ),
            _choice('All roles', _filters.role, _roles, (v) => _filters.copyWith(role: () => v),
                label: AuthService.getRoleDisplayName),
            _choice('All actions', _filters.action, _actions,
                (v) => _filters.copyWith(action: () => v),
                label: auditActionLabel, width: 170),
            _choice('All results', _filters.result, _results,
                (v) => _filters.copyWith(result: () => v), width: 125),
            _textFilter(_record, 'Record ID', width: 130),
            _filter<bool>(
              width: 145,
              value: _filters.recordExact,
              items: const {false: 'Record contains', true: 'Record exact'},
              onChanged: (v) => _setFilters(_filters.copyWith(recordExact: v)),
            ),
            _choice('All sensors', _filters.sensorId, _sensors,
                (v) => _filters.copyWith(sensorId: () => v), width: 130),
            _choice('All probes', _filters.probeId, _probes,
                (v) => _filters.copyWith(probeId: () => v), width: 130),
            _textFilter(_sequence, 'Sequence no.', width: 130),
          ]),
        ],
      ],
    );
  }

  /// One line that scrolls sideways, by touch or by dragging with a mouse, so
  /// the filters never push the list off a small panel.
  Widget _strip(List<Widget> children) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        scrollbars: false,
        dragDevices: PointerDeviceKind.values.toSet(),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (index, child) in children.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              child,
            ],
          ],
        ),
      ),
    );
  }

  Widget _tab(AuditTab tab) {
    return ChoiceChip(
      label: Text('${tab.label} (${tab.count(_counts)})'),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _filters.tab == tab ? Colors.white : AppColors.textDark,
      ),
      showCheckmark: false,
      selectedColor: AppColors.primary,
      backgroundColor: Colors.white.withValues(alpha: 0.8),
      side: const BorderSide(color: AppColors.border),
      visualDensity: VisualDensity.compact,
      selected: _filters.tab == tab,
      onSelected: (_) {
        if (_filters.tab != tab) _setFilters(_filters.copyWith(tab: tab));
      },
    );
  }

  /// A drop-down whose first entry, [all], means "no filter".
  Widget _choice(
    String all,
    String? value,
    List<String> values,
    AuditFilters Function(String?) apply, {
    String Function(String)? label,
    double width = 150,
  }) {
    return _filter<String?>(
      width: width,
      value: values.contains(value) ? value : null,
      items: {null: all, for (final v in values) v: label == null ? v : label(v)},
      onChanged: (v) => _setFilters(apply(v)),
    );
  }

  static final DateFormat _dayFormat = DateFormat('dd MMM yyyy');

  BoxDecoration get _filterDecoration => BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      );

  static const TextStyle _filterTextStyle = TextStyle(
    fontSize: 12,
    color: AppColors.textDark,
    fontWeight: FontWeight.w700,
  );

  Widget _dayButton(String label, DateTime? day, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        width: 155,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: _filterDecoration,
        child: Row(
          children: [
            Expanded(
              child: Text(
                day == null ? '$label: any day' : '$label: ${_dayFormat.format(day)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _filterTextStyle,
              ),
            ),
            const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.textMedium),
          ],
        ),
      ),
    );
  }

  Widget _textFilter(TextEditingController controller, String hint,
      {required double width, IconData? icon}) {
    return Container(
      width: width,
      height: 40,
      decoration: _filterDecoration,
      alignment: Alignment.center,
      child: OnscreenKeyboardTextField(
        controller: controller,
        autocorrect: false,
        enableSuggestions: false,
        style: _filterTextStyle,
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 12, color: AppColors.textLight),
          contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: icon == null ? 12 : 0),
          prefixIcon: icon == null ? null : Icon(icon, size: 18, color: AppColors.textMedium),
          prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.textMedium),
                  onPressed: controller.clear,
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
      ),
    );
  }

  Widget _filter<T>({
    required double width,
    required T value,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
  }) {
    return Container(
      width: width,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: _filterDecoration,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          items: [
            for (final entry in items.entries)
              DropdownMenuItem<T>(
                value: entry.key,
                child: Text(entry.value, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          // A null item is a real choice here ("All ..."), so pass it through.
          onChanged: (v) => onChanged(v as T),
          style: _filterTextStyle,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.textMedium),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget _buildList(bool showModule) {
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _fetch);
    if (_loading && _rows.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_rows.isEmpty) {
      return const EmptyState(icon: Icons.history_rounded, message: 'No records found');
    }
    return Stack(
      children: [
        ListView.separated(
          padding: EdgeInsets.zero,
          itemCount: _rows.length,
          separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
          itemBuilder: (context, index) => _AuditRow(
            row: _rows[index],
            showUser: widget.allUsers,
            showModule: showModule,
            onTap: () => AuditDetailDialog.show(context, _rows[index]),
            selected: _selected.contains(parseIntOrNull(_rows[index]['id'])),
            onSelect: widget.allUsers && widget.onSelected != null
                ? () => _toggleRow(parseInt(_rows[index]['id']))
                : null,
          ),
        ),
        if (_loading)
          const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
      ],
    );
  }

  Widget _buildFooter() {
    final pages = Paging.pageCount(_total, _pageSize);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _error != null ? '' : Paging.rangeLabel(_page, _pageSize, _total),
              style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
            ),
          ),
          if (_selected.isNotEmpty)
            TextButton(
              onPressed: () => _select(const {}),
              child: Text('${_selected.length} selected for export  ✕',
                  style: const TextStyle(fontSize: 12)),
            ),
          DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _pageSize,
              isDense: true,
              items: [
                for (final size in kAuditPageSizes)
                  DropdownMenuItem(value: size, child: Text('$size rows')),
              ],
              onChanged: (size) {
                if (size == null || size == _pageSize) return;
                setState(() => _pageSize = size);
                _fetch(page: 1);
              },
              style: _filterTextStyle,
              dropdownColor: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: _loading || _page <= 1 ? null : () => _fetch(page: _page - 1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Text(
            '$_page / $pages',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppColors.textDark,
            ),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: _loading || _page >= pages ? null : () => _fetch(page: _page + 1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

const TextStyle _auditHeaderStyle = TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w700,
  color: AppColors.textMedium,
);

const double _kSequenceWidth = 74;
const double _kResultWidth = 84;

class _AuditHeaderRow extends StatelessWidget {
  final bool showUser;
  final bool showModule;

  final AuditSort sort;

  /// Null where the order is fixed.
  final VoidCallback? onSort;
  final bool pageSelected;

  /// Null where rows cannot be selected.
  final ValueChanged<bool>? onSelectPage;

  const _AuditHeaderRow({
    required this.showUser,
    required this.showModule,
    required this.sort,
    required this.pageSelected,
    this.onSort,
    this.onSelectPage,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          if (onSelectPage != null)
            _SelectBox(
              tooltip: 'Select this page for export',
              value: pageSelected,
              onTap: () => onSelectPage!(!pageSelected),
            ),
          SizedBox(
            width: _kSequenceWidth,
            child: InkWell(
              onTap: onSort,
              child: Text(
                switch (sort) {
                  AuditSort.time => onSort == null ? 'ID' : 'Sequence',
                  AuditSort.sequenceAscending => 'Sequence ↑',
                  AuditSort.sequenceDescending => 'Sequence ↓',
                },
                style: _auditHeaderStyle,
              ),
            ),
          ),
          const Expanded(flex: 3, child: Text('Time', style: _auditHeaderStyle)),
          if (showUser) const Expanded(flex: 3, child: Text('User', style: _auditHeaderStyle)),
          if (showModule) const Expanded(flex: 2, child: Text('Module', style: _auditHeaderStyle)),
          const Expanded(flex: 4, child: Text('Action', style: _auditHeaderStyle)),
          const Expanded(flex: 4, child: Text('Details', style: _auditHeaderStyle)),
          const SizedBox(
            width: _kResultWidth,
            child: Text('Result', style: _auditHeaderStyle, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

/// A small checkbox at the start of a row.
class _SelectBox extends StatelessWidget {
  final String tooltip;
  final bool value;
  final VoidCallback onTap;

  const _SelectBox({required this.tooltip, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36,
      height: 24,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: tooltip,
          child: Checkbox(
            value: value,
            visualDensity: VisualDensity.compact,
            onChanged: (_) => onTap(),
          ),
        ),
      ),
    );
  }
}

/// The coloured outcome of an audit record (SUCCESS, FAILED, DENIED, ...).
class AuditResultPill extends StatelessWidget {
  final String result;
  final Color color;

  const AuditResultPill({super.key, required this.result, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        result,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  final Map<String, dynamic> row;
  final bool showUser;
  final bool showModule;
  final VoidCallback onTap;
  final bool selected;

  /// Null where rows cannot be selected; also on a long press.
  final VoidCallback? onSelect;

  const _AuditRow({
    required this.row,
    required this.showUser,
    required this.showModule,
    required this.onTap,
    this.selected = false,
    this.onSelect,
  });

  static final DateFormat _timeFormat = DateFormat('dd MMM yyyy, HH:mm');

  static IconData _iconFor(String action) {
    if (action.contains('login')) return Icons.login_rounded;
    if (action.contains('logout')) return Icons.logout_rounded;
    if (action.contains('password')) return Icons.key_rounded;
    if (action.contains('export')) return Icons.download_rounded;
    if (action.contains('calibration')) return Icons.tune_rounded;
    if (action.contains('delete') || action.contains('clear')) return Icons.delete_outline_rounded;
    if (action.contains('create')) return Icons.add_circle_outline_rounded;
    if (action.contains('update') || action.contains('change') || action.contains('rename')) {
      return Icons.edit_outlined;
    }
    if (action.contains('sensor') || action.contains('device')) return Icons.sensors_rounded;
    return Icons.circle_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final action = parseString(row['action']).toLowerCase();
    final at = parseDateTime(row['timestamp']);
    final time = at == null ? '-' : _timeFormat.format(at);
    final result = auditResultLabel(row);
    final role = parseStringOrNull(row['performed_by_role']);
    final reason = parseStringOrNull(row['reason']);
    final details = parseStringOrNull(row['error_message']) ??
        parseStringOrNull(row['details']) ??
        parseStringOrNull(row['ip_address']) ??
        '-';

    return InkWell(
      onTap: onTap,
      onLongPress: onSelect,
      child: Container(
        color: selected ? AppColors.primary.withValues(alpha: 0.08) : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: [
            if (onSelect != null)
              _SelectBox(tooltip: 'Select for export', value: selected, onTap: onSelect!),
            SizedBox(
              width: _kSequenceWidth,
              child: Text(
                parseStringOrNull(row['sequence']) ?? '-',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMedium,
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(time, style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
            ),
            if (showUser)
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      auditUserLabel(row),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    if (role != null)
                      Text(
                        AuthService.getRoleDisplayName(role),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10, color: AppColors.textMedium),
                      ),
                  ],
                ),
              ),
            if (showModule)
              Expanded(
                flex: 2,
                child: Text(
                  auditModuleLabel(row['module']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMedium,
                  ),
                ),
              ),
            Expanded(
              flex: 4,
              child: Row(
                children: [
                  Icon(_iconFor(action), size: 14, color: AppColors.primary.withValues(alpha: 0.7)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      auditActionLabel(action),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.textDark),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: Tooltip(
                message: reason == null ? details : '$details\nReason: $reason',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                    ),
                    if (reason != null)
                      Text(
                        'Reason: $reason',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: AppColors.textDark,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: _kResultWidth,
              child: Center(
                child: AuditResultPill(result: result, color: auditResultColor(result)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
