import 'dart:async';
import 'dart:convert';

import 'package:crest_ui/screens/audit_trail/audit_trail.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../config/constants.dart';
import '../../main.dart';
import '../../models/card_params.dart';
// import '../../models/connected_device.dart'; // Unused
import '../../models/device_data.dart';
import '../../services/auth_service.dart';
import '../../services/websocket_service.dart';
import '../../state/device_store.dart';
import '../../utils/sensor_type.dart';
// import '../../widgets/common/device_bar.dart'; // Unused
import '../../utils/session_manager.dart';
import '../../widgets/common/status_pill.dart';
import '../../widgets/user_profile_widget.dart';
import '../home/widgets/sensor_card.dart';
import '../sensor_detail/sensor_detail_page.dart';
import '../settings/settings_page.dart';
import '../user_management/users_management_screen.dart';

// -------------------------------------------------------------------
// CUSTOM APP BAR WIDGET
// -------------------------------------------------------------------

/// Helper class for navigation item data
class _NavItem {
  final IconData icon;
  final String label;
  final String route;
  _NavItem(this.icon, this.label, this.route);
}

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Pass in the route name of the current page (e.g., '/home')
  final String currentPage;
  /// Callback to notify the parent page of navigation
  final void Function(String route) onNavigate;
  /// The user object to determine permissions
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

    // Conditionally add the 'Users' tab
    if (user != null && AuthService.hasPermission(user!['role'], 'admin')) {
      items.add(_NavItem(Icons.people_outline, 'Users', '/users'));
    }

    items.add(_NavItem(Icons.settings_outlined, 'Settings', '/settings'));

    return items;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24),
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
            _buildSessionSection(), // <-- THIS SECTION IS NOW LIVE
            _buildVerticalDivider(),
            const Spacer(),
            _buildNavigationSection(context),
            const SizedBox(width: 16),
            const UserProfileWidget(),
          ],
        ),
      ),
    );
  }

  /// App Bar: Logo and Title
  Widget _buildLogoSection() {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            color: Color(0xFF2563EB), // Blue-600
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.water_drop_outlined,
              color: Colors.white, size: 20),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'NxGen | ElectroLab',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: Color(0xFF1F2937),
              ),
            ),
            Text(
              'Multi Sensor Platform',
              style: TextStyle(fontSize: 12, color: Color(0xFF4B5563)),
            ),
          ],
        ),
        const SizedBox(width: 20),
      ],
    );
  }

  /// App Bar: Session Info
  Widget _buildSessionSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Session Active',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: Color(0xFF1F2937),
            ),
          ),
          const _SessionTimerText(),
          const _LoggedInTimerText(),
        ],
      ),
    );
  }

  /// App Bar: Main Navigation Items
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

  /// App Bar: Helper for a single navigation item
  Widget _buildNavItem(
      BuildContext context,
      IconData icon,
      String label,
      String route, {
        bool isActive = false,
      }) {
    const activeColor = Color(0xFF2563EB); // Blue-600
    final inactiveColor = Colors.grey.shade600;

    return InkWell(
      onTap: () {
        if (isActive) return;
        onNavigate(route);
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: isActive ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: isActive ? Colors.white : inactiveColor),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isActive ? Colors.white : inactiveColor,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// App Bar: Vertical Divider
  Widget _buildVerticalDivider() {
    return Container(
      width: 1.5,
      height: 32,
      color: Colors.grey.shade200,
    );
  }

  @override
  Size get preferredSize =>
      const Size.fromHeight(64.0); // Standard height for this type of app bar
}

// -------------------------------------------------------------------
// FOCUS STACK HOME SCREEN
// -------------------------------------------------------------------

class FocusStackHome extends StatefulWidget {
  const FocusStackHome({super.key});

  @override
  State<FocusStackHome> createState() => _FocusStackHomeState();
}

class _FocusStackHomeState extends State<FocusStackHome> {
  final items = [SensorType.ec, SensorType.ph];
  int focused = 1;

  WSService? _ws;
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _isInitialized = false;

  Map<String, dynamic>? _user;

  String _currentPage = '/home';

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

        String source = (j['data_source'] as String?) ??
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
            },
            deviceId: (j['device']?.toString() ?? cur.deviceId),
            temperature: _parseDouble(j['temp']) ?? cur.temperature,
            battery: _parseDouble(j['bat']) ?? cur.battery,
            voltage: _parseDouble(j['adc']?['volt']) ?? cur.voltage,
            calibrationActive: j['calibration_active'] == true,
            status: (j['status']?.toString() ?? cur.status),
          ),
        );
      }
    } catch (_) {
      // ignore; WS will update soon
    }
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
          },
          dataSource: nextSource,
          isCalibrated: data['is_calibrated'] ?? cur.isCalibrated,
          lastCalibrationTimestamp:
          _parseDouble(data['last_calibration_timestamp']) ??
              cur.lastCalibrationTimestamp,
          lastCalibrationMode:
          data['last_calibration_mode']?.toString() ??
              cur.lastCalibrationMode,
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
    if (idx == focused) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) =>
              SensorDetailPage(sensorType: items[idx], deviceData: deviceData),
        ),
      );
      return;
    }
    setState(() => focused = idx);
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
              });
            },
            user: _user,
          ),
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFEAF2FF),
                  Color(0xFFBFDFF),
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  const Divider(
                      height: 1, thickness: 0.6, color: Colors.white70),
                  Expanded(
                    child: _buildPageContent(deviceData),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPageContent(DeviceData deviceData) {
    switch (_currentPage) {
      case '/home':
        return _buildHomeContent(deviceData);
      case '/graph':
        return const Center(child: Text('Graph Page Content', style: TextStyle(fontSize: 24)));
      case '/logs':
        return const Center(child: Text('Logs Page Content', style: TextStyle(fontSize: 24)));
      case '/alerts':
        return const Center(child: Text('Alerts Page Content', style: TextStyle(fontSize: 24)));
      case '/devices':
        return const Center(child: Text('Devices Page Content', style: TextStyle(fontSize: 24)));
      case '/audit':
        return const AuditTrailPage();
      case '/users':
        return const UsersManagementScreen();
      case '/settings':
        return const SettingsScreenWrapper();
      default:
        return _buildHomeContent(deviceData);
    }
  }

  Widget _buildHomeContent(DeviceData deviceData) {
    final sz = MediaQuery.of(context).size;
    final cardW = (sz.width * 0.60).clamp(400.0, 400.0);
    final cardH = (sz.height * 0.42).clamp(240.0, 300.0);

    const peekShift = 180.0;
    const smallScale = 0.90;

    final params = List.generate(items.length, (i) {
      final isFront = i == focused;
      final dx = (i - focused) * peekShift;
      final scale = isFront ? 1.0 : smallScale;
      final top = isFront ? 0.0 : 18.0;
      final opacity = isFront ? 1.0 : 0.86;
      final z = isFront ? 3 : (i == 1 ? 2 : 1);
      return CardParams(dx, top, scale, opacity, z, isFront);
    });

    final order = List<int>.generate(items.length, (i) => i)
      ..sort((a, b) => params[a].z.compareTo(params[b].z));

    return Center(
      child: SizedBox(
        width: cardW + 320,
        height: cardH + 120,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final i in order)
              AnimatedPositioned(
                key: ValueKey(i),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                left: (cardW + 320) / 2 - cardW / 2 + params[i].dx,
                top: 40 + params[i].top,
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
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            if (params[i].isFront)
                              BoxShadow(
                                color: Colors.black.withOpacity(.06),
                                blurRadius: 26,
                                offset: const Offset(0, 12),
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

  Widget _buildDataSourceIndicator(String dataSource, ColorScheme cs) {
    Color color;
    IconData icon;
    String text;

    switch (dataSource) {
      case 'dummy':
        color = const Color(0xFF2563EB); // blue-600
        icon = Icons.science;
        text = 'Simulated';
        break;
      case 'real_sensor':
        color = const Color(0xFF16A34A); // green-600
        icon = Icons.sensors;
        text = 'Real Sensor';
        break;
      case 'fallback_dummy':
        color = const Color(0xFFF59E0B); // amber-600
        icon = Icons.warning_amber_rounded;
        text = 'Fallback';
        break;
      default:
        color = Colors.grey;
        icon = Icons.help_outline;
        text = 'Unknown';
    }

    return StatusPill(icon: icon, text: text, color: color, bold: true);
  }
}

// -------------------------------------------------------------------
// NEW HELPER WIDGETS FOR SESSION TIMERS
// -------------------------------------------------------------------

/// Displays the "MM:SS remaining" text, listening to the SessionManager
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
      '$_remainingTime remaining',
      style: TextStyle(
        fontSize: 12,
        color: Colors.grey.shade600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Displays the "Logged in: MM:SS" text, counting up from login
class _LoggedInTimerText extends StatefulWidget {
  const _LoggedInTimerText({Key? key}) : super(key: key);

  @override
  State<_LoggedInTimerText> createState() => _LoggedInTimerTextState();
}

class _LoggedInTimerTextState extends State<_LoggedInTimerText> {
  Timer? _timer;
  int _secondsElapsed = 0;
  StreamSubscription? _sessionSub; // <-- UPDATED

  @override
  void initState() {
    super.initState();
    // --- UPDATED LOGIC ---
    // Optimistically start the timer
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _secondsElapsed++;
        });
      }
    });

    // Listen for the session to end, then stop the timer
    _sessionSub = SessionManager().onSessionExpired.listen((_) {
      _timer?.cancel();
      _timer = null;
    });
    // --- END UPDATE ---
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sessionSub?.cancel(); // <-- UPDATED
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
      'Logged in: ${_formatElapsedTime()}',
      style: TextStyle(
        fontSize: 12,
        color: Colors.grey.shade600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}