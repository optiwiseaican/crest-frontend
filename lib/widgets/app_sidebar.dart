import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../config/app_theme.dart';
import '../services/auth_service.dart';
import '../utils/app_log.dart';
import '../utils/app_navigator.dart';
import 'change_password_dialog.dart';
import 'session_header.dart';

class AppSidebar extends StatefulWidget {
  final String currentPage;
  final void Function(String route) onNavigate;
  final Map<String, dynamic>? user;

  const AppSidebar({
    super.key,
    required this.currentPage,
    required this.onNavigate,
    this.user,
  });

  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  bool _isExpanded = true;

  /// Entries the current user may open. The backend enforces the same
  /// permission keys; this only hides what would be refused anyway.
  List<_NavItem> get _navItems {
    bool can(List<String> keys) => AuthService.canAny(keys);
    return [
      const _NavItem(Icons.grid_view_rounded, 'Dashboard', '/home'),
      if (can(const ['view_historical_data']))
        const _NavItem(Icons.show_chart_rounded, 'Data', '/graph'),
      if (can(const ['view_alert_history']))
        const _NavItem(Icons.notifications_none_rounded, 'Alerts', '/alerts'),
      if (can(const ['view_device_status']))
        const _NavItem(Icons.memory_rounded, 'Devices', '/devices'),
      if (can(const ['file_manager_view']))
        const _NavItem(Icons.folder_copy_outlined, 'Files', '/files'),
      const _NavItem(Icons.fact_check_outlined, 'Audit', '/audit'),
      if (can(const ['manage_users']))
        const _NavItem(Icons.people_outline_rounded, 'Users', '/users'),
      if (can(const ['assign_roles', 'manage_roles']))
        const _NavItem(Icons.security_outlined, 'Roles', '/roles'),
      const _NavItem(Icons.settings_outlined, 'Settings', '/settings'),
    ];
  }

  Future<void> _logout() async {
    await AuthService.logout();
    goToLogin();
  }

  Future<void> _changePassword() async {
    final changed = await ChangePasswordDialog.show(context);
    if (!mounted || !changed) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Password changed'),
        backgroundColor: AppColors.success,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      clipBehavior: Clip.hardEdge,
      width: _isExpanded ? 210 : 70,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppColors.sidebarGradient,
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Column(
        children: [
          // Logo Section
          _buildLogoSection(),
          const Divider(height: 1, color: AppColors.sidebarDivider),
          const SizedBox(height: 10),

          // Fullscreen Toggle
          _buildFullscreenToggle(),
          const SizedBox(height: 10),

          // Navigation Items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: _navItems.map((item) => _buildNavItem(item)).toList(),
            ),
          ),
          
          // User Profile Section
          _buildUserSection(),
        ],
      ),
    );
  }

  Widget _buildLogoSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      child: _isExpanded
          ? Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.water_drop_rounded, color: AppColors.sidebarSelected, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'NxGen',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        'pH Lab',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.sidebarMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.menu_open, color: AppColors.sidebarAccent, size: 20),
                  onPressed: () => setState(() => _isExpanded = !_isExpanded),
                  tooltip: 'Collapse',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            )
          : Column(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.water_drop_rounded, color: AppColors.sidebarSelected, size: 20),
                ),
                const SizedBox(height: 8),
                IconButton(
                  icon: const Icon(Icons.menu, color: AppColors.sidebarAccent, size: 20),
                  onPressed: () => setState(() => _isExpanded = !_isExpanded),
                  tooltip: 'Expand',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
    );
  }

  Widget _buildNavItem(_NavItem item) {
    final isActive = item.route == widget.currentPage;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Tooltip(
        message: _isExpanded ? '' : item.label,
        child: InkWell(
          onTap: () {
            if (!isActive) widget.onNavigate(item.route);
          },
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.symmetric(
              horizontal: _isExpanded ? 6 : 14,
              vertical: 12,
            ),
            decoration: BoxDecoration(
              color: isActive ? AppColors.sidebarSelected : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // White marker on the left of the current page.
                if (_isExpanded) ...[
                  Container(
                    width: 3,
                    height: 20,
                    decoration: BoxDecoration(
                      color: isActive ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 9),
                ],
                Icon(
                  item.icon,
                  size: 20,
                  color: isActive ? Colors.white : AppColors.sidebarText,
                ),
                if (_isExpanded) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.label,
                      style: TextStyle(
                        color: isActive ? Colors.white : AppColors.sidebarText,
                        fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                        fontSize: 14,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFullscreenToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Tooltip(
        message: _isExpanded ? '' : 'Toggle Fullscreen',
        child: InkWell(
          onTap: _toggleFullscreen,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: _isExpanded ? 16 : 14,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              color: AppColors.sidebarPanel,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.sidebarPanelBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.fullscreen,
                  size: 18,
                  color: AppColors.sidebarAccent,
                ),
                if (_isExpanded) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Fullscreen',
                      style: TextStyle(
                        color: AppColors.sidebarText,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleFullscreen() async {
    try {
      final isFull = await windowManager.isFullScreen();
      await windowManager.setFullScreen(!isFull);
    } catch (e) {
      AppLog.w('Could not toggle fullscreen', e);
    }
  }

  Widget _buildUserSection() {
    final username = _displayName(widget.user);
    final role = AuthService.getRoleDisplayName(widget.user?['role']?.toString());
    final initial = SessionHeader.initialOf(username);

    final avatar = CircleAvatar(
      radius: 16,
      backgroundColor: AppColors.sidebarSelected,
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    );

    final passwordButton = IconButton(
      icon: const Icon(Icons.key_outlined, size: 18, color: AppColors.sidebarAccent),
      onPressed: _changePassword,
      tooltip: 'Change password',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );

    final logoutButton = IconButton(
      icon: const Icon(Icons.logout, size: 18, color: Color(0xFFFCA5A5)),
      onPressed: _logout,
      tooltip: 'Logout',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );

    return Container(
      margin: const EdgeInsets.all(10),
      padding: _isExpanded
          ? const EdgeInsets.fromLTRB(10, 8, 4, 8)
          : const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.sidebarPanel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.sidebarPanelBorder),
      ),
      child: _isExpanded
          ? Row(
              children: [
                avatar,
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        username,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        role,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.sidebarAccent,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                passwordButton,
                logoutButton,
              ],
            )
          : Column(
              children: [
                avatar,
                const SizedBox(height: 8),
                passwordButton,
                logoutButton,
              ],
            ),
    );
  }

  static String _displayName(Map<String, dynamic>? user) {
    for (final key in const ['username', 'full_name']) {
      final value = user?[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'User';
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  final String route;

  const _NavItem(this.icon, this.label, this.route);
}
