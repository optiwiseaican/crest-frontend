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
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blueGrey),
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

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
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
    await Future.delayed(const Duration(milliseconds: 1500));

    if (!mounted) return;

    final isLoggedIn = await AuthService.isLoggedIn();

    if (isLoggedIn) {
      // Verify token is still valid
      final user = await AuthService.getCurrentUser();

      if (user != null && mounted) {
        Navigator.of(context).pushReplacementNamed('/home');
      } else if (mounted) {
        Navigator.of(context).pushReplacementNamed('/login');
      }
    } else if (mounted) {
      Navigator.of(context).pushReplacementNamed('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.blue.shade50,
              Colors.purple.shade50,
            ],
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ScaleTransition(
                  scale: Tween<double>(begin: 0.8, end: 1.0).animate(
                    CurvedAnimation(parent: _controller, curve: Curves.easeOut),
                  ),
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: Colors.blue.shade700,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.blue.withOpacity(0.3),
                          blurRadius: 20,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.science,
                      size: 60,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                Text(
                  'CREST',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade700,
                    letterSpacing: 4,
                  ),
                ),
                Text(
                  'Multi-Sensor System',
                  style: TextStyle(
                    fontSize: 20,
                    color: Colors.grey.shade600,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 48),
                SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.blue.shade700),
                  ),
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

/* -------------------- Focus Stack Home -------------------- */

class FocusStackHome extends StatefulWidget {
  const FocusStackHome({super.key});

  @override
  State<FocusStackHome> createState() => _FocusStackHomeState();
}

class _FocusStackHomeState extends State<FocusStackHome> {
  final items = [SensorType.ec, SensorType.ph];
  int focused = 1; // start with pH focused

  WSService? _ws;  // Make nullable
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _isInitialized = false;  // Track initialization state

  @override
  void initState() {
    super.initState();
    _checkAuthAndInit();
  }

  Future<void> _checkAuthAndInit() async {
    // Check if user is logged in
    final isLoggedIn = await AuthService.isLoggedIn();
    if (!isLoggedIn && mounted) {
      Navigator.of(context).pushReplacementNamed('/login');
      return;
    }

    // Initialize WebSocket connection
    _ws = WSService(AppConstants.wsUrl)..connect();
    _attachToWebSocket();
    _seedFromStatus();

    // Mark as initialized
    if (mounted) {
      setState(() {
        _isInitialized = true;
      });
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
      // Resolve data source
      String nextSource = (data['data_source'] as String?) ?? '';
      if (nextSource.isEmpty) {
        final bool useDummy = data['use_dummy_data'] == true;
        final m = data['sensors_connected'] as Map<String, dynamic>?;
        if (useDummy) {
          nextSource = 'dummy';
        } else {
          final anyConnected = (m?['ph'] == true) || (m?['ec'] == true) || (m?['do'] == true);
          nextSource = anyConnected ? 'real_sensor' : 'fallback_dummy';
        }
      }

      store.update((cur) {
        final sensorsMap = data['sensors_connected'] as Map<String, dynamic>?;

        // Parse pH - handle special values
        double? phValue;
        final phData = data['pH'];
        if (phData == 'CAL') {
          phValue = null; // Calibrating
        } else if (phData == 'NOT_CAL') {
          phValue = null; // Not calibrated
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
          calibrationActive: data['calibration_active'] ?? cur.calibrationActive,
          status: data['status']?.toString() ?? cur.status,
          sensorsConnected: {
            SensorType.ph: sensorsMap?['ph'] ?? false,
            SensorType.ec: sensorsMap?['ec'] ?? false,
          },
          dataSource: nextSource,
          // NEW FIELDS
          isCalibrated: data['is_calibrated'] ?? cur.isCalibrated,
          lastCalibrationTimestamp: _parseDouble(data['last_calibration_timestamp']) ?? cur.lastCalibrationTimestamp,
          lastCalibrationMode: data['last_calibration_mode']?.toString() ?? cur.lastCalibrationMode,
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
          builder: (context) => SensorDetailPage(sensorType: items[idx], deviceData: deviceData),
        ),
      );
      return;
    }
    setState(() => focused = idx);
  }

  List<ConnectedDevice> _connectedDevices(DeviceData deviceData) {
    return items
        .map((type) => ConnectedDevice(type, deviceData.sensorsConnected[type] ?? false))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    // Show loading while initializing
    if (!_isInitialized || _ws == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('CREST — Home'),
        ),

        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return ValueListenableBuilder<DeviceData>(
      valueListenable: DeviceStore.I.device,
      builder: (_, deviceData, __) {
        final sz = MediaQuery.of(context).size;
        final cardW = (sz.width * 0.62).clamp(420.0, 900.0);
        final cardH = (sz.height * 0.42).clamp(220.0, 520.0);

        const peekShift = 180.0;
        const smallScale = 0.90;

        final params = List.generate(items.length, (i) {
          final isFront = i == focused;
          final dx = (i - focused) * peekShift;
          final scale = isFront ? 1.0 : smallScale;
          final top = isFront ? 0.0 : 18.0;
          final opacity = isFront ? 1.0 : 0.8;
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
              // Data Source Status (global)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _buildDataSourceIndicator(deviceData.dataSource),
              ),

              // Connection Status (WS connection)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ValueListenableBuilder<bool>(
                  valueListenable: _ws!.connected,  // Use ! since we checked above
                  builder: (_, isConnected, __) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isConnected ? Colors.green.shade100 : Colors.red.shade100,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isConnected ? Colors.green : Colors.red,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isConnected ? Colors.green : Colors.red,
                            shape: BoxShape.circle,
                            boxShadow: isConnected
                                ? [
                              BoxShadow(
                                color: Colors.green.withOpacity(0.5),
                                blurRadius: 4,
                                spreadRadius: 1,
                              ),
                            ]
                                : [],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isConnected ? 'Connected' : 'Disconnected',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isConnected ? Colors.green.shade900 : Colors.red.shade900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // User Profile Widget - ADDED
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
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOutCubic,
                              left: (cardW + 320) / 2 - cardW / 2 + params[i].dx,
                              top: 40 + params[i].top,
                              child: AnimatedScale(
                                scale: params[i].scale,
                                duration: const Duration(milliseconds: 250),
                                child: AnimatedOpacity(
                                  opacity: params[i].opacity,
                                  duration: const Duration(milliseconds: 250),
                                  child: GestureDetector(
                                    onTap: () => _bringToFront(context, i, deviceData),
                                    child: SensorCard(
                                      width: cardW,
                                      height: cardH,
                                      type: items[i],
                                      value: deviceData.getValue(items[i]),
                                      active: params[i].isFront,
                                      connected: deviceData.sensorsConnected[items[i]] ?? false,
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

  Widget _buildDataSourceIndicator(String dataSource) {
    Color indicatorColor;
    IconData indicatorIcon;
    String indicatorText;

    switch (dataSource) {
      case 'dummy':
        indicatorColor = Colors.blue;
        indicatorIcon = Icons.science;
        indicatorText = 'Simulated';
        break;
      case 'real_sensor':
        indicatorColor = Colors.green;
        indicatorIcon = Icons.sensors;
        indicatorText = 'Real Sensor';
        break;
      case 'fallback_dummy':
        indicatorColor = Colors.orange;
        indicatorIcon = Icons.warning_amber;
        indicatorText = 'Fallback';
        break;
      default:
        indicatorColor = Colors.grey;
        indicatorIcon = Icons.help_outline;
        indicatorText = 'Unknown';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: indicatorColor.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: indicatorColor, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(indicatorIcon, size: 16, color: indicatorColor),
          const SizedBox(width: 6),
          Text(
            indicatorText,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: indicatorColor,
            ),
          ),
        ],
      ),
    );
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
      color: cs.surface,
      height: 52,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: devices.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final d = devices[i];
          final bool online = d.online;
          final Color accent = online ? Colors.green : Colors.red;
          final String statusText = online ? 'Connected' : 'Not connected';

          return InkWell(
            onTap: () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${d.name} • $statusText')),
            ),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.10),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: accent, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.memory_rounded, size: 18, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    d.name,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  DataSourcePill(dataSource: dataSource),
                  const SizedBox(width: 10),
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                  ),
                  Text(
                    statusText,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w600,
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