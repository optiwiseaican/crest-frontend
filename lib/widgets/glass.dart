import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Card used by every page: white, thin border, no shadow or blur (both are
/// slow on the Raspberry Pi).
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final bool border;

  /// A fill other than white (e.g. the offline tint).
  final Color? color;
  final Color? borderColor;
  final double borderWidth;

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.borderRadius = AppColors.cardRadius,
    this.border = true,
    this.color,
    this.borderColor,
    this.borderWidth = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: border
            ? Border.all(
                color: borderColor ?? AppColors.border,
                width: borderWidth,
              )
            : null,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Flat background behind the page content. Built once by the dashboard
/// shell; pages shown inside it must not add their own.
class PageBackground extends StatelessWidget {
  const PageBackground({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(color: AppColors.background);
}
