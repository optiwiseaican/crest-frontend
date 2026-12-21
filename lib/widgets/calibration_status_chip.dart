import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/calibration_compliance.dart';

/// Green for a valid calibration, amber when due soon, red when the sensor
/// may not be used (overdue, failed, not calibrated).
Color calibrationLevelColor(CalibrationLevel level) {
  switch (level) {
    case CalibrationLevel.ok:
      return AppColors.success;
    case CalibrationLevel.warning:
      return AppColors.warning;
    case CalibrationLevel.bad:
      return AppColors.error;
    case CalibrationLevel.unknown:
      return AppColors.textMedium;
  }
}

/// Compact calibration due status of a sensor. Looks like the other status
/// chips of the sensor pages.
class CalibrationStatusChip extends StatelessWidget {
  const CalibrationStatusChip({
    super.key,
    required this.status,
    this.label,
    this.short = false,
  });

  /// `VALID`, `DUE_SOON`, `OVERDUE`, `FAILED` or `NOT_CALIBRATED`.
  final String status;

  /// The backend's label; a built-in one is used when null.
  final String? label;

  /// Use the short wording ("Cal. overdue").
  final bool short;

  static IconData iconOf(CalibrationLevel level) {
    switch (level) {
      case CalibrationLevel.ok:
        return Icons.verified_outlined;
      case CalibrationLevel.warning:
        return Icons.schedule_rounded;
      case CalibrationLevel.bad:
        return Icons.warning_amber_rounded;
      case CalibrationLevel.unknown:
        return Icons.help_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = CalibrationDueStatus.levelOf(status);
    final color = calibrationLevelColor(level);
    final text = short
        ? CalibrationDueStatus.shortLabelOf(status, label)
        : CalibrationDueStatus.labelOf(status, label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconOf(level), size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            maxLines: 1,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }
}
