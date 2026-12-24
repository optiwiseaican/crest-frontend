class AppConstants {
  const AppConstants._();

  /// Base URL of the CREST backend. Override at build/run time with
  /// `--dart-define=CREST_API_BASE=http://192.168.1.50:8000`.
  static const String baseUrl = String.fromEnvironment(
    'CREST_API_BASE',
    defaultValue: 'http://127.0.0.1:8000',
  );

  /// WebSocket endpoint derived from [baseUrl] (http -> ws, https -> wss).
  /// The access token is added by `WSService`.
  static String get wsUrl => wsUri().toString();

  static Uri wsUri({String? token}) {
    final base = Uri.parse(baseUrl);
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return Uri(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: '$basePath/ws',
      queryParameters: (token == null || token.isEmpty) ? null : {'token': token},
    );
  }

  /// App version shown on the Settings page. Keep in step with `version:` in
  /// pubspec.yaml.
  static const String appVersion = '1.0.0';

  /// Text of the "Need help?" dialog on the login screen.
  static const String helpTitle = 'Need help signing in?';
  static const List<String> helpLines = [
    'Use the user ID and password given to you by your laboratory administrator.',
    'After several wrong attempts the account is locked for a few minutes; wait and try again.',
    'Forgotten password: ask an administrator to reset it from Users > Reset password. '
        'Administrators can use "Forgot password?" on this screen.',
    'If the screen says the instrument service cannot be reached, restart the instrument. '
        'If it keeps happening, contact your service representative.',
  ];

  // Calibration Settings
  static const int captureDelaySeconds = 15;
  static const List<double> buffers5Point = [4.01, 6.86, 7.00, 9.18, 10.01];
  static const List<String> bufferNames5Point = [
    'pH 4.01 (Acidic)',
    'pH 6.86 (Near Neutral)',
    'pH 7.00 (Neutral)',
    'pH 9.18 (Alkaline)',
    'pH 10.01 (Alkaline)',
  ];

  // Card Sizing
  static const double cardWidthPercent = 0.62;
  static const double cardHeightPercent = 0.42;
  static const double minCardWidth = 420.0;
  static const double maxCardWidth = 900.0;
  static const double minCardHeight = 220.0;
  static const double maxCardHeight = 520.0;
  static const double peekShift = 180.0;
  static const double smallScale = 0.90;
}
