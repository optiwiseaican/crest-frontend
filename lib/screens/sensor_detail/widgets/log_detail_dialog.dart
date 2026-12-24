import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/log_entry.dart';
import '../../../services/auth_service.dart';
import '../../../utils/display_format.dart';
import '../../../widgets/admin_kit.dart';

/// Label / value pairs of one measurement record, in display order (unit tested).
List<(String, String)> logDetailRows(LogEntry log) {
  String text(String? value) => DisplayFormat.text(value);
  return [
    ('Record ID', text(log.recordId)),
    ('Row', log.displayId),
    ('Recorded (local)', '${log.formattedDate} ${log.formattedTime}'),
    ('Recorded (UTC)', text(log.timestampUtc)),
    ('Sensor', text(log.sensorId)),
    ('pH', log.formattedPh),
    (
      'Temperature',
      '${log.formattedTemp} °C${log.tempIsFallback ? ' (not measured, instrument default)' : ''}'
    ),
    ('Voltage', log.voltageMv == null ? DisplayFormat.missing : '${log.voltageMv!.toStringAsFixed(2)} mV'),
    ('Calibration', text(log.calibrationId)),
    ('Probe', text(log.probeId)),
    ('Mode', text(log.mode)),
    ('Batch', text(log.field1)),
    ('Product', text(log.field2)),
    ('Plant / company', text(log.field3)),
    ('Recorded by', text(log.userName)),
    (
      'Role',
      log.userRole == null ? DisplayFormat.missing : AuthService.getRoleDisplayName(log.userRole)
    ),
    ('Record hash (SHA-256)', text(log.recordHash)),
  ];
}

/// Everything stored with one measurement record.
Future<void> showLogDetailDialog(BuildContext context, LogEntry log) => showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Measurement Record',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (label, value) in logDetailRows(log))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 150,
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textMedium,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: SelectableText(
                                    value,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

/// Green / red outcome of "Verify records".
Future<void> showLogVerificationDialog(BuildContext context, LogVerification result) =>
    showVerdictDialog(
      context,
      valid: result.valid,
      validTitle: 'Records verified',
      invalidTitle: 'Verification FAILED',
      headline: result.headline,
      listTitle: 'Changed records:',
      items: result.failedRecordIds,
      note: result.legacyNote,
    );
