// High Contrast Theme Constants for Raspberry Pi Visibility
// Optimized for better readability on industrial displays

import 'package:flutter/material.dart';

/// Primary brand colors
class AppColors {
  // Primary colors
  static const Color primary = Color(0xFF0F50D6);
  static const Color primaryDark = Color(0xFF0A3BA0);
  static const Color primaryLight = Color(0xFF3B82F6);
  
  // Text colors - OPTIMIZED FOR HIGH CONTRAST
  static const Color textDark = Color(0xFF0F172A);      // Very dark for maximum contrast
  static const Color textMedium = Color(0xFF334155);    // Dark gray for secondary text
  static const Color textLight = Color(0xFF475569);     // Medium gray for tertiary text
  static const Color textDisabled = Color(0xFF94A3B8);  // Light gray for disabled
  
  // Background colors
  static const Color background = Color(0xFFF1F5F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF8FAFC);
  
  // Status colors
  static const Color success = Color(0xFF16A34A);
  static const Color successLight = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color error = Color(0xFFEF4444);
  static const Color errorLight = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF3B82F6);
  static const Color infoLight = Color(0xFFDBeafe);
  
  // Offline state - high visibility
  static const Color offlineBackground = Color(0xFFFFEBEB);
  static const Color offlineBorder = Color(0xFFEF5350);
  
  // Border colors
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderDark = Color(0xFFCBD5E1);
}

/// Text styles optimized for Raspberry Pi screens
class AppTextStyles {
  // Display styles
  static const TextStyle displayLarge = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w900,
    color: AppColors.textDark,
    letterSpacing: -0.8,
  );
  
  static const TextStyle displayMedium = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w800,
    color: AppColors.textDark,
    letterSpacing: -0.6,
  );
  
  static const TextStyle displaySmall = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w800,
    color: AppColors.textDark,
    letterSpacing: -0.4,
  );
  
  // Heading styles
  static const TextStyle headingLarge = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );
  
  static const TextStyle headingMedium = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );
  
  static const TextStyle headingSmall = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );
  
  // Body styles
  static const TextStyle bodyLarge = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w800,
    color: AppColors.textDark,
  );
  
  static const TextStyle bodyMedium = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w800,
    color: AppColors.textMedium,
  );
  
  static const TextStyle bodySmall = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w800,
    color: AppColors.textMedium,
  );
  
  // Label styles
  static const TextStyle labelLarge = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );
  
  static const TextStyle labelMedium = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );
  
  static const TextStyle labelSmall = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w700,
    color: AppColors.textMedium,
  );
  
  // Caption styles
  static const TextStyle caption = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w800,
    color: AppColors.textLight,
  );
  
  static const TextStyle captionSmall = TextStyle(
    fontSize: 9,
    fontWeight: FontWeight.w800,
    color: AppColors.textLight,
  );
  
  // Value styles (for displaying measurements)
  static const TextStyle valueLarge = TextStyle(
    fontSize: 36,
    fontWeight: FontWeight.w900,
    color: AppColors.textDark,
    height: 1.0,
  );
  
  static const TextStyle valueMedium = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w900,
    color: AppColors.textDark,
    height: 1.0,
  );
  
  static const TextStyle valueSmall = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w900,
    color: AppColors.textDark,
    height: 1.0,
  );
}

/// Spacing constants
class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 16.0;
  static const double lg = 24.0;
  static const double xl = 32.0;
  static const double xxl = 48.0;
}

/// Border radius constants
class AppRadius {
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
  static const double full = 9999.0;
}
