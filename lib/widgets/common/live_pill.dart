import 'package:flutter/material.dart';

class LivePill extends StatelessWidget {
  const LivePill({super.key, required this.active, required this.color});

  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active ? color.withOpacity(0.12) : cs.surfaceVariant,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: active ? color.withOpacity(0.45) : cs.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 6),
            decoration: BoxDecoration(
              color: active ? color : cs.outline,
              shape: BoxShape.circle,
            ),
          ),
          Text(
            active ? 'LIVE' : 'IDLE',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: active ? _darken(color, .1) : cs.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

Color _darken(Color c, [double amount = .1]) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
}
