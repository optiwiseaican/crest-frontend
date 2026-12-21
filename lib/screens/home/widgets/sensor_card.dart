import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/device_data.dart';
import '../../../widgets/calibration_status_chip.dart';
import '../../sensor_detail/widgets/ui_kit.dart';

/// Dashboard tile of one sensor.
///
/// Everything shown comes from [sensorData]: the name, the connection state
/// and the readings. Values that do not exist (offline, calibrating, not
/// calibrated) are shown as `--` or as the state, never as 0.
class SensorCard extends StatelessWidget {
  const SensorCard({
    super.key,
    required this.width,
    required this.height,
    required this.sensorId,
    required this.sensorData,
  });

  final double width;
  final double height;
  final String? sensorId;
  final DeviceData? sensorData;

  String get _displayName {
    final friendly = sensorData?.friendlyName?.trim();
    if (friendly != null && friendly.isNotEmpty) return friendly;
    return sensorId ?? sensorData?.sensorId ?? 'pH Sensor';
  }

  /// Number, or the state that explains why there is none.
  String get _phText {
    final data = sensorData;
    if (data == null) return '--';
    final ph = data.phValue;
    if (ph != null) return ph.toStringAsFixed(2);
    if (data.isOffline) return '--';
    switch (data.pH) {
      case 'CAL':
        return 'CAL';
      case 'NOT_CAL':
        return 'NOT CAL';
      case 'ERR':
        return 'ERR';
      default:
        return '--';
    }
  }

  String get _temperatureText {
    final data = sensorData;
    final temp = data?.tempValue;
    if (data == null || data.isOffline || temp == null) return 'Temperature: --';
    final suffix = data.tempIsFallback ? ' (not measured)' : '';
    return 'Temperature: ${temp.toStringAsFixed(1)} °C$suffix';
  }

  @override
  Widget build(BuildContext context) {
    final online = sensorData?.isOnline ?? false;
    final showUnit = sensorData?.phValue != null;
    final calibrationStatus = sensorData?.calibrationStatus;
    final friendly = sensorData?.friendlyName?.trim();
    final hasFriendly = friendly != null && friendly.isNotEmpty && sensorId != null;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.selected,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.water_drop_rounded, color: AppColors.primary, size: 22),
                ),
                const SizedBox(width: 8),
                // Calibration due status and/or "Offline"; scaled down rather
                // than overflowing on a narrow card.
                if (calibrationStatus != null || !online)
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (calibrationStatus != null)
                            CalibrationStatusChip(
                              status: calibrationStatus,
                              label: sensorData?.calibrationStatusLabel,
                              short: true,
                            ),
                          if (calibrationStatus != null && !online) const SizedBox(width: 6),
                          if (!online) const _OfflineBadge(),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              hasFriendly ? 'pH Sensor - $sensorId' : 'pH Sensor',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.textMedium,
              ),
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _phText,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: AppColors.heading,
                      height: 1.0,
                    ),
                  ),
                  if (showUnit) ...[
                    const SizedBox(width: 6),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        'pH',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMedium,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _temperatureText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textMedium,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: const Text(
                'View Details',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primarySoftText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineBadge extends StatelessWidget {
  const _OfflineBadge();

  @override
  Widget build(BuildContext context) =>
      const StatusChip(label: 'Offline', color: AppColors.error);
}
