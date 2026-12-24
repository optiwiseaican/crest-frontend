/// Size of the app's on-screen keyboard, which lies over the bottom of the screen.
class KioskKeyboard {
  const KioskKeyboard._();

  static const double aspectRatio = 6 / 2;
  static const double margin = 8;

  static double width(double screenWidth) => (screenWidth * 0.9).clamp(0.0, 800.0);

  /// Height of the strip it covers.
  static double coveredHeight(double screenWidth) =>
      width(screenWidth) / aspectRatio + 2 * margin;
}
