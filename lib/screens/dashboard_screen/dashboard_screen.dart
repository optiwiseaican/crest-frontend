import 'dart:async';
import 'dart:convert';

import 'package:crest_ui/screens/alert/alert_screen.dart';

import '../audit_trail/audit_trail.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../config/constants.dart';
import '../../main.dart';
import '../../models/card_params.dart';
import '../../models/device_data.dart';
import '../../services/auth_service.dart';
import '../../services/websocket_service.dart';
import '../../state/device_store.dart';
import '../../utils/sensor_type.dart';
import '../../utils/session_manager.dart';
import '../../widgets/common/status_pill.dart';
import '../../widgets/user_profile_widget.dart';
import '../devices/devices_page.dart';
import '../home/widgets/sensor_card.dart';
import '../sensor_detail/new_sensor_details_page.dart';
import '../settings/settings_page.dart';
import '../user_management/users_management_screen.dart';

// Navigation item helper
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
      _NavItem(Icons.auto_graph_outlined, 'Graph', '/graph'),
      _NavItem(Icons.list_alt_outlined, 'Logs', '/logs'),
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

  @override
  Widget build(BuildContext context) {
    return Container(
      // Reduced vertical padding slightly to gain clearance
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
            // Applied fix for horizontal overflow from previous request
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: _buildNavigationSection(context),
            ),
            const SizedBox(width: 8),
            const UserProfileWidget(),
          ],
        ),
      ),
    );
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
        // Changed to use non-const Column to apply the height fix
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
                height: 1.0, // FIX: Minimize line height
              ),
            ),
            Text(
              'Multi Sensor Platform',
              style: TextStyle(
                fontSize: 8,
                color: Color(0xFF4B5563),
                height: 1.0, // FIX: Minimize line height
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
      // Reduced horizontal padding slightly for clearance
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
              height: 1.0, // FIX: Minimize line height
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

  @override
  void initState() {
    super.initState();
    _checkAuthAndInit();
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

        String source =
            (j['data_source'] as String?) ??
                (j['use_dummy_data'] == true
                    ? 'dummy'
                    : (((m?['ph'] == true) ||
                    (m?['ec'] == true) ||
                    (m?['do'] == true))
                    ? 'real_sensor'
                    : 'fallback_dummy'));

        DeviceStore.I.update(
              (cur) => cur.copyWith(
            dataSource: source,
            sensorsConnected: {
              SensorType.ph: m?['ph'] ?? false,
              SensorType.ec: m?['ec'] ?? false,
              SensorType.dox: m?['do'] ?? false,
            },
            deviceId: (j['device']?.toString() ?? cur.deviceId),
            temperature: _parseDouble(j['temp']) ?? cur.temperature,
            battery: _parseDouble(j['bat']) ?? cur.battery,
            voltage: _parseDouble(j['adc']?['volt']) ?? cur.voltage,
            calibrationActive: j['calibration_active'] == true,
            status: (j['status']?.toString() ?? cur.status),
            dox: _parseDouble(j['do']) ?? cur.dox,
            ph: _parseDouble(j['ph']) ?? cur.ph,
            ec: _parseDouble(j['ec']) ?? cur.ec,
            activeSensors: j['active_sensors']?.toString() ?? '',
            logsToday: j['logs_today']?.toString() ?? '',
            activeAlerts: j['active_alerts']?.toString() ?? '',
            lastCalibration: j['last_calibration']?.toString() ?? '',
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
      String nextSource = (data['data_source'] as String?) ?? '';
      if (nextSource.isEmpty) {
        final bool useDummy = data['use_dummy_data'] == true;
        final m = data['sensors_connected'] as Map<String, dynamic>?;
        if (useDummy) {
          nextSource = 'dummy';
        } else {
          final anyConnected =
              (m?['ph'] == true) || (m?['ec'] == true) || (m?['do'] == true);
          nextSource = anyConnected ? 'real_sensor' : 'fallback_dummy';
        }
      }

      store.update((cur) {
        final sensorsMap = data['sensors_connected'] as Map<String, dynamic>?;

        double? phValue;
        final phData = data['pH'];
        if (phData == 'CAL' || phData == 'NOT_CAL') {
          phValue = null;
        } else {
          phValue = _parseDouble(phData);
        }

        return cur.copyWith(
          ph: phValue ?? cur.ph,
          ec: _parseDouble(data['ec']) ?? cur.ec,
          dox: _parseDouble(data['do']) ?? cur.dox,
          temperature: _parseDouble(data['temp']) ?? cur.temperature,
          voltage: _parseDouble(data['adc']?['volt']) ?? cur.voltage,
          battery: _parseDouble(data['bat']) ?? cur.battery,
          slope: _parseDouble(data['slope_total']) ?? cur.slope,
          isConnected: true,
          calibrationActive:
          data['calibration_active'] ?? cur.calibrationActive,
          status: data['status']?.toString() ?? cur.status,
          sensorsConnected: {
            SensorType.ph: sensorsMap?['ph'] ?? false,
            SensorType.ec: sensorsMap?['ec'] ?? false,
            SensorType.dox: sensorsMap?['do'] ?? false,
          },
          dataSource: nextSource,
          isCalibrated: data['is_calibrated'] ?? cur.isCalibrated,
          lastCalibrationTimestamp:
          _parseDouble(data['last_calibration_timestamp']) ??
              cur.lastCalibrationTimestamp,
          lastCalibrationMode:
          data['last_calibration_mode']?.toString() ??
              cur.lastCalibrationMode,
          activeSensors:
          data['active_sensors']?.toString() ?? cur.activeSensors,
          logsToday: data['logs_today']?.toString() ?? cur.logsToday,
          activeAlerts: data['active_alerts']?.toString() ?? cur.activeAlerts,
          lastCalibration:
          data['last_calibration']?.toString() ?? cur.lastCalibration,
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

  void _bringToFront(BuildContext context, int idx, DeviceData deviceData) {
    final selectedType = items[idx];

    if (idx == focused) {
      if (selectedType == SensorType.ph) {
        setState(() {
          _selectedSensor = selectedType;
          _showSensorDetail = true;
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${selectedType.label} detail is coming soon!'),
            backgroundColor: selectedType.accentColor,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }
    setState(() => focused = idx);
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
              const SizedBox(height: 16),
              _buildSensorStack(deviceData),
              const SizedBox(height: 20),
              _buildSummaryCards(deviceData),
            ],
          ),
        );
      case '/graph':
        return const Center(
          child: Text('Graph Page', style: TextStyle(fontSize: 18)),
        );
      case '/logs':
        return const Center(
          child: Text('Logs Page', style: TextStyle(fontSize: 18)),
        );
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
              const SizedBox(height: 16),
              _buildSensorStack(deviceData),
              const SizedBox(height: 20),
              _buildSummaryCards(deviceData),
            ],
          ),
        );
    }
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
                left:
                (cardW + (peekShift * (items.length - 1))) / 2 -
                    cardW / 2 +
                    params[i].dx,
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
                          value: deviceData.getValue(items[i]),
                          active: params[i].isFront,
                          connected:
                          deviceData.sensorsConnected[items[i]] ?? false,
                          temperature: deviceData.temperature,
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
                value: deviceData.activeSensors,
                color: Colors.green.shade700,
              ),
              _SummaryCard(
                title: 'Logs Today',
                value: deviceData.logsToday,
                color: Colors.blue.shade800,
              ),
              _SummaryCard(
                title: 'Active Alerts',
                value: deviceData.activeAlerts,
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
                value: deviceData.activeSensors,
                color: Colors.green.shade700,
              ),
              _SummaryCard(
                title: 'Logs Today',
                value: deviceData.logsToday,
                color: Colors.blue.shade800,
              ),
              _SummaryCard(
                title: 'Active Alerts',
                value: deviceData.activeAlerts,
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
    _timeSubscription = _sessionManager.onRemainingTimeChanged.listen((
        seconds,
        ) {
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
        height: 1.0, // FIX: Minimize line height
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
        height: 1.0, // FIX: Minimize line height
      ),
    );
  }
}