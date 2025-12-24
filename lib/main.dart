import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crest_ui/screens/dashboard_screen/dashboard_screen.dart';
import 'package:crest_ui/screens/multi_sensor_dashboard.dart';
import 'package:crest_ui/screens/splash_screen/splash_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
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
import 'utils/session_manager.dart'; // Ensure this import is present

import 'services/auth_service.dart';
import 'screens/login_screen/login_screen.dart';
import 'screens/user_management/users_management_screen.dart';
import 'screens/activity_screens/my_activity_screen.dart';
import 'screens/admin_activity/admin_activity_screen.dart';
import 'screens/calibration/calibration_history_screen.dart';
import 'widgets/user_profile_widget.dart';
import 'package:window_manager/window_manager.dart';

// 1. Create a Global Key to access the Navigator from anywhere
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Entry point
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(
      fullScreen: true,
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(const CrestApp());
}

// 2. Convert to StatefulWidget to manage the Session Listener
class CrestApp extends StatefulWidget {
  const CrestApp({super.key});

  @override
  State<CrestApp> createState() => _CrestAppState();
}

class _CrestAppState extends State<CrestApp> {
  StreamSubscription<bool>? _sessionSubscription;

  @override
  void initState() {
    super.initState();
    // 3. Listen for session expiration globally
    _sessionSubscription = SessionManager().onSessionExpired.listen((expired) {
      if (expired) {
        debugPrint('⚠️ Global Listener: Session Expired. Redirecting to login...');
        // Use the global key to push to login, removing all previous routes
        navigatorKey.currentState?.pushNamedAndRemoveUntil('/login', (route) => false);
      }
    });
  }

  @override
  void dispose() {
    _sessionSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // 4. Assign the navigator key here
      navigatorKey: navigatorKey,
      title: 'CREST Multi-Sensor System',
      debugShowCheckedModeBanner: false,
      builder: OnscreenKeyboard.builder(
        layout: const MobileKeyboardLayout(),
        width: (context) {
          final w = MediaQuery.of(context).size.width * 0.9;
          return w.clamp(0.0, 800.0);
        },
        aspectRatio: 6 / 2,
        showControlBar: false,
        theme: OnscreenKeyboardThemeData(
          color: const Color(0xFFE8EDF4),
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFD1D9E6),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 20,
              offset: const Offset(0, 8),
              spreadRadius: 2,
            ),
          ],
          textKeyThemeData: TextKeyThemeData(
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1E293B),
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFFD1D9E6),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 3,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          actionKeyThemeData: ActionKeyThemeData(
            backgroundColor: const Color(0xFF64748B),
            foregroundColor: Colors.white,
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFF475569),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 3,
                offset: const Offset(0, 2),
              ),
            ],
            iconSize: 20,
          ),
        ),
      ),
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3A5A7F),
        brightness: Brightness.light,
        visualDensity: VisualDensity.compact,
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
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
        '/home': (context) => const MultiSensorDashboard(),
        '/users': (context) => const UsersManagementScreen(),
        '/activity': (context) => const MyActivityScreen(),
        '/admin_activity': (context) => const AdminActivityScreen(),
        // '/history': (context) => const CalibrationHistoryScreen(),
        '/settings': (context) => const SettingsScreenWrapper(),
      },
    );
  }
}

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