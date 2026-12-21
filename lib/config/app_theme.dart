import 'package:flutter/material.dart';

/// The single source of colours for the app.
///
/// Screens that still declare their own `kTextDark`, `kLiquidPrimary`, ... can
/// delete those and import this file instead: the same names are exported below.
class AppColors {
  const AppColors._();

  // Brand (the indigo-violet of the LabApp pH module)
  static const Color primary = Color(0xFF5D5FEF);
  static const Color primaryDark = Color(0xFF5B35D5);
  static const Color primaryLight = Color(0xFF7655E8);
  static const Color accent = Color(0xFF4F46E5);

  /// Left-to-right fill of primary buttons and the brand mark.
  static const List<Color> primaryGradient = [Color(0xFF5B35D5), Color(0xFF6C4BE2)];

  /// Fill and outline of a selected row, chip or tab.
  static const Color selected = Color(0xFFEEEAFE);
  static const Color selectedBorder = Color(0xFFC7B9F6);

  /// Soft fill and text of secondary buttons and icon tiles.
  static const Color primarySoft = Color(0xFFEEF0FE);
  static const Color primarySoftText = Color(0xFF4B3FC0);

  // Navy sidebar of the LabApp dashboard
  static const List<Color> sidebarGradient = [Color(0xFF071C3B), Color(0xFF0B2B57)];
  static const Color sidebarSelected = Color(0xFF1769E8);
  static const Color sidebarPanel = Color(0xFF16375F);
  static const Color sidebarPanelBorder = Color(0xFF28527E);
  static const Color sidebarDivider = Color(0xFF24466D);
  static const Color sidebarText = Color(0xFFEAF2FF);
  static const Color sidebarMuted = Color(0xFF89A7CE);
  static const Color sidebarAccent = Color(0xFF9FC4FF);

  // Login screen
  static const Color loginAccent = Color(0xFF159DDB);
  static const Color loginBlue = Color(0xFF0868E8);
  static const Color loginText = Color(0xFF071839);

  // Text (high contrast for the Raspberry Pi panel)
  static const Color heading = Color(0xFF0F1F4B);
  static const Color textDark = Color(0xFF0F172A);
  static const Color textMedium = Color(0xFF64748B);
  static const Color textLight = Color(0xFF94A3B8);

  // Surfaces
  static const Color background = Color(0xFFF8FAFD);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF7F8FB);
  static const Color border = Color(0xFFE2E8F0);
  static const Color inputBorder = Color(0xFFDCE2EB);

  /// Corner radius of cards, and of buttons and inputs.
  static const double cardRadius = 14;
  static const double controlRadius = 12;

  // Status
  static const Color success = Color(0xFF15803D);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFDC2626);
  static const Color info = Color(0xFF3B5BDB);

  // Offline state
  static const Color offlineBackground = Color(0xFFFFEBEB);
  static const Color offlineBorder = Color(0xFFEF5350);
}

// Names used across the screens.
const Color kPrimaryColor = AppColors.primary;
const Color kLiquidPrimary = AppColors.primary;
const Color kTextDark = AppColors.textDark;
const Color kTextMedium = AppColors.textMedium;
const Color kTextLight = AppColors.textLight;
const Color kOfflineBackground = AppColors.offlineBackground;
const Color kOfflineBorder = AppColors.offlineBorder;
