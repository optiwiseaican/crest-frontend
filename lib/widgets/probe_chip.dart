import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/probe.dart';

/// The probe in service on a sensor: its id and lifecycle status, or
/// "No probe" (red) when none is in service.
class ProbeChip extends StatelessWidget {
  const ProbeChip({
    super.key,
    required this.probeId,
    required this.status,
    this.blockReason,
    this.maxWidth = 150,
  });

  final String? probeId;
  final String? status;

  /// Why the probe may not be used. An Active probe is only blocked once it
  /// has expired.
  final String? blockReason;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final id = probeId;
    final status = blockReason != null && this.status == ProbeStatus.active
        ? ProbeStatus.expired
        : this.status;
    final color = id == null ? AppColors.error : ProbeStatus.colorOf(status);
    final text = id == null ? 'No probe' : (status == null ? id : '$id · $status');
    return Tooltip(
      message: id == null
          ? 'No probe is in service on this sensor'
          : blockReason ?? 'Probe $id${status == null ? '' : ' is $status'}',
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.science_outlined, size: 12, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
