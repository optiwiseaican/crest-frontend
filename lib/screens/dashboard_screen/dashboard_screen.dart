// focus_stack_home.dart (OPTIMIZED FOR RASPBERRY PI - HIGH VISIBILITY OFFLINE)
import 'dart:async';
import 'dart:convert';

import 'package:crest_ui/screens/graph_log/graph_nd_log_page.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// Internal imports
import '../../config/constants.dart';
import '../../main.dart' show SettingsScreenWrapper;
import '../../models/card_params.dart';
import '../../models/device_data.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/websocket_service.dart';
import '../../state/device_store.dart';
import '../../utils/sensor_type.dart';
import '../../utils/session_manager.dart';
import '../audit_trail/audit_trail.dart';
import '../devices/devices_page.dart';
import '../home/widgets/sensor_card.dart';
import '../sensor_detail/new_sensor_details_page.dart';
import '../user_management/users_management_screen.dart';
import '../../widgets/session_warning_dialog.dart';

import '../roles/roles_management_screen.dart';
import 'package:crest_ui/screens/alert/alert_screen.dart';
import '../../widgets/app_sidebar.dart';
import '../../widgets/session_header.dart';

import 'package:window_manager/window_manager.dart';

// --- VISUAL CONSTANTS (OPTIMIZED FOR RASPBERRY PI HIGH CONTRAST) ---
const Color kLiquidPrimary = Color(0xFF0F50D6);
const Color kTextDark = Color(0xFF0F172A);      // Much darker for better contrast
const Color kTextLight = Color(0xFF334155);     // Darker gray instead of light gray
const Color kTextMedium = Color(0xFF475569);    // Medium gray for secondary text

// UPDATED: Much stronger colors for offline state
const Color kOfflineBackground = Color(0xFFFFEBEB); // Solid light red background
const Color kOfflineBorder = Color(0xFFEF5350);     // Strong Red-400 border

// --- OPTIMIZED GLASS WIDGET (UPDATED FOR HIGH VISIBILITY) ---
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final bool border;
  final double surfaceOpacity;
  final double blurStrength;
  final double shadowStrength;
  final Color color;
  final Color? borderColor;
  final double? borderWidth; // Added to support thicker borders

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 24,
    this.border = true,
    this.surfaceOpacity = 0.65,
    this.blurStrength = 20.0,
    this.shadowStrength = 0.06,
    this.color = Colors.white,
    this.borderColor,
    this.borderWidth,
  });

  @override
  Widget build(BuildContext context) {
    final bool isSolid = color != Colors.white;

    return Container(
      margin: margin,
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isSolid ? color : color.withOpacity(0.85),
        borderRadius: BorderRadius.circular(borderRadius),
        border: border
            ? Border.all(
            color: borderColor ?? Colors.white.withOpacity(0.5),
            width: borderWidth ?? 1.0
        )
            : null,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

// --- SIMPLIFIED BACKGROUND ---
class MeshGradientBackground extends StatelessWidget {
  const MeshGradientBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Container(
      width: size.width,
      height: size.height,
      decoration: const BoxDecoration(
        color: Color(0xFFF1F5F9),
      ),
      child: Stack(
        children: [
          _buildOrb(
              top: -100,
              left: -100,
              color: Colors.blue.shade200,
              size: 600,
              opacity: 0.15),
          _buildOrb(
              bottom: -100,
              right: -100,
              color: Colors.indigo.shade200,
              size: 700,
              opacity: 0.12),
          _buildOrb(
              top: size.height * 0.3,
              left: size.width * 0.2,
              color: Colors.teal.shade100,
              size: 500,
              opacity: 0.15),
        ],
      ),
    );
  }

  Widget _buildOrb(
      {double? top,
        double? bottom,
        double? left,
        double? right,
        required Color color,
        required double size,
        required double opacity}) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withOpacity(opacity), Colors.transparent],
            radius: 0.65,
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  final String route;
  _NavItem(this.icon, this.label, this.route);
}

class CustomGlassAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  final String currentPage;
  final void Function(String route) onNavigate;
  final Map<String, dynamic>? user;

  const CustomGlassAppBar({
    super.key,
    required this.currentPage,
    required this.onNavigate,
    this.user,
  });

  List<_NavItem> get _navItems {
    final List<_NavItem> items = [
      _NavItem(Icons.grid_view_rounded, 'Dashboard', '/home'),
      _NavItem(Icons.show_chart_rounded, 'Data', '/graph'),
      _NavItem(Icons.notifications_none_rounded, 'Alerts', '/alerts'),
      _NavItem(Icons.memory_rounded, 'Devices', '/devices'),
      _NavItem(Icons.fact_check_outlined, 'Audit', '/audit'),
    ];
    if (user != null &&
        AuthService.hasPermission(user!['role'], 'admin')) {
      items.add(
          _NavItem(Icons.people_outline_rounded, 'Users', '/users'));
      items.add(
          _NavItem(Icons.security_outlined, 'Roles', '/roles'));

    }
    items.add(_NavItem(Icons.settings_outlined, 'Settings', '/settings'));
    return items;
  }

  void _restartApp(BuildContext context) {
    Navigator.of(context)
        .pushNamedAndRemoveUntil('/', (route) => false);
  }

  Future<void> _logout(BuildContext context) async {
    await AuthService.logout();
    if (context.mounted) {
      Navigator.of(context)
          .pushNamedAndRemoveUntil('/login', (route) => false);
    }
  }

  Future<void> _toggleFullscreen() async {
    try {
      final isFull = await windowManager.isFullScreen();
      await windowManager.setFullScreen(!isFull);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        height: 72,
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.9),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: Colors.white.withOpacity(0.6), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
          child: Row(
            children: [
              _buildLogoSection(),
              const SizedBox(width: 24),
              Expanded(
                child: Row(
                  children: _navItems.map((item) {
                    return _buildNavItem(
                      context,
                      item.icon,
                      item.label,
                      item.route,
                      isActive: item.route == currentPage,
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(width: 8),
              // --- UPDATED: Timer Section with Labels ---
              _buildTimerSection(),
              const SizedBox(width: 12),
              _buildVerticalDivider(),
              const SizedBox(width: 10),
              _buildActionIcons(context),
              const SizedBox(width: 12),
              _buildCompactProfile(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimerSection() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: kLiquidPrimary.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kLiquidPrimary.withOpacity(0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _SessionTimerText(),
          Container(width: 1, height: 10, color: kTextLight.withOpacity(0.2), margin: const EdgeInsets.symmetric(horizontal: 6)),
          const _LoggedInTimerText(),
        ],
      ),
    );
  }

  Widget _buildLogoSection() {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                  color: const Color(0xFF2563EB).withOpacity(0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 4))
            ],
          ),
          child: const Icon(Icons.water_drop_rounded,
              color: Colors.white, size: 20),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Text('NxGen',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: kTextDark,
                    height: 1.1)),
            Text('pH Lab',
                style: TextStyle(
                    fontSize: 11,
                    color: kTextLight,
                    fontWeight: FontWeight.w700)),
          ],
        )
      ],
    );
  }

  Widget _buildNavItem(BuildContext context, IconData icon, String label,
      String route,
      {bool isActive = false}) {
    return InkWell(
      onTap: () {
        if (!isActive) onNavigate(route);
      },
      borderRadius: BorderRadius.circular(50),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding:
        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          color:
          isActive ? kLiquidPrimary.withOpacity(0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 16,
                color: isActive ? kLiquidPrimary : kTextDark.withOpacity(0.7)),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    color: isActive ? kLiquidPrimary : kTextDark.withOpacity(0.7),
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildActionIcons(BuildContext context) {
    return Row(
      children: [
        // IconButton(
        //   onPressed: () => _restartApp(context),
        //   icon: const Icon(Icons.refresh_rounded,
        //       color: kTextLight, size: 18),
        //   tooltip: 'Reload',
        //   padding: EdgeInsets.zero,
        //   constraints: const BoxConstraints(),
        // ),
        // const SizedBox(width: 12),
        IconButton(
          onPressed: _toggleFullscreen,
          icon: const Icon(
            Icons.fullscreen_exit_rounded,
            color: kTextLight,
            size: 18,
          ),
          tooltip: 'Toggle Fullscreen',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
        const SizedBox(width: 12),
        IconButton(
          onPressed: () => _logout(context),
          icon: Icon(Icons.logout_rounded,
              color: Colors.red.shade300, size: 18),
          tooltip: 'Logout',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
      ],
    );
  }

  Widget _buildCompactProfile() {
    final username = user?['username'] ?? user?['full_name'] ?? 'User';
    final role = user?['role'] ?? 'viewer';
    final initial = username.isNotEmpty ? username[0].toUpperCase() : 'U';
    
    // Format role for display
    String displayRole = role;
    if (role == 'system_administrator') {
      displayRole = 'System Admin';
    } else if (role == 'lab_manager') {
      displayRole = 'Lab Manager';
    } else if (role == 'operator') {
      displayRole = 'Operator';
    } else if (role == 'viewer') {
      displayRole = 'Viewer';
    }
    
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              username,
              style: const TextStyle(
                color: kTextDark,
                fontWeight: FontWeight.w700,
                fontSize: 12,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: kLiquidPrimary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                displayRole,
                style: TextStyle(
                  color: kLiquidPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 9,
                  height: 1.0,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 10),
        CircleAvatar(
          radius: 16,
          backgroundColor: kLiquidPrimary.withOpacity(0.15),
          child: Text(
            initial,
            style: const TextStyle(
              color: kLiquidPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVerticalDivider() {
    return Container(
        width: 1,
        height: 24,
        color: Colors.blueGrey.shade100);
  }

  @override
  Size get preferredSize => const Size.fromHeight(90.0);
}

class FocusStackHome extends StatefulWidget {
  const FocusStackHome({super.key});

  @override
  State<FocusStackHome> createState() => _FocusStackHomeState();
}

class _FocusStackHomeState extends State<FocusStackHome> {
  // Multi-sensor support: Store sensor IDs instead of hardcoded types
  List<String> _sensorIds = [];
  int focused = 0;

  WSService? _ws;
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _isInitialized = false;
  bool _isLoadingSensors = false;

  Map<String, dynamic>? _user;
  String _currentPage = '/home';

  String? _selectedSensorId;
  bool _showSensorDetail = false;
  bool _isGridView = false;

  // Session management
  final _sessionManager = SessionManager();
  StreamSubscription<int>? _sessionWarningSubscription;

  @override
  void initState() {
    super.initState();
    _checkAuthAndInit();
    _loadViewPreference();
  }

  void _setupSessionWarningListener() {
    try {
      _sessionWarningSubscription?.cancel(); // Cancel any existing subscription
      _sessionWarningSubscription = _sessionManager.onSessionWarning.listen(
        (remainingSeconds) {
          if (mounted) {
            _showSessionWarningDialog(remainingSeconds);
          }
        },
        onError: (error) {
          print('Session warning listener error: $error');
        },
      );
    } catch (e) {
      print('Failed to setup session warning listener: $e');
    }
  }

  void _showSessionWarningDialog(int remainingSeconds) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => SessionWarningDialog(
        remainingSeconds: remainingSeconds,
        onContinueSession: () async {
          final success = await _sessionManager.refreshSession();
          if (success) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Session extended successfully'),
                  backgroundColor: Colors.green,
                  duration: Duration(seconds: 2),
                ),
              );
            }
          } else {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Failed to extend session'),
                  backgroundColor: Colors.red,
                  duration: Duration(seconds: 2),
                ),
              );
            }
          }
        },
        onLogout: () async {
          await AuthService.logout();
          if (mounted) {
            Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
          }
        },
      ),
    );
  }

  Future<void> _checkAuthAndInit() async {
    final results = await Future.wait([
      AuthService.isLoggedIn(),
      AuthService.getUser(),
    ]);

    final isLoggedIn = results[0] as bool;
    final user = results[1] as Map<String, dynamic>?;

    if (!isLoggedIn || user == null) {
      if (mounted) Navigator.of(context).pushReplacementNamed('/login');
      return;
    }

    if (!mounted) return;
    setState(() => _user = user);

    // Load sensors from API
    await _loadSensors();

    _ws = WSService(AppConstants.wsUrl)..connect();
    _attachToWebSocket();
    _seedFromStatus();

    // Setup session warning listener after authentication
    _setupSessionWarningListener();

    if (mounted) setState(() => _isInitialized = true);
  }

  /// Load sensors from backend API (always returns 4 sensors)
  Future<void> _loadSensors() async {
    if (mounted) setState(() => _isLoadingSensors = true);

    try {
      // Load sensors from backend (always returns 4 sensors: PH-001 to PH-004)
      final sensors = await ApiService.getAllSensors();
      
      if (mounted) {
        setState(() {
          // Filter to only include PH-001 to PH-004 (exclude PH-005)
          _sensorIds = sensors
              .map((s) {
                final sensorMap = s is Map ? Map<String, dynamic>.from(s) : s as Map<String, dynamic>;
                return sensorMap['sensor_id']?.toString() ?? 'UNKNOWN';
              })
              .where((sensorId) => sensorId.startsWith('PH-') && 
                     ['PH-001', 'PH-002', 'PH-003', 'PH-004'].contains(sensorId))
              .toList()..sort();
          
        });

        // Initialize sensor data in DeviceStore (only PH-001 to PH-004)
        for (var sensor in sensors) {
          // Ensure sensor is a proper Map<String, dynamic>
          final sensorMap = sensor is Map ? Map<String, dynamic>.from(sensor) : sensor as Map<String, dynamic>;
          
          final sensorId = sensorMap['sensor_id']?.toString() ?? 'UNKNOWN';
          
          // Skip PH-005 (only support PH-001 to PH-004)
          if (!['PH-001', 'PH-002', 'PH-003', 'PH-004'].contains(sensorId)) {
            continue;
          }
          final connectionStatus = sensorMap['connection_status']?.toString() ?? 'disconnected';
          final dataSource = sensorMap['data_source']?.toString() ?? 'real_sensor';
          
          // Create a proper Map<String, dynamic> for DeviceData.fromJson
          final sensorDataMap = <String, dynamic>{
            'device': sensorMap['device_id']?.toString() ?? 'EPT2006',
            'status': connectionStatus == 'connected' ? 'RUN' : 'INIT',
            'pH': '0.00',
            'temp': '0.0',
            'voltage_mv': 0.0,
            'calibration_active': false,
            'cal_mode': 5,
            'current_buffer_index': 0,
            'bufferValue': [],
            'phCalValue': [],
            'phCalCoeff': [],
            'buf_slope': [],
            'slope_total': 0.0,
            'adc': <String, dynamic>{},
            'sensors_connected': <String, dynamic>{'ph': true, 'ec': false, 'do': false},
            'data_source': dataSource,
            'is_calibrated': sensorMap['is_calibrated'] == true,
            'connection_status': connectionStatus,
            'active_sensors': sensors.length,
          };
          
          final sensorData = DeviceData.fromJson(sensorDataMap);
          DeviceStore.I.updateSensor(sensorId, sensorData);
        }
      }
    } catch (e) {
      print('Error loading sensors: $e');
      // On error, sensors list will be empty - WebSocket will provide data
    } finally {
      if (mounted) setState(() => _isLoadingSensors = false);
    }
  }


  Future<void> _loadViewPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() => _isGridView = prefs.getBool('sensor_grid_view') ?? false);
    } catch (_) {}
  }

  Future<void> _toggleViewMode(bool value) async {
    setState(() => _isGridView = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('sensor_grid_view', value);
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ws?.dispose();
    _sessionWarningSubscription?.cancel();
    super.dispose();
  }

  Future<void> _seedFromStatus() async {
    try {
      final res = await http.get(Uri.parse('${AppConstants.baseUrl}/api/status'));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        _updateStore(jsonDecode(res.body) as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  void _attachToWebSocket() {
    if (_ws == null) return;
    _sub?.cancel();
    _sub = _ws!.stream.listen((data) => _updateStore(data));
  }

  void _updateStore(Map<String, dynamic> data) {
    // Update global statistics
    DeviceStore.I.updateStats(GlobalStats(
      activeSensors: data['active_sensors'] ?? 0,
      logsToday: data['logs_today'] ?? 0,
      activeAlerts: data['active_alerts'] ?? 0,
      lastCalibration: data['last_calibration']?.toString() ?? 'Never',
      device: data['device']?.toString() ?? 'EPT2006',
    ));

    // Handle multi-sensor data from backend
    if (data.containsKey('sensors') && data['sensors'] is Map) {
      final sensorsData = data['sensors'] as Map<String, dynamic>;
      
      for (var entry in sensorsData.entries) {
        final sensorId = entry.key;
        
        // Skip PH-005 (only support PH-001 to PH-004)
        if (!['PH-001', 'PH-002', 'PH-003', 'PH-004'].contains(sensorId)) {
          continue;
        }
        
        final sensorJson = entry.value as Map<String, dynamic>;
        
        // Convert sensor JSON to DeviceData
        final sensorData = DeviceData.fromJson({
          ...sensorJson,
          'device': data['device']?.toString() ?? 'EPT2006',
          'voltage_mv': sensorJson['voltage_mv'] ?? 0.0,
          'active_sensors': data['active_sensors'] ?? 0,
          'logs_today': data['logs_today'] ?? 0,
          'active_alerts': data['active_alerts'] ?? 0,
          'last_calibration': data['last_calibration']?.toString() ?? 'Never',
        });
        
        DeviceStore.I.updateSensor(sensorId, sensorData);
      }

      // Update sensor IDs list if new sensors detected (only PH-001 to PH-004)
      final currentIds = DeviceStore.I.getSensorIds();
      // Filter to only include PH-001 to PH-004 (exclude PH-005)
      final filteredIds = currentIds
          .where((sensorId) => sensorId.startsWith('PH-') && 
                 ['PH-001', 'PH-002', 'PH-003', 'PH-004'].contains(sensorId))
          .toList()..sort();
      
      if (mounted && filteredIds.length != _sensorIds.length) {
        setState(() {
          _sensorIds = filteredIds;
        });
      }
    } else {
      // Legacy fallback: Update first sensor or create default
      final firstSensorId = _sensorIds.isNotEmpty ? _sensorIds.first : 'PH-001';
      final legacyData = DeviceData.fromJson({
        'device': data['device']?.toString() ?? 'EPT2006',
        'status': data['status']?.toString() ?? 'INIT',
        'pH': data['pH']?.toString() ?? '0.00',
        'temp': data['temp']?.toString() ?? '0.0',
        'bat': data['bat']?.toString() ?? '0.00',
        'voltage_mv': data['voltage_mv'] ?? 0.0,
        'calibration_active': data['calibration_active'] ?? false,
        'calibration_step': data['calibration_step']?.toString(),
        'expected_buffer_ph': data['expected_buffer_ph'],
        'cal_mode': data['cal_mode'] ?? 5,
        'current_buffer_index': data['current_buffer_index'] ?? 0,
        'bufferValue': data['bufferValue'] ?? [],
        'phCalValue': data['phCalValue'] ?? [],
        'phCalCoeff': data['phCalCoeff'] ?? [],
        'buf_slope': data['buf_slope'] ?? [],
        'slope_total': data['slope_total'] ?? 0.0,
        'adc': data['adc'] ?? {},
        'sensors_connected': data['sensors_connected'] ?? {'ph': false, 'ec': false, 'do': false},
        'data_source': data['data_source'] ?? 'real_sensor',
        'is_calibrated': data['is_calibrated'] ?? false,
        'last_calibration_timestamp': data['last_calibration_timestamp']?.toString(),
        'active_sensors': data['active_sensors'] ?? 0,
        'logs_today': data['logs_today'] ?? 0,
        'active_alerts': data['active_alerts'] ?? 0,
        'last_calibration': data['last_calibration'] ?? 'Never',
      });
      DeviceStore.I.updateSensor(firstSensorId, legacyData);
    }
  }


  void _bringToFront(BuildContext context, int idx) {
    if (idx >= _sensorIds.length) return;
    final sensorId = _sensorIds[idx];
    if (idx == focused) {
      _openSensorDetail(sensorId);
      return;
    }
    setState(() => focused = idx);
  }

  void _openSensorDetail(String sensorId) {
    setState(() {
      _selectedSensorId = sensorId;
      _showSensorDetail = true;
      DeviceStore.I.selectSensor(sensorId);
    });
  }


  @override
  Widget build(BuildContext context) {
    if (!_isInitialized || _ws == null || _user == null || _isLoadingSensors) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return ValueListenableBuilder<Map<String, DeviceData>>(
      valueListenable: DeviceStore.I.sensors,
      builder: (_, sensorsMap, __) {
        // Get first sensor for legacy compatibility or use selected sensor
        final deviceData = _selectedSensorId != null && sensorsMap.containsKey(_selectedSensorId)
            ? sensorsMap[_selectedSensorId]!
            : (sensorsMap.isNotEmpty ? sensorsMap.values.first : DeviceStore.I.device.value);

        return Scaffold(
          backgroundColor: const Color(0xFFF1F5F9),  // Match background color
          body: Row(
            children: [
              // Sidebar
              AppSidebar(
                currentPage: _currentPage,
                onNavigate: (route) {
                  if (route == _currentPage) return;
                  setState(() {
                    _currentPage = route;
                    _showSensorDetail = false;
                    _selectedSensorId = null;
                  });
                },
                user: _user,
              ),
              
              // Main Content
              Expanded(
                child: Column(
                  children: [
                    // Fixed Session Header at top
                    SessionHeader(user: _user),
                    
                    // Main content area
                    Expanded(
                      child: SizedBox.expand(
                        child: Stack(
                          children: [
                            const Positioned.fill(child: MeshGradientBackground()),
                            SafeArea(child: _buildPageContent(deviceData, sensorsMap)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPageContent(DeviceData deviceData, Map<String, DeviceData> sensorsMap) {
    if (_showSensorDetail && _selectedSensorId != null) {
      final sensorData = sensorsMap[_selectedSensorId];
      if (sensorData != null) {
        return SensorDetailWithTabs(
          sensorId: _selectedSensorId!,
          sensorData: sensorData,
          onBack: () => setState(() {
            _showSensorDetail = false;
            _selectedSensorId = null;
            DeviceStore.I.selectSensor(null);
          }),
        );
      }
    }

    Widget content;
    switch (_currentPage) {
      case '/home': content = _buildDashboard(deviceData); break;
      case '/graph': content = GraphAndLogPage(); break;
      case '/alerts': content = const AlertScreen(); break;
      case '/devices': content = const DevicesPage(); break;
      case '/audit': content = const AuditTrailPage(); break;
      case '/users': content = const UsersManagementScreen(); break;
      case '/roles': content = const RolesManagementScreen(); break;

      case '/settings': content = const SettingsScreenWrapper(); break;
      default: content = _buildDashboard(deviceData);
    }

    if (_currentPage != '/home') {
      return GlassContainer(
        margin: const EdgeInsets.all(24),
        child: content,
      );
    }
    return content;
  }

  Widget _buildDashboard(DeviceData deviceData) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _buildTitle(),
              _buildViewToggle(),
            ],
          ),
          const SizedBox(height: 30),
          _isGridView ? _buildSensorGrid(deviceData) : _buildSensorStack(deviceData),
          const SizedBox(height: 40),
          _buildSummaryRow(deviceData),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildTitle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('Dashboard', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: kTextDark, letterSpacing: -0.8)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Overview',
          style: TextStyle(
            fontSize: 14,
            color: kTextMedium,  // Changed from kTextLight for better visibility
            fontWeight: FontWeight.w800,  // Bolder
          ),
        ),
      ],
    );
  }

  Widget _buildViewToggle() {
    return GlassContainer(
      padding: const EdgeInsets.all(4),
      borderRadius: 100, width: 140,
      surfaceOpacity: 0.6,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _toggleBtn('Stack', !_isGridView),
          _toggleBtn('Grid', _isGridView),
        ],
      ),
    );
  }

  Widget _toggleBtn(String text, bool active) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _toggleViewMode(text == 'Grid'),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            boxShadow: active ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))] : null,
          ),
          child: Text(
            text, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, fontWeight: active ? FontWeight.bold : FontWeight.normal, color: active ? kTextDark : kTextLight),
          ),
        ),
      ),
    );
  }

  Widget _buildSensorGrid(DeviceData deviceData) {
    final sz = MediaQuery.of(context).size;
    // Calculate card width to fit 4 cards in one row with spacing
    final availableWidth = sz.width - 48 - 60;
    final cardW = (availableWidth / 4).clamp(220.0, 260.0);
    final cardH = 240.0; // Reduced height for Raspberry Pi display

    if (_sensorIds.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.sensors_off, size: 64, color: Color(0xFF94A3B8)),
            const SizedBox(height: 16),
            Text(
              'No sensors detected',
              style: TextStyle(fontSize: 16, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _loadSensors,
              icon: const Icon(Icons.refresh),
              label: const Text('Scan for Sensors'),
            ),
          ],
        ),
      );
    }

    return ValueListenableBuilder<Map<String, DeviceData>>(
      valueListenable: DeviceStore.I.sensors,
      builder: (_, sensorsMap, __) {
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Wrap(
              alignment: WrapAlignment.start,
              spacing: 20,
              runSpacing: 20,
              children: _sensorIds.map((sensorId) {
                final sensorData = sensorsMap[sensorId];
                if (sensorData == null) return const SizedBox.shrink();

                final isConnected = sensorData.connectionStatus == 'online' ||
                    sensorData.connectionStatus == 'connected' ||
                    sensorData.status == 'RUN';
                final phValue = double.tryParse(sensorData.pH) ?? 0.0;
                final tempValue = double.tryParse(sensorData.temp) ?? 0.0;

                return GestureDetector(
                  onTap: () => _openSensorDetail(sensorId),
                  child: SensorCard(
                    width: cardW,
                    height: cardH,
                    sensorId: sensorId,
                    sensorData: sensorData,
                    value: phValue,
                    active: true,
                    connected: isConnected,
                    temperature: tempValue,
                  ),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSensorStack(DeviceData deviceData) {
    final sz = MediaQuery.of(context).size;
    final cardW = (sz.width * 0.40).clamp(280.0, 320.0);
    final cardH = 280.0; // Updated to match new gradient card design

    if (_sensorIds.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.sensors_off, size: 64, color: Color(0xFF94A3B8)),
            const SizedBox(height: 16),
            Text(
              'No sensors detected',
              style: TextStyle(fontSize: 16, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _loadSensors,
              icon: const Icon(Icons.refresh),
              label: const Text('Scan for Sensors'),
            ),
          ],
        ),
      );
    }

    const peekShift = 140.0;
    const smallScale = 0.88;

    final params = List.generate(_sensorIds.length, (i) {
      final isFront = i == focused;
      final dx = (i - focused) * peekShift;
      final scale = isFront ? 1.0 : smallScale;
      final top = isFront ? 0.0 : 14.0;
      final opacity = isFront ? 1.0 : 0.6;
      final z = isFront ? 3 : (i == 1 ? 2 : 1);
      return CardParams(dx, top, scale, opacity, z, isFront);
    });

    final order = List<int>.generate(_sensorIds.length, (i) => i)..sort((a, b) => params[a].z.compareTo(params[b].z));

    return ValueListenableBuilder<Map<String, DeviceData>>(
      valueListenable: DeviceStore.I.sensors,
      builder: (_, sensorsMap, __) {
        return Center(
          child: SizedBox(
            width: cardW + (peekShift * (_sensorIds.length - 1)),
            height: cardH + 60,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final i in order)
                  AnimatedPositioned(
                    key: ValueKey(_sensorIds[i]),
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutBack,
                    left: (cardW + (peekShift * (_sensorIds.length - 1))) / 2 - cardW / 2 + params[i].dx,
                    top: 20 + params[i].top,
                    child: AnimatedScale(
                      scale: params[i].scale,
                      duration: const Duration(milliseconds: 300),
                      child: AnimatedOpacity(
                        opacity: params[i].opacity,
                        duration: const Duration(milliseconds: 300),
                        child: GestureDetector(
                          onTap: () => _bringToFront(context, i),
                          child: Builder(
                            builder: (context) {
                              final sensorId = _sensorIds[i];
                              final sensorData = sensorsMap[sensorId];
                              if (sensorData == null) return const SizedBox.shrink();

                              final isConnected = sensorData.connectionStatus == 'connected' ||
                                  sensorData.status == 'RUN';
                              final phValue = double.tryParse(sensorData.pH) ?? 0.0;
                              final tempValue = double.tryParse(sensorData.temp) ?? 0.0;

                              return SensorCard(
                                width: cardW,
                                height: cardH,
                                sensorId: sensorId,
                                sensorData: sensorData,
                                value: phValue,
                                active: params[i].isFront,
                                connected: isConnected,
                                temperature: tempValue,
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Removed _getSensorValue - no longer needed with multi-sensor support

  Widget _buildSummaryRow(DeviceData deviceData) {
    return ValueListenableBuilder<GlobalStats>(
      valueListenable: DeviceStore.I.stats,
      builder: (_, stats, __) {
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 16,
          children: [
            _GlassStatCard(
              title: 'Active Sensors',
              value: stats.activeSensors.toString(),
              icon: Icons.hub_rounded,
              color: Colors.green.shade600,
            ),
            _GlassStatCard(
              title: 'Logs Today',
              value: stats.logsToday.toString(),
              icon: Icons.history_edu_rounded,
              color: Colors.blue.shade600,
            ),
            _GlassStatCard(
              title: 'Active Alerts',
              value: stats.activeAlerts.toString(),
              icon: Icons.warning_amber_rounded,
              color: Colors.orange.shade600,
            ),
            _GlassStatCard(
              title: 'Last Calibration',
              value: stats.lastCalibration.isEmpty ? '--' : stats.lastCalibration,
              icon: Icons.tune_rounded,
              color: Colors.purple.shade600,
              isDate: true,
            ),
          ],
        );
      },
    );
  }
}

class _GlassStatCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  final Color color;
  final bool isDate;

  const _GlassStatCard({required this.title, required this.value, required this.icon, required this.color, this.isDate = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 200,
      height: 100,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.6), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(icon, size: 18, color: color.withOpacity(0.7)),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: isDate ? 16 : 28,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
              letterSpacing: -0.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _SessionTimerText extends StatefulWidget {
  const _SessionTimerText({Key? key}) : super(key: key);
  @override
  State<_SessionTimerText> createState() => _SessionTimerTextState();
}

class _SessionTimerTextState extends State<_SessionTimerText> {
  final _sessionManager = SessionManager();
  late StreamSubscription<int> _timeSubscription;
  String _remainingTime = '';

  @override
  void initState() {
    super.initState();
    _remainingTime = _sessionManager.getFormattedRemainingTime();
    _timeSubscription = _sessionManager.onRemainingTimeChanged.listen((seconds) {
      if (mounted) setState(() => _remainingTime = _sessionManager.getFormattedRemainingTime());
    });
  }

  @override
  void dispose() { _timeSubscription.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.timer_outlined, size: 10, color: kTextLight),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Session', style: TextStyle(fontSize: 8, color: kTextMedium, fontWeight: FontWeight.w600)),
            Text(_remainingTime, style: const TextStyle(fontSize: 10, color: kTextDark, fontWeight: FontWeight.w700, height: 1.1)),
          ],
        ),
      ],
    );
  }
}

class _LoggedInTimerText extends StatefulWidget {
  const _LoggedInTimerText({Key? key}) : super(key: key);
  @override
  State<_LoggedInTimerText> createState() => _LoggedInTimerTextState();
}

class _LoggedInTimerTextState extends State<_LoggedInTimerText> {
  Timer? _timer;
  int _secondsElapsed = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() => _secondsElapsed++);
    });
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  String _formatElapsedTime() {
    final minutes = (_secondsElapsed / 60).floor().toString().padLeft(2, '0');
    final seconds = (_secondsElapsed % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.access_time, size: 10, color: kTextLight),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Login', style: TextStyle(fontSize: 8, color: kTextMedium, fontWeight: FontWeight.w600)),
            Text(_formatElapsedTime(), style: const TextStyle(fontSize: 10, color: kTextDark, fontWeight: FontWeight.w700, height: 1.1)),
          ],
        ),
      ],
    );
  }
}

extension SensorsConnectedExtension on SensorsConnected {
  bool getSensorStatus(SensorType type) {
    switch (type) {
      case SensorType.ph: return ph;
      case SensorType.ec: return ec;
      case SensorType.dox: return doSensor;
    }
  }
}