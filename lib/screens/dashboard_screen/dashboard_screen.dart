import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/app_theme.dart';
import '../../models/device_data.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/websocket_service.dart';
import '../../state/device_store.dart';
import '../../utils/app_log.dart';
import '../../utils/app_navigator.dart';
import '../../utils/json_parse.dart';
import '../../utils/session_manager.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_sidebar.dart';
import '../../widgets/glass.dart';
import '../../widgets/session_header.dart';
import '../../widgets/session_warning_dialog.dart';
import '../alert/alert_screen.dart';
import '../audit_trail/audit_trail.dart';
import '../devices/devices_page.dart';
import '../graph_log/graph_nd_log_page.dart';
import '../home/widgets/sensor_card.dart';
import '../roles/roles_management_screen.dart';
import '../file_manager/file_manager_screen.dart';
import '../sensor_detail/new_sensor_details_page.dart';
import '../settings/settings_page.dart';
import '../user_management/users_management_screen.dart';
import 'welcome_banner.dart';

/// Permission keys needed to open each page hosted by the dashboard shell.
/// A page that is not listed is open to every logged-in user. The sidebar
/// hides the same entries; this is the check that actually guards the page,
/// and the backend enforces the same keys on its side.
const Map<String, List<String>> kPagePermissions = {
  '/graph': ['view_historical_data'],
  '/alerts': ['view_alert_history'],
  '/devices': ['view_device_status'],
  '/files': ['file_manager_view'],
  '/users': ['manage_users'],
  '/roles': ['assign_roles', 'manage_roles'],
};

const Map<String, String> _pageDescriptions = {
  '/graph': 'viewing recorded data',
  '/alerts': 'viewing alerts',
  '/devices': 'viewing device status',
  '/files': 'opening the file manager',
  '/users': 'managing users',
  '/roles': 'managing roles',
};

const Map<String, String> _pageTitles = {
  '/home': 'Dashboard',
  '/graph': 'Data',
  '/alerts': 'Alerts',
  '/devices': 'Devices',
  '/files': 'File Manager',
  '/audit': 'Audit Trail',
  '/users': 'User Management',
  '/roles': 'Roles',
  '/settings': 'Settings',
};

/// True when the current user may open [route].
bool canOpenPage(String route) {
  final keys = kPagePermissions[route];
  return keys == null || AuthService.canAny(keys);
}

/// The application shell: sidebar, session header and the current page.
///
/// It also feeds live frames from [WSService] into [DeviceStore]. Only the
/// widgets that show live values listen to the store, so a frame never
/// rebuilds the shell itself.
class FocusStackHome extends StatefulWidget {
  const FocusStackHome({super.key});

  @override
  State<FocusStackHome> createState() => _FocusStackHomeState();
}

class _FocusStackHomeState extends State<FocusStackHome> {
  static const String _gridViewPrefKey = 'sensor_grid_view';

  /// Ids of the sensors to show, sorted. Changes only when the set changes.
  final ValueNotifier<List<String>> _sensorIds = ValueNotifier(const []);

  /// Device ids from `/api/sensors`; live frames do not carry them.
  Map<String, String> _deviceIds = const {};

  StreamSubscription<Map<String, dynamic>>? _frames;
  StreamSubscription<int>? _sessionWarnings;

  bool _loading = true;
  bool _reloading = false;
  String? _loadError;

  String _currentPage = '/home';
  String? _selectedSensorId;
  bool _isGridView = false;
  int _focused = 0;
  bool _warningDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _loadViewPreference();
    _init();
  }

  @override
  void dispose() {
    _frames?.cancel();
    _sessionWarnings?.cancel();
    _sensorIds.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (!AuthService.isAuthenticated) {
      WidgetsBinding.instance.addPostFrameCallback((_) => goToLogin());
      return;
    }

    _frames = WSService.I.stream.listen(_applyFrame);
    _sessionWarnings = SessionManager().onSessionWarning.listen(_showSessionWarning);
    WSService.I.start(); // no-op when the login already started it

    await _loadSensors(initial: true);
  }

  /// Loads the sensor list and the current readings over REST so the page
  /// has data before the first live frame arrives.
  Future<void> _loadSensors({bool initial = false}) async {
    if (!initial) {
      if (_reloading) return;
      setState(() => _reloading = true);
    }

    String? error;
    try {
      final sensors = await ApiService.getAllSensors();
      _deviceIds = {
        for (final sensor in sensors)
          if (parseStringOrNull(sensor['sensor_id']) != null &&
              parseStringOrNull(sensor['device_id']) != null)
            sensor['sensor_id'].toString(): sensor['device_id'].toString(),
      };
      _applyFrame(await ApiService.getSystemStatus());
    } on ApiException catch (e) {
      if (e.isUnauthorized) return; // the session handler is already navigating
      error = e.userMessage;
      AppLog.w('Could not load sensors', e.statusCode);
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _reloading = false;
      _loadError = error;
    });
    if (error != null && !initial) AppSnack.error(context, error);
  }

  /// Stores one status frame (REST or WebSocket): one notification for the
  /// statistics and one for all sensors together.
  void _applyFrame(Map<String, dynamic> data) {
    if (!mounted) return;

    DeviceStore.I.updateStats(GlobalStats(
      activeSensors: parseInt(data['active_sensors']),
      logsToday: parseInt(data['logs_today']),
      activeAlerts: parseInt(data['active_alerts']),
      lastCalibration: parseString(data['last_calibration'], fallback: 'Never'),
      device: parseStringOrNull(data['device']) ?? '--',
    ));

    final sensors = data['sensors'];
    if (sensors is! Map) return;

    final next = <String, DeviceData>{};
    sensors.forEach((key, value) {
      if (value is! Map) return;
      final id = key.toString();
      final json = asJsonMap(value);
      next[id] = DeviceData.fromJson({
        ...json,
        'sensor_id': id,
        if (json['device_id'] == null && _deviceIds[id] != null) 'device_id': _deviceIds[id],
      });
    });
    DeviceStore.I.updateSensors(next, replace: true);

    final ids = next.keys.toList()..sort();
    if (!listEquals(ids, _sensorIds.value)) {
      _sensorIds.value = ids;
      if (_focused >= ids.length) setState(() => _focused = 0);
    }
  }

  Future<void> _loadViewPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final grid = prefs.getBool(_gridViewPrefKey) ?? false;
      if (mounted && grid != _isGridView) setState(() => _isGridView = grid);
    } catch (e) {
      AppLog.w('Could not read the view preference', e);
    }
  }

  Future<void> _setGridView(bool value) async {
    if (value == _isGridView) return;
    setState(() => _isGridView = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_gridViewPrefKey, value);
    } catch (e) {
      AppLog.w('Could not save the view preference', e);
    }
  }

  Future<void> _showSessionWarning(int remainingSeconds) async {
    if (!mounted || _warningDialogOpen) return;
    _warningDialogOpen = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => SessionWarningDialog(
        remainingSeconds: remainingSeconds,
        onContinueSession: () async {
          final extended = await SessionManager().refreshSession();
          if (!mounted) return;
          if (extended) {
            AppSnack.success(context, 'Session extended');
          } else {
            AppSnack.error(context, 'The session could not be extended.');
          }
        },
        onLogout: () async {
          await AuthService.logout();
          goToLogin();
        },
      ),
    );
    _warningDialogOpen = false;
  }

  void _navigate(String route) {
    if (route == _currentPage && _selectedSensorId == null) return;
    DeviceStore.I.selectSensor(null);
    setState(() {
      _currentPage = route;
      _selectedSensorId = null;
    });
  }

  void _openSensorDetail(String sensorId) {
    DeviceStore.I.selectSensor(sensorId);
    setState(() => _selectedSensorId = sensorId);
  }

  void _closeSensorDetail() {
    DeviceStore.I.selectSensor(null);
    setState(() => _selectedSensorId = null);
  }

  void _onStackCardTap(int index, String sensorId) {
    if (index == _focused) {
      _openSensorDetail(sensorId);
    } else {
      setState(() => _focused = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.currentUser;
    if (_loading || user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          AppSidebar(currentPage: _currentPage, onNavigate: _navigate, user: user),
          Expanded(
            child: Column(
              children: [
                SessionHeader(
                  user: user,
                  title: _selectedSensorId != null
                      ? 'Sensor Details'
                      : _pageTitles[_currentPage] ?? 'Dashboard',
                ),
                Expanded(
                  child: Stack(
                    children: [
                      const Positioned.fill(child: PageBackground()),
                      Positioned.fill(child: SafeArea(child: _buildPageContent())),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPageContent() {
    final selected = _selectedSensorId;
    if (selected != null) return _buildSensorDetail(selected);

    if (_currentPage == '/home') return _buildDashboard();

    final Widget page;
    if (!canOpenPage(_currentPage)) {
      page = NoAccess(what: _pageDescriptions[_currentPage] ?? 'opening this page');
    } else {
      switch (_currentPage) {
        case '/graph':
          page = const GraphAndLogPage();
        case '/alerts':
          page = const AlertScreen();
        case '/devices':
          page = const DevicesPage();
        case '/files':
          page = const FileManagerScreen();
        case '/audit':
          page = const AuditTrailPage();
        case '/users':
          page = const UsersManagementScreen();
        case '/roles':
          page = const RolesManagementScreen();
        case '/settings':
          page = const SettingsScreenWrapper();
        default:
          return _buildDashboard();
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final tight = constraints.maxWidth < 760 || constraints.maxHeight < 460;
        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: tight ? 10 : 18,
            vertical: tight ? 8 : 12,
          ),
          child: page,
        );
      },
    );
  }

  Widget _buildSensorDetail(String sensorId) {
    return ValueListenableBuilder<DeviceData?>(
      valueListenable: DeviceStore.I.sensorListenable(sensorId),
      builder: (context, data, _) {
        if (data == null) {
          // Keep the page open (a calibration may be running) and say why
          // there is nothing to show, instead of dropping back silently.
          return Center(
            child: GlassContainer(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmptyState(
                    icon: Icons.sensors_off_rounded,
                    message: 'No data is being received for $sensorId.',
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _closeSensorDetail,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back to dashboard'),
                  ),
                ],
              ),
            ),
          );
        }
        return SensorDetailWithTabs(
          key: ValueKey(sensorId),
          sensorId: sensorId,
          onBack: _closeSensorDetail,
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Dashboard page
  // ---------------------------------------------------------------------------

  Widget _buildDashboard() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final compact = constraints.maxHeight < 460 || width < 620;
        final padding = compact ? 12.0 : 18.0;
        final contentWidth = math.max(0.0, width - padding * 2);

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(vertical: compact ? 8 : 12, horizontal: padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // On a short panel the readings come first and the greeting is
              // left out.
              if (!compact) ...[
                WelcomeBanner(name: _displayName),
                const SizedBox(height: 10),
                _SummaryRow(width: contentWidth),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  Expanded(child: _buildTitle(compact)),
                  _buildReloadButton(),
                  const SizedBox(width: 8),
                  _buildViewToggle(),
                ],
              ),
              SizedBox(height: compact ? 8 : 12),
              if (_loadError != null) _buildLoadError(_loadError!),
              ValueListenableBuilder<List<String>>(
                valueListenable: _sensorIds,
                builder: (context, ids, _) {
                  if (ids.isEmpty) return _buildNoSensors();
                  return _isGridView
                      ? _buildSensorGrid(ids, contentWidth, compact)
                      : _buildSensorStack(ids, contentWidth, compact);
                },
              ),
              if (compact) ...[
                const SizedBox(height: 10),
                _SummaryRow(width: contentWidth),
              ],
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  String get _displayName {
    final user = AuthService.currentUser;
    for (final key in const ['full_name', 'username']) {
      final value = user?[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  Widget _buildTitle(bool compact) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Sensors',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark),
        ),
        if (!compact)
          const Text(
            'Live readings of every connected sensor',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: AppColors.textMedium),
          ),
      ],
    );
  }

  Widget _buildReloadButton() {
    return IconButton(
      tooltip: 'Reload sensors',
      onPressed: _reloading ? null : _loadSensors,
      icon: _reloading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
    );
  }

  Widget _buildViewToggle() {
    return GlassContainer(
      padding: const EdgeInsets.all(4),
      borderRadius: AppColors.controlRadius,
      width: 140,
      child: Row(
        children: [
          _toggleButton('Stack', !_isGridView, () => _setGridView(false)),
          _toggleButton('Grid', _isGridView, () => _setGridView(true)),
        ],
      ),
    );
  }

  Widget _toggleButton(String text, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.bold : FontWeight.w600,
              color: active ? Colors.white : AppColors.textMedium,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadError(String message) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassContainer(
        color: AppColors.offlineBackground,
        borderColor: AppColors.offlineBorder,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        borderRadius: 12,
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ),
            TextButton(onPressed: _reloading ? null : _loadSensors, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  Widget _buildNoSensors() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const EmptyState(icon: Icons.sensors_off_rounded, message: 'No sensors reported yet'),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _reloading ? null : _loadSensors,
            icon: _reloading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 18),
            label: Text(_reloading ? 'Reloading...' : 'Reload sensors'),
          ),
        ],
      ),
    );
  }

  Widget _buildSensorGrid(List<String> ids, double width, bool compact) {
    const spacing = 16.0;
    final columns = width >= 980 ? 4 : (width >= 700 ? 3 : (width >= 420 ? 2 : 1));
    final cardWidth =
        ((width - spacing * (columns - 1)) / columns).clamp(180.0, 320.0).toDouble();
    final cardHeight = compact ? 230.0 : 240.0;

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        for (final id in ids)
          _LiveSensorCard(
            key: ValueKey('grid-$id'),
            sensorId: id,
            width: cardWidth,
            height: cardHeight,
            onTap: () => _openSensorDetail(id),
          ),
      ],
    );
  }

  Widget _buildSensorStack(List<String> ids, double width, bool compact) {
    final count = ids.length;
    final focused = _focused.clamp(0, count - 1).toInt();
    final cardWidth = math.min(320.0, math.max(200.0, width * 0.5));
    final cardHeight = compact ? 230.0 : 280.0;

    // How far a neighbouring card peeks out, reduced until the row fits.
    // All of them can be on one side, so that side alone must have the room.
    final room = math.max(0.0, (width - cardWidth) / 2);
    final peek = count <= 1 ? 0.0 : math.min(140.0, room / (count - 1));
    final stackWidth = cardWidth + 2 * peek * (count - 1);

    // Cards further from the focused one are painted first (underneath).
    final order = List<int>.generate(count, (i) => i)
      ..sort((a, b) => (b - focused).abs().compareTo((a - focused).abs()));

    return Center(
      child: SizedBox(
        width: stackWidth,
        height: cardHeight + 30,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final i in order)
              AnimatedPositioned(
                key: ValueKey('stack-${ids[i]}'),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                // Keep the focused card centred; neighbours fan out by `peek`.
                left: (stackWidth - cardWidth) / 2 + (i - focused) * peek,
                top: i == focused ? 0 : 14,
                child: AnimatedScale(
                  scale: i == focused ? 1.0 : 0.88,
                  duration: const Duration(milliseconds: 300),
                  child: _LiveSensorCard(
                    sensorId: ids[i],
                    width: cardWidth,
                    height: cardHeight,
                    onTap: () => _onStackCardTap(i, ids[i]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One sensor card that rebuilds only when that sensor's data changes.
class _LiveSensorCard extends StatelessWidget {
  final String sensorId;
  final double width;
  final double height;
  final VoidCallback onTap;

  const _LiveSensorCard({
    super.key,
    required this.sensorId,
    required this.width,
    required this.height,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ValueListenableBuilder<DeviceData?>(
        valueListenable: DeviceStore.I.sensorListenable(sensorId),
        builder: (context, data, _) {
          final sensor = data ?? DeviceData.empty(sensorId: sensorId);
          return SensorCard(
            width: width,
            height: height,
            sensorId: sensorId,
            sensorData: sensor,
          );
        },
      ),
    );
  }
}

/// The four statistic tiles; rebuilds only when a statistic changes.
class _SummaryRow extends StatelessWidget {
  final double width;

  const _SummaryRow({required this.width});

  @override
  Widget build(BuildContext context) {
    const spacing = 12.0;
    final columns = width >= 720 ? 4 : 2;
    final tileWidth = math.max(120.0, (width - spacing * (columns - 1)) / columns);

    return ValueListenableBuilder<GlobalStats>(
      valueListenable: DeviceStore.I.stats,
      builder: (context, stats, _) {
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            _StatTile(
              width: tileWidth,
              title: 'Active Sensors',
              subtitle: 'Currently connected',
              value: stats.activeSensors.toString(),
              icon: Icons.sensors_rounded,
              tint: _StatTint.green,
            ),
            _StatTile(
              width: tileWidth,
              title: 'Logs Today',
              subtitle: 'Recorded readings',
              value: stats.logsToday.toString(),
              icon: Icons.history_edu_rounded,
              tint: _StatTint.blue,
            ),
            _StatTile(
              width: tileWidth,
              title: 'Last Calibration',
              subtitle: 'Across all sensors',
              value: stats.lastCalibration.isEmpty ? '--' : stats.lastCalibration,
              icon: Icons.calendar_month_rounded,
              tint: _StatTint.orange,
            ),
            _StatTile(
              width: tileWidth,
              title: 'Active Alerts',
              subtitle: stats.activeAlerts > 0 ? 'Requires action' : 'Nothing to do',
              value: stats.activeAlerts.toString(),
              icon: Icons.warning_amber_rounded,
              tint: _StatTint.red,
            ),
          ],
        );
      },
    );
  }
}

/// Card fill, card border, icon tile and icon colour of a statistic.
enum _StatTint {
  blue(Color(0xFFF7FAFF), Color(0xFFE3EAF7), Color(0xFFE6EEFD), Color(0xFF2F6FE4)),
  green(Color(0xFFF3FBF6), Color(0xFFDCEFE3), Color(0xFFDDF3E6), Color(0xFF2E9960)),
  orange(Color(0xFFFFF9F2), Color(0xFFF8E6D2), Color(0xFFFDEBD9), Color(0xFFE0822A)),
  red(Color(0xFFFFF6F6), Color(0xFFF6DCDC), Color(0xFFFBE1E1), Color(0xFFDC4B4B));

  const _StatTint(this.fill, this.border, this.tile, this.icon);

  final Color fill;
  final Color border;
  final Color tile;
  final Color icon;
}

class _StatTile extends StatelessWidget {
  final double width;
  final String title;
  final String subtitle;
  final String value;
  final IconData icon;
  final _StatTint tint;

  const _StatTile({
    required this.width,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.icon,
    required this.tint,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      width: width,
      color: tint.fill,
      borderColor: tint.border,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: tint.tile,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: tint.icon),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
