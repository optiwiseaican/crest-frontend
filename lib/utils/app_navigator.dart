import 'package:flutter/material.dart';

/// Global navigator, so services can send the user to the login screen.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Global messenger, so a message survives a route change (e.g. "Session expired").
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

const String kLoginRoute = '/login';
const String kSplashRoute = '/';
const String kHomeRoute = '/home';

/// Replaces the whole stack with the login screen and optionally shows a message.
void goToLogin({String? message}) {
  final nav = navigatorKey.currentState;
  if (nav == null) return;
  nav.pushNamedAndRemoveUntil(kLoginRoute, (route) => false);
  if (message != null && message.isNotEmpty) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scaffoldMessengerKey.currentState
        ?..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFFB45309),
          duration: const Duration(seconds: 6),
        ));
    });
  }
}
