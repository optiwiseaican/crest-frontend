import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'config/constants.dart';
import 'models/connected_device.dart';
import 'models/device_data.dart';
import 'screens/home/widgets/sensor_card.dart';
import 'screens/sensor_detail/sensor_detail_page.dart';
import 'screens/settings/settings_page.dart';
import 'services/websocket_service.dart';
import 'state/device_store.dart';
import 'utils/sensor_type.dart';
import 'widgets/common/data_source_pill.dart';

// Authentication imports
import 'services/auth_service.dart';
import 'screens/login_screen.dart';
import 'screens/users_management_screen.dart';
import 'screens/my_activity_screen.dart';
import 'screens/admin_activity_screen.dart';
import 'screens/calibration_history_screen.dart';
import 'widgets/user_profile_widget.dart';

void main() => runApp(const CrestApp());

class CrestApp extends StatelessWidget {
  const CrestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CREST Multi-Sensor System',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3A5A7F),
        brightness: Brightness.light,
        visualDensity: VisualDensity.compact,

        // Cleaner, enterprise-like defaults
        scaffoldBackgroundColor: const Color(0xFFF6F8FB),
        appBarTheme: const AppBarTheme(
          elevation: 0,
          centerTitle: false,
          surfaceTintColor: Colors.transparent,
          backgroundColor: Colors.white,
          titleTextStyle: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: .2,
            color: Color(0xFF0E1A24),
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.black12),
          ),
        ),
        chipTheme: ChipThemeData(
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          side: BorderSide(color: Colors.black.withOpacity(.08)),
          selectedColor: const Color(0xFFEFF6FF),
          backgroundColor: const Color(0xFFF7F9FC),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        dividerTheme: DividerThemeData(
          color: Colors.black.withOpacity(.06),
          thickness: 1,
          space: 1,
        ),
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/login': (context) => const LoginScreen(),
        '/home': (context) => const FocusStackHome(),
        '/users': (context) => const UsersManagementScreen(),
        '/activity': (context) => const MyActivityScreen(),
        '/admin_activity': (context) => const AdminActivityScreen(),
        '/history': (context) => const CalibrationHistoryScreen(),
        '/settings': (context) => const SettingsScreenWrapper(),
      },
    );
  }
}

/// Splash screen to check authentication
class SplashScreen extends StatefulWidget {
  const SplashScreen({Key? key}) : super(key: key);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeIn,
    );

    _controller.forward();
    _checkAuth();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _checkAuth() async {
    await Future.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;

    final isLoggedIn = await AuthService.isLoggedIn();
    if (isLoggedIn) {
      final user = await AuthService.getCurrentUser();
      if (user != null && mounted) {
        Navigator.of(context).pushReplacementNamed('/home');
      } else {
        if (mounted) Navigator.of(context).pushReplacementNamed('/login');
      }
    } else {
      if (mounted) Navigator.of(context).pushReplacementNamed('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [cs.primary.withOpacity(.04), cs.secondary.withOpacity(.04)],
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ScaleTransition(
                  scale: Tween<double>(begin: .9, end: 1.0)
                      .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack)),
                  child: Container(
                    width: 118,
                    height: 118,
                    decoration: BoxDecoration(
                      color: cs.primary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: cs.primary.withOpacity(.22),
                          blurRadius: 26,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.science, size: 58, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'CREST',
                  style: TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    color: cs.primary,
                    letterSpacing: 3,
                  ),
                ),
                Text(
                  'Multi-Sensor System',
                  style: TextStyle(
                    fontSize: 18,
                    color: Colors.black.withOpacity(.55),
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 40),
                SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(strokeWidth: 3, color: cs.primary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wrapper for settings page that passes device data
class SettingsScreenWrapper extends StatelessWidget {
  const SettingsScreenWrapper({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DeviceData>(
      valueListenable: DeviceStore.I.device,
      builder: (_, deviceData, __) {
        return SettingsPage(deviceData: deviceData);
      },
    );
  }
}

/* -------------------- Helpers -------------------- */

String label(SensorType t) => switch (t) {
  SensorType.ph => 'pH',
  SensorType.ec => 'EC',
};

/// A consistent status pill used in AppBar and device bar
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
    this.bold = false,
  });

  final IconData icon;
  final String text;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color,
              letterSpacing: .2,
            ),
          ),
        ],
      ),
    );
  }
}

/* -------------------- Focus Stack Home -------------------- */

class FocusStackHome extends StatefulWidget {
  const FocusStackHome({super.key});

  @override
  State<FocusStackHome> createState() => _FocusStackHomeState();
}

class _FocusStackHomeState extends State<FocusStackHome> {
  final items = [SensorType.ec, SensorType.ph];
  int focused = 1; // start with pH focused

  WSService? _ws;
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _isInitialized = false;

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
      final res = await http.get(Uri.parse('${AppConstants.baseUrl}/api/status'));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final j = jsonDecode(res.body) as Map<String, dynamic>;
        final m = j['sensors_connected'] as Map<String, dynamic>?;

        String source = (j['data_source'] as String?) ??
            (j['use_dummy_data'] == true
                ? 'dummy'
                : (((m?['ph'] == true) || (m?['ec'] == true) || (m?['do'] == true))
                ? 'real_sensor'
                : 'fallback_dummy'));

        DeviceStore.I.update((cur) => cur.copyWith(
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
        ));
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

  List<ConnectedDevice> _connectedDevices(DeviceData deviceData) {
    return items
        .map((type) =>
        ConnectedDevice(type, deviceData.sensorsConnected[type] ?? false))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (!_isInitialized || _ws == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('CREST — Home')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return ValueListenableBuilder<DeviceData>(
      valueListenable: DeviceStore.I.device,
      builder: (_, deviceData, __) {
        final sz = MediaQuery.of(context).size;
        final cardW = (sz.width * 0.60).clamp(460.0, 920.0);
        final cardH = (sz.height * 0.42).clamp(240.0, 520.0);

        const peekShift = 180.0;
        const smallScale = 0.90;

        final params = List.generate(items.length, (i) {
          final isFront = i == focused;
          final dx = (i - focused) * peekShift;
          final scale = isFront ? 1.0 : smallScale;
          final top = isFront ? 0.0 : 18.0;
          final opacity = isFront ? 1.0 : 0.86;
          final z = isFront ? 3 : (i == 1 ? 2 : 1);
          return _CardParams(dx, top, scale, opacity, z, isFront);
        });

        final order = List<int>.generate(items.length, (i) => i)
          ..sort((a, b) => params[a].z.compareTo(params[b].z));

        return Scaffold(
          appBar: AppBar(
            title: const Text('CREST — Home'),
            automaticallyImplyLeading: false,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _buildDataSourceIndicator(deviceData.dataSource, cs),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ValueListenableBuilder<bool>(
                  valueListenable: _ws!.connected,
                  builder: (_, isConnected, __) => StatusPill(
                    icon: isConnected ? Icons.check_circle : Icons.wifi_off,
                    text: isConnected ? 'Connected' : 'Disconnected',
                    color: isConnected ? Colors.green : Colors.red,
                    bold: true,
                  ),
                ),
              ),
              const UserProfileWidget(),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                _DeviceBar(
                  devices: _connectedDevices(deviceData),
                  dataSource: deviceData.dataSource,
                ),
                const Divider(height: 1),
                Expanded(
                  child: Center(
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
                                    onTap: () =>
                                        _bringToFront(context, i, deviceData),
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
                                        connected: deviceData
                                            .sensorsConnected[items[i]] ??
                                            false,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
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

/* -------------------- Device Bar -------------------- */

class _DeviceBar extends StatelessWidget {
  const _DeviceBar({required this.devices, required this.dataSource});

  final List<ConnectedDevice> devices;
  final String dataSource;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      color: Colors.white,
      height: 56,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: devices.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final d = devices[i];
          final bool online = d.online;
          final Color accent = online ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
          final String statusText = online ? 'Connected' : 'Not connected';

          return InkWell(
            onTap: () => ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text('${d.name} • $statusText'))),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.black.withOpacity(.08)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    d.type == SensorType.ph
                        ? Icons.science
                        : Icons.water_drop_outlined,
                    size: 18,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    d.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: .2,
                    ),
                  ),
                  const SizedBox(width: 10),
                  DataSourcePill(dataSource: dataSource),
                  const SizedBox(width: 10),
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 6),
                    decoration:
                    BoxDecoration(color: accent, shape: BoxShape.circle),
                  ),
                  Text(
                    statusText,
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/* -------------------- Internal layout params -------------------- */

class _CardParams {
  final double dx, top, scale, opacity;
  final int z;
  final bool isFront;
  _CardParams(this.dx, this.top, this.scale, this.opacity, this.z, this.isFront);
}
