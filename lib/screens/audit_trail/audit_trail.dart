import 'dart:async';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:intl/intl.dart';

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

/// Rows fetched per page; the backend does the paging and filtering.
const int kAuditPageSize = 25;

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
/// `manage_users`. Shown inside the dashboard shell (no Scaffold of its own).
class AuditTrailPage extends StatefulWidget {
  const AuditTrailPage({super.key});

  @override
  State<AuditTrailPage> createState() => _AuditTrailPageState();
}

class _AuditTrailPageState extends State<AuditTrailPage> {
  bool _showAll = false;

  /// `csv` or `pdf` while that export is running.
  String? _exporting;
  bool _verifying = false;
  AuditVerifyResult? _verified;
  String? _verifyError;

  /// Filters of the "All Users" list as last sent; exports reuse them.
  Map<String, dynamic> _activeQuery = const {};

  bool get _canViewAll => AuthService.can('manage_users');
  bool get _canExport => AuthService.can('export_data') && _canViewAll;

  Future<void> _export(String format) async {
    if (_exporting != null) return;
    setState(() => _exporting = format);
    try {
      final response = await ApiService.exportAudit(format: format, filters: _activeQuery);
      final pdf = format == 'pdf';
      final path = await FileExport.save(
        name: FileExport.stampedName('audit_trail'),
        bytes: response.bodyBytes,
        ext: pdf ? 'pdf' : 'csv',
        mimeType: pdf ? MimeType.pdf : MimeType.csv,
      );
      if (mounted) AppSnack.success(context, 'Audit trail saved to $path');
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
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
  Widget build(BuildContext context) {
    final showAll = _showAll && _canViewAll;
    final exportBusy = _exporting != null;
    return Column(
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
                      label: 'Verify integrity',
                      tooltip: 'Check every record against the hash chain',
                      icon: Icons.verified_user_outlined,
                      busy: _verifying,
                      onPressed: _verifying ? null : _verify,
                    ),
                  if (showAll && _canExport) ...[
                    _headerButton(
                      label: 'CSV',
                      tooltip: 'Export the filtered records as CSV',
                      icon: Icons.download_rounded,
                      busy: _exporting == 'csv',
                      onPressed: exportBusy ? null : () => _export('csv'),
                    ),
                    _headerButton(
                      label: 'PDF',
                      tooltip: 'Export the filtered records as PDF',
                      icon: Icons.picture_as_pdf_outlined,
                      busy: _exporting == 'pdf',
                      onPressed: exportBusy ? null : () => _export('pdf'),
                    ),
                  ],
                  if (_canViewAll)
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                      segments: const [
                        ButtonSegment(value: false, label: Text('My Activity')),
                        ButtonSegment(value: true, label: Text('All Users')),
                      ],
                      selected: {showAll},
                      onSelectionChanged: (s) => setState(() => _showAll = s.first),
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
        Expanded(
          child: AuditLogView(
            key: ValueKey(showAll),
            allUsers: showAll,
            onQueryChanged: (query) => _activeQuery = query,
          ),
        ),
      ],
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

  const AuditLogView({super.key, required this.allUsers, this.onQueryChanged});

  @override
  State<AuditLogView> createState() => _AuditLogViewState();
}

class _AuditLogViewState extends State<AuditLogView> {
  List<Map<String, dynamic>> _rows = const [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  String? _error;

  /// Period of "My Activity" (that endpoint only filters by days back).
  int? _days = 7;

  /// Filters of the "All Users" list.
  AuditFilters _filters = const AuditFilters();

  final _search = TextEditingController();
  Timer? _searchDebounce;

  List<Map<String, dynamic>> _users = const [];
  List<String> _actions = const [];
  List<String> _modules = const [];
  List<String> _results = const [];

  /// Guards against an older, slower request overwriting a newer one.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearchText);
    _fetch();
    if (widget.allUsers) _loadFilterChoices();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.removeListener(_onSearchText);
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadFilterChoices() async {
    // Each list is optional: the audit list still works without it.
    try {
      final users = await AuthService.getAllUsers();
      if (mounted) setState(() => _users = users);
    } on ApiException catch (e) {
      AppLog.w('Could not load users for the audit filter', e.statusCode);
    }
    try {
      final values = await ApiService.getAuditFilters();
      if (!mounted) return;
      setState(() {
        _modules = parseStringList(values['modules']);
        _results = parseStringList(values['results']);
        _actions = parseStringList(values['actions']);
      });
    } on ApiException catch (e) {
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
      final offset = Paging.offset(target, kAuditPageSize);
      final Map<String, dynamic> data;
      if (widget.allUsers) {
        final query = _filters.toQuery();
        widget.onQueryChanged?.call(query);
        data = await ApiService.getAllActivity(
          limit: kAuditPageSize,
          offset: offset,
          filters: query,
        );
      } else {
        // The "my activity" endpoint always needs a period.
        data = await ApiService.getMyActivity(
          days: _days ?? 3650,
          limit: kAuditPageSize,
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
      final valid = Paging.clampPage(target, total, kAuditPageSize);
      if (rows.isEmpty && total > 0 && valid != target) {
        await _fetch(page: valid);
        return;
      }

      setState(() {
        _rows = rows;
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
    setState(() => _filters = filters);
    _fetch(page: 1);
  }

  // The on-screen keyboard writes to the controller, so listen there.
  void _onSearchText() {
    if (mounted) setState(() {}); // shows or hides the clear button
    _searchDebounce?.cancel();
    if (_search.text.trim() == _filters.search) return;
    _searchDebounce = Timer(kAuditSearchDebounce, () {
      if (!mounted) return;
      final text = _search.text.trim();
      if (text != _filters.search) _setFilters(_filters.copyWith(search: text));
    });
  }

  void _reset() {
    _searchDebounce?.cancel();
    if (widget.allUsers) {
      // Set the filters first so clearing the text does not start a search.
      setState(() => _filters = const AuditFilters());
      _search.clear();
      _fetch(page: 1);
    } else {
      _setDays(7);
    }
  }

  Future<void> _pickDay({required bool from}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final earliest = DateTime(2020);
    final other = from ? _filters.customTo : _filters.customFrom;
    // Keep the range valid: "from" cannot pass "to" and the other way round.
    final first = from ? earliest : (other ?? earliest);
    final last = from ? (other ?? today) : today;
    var initial = (from ? _filters.customFrom : _filters.customTo) ?? last;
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
    _setFilters(from
        ? _filters.copyWith(customFrom: () => picked)
        : _filters.copyWith(customTo: () => picked));
  }

  bool get _hasFilters => widget.allUsers ? !_filters.isDefault : _days != 7;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFilters(),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Too narrow for every column: the module stays in the detail dialog.
              final showModule = constraints.maxWidth >= 640;
              return GlassContainer(
                padding: EdgeInsets.zero,
                borderRadius: 14,
                child: Column(
                  children: [
                    _AuditHeaderRow(showUser: widget.allUsers, showModule: showModule),
                    Expanded(child: _buildList(showModule)),
                    _buildFooter(),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!widget.allUsers)
          _filter<int?>(
            width: 160,
            value: _days,
            items: {for (final e in kAuditPeriods.entries) e.key: e.value},
            onChanged: _setDays,
          ),
        if (widget.allUsers) ...[
          _filter<AuditRange>(
            width: 140,
            value: _filters.range,
            items: kAuditRangeLabels,
            onChanged: (v) => _setFilters(_filters.copyWith(range: v)),
          ),
          if (_filters.range == AuditRange.custom) ...[
            _dayButton('From', _filters.customFrom, () => _pickDay(from: true)),
            _dayButton('To', _filters.customTo, () => _pickDay(from: false)),
          ],
          _filter<int?>(
            width: 150,
            value: _users.any((u) => parseIntOrNull(u['id']) == _filters.userId)
                ? _filters.userId
                : null,
            items: {
              null: 'All users',
              for (final user in _users)
                if (parseIntOrNull(user['id']) != null)
                  parseIntOrNull(user['id']): parseString(user['username'], fallback: 'User'),
            },
            onChanged: (v) => _setFilters(_filters.copyWith(userId: () => v)),
          ),
          _filter<String?>(
            width: 160,
            value: _modules.contains(_filters.module) ? _filters.module : null,
            items: {
              null: 'All modules',
              for (final module in _modules) module: auditModuleLabel(module),
            },
            onChanged: (v) => _setFilters(_filters.copyWith(module: () => v)),
          ),
          _filter<String?>(
            width: 130,
            value: _results.contains(_filters.result) ? _filters.result : null,
            items: {
              null: 'All results',
              for (final result in _results) result: result,
            },
            onChanged: (v) => _setFilters(_filters.copyWith(result: () => v)),
          ),
          _filter<String?>(
            width: 170,
            value: _actions.contains(_filters.action) ? _filters.action : null,
            items: {
              null: 'All actions',
              for (final action in _actions) action: auditActionLabel(action),
            },
            onChanged: (v) => _setFilters(_filters.copyWith(action: () => v)),
          ),
          _searchField(),
        ],
        if (_hasFilters)
          TextButton(
            onPressed: _reset,
            child: const Text('Reset', style: TextStyle(fontSize: 12)),
          ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _loading ? null : _fetch,
          icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
        ),
      ],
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
        width: 150,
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

  Widget _searchField() {
    return Container(
      width: 200,
      height: 40,
      decoration: _filterDecoration,
      alignment: Alignment.center,
      child: OnscreenKeyboardTextField(
        controller: _search,
        autocorrect: false,
        enableSuggestions: false,
        style: _filterTextStyle,
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: 'Search',
          hintStyle: const TextStyle(fontSize: 12, color: AppColors.textLight),
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AppColors.textMedium),
          prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.textMedium),
                  onPressed: _search.clear,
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
          ),
        ),
        if (_loading)
          const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
      ],
    );
  }

  Widget _buildFooter() {
    final pages = Paging.pageCount(_total, kAuditPageSize);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _error != null ? '' : Paging.rangeLabel(_page, kAuditPageSize, _total),
              style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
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

  const _AuditHeaderRow({required this.showUser, required this.showModule});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          const SizedBox(width: _kSequenceWidth, child: Text('ID', style: _auditHeaderStyle)),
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

  const _AuditRow({
    required this.row,
    required this.showUser,
    required this.showModule,
    required this.onTap,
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: [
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
