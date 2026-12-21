import 'package:flutter/material.dart';

import '../../config/app_theme.dart';

/// Left half of the login screen on a wide panel: logo, tagline and the
/// feature strip.
class LoginBrandPanel extends StatelessWidget {
  const LoginBrandPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(48, 24, 16, 24),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Image.asset('assets/crest_logo.png', fit: BoxFit.contain),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Precision you trust.\nResults you can rely on.',
                    style: TextStyle(
                      fontSize: 19,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                      color: AppColors.loginText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            constraints: const BoxConstraints(maxWidth: 520),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.loginText.withValues(alpha: 0.10),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Feature(Icons.track_changes_rounded, 'Accurate', 'Precise pH measurement'),
                _Feature(Icons.verified_outlined, 'Reliable', 'Calibration is tracked'),
                _Feature(Icons.shield_outlined, 'Secure', 'All access is audited'),
                _Feature(Icons.speed_rounded, 'Efficient', 'Simple lab workflows'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.title, this.text);

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26, color: AppColors.loginAccent),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.loginBlue,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, height: 1.25, color: AppColors.loginText),
            ),
          ],
        ),
      ),
    );
  }
}
