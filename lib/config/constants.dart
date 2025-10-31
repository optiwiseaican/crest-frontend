class AppConstants {
  // API Configuration
  static const String baseUrl = 'http://127.0.0.1:8000';
  static const String wsUrl = 'ws://127.0.0.1:8000/ws';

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
