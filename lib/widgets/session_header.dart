import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../services/auth_service.dart';
import 'session_timer_text.dart';

/// White top bar: page title, session countdown, time since login and user.
class SessionHeader extends StatelessWidget {
  final Map<String, dynamic>? user;

  /// Name of the page shown below the bar.
  final String title;

  const SessionHeader({super.key, this.user, this.title = ''});

  /// First letter for an avatar; never throws on an empty name.
  static String initialOf(String? name) {
    final trimmed = (name ?? '').trim();
    return trimmed.isEmpty ? 'U' : trimmed[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final username = _firstNonEmpty([user?['username'], user?['full_name']]) ?? 'User';
    final displayRole = AuthService.getRoleDisplayName(user?['role']?.toString());

    return LayoutBuilder(
      builder: (context, constraints) =>
          _buildBar(username, displayRole, narrow: constraints.maxWidth < 720),
    );
  }

  /// On a [narrow] panel the user's name is left to the sidebar.
  Widget _buildBar(String username, String displayRole, {required bool narrow}) {
    final gap = SizedBox(width: narrow ? 14 : 24);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 14 : 24, vertical: 10),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: narrow ? 18 : 22,
                fontWeight: FontWeight.w800,
                color: AppColors.heading,
              ),
            ),
          ),
          gap,
          _buildTimerItem(
            label: 'Session Timer',
            icon: Icons.timer_outlined,
            child: const SessionRemainingText(),
          ),
          gap,
          _buildTimerItem(
            label: 'Login Time',
            icon: Icons.access_time,
            child: const LoginElapsedText(),
          ),
          gap,
          Container(width: 1, height: 32, color: AppColors.textLight.withValues(alpha: 0.3)),
          gap,
          if (!narrow) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    username,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    displayRole,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMedium,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
          ],
          CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFFEAF2FF),
            child: Text(
              initialOf(username),
              style: const TextStyle(
                color: AppColors.sidebarSelected,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String? _firstNonEmpty(List<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  Widget _buildTimerItem({required String label, required IconData icon, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: AppColors.textMedium),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.textMedium,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        child,
      ],
    );
  }
}
