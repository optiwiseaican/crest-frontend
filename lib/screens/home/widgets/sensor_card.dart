import 'package:crest_ui/widgets/common/live_pill.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../utils/sensor_type.dart';
import '../../../widgets/common/data_source_banner.dart';

class SensorCard extends StatelessWidget {
  const SensorCard({
    super.key,
    required this.width,
    required this.height,
    required this.type,
    required this.value,
    required this.active,
    required this.connected,
  });

  final double width, height;
  final SensorType type;
  final double value;
  final bool active;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final accent = type.accentColor;
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: [
              accent.withValues(alpha: 0.12),
              cs.surfaceContainerHighest.withValues(alpha: 0.08),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1.2),
          child: Material(
            color: cs.surface,
            elevation: active ? 10 : 3,
            shadowColor: accent.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: active
                      ? accent.withValues(alpha: 0.35)
                      : cs.outlineVariant,
                  width: active ? 1.2 : 1.0,
                ),
              ),
              padding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [

                      Container(
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.all(8),
                        child: Icon(type.icon, color: accent, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        type.label,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: cs.onSurface.withValues(alpha: 0.72),
                          letterSpacing: 0.2,
                        ),
                      ),
                      const Spacer(),
                      LivePill(active: connected, color: accent),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        connected ? value.toStringAsFixed(2) : '--',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .displayLarge
                            ?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface.withValues(alpha: 0.92),
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          type.unit,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                            color:
                            cs.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      const Icon(Icons.touch_app_outlined, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        active ? 'Tap to open details' : 'Tap to focus',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(
                          color:
                          cs.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}



class CardParams {
  const CardParams(
      this.dx,
      this.top,
      this.scale,
      this.opacity,
      this.z,
      this.isFront,
      );

  final double dx, top, scale, opacity;
  final int z;
  final bool isFront;
}