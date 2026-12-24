import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'config/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:window_manager/window_manager.dart';

import 'screens/dashboard_screen/dashboard_screen.dart';
import 'screens/login_screen/login_screen.dart';
import 'screens/splash_screen/splash_screen.dart';
import 'services/auth_service.dart';
import 'utils/kiosk_keyboard.dart';
import 'utils/app_navigator.dart';
import 'utils/session_manager.dart';

export 'utils/app_navigator.dart' show navigatorKey, scaffoldMessengerKey;

/// True on the desktop platforms the kiosk runs on (never on web).
bool get _isDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Remove credentials an older build may have left on disk.
  await AuthService.init();

  if (_isDesktop) {
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(fullScreen: true);

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(const CrestApp());
}

class CrestApp extends StatefulWidget {
  const CrestApp({super.key});

  @override
  State<CrestApp> createState() => _CrestAppState();
}

class _CrestAppState extends State<CrestApp> {
  StreamSubscription<bool>? _sessionSubscription;
  late final TransitionBuilder _keyboardBuilder;

  @override
  void initState() {
    super.initState();
    _keyboardBuilder = _buildKeyboardBuilder();

    // The session ended (expiry, 401 or the server closed it): back to login,
    // with the reason shown.
    _sessionSubscription = SessionManager().onSessionExpired.listen((expired) {
      if (!expired) return;
      final message = SessionManager.lastEndMessage;
      SessionManager.lastEndMessage = null;
      goToLogin(
        message: message ?? 'Your session has ended. Please log in again.',
      );
    });

    // Physical keyboard input counts as activity too.
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  bool _onKey(KeyEvent event) {
    SessionManager().registerActivity();
    return false; // never consume the event
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _sessionSubscription?.cancel();
    super.dispose();
  }

  /// Any route except splash and login needs a logged-in user.
  Route<dynamic> _onGenerateRoute(RouteSettings settings) {
    final name = settings.name ?? kSplashRoute;
    final Widget page;
    if (name == kSplashRoute) {
      page = const SplashScreen();
    } else if (name == kLoginRoute || !AuthService.isAuthenticated) {
      page = const LoginScreen();
    } else if (name == kHomeRoute) {
      page = const FocusStackHome();
    } else {
      // Unknown route for a logged-in user: the dashboard hosts every page.
      page = const FocusStackHome();
    }
    final effectiveName =
        (name != kSplashRoute &&
            name != kLoginRoute &&
            !AuthService.isAuthenticated)
        ? kLoginRoute
        : name;
    return MaterialPageRoute<void>(
      builder: (_) => page,
      settings: RouteSettings(
        name: effectiveName,
        arguments: settings.arguments,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      title: 'CREST Multi-Sensor System',
      debugShowCheckedModeBanner: false,
      // Every touch anywhere in the app counts as activity and keeps the
      // session alive; without input it runs out.
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => SessionManager().registerActivity(),
        child: _keyboardBuilder(context, child),
      ),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppColors.primary,
          onPrimary: Colors.white,
          secondary: AppColors.accent,
          surface: AppColors.surface,
          onSurface: AppColors.textDark,
          error: AppColors.error,
          outline: AppColors.border,
        ),
        visualDensity: VisualDensity.compact,
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          elevation: 0,
          centerTitle: false,
          surfaceTintColor: Colors.transparent,
          backgroundColor: Colors.white,
          titleTextStyle: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: .2,
            color: AppColors.heading,
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            side: const BorderSide(color: AppColors.border),
          ),
        ),
        chipTheme: ChipThemeData(
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          side: const BorderSide(color: AppColors.inputBorder),
          selectedColor: AppColors.selected,
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppColors.controlRadius)),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppColors.controlRadius)),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.selectedBorder),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppColors.controlRadius)),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: AppColors.primary),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          hintStyle: const TextStyle(color: Color(0xFF7A8498)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.inputBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.inputBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
        switchTheme: SwitchThemeData(
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? AppColors.primary : null,
          ),
        ),
        checkboxTheme: CheckboxThemeData(
          fillColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? AppColors.primary : null,
          ),
        ),
        tabBarTheme: const TabBarThemeData(
          labelColor: AppColors.primary,
          indicatorColor: AppColors.primary,
          unselectedLabelColor: AppColors.textMedium,
        ),
        dividerTheme: const DividerThemeData(
          color: AppColors.border,
          thickness: 1,
          space: 1,
        ),
      ),
      initialRoute: kSplashRoute,
      onGenerateRoute: _onGenerateRoute,
    );
  }

  TransitionBuilder _buildKeyboardBuilder() {
    return OnscreenKeyboard.builder(
      layout: const MobileKeyboardLayout(),
      width: (context) => KioskKeyboard.width(MediaQuery.of(context).size.width),
      aspectRatio: KioskKeyboard.aspectRatio,
      showControlBar: false,
      theme: OnscreenKeyboardThemeData(
        color: const Color(0xFFE8EDF4),
        margin: const EdgeInsets.all(KioskKeyboard.margin),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD1D9E6), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 8),
            spreadRadius: 2,
          ),
        ],
        textKeyThemeData: TextKeyThemeData(
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0F172A),
          margin: const EdgeInsets.all(3),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFD1D9E6), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 3,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        actionKeyThemeData: ActionKeyThemeData(
          backgroundColor: const Color(0xFF334155),
          foregroundColor: Colors.white,
          margin: const EdgeInsets.all(3),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF475569), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 3,
              offset: const Offset(0, 2),
            ),
          ],
          iconSize: 20,
        ),
      ),
    );
  }
}
