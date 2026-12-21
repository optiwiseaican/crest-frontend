import 'package:flutter/foundation.dart';

/// Minimal logger. Prints only in debug builds and is a no-op in release.
///
/// Never pass tokens, passwords, permission lists or request/response bodies
/// to these methods.
class AppLog {
  const AppLog._();

  static void d(String message) => _log('D', message);
  static void i(String message) => _log('I', message);
  static void w(String message, [Object? error]) => _log('W', message, error);
  static void e(String message, [Object? error, StackTrace? stack]) {
    _log('E', message, error);
    if (kDebugMode && stack != null) debugPrintStack(stackTrace: stack, maxFrames: 8);
  }

  static void _log(String level, String message, [Object? error]) {
    if (!kDebugMode) return;
    debugPrint(error == null ? '[$level] $message' : '[$level] $message: $error');
  }
}
