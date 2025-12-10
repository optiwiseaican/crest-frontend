import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crest_ui/screens/dashboard_screen/dashboard_screen.dart';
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

import 'services/auth_service.dart';
import 'screens/login_screen/login_screen.dart';
import 'screens/user_management/users_management_screen.dart';
import 'screens/activity_screens/my_activity_screen.dart';
import 'screens/admin_activity/admin_activity_screen.dart';
import 'screens/calibration/calibration_history_screen.dart';
import 'widgets/user_profile_widget.dart';
import 'package:window_manager/window_manager.dart';

/// Entry point
Future<void> main() async {
  // Needed before using any plugins (like window_manager)
  WidgetsFlutterBinding.ensureInitialized();

  // Only run window_manager on desktop platforms (Linux/Windows/macOS)
  if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(
      fullScreen: true, // Start in fullscreen (kiosk-style)
      // You can tweak more options here if needed:
      // titleBarStyle: TitleBarStyle.hidden,
      // skipTaskbar: true,
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(const CrestApp());
}

class CrestApp extends StatelessWidget {
  const CrestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CREST Multi-Sensor System',
      debugShowCheckedModeBanner: false,
      builder: OnscreenKeyboard.builder(
        layout: const MobileKeyboardLayout(),
        width: (context) {
          // 90% of screen width but no wider than 800
          final w = MediaQuery.of(context).size.width * 0.9;
          return w.clamp(0.0, 800.0);
        },
        aspectRatio: 6 / 2, // width : height => higher ratio = shorter keyboard
        showControlBar: false, // remove control bar to save vertical space
        theme: OnscreenKeyboardThemeData(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          // you can also adjust text/key theme below if available in your OnscreenKeyboardThemeData
          textKeyThemeData: TextKeyThemeData(
            textStyle: const TextStyle(fontSize: 14),
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          ),
        ),
      ),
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
