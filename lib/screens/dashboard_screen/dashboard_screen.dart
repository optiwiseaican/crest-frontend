// focus_stack_home.dart (COMPLETE - UPDATED)
import 'dart:async';
import 'dart:convert';
import 'dart:ui'; // Needed for FontFeature

import 'package:crest_ui/screens/graph_log/graph_nd_log_page.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart'; // Added for persistence

// Internal imports
import '../../config/constants.dart';
import '../../main.dart';
import '../../models/card_params.dart';
import '../../models/device_data.dart';
import '../../services/auth_service.dart';
import '../../services/websocket_service.dart';
import '../../state/device_store.dart';
import '../../utils/sensor_type.dart';
import '../../utils/session_manager.dart';
import '../audit_trail/audit_trail.dart';
import '../devices/devices_page.dart';
import '../home/widgets/sensor_card.dart';
import '../sensor_detail/new_sensor_details_page.dart';
import '../settings/settings_page.dart';
import '../user_management/users_management_screen.dart';
import 'package:crest_ui/screens/alert/alert_screen.dart';

class _NavItem {
  final IconData icon;
  final String label;
  final String route;

  _NavItem(this.icon, this.label, this.route);
}

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String currentPage;
  final void Function(String route) onNavigate;
  final Map<String, dynamic>? user;

  const CustomAppBar({
    super.key,
    required this.currentPage,
    required this.onNavigate,
    this.user,
  });

  List<_NavItem> get _navItems {
    final List<_NavItem> items = [
      _NavItem(Icons.home, 'Home', '/home'),
      _NavItem(Icons.auto_graph_outlined, 'Graph & Logs', '/graph'),
      _NavItem(Icons.notifications_none_outlined, 'Alerts', '/alerts'),
      _NavItem(Icons.memory_outlined, 'Devices', '/devices'),
      _NavItem(Icons.fact_check_outlined, 'Audit', '/audit'),
    ];

    if (user != null && AuthService.hasPermission(user!['role'], 'admin')) {
      items.add(_NavItem(Icons.people_outline, 'Users', '/users'));
    }

    items.add(_NavItem(Icons.settings_outlined, 'Settings', '/settings'));

    return items;
  }

  void _restartApp(BuildContext context) {
    // restart/reload the application by pushing the root route
    Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
  }

  Future<void> _logout(BuildContext context) async {
    // Call auth service logout and navigate to login screen
    await AuthService.logout();
    if (context.mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200, width: 1.5),
        ),
      ),
      child: SafeArea(
        child: Row(
          children: [
            _buildLogoSection(),
            _buildVerticalDivider(),
            _buildSessionSection(),
            _buildVerticalDivider(),
            const Spacer(),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: _buildNavigationSection(context),
            ),
            const SizedBox(width: 12),

            // REFRESH BUTTON
            IconButton(
              onPressed: () => _restartApp(context),
              tooltip: 'Restart Application',
              icon: const Icon(Icons.refresh, color: Color(0xFF4B5563), size: 20),
              splashRadius: 20,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
            const SizedBox(width: 8),

            // LOGOUT BUTTON
            IconButton(
              onPressed: () => _logout(context),
              tooltip: 'Logout',
              icon: const Icon(Icons.logout, color: Color(0xFF4B5563), size: 20),
              splashRadius: 20,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
            const SizedBox(width: 16),

            // CUSTOM USER PROFILE (No Popup)
            _buildStaticUserProfile(),
          ],
        ),
      ),
    );
  }

  Widget _buildStaticUserProfile() {
    final username = user?['username'] ?? user?['full_name'] ?? 'User';
    final role = user?['role'] ?? 'Viewer';
    final initial = username.isNotEmpty ? username[0].toUpperCase() : 'U';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Avatar
        Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            color: Color(0xFFDC2626), // Red color from screenshot
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Name and Role
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              username,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: Color(0xFF1F2937),
                height: 1.2,
              ),
            ),
            Text(
              _capitalize(role),
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFDC2626), // Red color for role text
                height: 1.0,
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  Widget _buildLogoSection() {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            color: Color(0xFF2563EB),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.water_drop_outlined,
            color: Colors.white,
            size: 14,
          ),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Text(
              'NxGen | ElectroLab',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 11,
                color: Color(0xFF1F2937),
                height: 1.0,
              ),
            ),
            Text(
              'Multi Sensor Platform',
              style: TextStyle(
                fontSize: 8,
                color: Color(0xFF4B5563),
                height: 1.0,
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildSessionSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Text(
            'Session',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 9,
              color: Color(0xFF1F2937),
              height: 1.0,
            ),
          ),
          _SessionTimerText(),
          _LoggedInTimerText(),
        ],
      ),
    );
  }

  Widget _buildNavigationSection(BuildContext context) {
    return Row(
      children: _navItems.map((item) {
        return _buildNavItem(
          context,
          item.icon,
          item.label,
          item.route,
          isActive: item.route == currentPage,
        );
      }).toList(),
    );
  }

  Widget _buildNavItem(
      BuildContext context,
      IconData icon,
      String label,
      String route, {
        bool isActive = false,
      }) {
    const activeColor = Color(0xFF2563EB);
    final inactiveColor = Colors.grey.shade600;

    return InkWell(
      onTap: () {
        if (isActive) return;
        onNavigate(route);
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: isActive ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 13,
              color: isActive ? Colors.white : inactiveColor,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: isActive ? Colors.white : inactiveColor,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerticalDivider() {
    return Container(width: 1.5, height: 20, color: Colors.grey.shade200);
  }

  @override
  Size get preferredSize => const Size.fromHeight(48.0);
}

class FocusStackHome extends StatefulWidget {
  const FocusStackHome({super.key});

  @override
  State<FocusStackHome> createState() => _FocusStackHomeState();
}

class _FocusStackHomeState extends State<FocusStackHome> {
  final items = [SensorType.ec, SensorType.ph, SensorType.dox];
  int focused = 1;

  WSService? _ws;
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _isInitialized = false;

  Map<String, dynamic>? _user;
  String _currentPage = '/home';

  SensorType? _selectedSensor;
  bool _showSensorDetail = false;

  // VIEW TOGGLE STATE
  bool _isGridView = false;

  @override
  void initState() {
    super.initState();
    _checkAuthAndInit();
    _loadViewPreference(); // Load saved preference
  }

  Future<void> _checkAuthAndInit() async {
    final isLoggedIn = await AuthService.isLoggedIn();
    if (!isLoggedIn && mounted) {
      Navigator.of(context).pushReplacementNamed('/login');
      return;
    }

    final user = await AuthService.getUser();
    if (!mounted) return;

    setState(() {
      _user = user;
    });

    _ws = WSService(AppConstants.wsUrl)..connect();
    _attachToWebSocket();
    _seedFromStatus();

    if (mounted) {
      setState(() => _isInitialized = true);
    }
  }

  // LOAD PREFERENCE
  Future<void> _loadViewPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _isGridView = prefs.getBool('sensor_grid_view') ?? false;
      });
    } catch (e) {
      // Handle error gracefully or ignore
    }
  }

  // TOGGLE AND SAVE PREFERENCE
  Future<void> _toggleViewMode(bool value) async {
    setState(() {
      _isGridView = value;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('sensor_grid_view', value);
    } catch (e) {
      // Handle error
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ws?.dispose();
    super.dispose();
  }

  Future<void> _seedFromStatus() async {
    try {
      final res = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/status'),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final j = jsonDecode(res.body) as Map<String, dynamic>;
        final m = j['sensors_connected'] as Map<String, dynamic>?;

        String source = (j['data_source'] as String?) ?? 'real_sensor';

        DeviceStore.I.update(
              (cur) => DeviceData(
            device: j['device']?.toString() ?? cur.device,
            status: j['status']?.toString() ?? cur.status,
            pH: j['pH']?.toString() ?? cur.pH,
            temp: j['temp']?.toString() ?? cur.temp,
            bat: j['bat']?.toString() ?? cur.bat,
            voltageDisplay: j['voltage_mv']?.toString() ?? cur.voltageDisplay,
            calibrationActive: j['calibration_active'] ?? cur.calibrationActive,
            calibrationStep: j['calibration_step']?.toString(),
            expectedBufferPh: _parseDouble(j['expected_buffer_ph']),
            calMode: j['cal_mode'] ?? cur.calMode,
            currentBufferIndex: j['current_buffer_index'] ?? cur.currentBufferIndex,
            bufferValue: _parseList(j['bufferValue']) ?? cur.bufferValue,
            phCalValue: _parseList(j['phCalValue']) ?? cur.phCalValue,
            phCalCoeff: _parseList(j['phCalCoeff']) ?? cur.phCalCoeff,
            bufSlope: _parseList(j['buf_slope']) ?? cur.bufSlope,
            slopeTotal: _parseDouble(j['slope_total']) ?? cur.slopeTotal,
            adc: AdcData.fromJson(j['adc'] ?? {}),
            sensorsConnected: SensorsConnected(
              ph: m?['ph'] ?? false,
              ec: m?['ec'] ?? false,
              doSensor: m?['do'] ?? false,
            ),
            dataSource: source,
            isCalibrated: j['is_calibrated'] ?? cur.isCalibrated,
            lastCalibrationTimestamp: j['last_calibration_timestamp']?.toString(),
            activeSensors: j['active_sensors'] ?? cur.activeSensors,
            logsToday: j['logs_today'] ?? cur.logsToday,
            activeAlerts: j['active_alerts'] ?? cur.activeAlerts,
            lastCalibration: j['last_calibration'] ?? cur.lastCalibration,
          ),
        );
      }
    } catch (_) {}
  }

  void _attachToWebSocket() {
    if (_ws == null) return;

    final store = DeviceStore.I;
    _sub?.cancel();

    _sub = _ws!.stream.listen((data) {
      String nextSource = (data['data_source'] as String?) ?? 'real_sensor';

      store.update((cur) {
        final sensorsMap = data['sensors_connected'] as Map<String, dynamic>?;

        return DeviceData(
          device: data['device']?.toString() ?? cur.device,
          status: data['status']?.toString() ?? cur.status,
          pH: data['pH']?.toString() ?? cur.pH,
          temp: data['temp']?.toString() ?? cur.temp,
          bat: data['bat']?.toString() ?? cur.bat,
          voltageDisplay: data['voltage_mv']?.toString() ?? cur.voltageDisplay,
          calibrationActive: data['calibration_active'] ?? cur.calibrationActive,
          calibrationStep: data['calibration_step']?.toString(),
          expectedBufferPh: _parseDouble(data['expected_buffer_ph']),
          calMode: data['cal_mode'] ?? cur.calMode,
          currentBufferIndex: data['current_buffer_index'] ?? cur.currentBufferIndex,
          bufferValue: _parseList(data['bufferValue']) ?? cur.bufferValue,
          phCalValue: _parseList(data['phCalValue']) ?? cur.phCalValue,
          phCalCoeff: _parseList(data['phCalCoeff']) ?? cur.phCalCoeff,
          bufSlope: _parseList(data['buf_slope']) ?? cur.bufSlope,
          slopeTotal: _parseDouble(data['slope_total']) ?? cur.slopeTotal,
          adc: AdcData.fromJson(data['adc'] ?? {}),
          sensorsConnected: SensorsConnected(
            ph: sensorsMap?['ph'] ?? false,
            ec: sensorsMap?['ec'] ?? false,
            doSensor: sensorsMap?['do'] ?? false,
          ),
          dataSource: nextSource,
          isCalibrated: data['is_calibrated'] ?? cur.isCalibrated,
          lastCalibrationTimestamp: data['last_calibration_timestamp']?.toString(),
          activeSensors: data['active_sensors'] ?? cur.activeSensors,
          logsToday: data['logs_today'] ?? cur.logsToday,
          activeAlerts: data['active_alerts'] ?? cur.activeAlerts,
          lastCalibration: data['last_calibration'] ?? cur.lastCalibration,
        );
      });
    });
  }

  double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  List<double>? _parseList(dynamic value) {
    if (value == null) return null;
    if (value is List) {
      return value.map((e) => (e as num).toDouble()).toList();
    }
    return null;
  }

  // Logic for Stack View (Bring to front / Open)
  void _bringToFront(BuildContext context, int idx, DeviceData deviceData) {
    final selectedType = items[idx];

    if (idx == focused) {
      _openSensorDetail(selectedType);
      return;
    }
    setState(() => focused = idx);
  }

  // Logic for Grid View (Open directly)
  void _openSensorDetail(SensorType type) {
    if (type == SensorType.ph) {
      setState(() {
        _selectedSensor = type;
        _showSensorDetail = true;
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${type.label} detail is coming soon!'),
          backgroundColor: type.accentColor,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _closeSensorDetail() {
    setState(() {
      _showSensorDetail = false;
      _selectedSensor = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized || _ws == null || _user == null) {
      return Scaffold(
        appBar: CustomAppBar(
          currentPage: _currentPage,
          onNavigate: (route) {},
          user: _user,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return ValueListenableBuilder<DeviceData>(
      valueListenable: DeviceStore.I.device,
      builder: (_, deviceData, __) {
        return Scaffold(
          appBar: CustomAppBar(
            currentPage: _currentPage,
            onNavigate: (route) {
              if (route == _currentPage) return;
              setState(() {
                _currentPage = route;
                _showSensorDetail = false;
                _selectedSensor = null;
              });
            },
            user: _user,
          ),
          body: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFEAF2FF), Color(0xFFFBFDFF)],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  const Divider(
                    height: 1,
                    thickness: 0.6,
                    color: Colors.white70,
                  ),
                  Expanded(child: _buildPageContent(deviceData)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPageContent(DeviceData deviceData) {
    if (_showSensorDetail && _selectedSensor != null) {
      return SensorDetailWithTabs(
        sensorType: _selectedSensor!,
        deviceData: deviceData,
        onBack: _closeSensorDetail,
      );
    }

    switch (_currentPage) {
      case '/home':
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          child: Column(
            children: [
              _buildHomeTitle(),
              const SizedBox(height: 10),
              // TOGGLE SWITCH
              _buildViewToggle(),
              const SizedBox(height: 16),
              // CONDITIONAL SENSOR VIEW
              _isGridView
                  ? _buildSensorGrid(deviceData)
                  : _buildSensorStack(deviceData),
              const SizedBox(height: 20),
              _buildSummaryCards(deviceData),
            ],
          ),
        );
      case '/graph':
        return GraphAndLogPage();
      case '/alerts':
        return const AlertScreen();
      case '/devices':
        return const DevicesPage();
      case '/audit':
        return const AuditTrailPage();
      case '/users':
        return const UsersManagementScreen();
      case '/settings':
        return const SettingsScreenWrapper();
      default:
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          child: Column(
            children: [
              _buildHomeTitle(),
              const SizedBox(height: 10),
              _buildViewToggle(),
              const SizedBox(height: 16),
              _isGridView
                  ? _buildSensorGrid(deviceData)
                  : _buildSensorStack(deviceData),
              const SizedBox(height: 20),
              _buildSummaryCards(deviceData),
            ],
          ),
        );
    }
  }

  Widget _buildViewToggle() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Stack View',
          style: TextStyle(
            fontSize: 12,
            color: !_isGridView ? Colors.blue.shade700 : Colors.grey,
            fontWeight: !_isGridView ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Switch(
          value: _isGridView,
          onChanged: _toggleViewMode,
          activeColor: Colors.blue,
          activeTrackColor: Colors.blue.shade100,
        ),
        Text(
          'Grid View',
          style: TextStyle(
            fontSize: 12,
            color: _isGridView ? Colors.blue.shade700 : Colors.grey,
            fontWeight: _isGridView ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    );
  }

  Widget _buildHomeTitle() {
    return Column(
      children: [
        Text(
          'Sensor Dashboard',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.blue.shade800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Select a sensor module to view detailed measurements',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
        ),
      ],
    );
  }

  // --- NEW GRID VIEW ---
  Widget _buildSensorGrid(DeviceData deviceData) {
    // Normal view, arrange line by line
    final sz = MediaQuery.of(context).size;
    final cardW = (sz.width * 0.40).clamp(280.0, 300.0);
    final cardH = (sz.height * 0.30).clamp(180.0, 200.0);

    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 16,
        children: items.map((type) {
          return GestureDetector(
            onTap: () => _openSensorDetail(type),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(.04),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SensorCard(
                width: cardW,
                height: cardH,
                type: type,
                value: _getSensorValue(deviceData, type),
                active: true, // Always "active" color in grid view
                connected: deviceData.sensorsConnected.getSensorStatus(type),
                temperature: double.tryParse(deviceData.temp) ?? 0.0,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // --- ORIGINAL STACK VIEW ---
  Widget _buildSensorStack(DeviceData deviceData) {
    final sz = MediaQuery.of(context).size;
    final cardW = (sz.width * 0.40).clamp(280.0, 320.0);
    final cardH = (sz.height * 0.30).clamp(180.0, 220.0);

    const peekShift = 140.0;
    const smallScale = 0.88;

    final params = List.generate(items.length, (i) {
      final isFront = i == focused;
      final dx = (i - focused) * peekShift;
      final scale = isFront ? 1.0 : smallScale;
      final top = isFront ? 0.0 : 14.0;
      final opacity = isFront ? 1.0 : 0.86;
      final z = isFront ? 3 : (i == 1 ? 2 : 1);
      return CardParams(dx, top, scale, opacity, z, isFront);
    });

    final order = List<int>.generate(items.length, (i) => i)
      ..sort((a, b) => params[a].z.compareTo(params[b].z));

    return Center(
      child: SizedBox(
        width: cardW + (peekShift * (items.length - 1)),
        height: cardH + 80,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final i in order)
              AnimatedPositioned(
                key: ValueKey(i),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                left: (cardW + (peekShift * (items.length - 1))) / 2 - cardW / 2 + params[i].dx,
                top: 30 + params[i].top,
                child: AnimatedScale(
                  scale: params[i].scale,
                  duration: const Duration(milliseconds: 260),
                  child: AnimatedOpacity(
                    opacity: params[i].opacity,
                    duration: const Duration(milliseconds: 260),
                    child: GestureDetector(
                      onTap: () => _bringToFront(context, i, deviceData),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            if (params[i].isFront)
                              BoxShadow(
                                color: Colors.black.withOpacity(.06),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                          ],
                        ),
                        child: SensorCard(
                          width: cardW,
                          height: cardH,
                          type: items[i],
                          value: _getSensorValue(deviceData, items[i]),
                          active: params[i].isFront,
                          connected: deviceData.sensorsConnected.getSensorStatus(items[i]),
                          temperature: double.tryParse(deviceData.temp) ?? 0.0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  double _getSensorValue(DeviceData deviceData, SensorType type) {
    switch (type) {
      case SensorType.ph:
        return double.tryParse(deviceData.pH) ?? 0.0;
      case SensorType.ec:
        return 0.0; // EC not implemented yet
      case SensorType.dox:
        return 0.0; // DO not implemented yet
    }
  }

  Widget _buildSummaryCards(DeviceData deviceData) {
    return LayoutBuilder(
      builder: (context, constraints) {
        bool isWide = constraints.maxWidth > 700;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          child: isWide
              ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _SummaryCard(
                title: 'Active Sensors',
                value: deviceData.activeSensors.toString(),
                color: Colors.green.shade700,
              ),
              _SummaryCard(
                title: 'Logs Today',
                value: deviceData.logsToday.toString(),
                color: Colors.blue.shade800,
              ),
              _SummaryCard(
                title: 'Active Alerts',
                value: deviceData.activeAlerts.toString(),
                color: Colors.orange.shade800,
              ),
              _SummaryCard(
                title: 'Last Calibration',
                value: deviceData.lastCalibration,
                color: Colors.blue.shade700,
              ),
            ],
          )
              : Wrap(
            alignment: WrapAlignment.center,
            spacing: 12.0,
            runSpacing: 12.0,
            children: [
              _SummaryCard(
                title: 'Active Sensors',
                value: deviceData.activeSensors.toString(),
                color: Colors.green.shade700,
              ),
              _SummaryCard(
                title: 'Logs Today',
                value: deviceData.logsToday.toString(),
                color: Colors.blue.shade800,
              ),
              _SummaryCard(
                title: 'Active Alerts',
                value: deviceData.activeAlerts.toString(),
                color: Colors.orange.shade800,
              ),
              _SummaryCard(
                title: 'Last Calibration',
                value: deviceData.lastCalibration,
                color: Colors.blue.shade700,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final Color color;

  const _SummaryCard({
    Key? key,
    required this.title,
    required this.value,
    required this.color,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.grey.shade200, width: 1),
      ),
      child: Container(
        width: 150,
        height: 80,
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              value.isEmpty ? '--' : value,
              style: TextStyle(
                fontSize: 20,
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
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
      if (mounted) {
        setState(() {
          _remainingTime = _sessionManager.getFormattedRemainingTime();
        });
      }
    });
  }

  @override
  void dispose() {
    _timeSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _remainingTime,
      style: TextStyle(
        fontSize: 8,
        color: Colors.grey.shade600,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.0,
      ),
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
  StreamSubscription? _sessionSub;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _secondsElapsed++;
        });
      }
    });

    _sessionSub = SessionManager().onSessionExpired.listen((_) {
      _timer?.cancel();
      _timer = null;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sessionSub?.cancel();
    super.dispose();
  }

  String _formatElapsedTime() {
    final minutes = (_secondsElapsed / 60).floor().toString().padLeft(2, '0');
    final seconds = (_secondsElapsed % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      'In: ${_formatElapsedTime()}',
      style: TextStyle(
        fontSize: 8,
        color: Colors.grey.shade600,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.0,
      ),
    );
  }
}

// Extension for SensorsConnected
extension SensorsConnectedExtension on SensorsConnected {
  bool getSensorStatus(SensorType type) {
    switch (type) {
      case SensorType.ph:
        return ph;
      case SensorType.ec:
        return ec;
      case SensorType.dox:
        return doSensor;
    }
  }
}