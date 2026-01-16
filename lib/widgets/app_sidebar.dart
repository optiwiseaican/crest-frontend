import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'package:window_manager/window_manager.dart';
import 'dart:async';
import '../utils/session_manager.dart';

// Theme constants
const Color kPrimaryColor = Color(0xFF0F50D6);
const Color kTextDark = Color(0xFF0F172A);
const Color kTextLight = Color(0xFF94A3B8);
const Color kTextMedium = Color(0xFF64748B);

class AppSidebar extends StatefulWidget {
  final String currentPage;
  final void Function(String route) onNavigate;
  final Map<String, dynamic>? user;

  const AppSidebar({
    Key? key,
    required this.currentPage,
    required this.onNavigate,
    this.user,
  }) : super(key: key);

  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  bool _isExpanded = true;

  List<_NavItem> get _navItems {
    final List<_NavItem> items = [
      _NavItem(Icons.grid_view_rounded, 'Dashboard', '/home'),
      _NavItem(Icons.show_chart_rounded, 'Data', '/graph'),
      _NavItem(Icons.notifications_none_rounded, 'Alerts', '/alerts'),
      _NavItem(Icons.memory_rounded, 'Devices', '/devices'),
      _NavItem(Icons.fact_check_outlined, 'Audit', '/audit'),
    ];
    
    if (widget.user != null && AuthService.hasPermission(widget.user!['role'], 'admin')) {
      items.add(_NavItem(Icons.people_outline_rounded, 'Users', '/users'));
      items.add(_NavItem(Icons.security_outlined, 'Roles', '/roles'));
      items.add(_NavItem(Icons.admin_panel_settings_outlined, 'Permissions', '/permissions'));
    }
    
    items.add(_NavItem(Icons.settings_outlined, 'Settings', '/settings'));
    return items;
  }

  Future<void> _logout() async {
    await AuthService.logout();
    if (mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: _isExpanded ? 240 : 70,
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        border: Border(
          right: BorderSide(color: Colors.grey.shade200, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(2, 0),
          ),
        ],
      ),
      child: Column(
        children: [
          // Logo Section
          _buildLogoSection(),
          
          const SizedBox(height: 12),
          
          // Fullscreen Toggle
          _buildFullscreenToggle(),
          
          const SizedBox(height: 20),
          
          // Navigation Items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: _navItems.map((item) => _buildNavItem(item)).toList(),
            ),
          ),
          
          // Session Timer Section
          if (_isExpanded) _buildSessionTimerSection(),
          
          // User Profile Section
          _buildUserSection(),
        ],
      ),
    );
  }

  Widget _buildLogoSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: _isExpanded
          ? Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2563EB).withOpacity(0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.water_drop_rounded, color: Colors.white, size: 22),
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
                          color: kTextDark,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        'pH Lab',
                        style: TextStyle(
                          fontSize: 12,
                          color: kTextLight,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.menu_open, color: kTextMedium, size: 20),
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
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2563EB).withOpacity(0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.water_drop_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(height: 8),
                IconButton(
                  icon: const Icon(Icons.menu, color: kTextMedium, size: 20),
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
              horizontal: _isExpanded ? 16 : 12,
              vertical: 12,
            ),
            decoration: BoxDecoration(
              color: isActive ? kPrimaryColor.withOpacity(0.1) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  item.icon,
                  size: 20,
                  color: isActive ? kPrimaryColor : kTextMedium,
                ),
                if (_isExpanded) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.label,
                      style: TextStyle(
                        color: isActive ? kPrimaryColor : kTextDark,
                        fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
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
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Tooltip(
        message: _isExpanded ? '' : 'Toggle Fullscreen',
        child: InkWell(
          onTap: _toggleFullscreen,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: _isExpanded ? 16 : 12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kTextLight.withOpacity(0.3), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.fullscreen,
                  size: 18,
                  color: kTextMedium,
                ),
                if (_isExpanded) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Fullscreen',
                      style: TextStyle(
                        color: kTextDark,
                        fontWeight: FontWeight.w500,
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
    } catch (_) {}
  }

  Widget _buildSessionTimerSection() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kPrimaryColor.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kPrimaryColor.withOpacity(0.1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Expanded(child: _SessionTimerText()),
          Container(
            width: 1,
            height: 24,
            color: kTextLight.withOpacity(0.2),
            margin: const EdgeInsets.symmetric(horizontal: 8),
          ),
          Expanded(child: _LoggedInTimerText()),
        ],
      ),
    );
  }

  Widget _buildUserSection() {
    final username = widget.user?['username'] ?? 'User';
    final role = widget.user?['role'] ?? 'user';
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.grey.shade200, width: 1),
        ),
      ),
      child: _isExpanded
          ? Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: kPrimaryColor.withOpacity(0.1),
                  child: Text(
                    username[0].toUpperCase(),
                    style: const TextStyle(
                      color: kPrimaryColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        username,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kTextDark,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        role,
                        style: const TextStyle(
                          fontSize: 11,
                          color: kTextLight,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.logout, size: 18, color: kTextMedium),
                  onPressed: _logout,
                  tooltip: 'Logout',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            )
          : Column(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: kPrimaryColor.withOpacity(0.1),
                  child: Text(
                    username[0].toUpperCase(),
                    style: const TextStyle(
                      color: kPrimaryColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                IconButton(
                  icon: const Icon(Icons.logout, size: 18, color: kTextMedium),
                  onPressed: _logout,
                  tooltip: 'Logout',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  final String route;

  _NavItem(this.icon, this.label, this.route);
}

class _SessionTimerText extends StatefulWidget {
  const _SessionTimerText({Key? key}) : super(key: key);
  @override
  State<_SessionTimerText> createState() => _SessionTimerTextState();
}

class _SessionTimerTextState extends State<_SessionTimerText> {
  final _sessionManager = SessionManager();
  late StreamSubscription<int> _timeSubscription;
  String _remainingTime = '';

  @override
  void initState() {
    super.initState();
    _remainingTime = _sessionManager.getFormattedRemainingTime();
    _timeSubscription = _sessionManager.onRemainingTimeChanged.listen((seconds) {
      if (mounted) setState(() => _remainingTime = _sessionManager.getFormattedRemainingTime());
    });
  }

  @override
  void dispose() { _timeSubscription.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.timer_outlined, size: 14, color: kTextMedium),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Session', style: TextStyle(fontSize: 9, color: kTextMedium, fontWeight: FontWeight.w600)),
              Text(_remainingTime, style: const TextStyle(fontSize: 12, color: kTextDark, fontWeight: FontWeight.w700, height: 1.1)),
            ],
          ),
        ),
      ],
    );
  }
}

class _LoggedInTimerText extends StatefulWidget {
  const _LoggedInTimerText({Key? key}) : super(key: key);
  @override
  State<_LoggedInTimerText> createState() => _LoggedInTimerTextState();
}

class _LoggedInTimerTextState extends State<_LoggedInTimerText> {
  Timer? _timer;
  int _secondsElapsed = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() => _secondsElapsed++);
    });
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  String _formatElapsedTime() {
    final minutes = (_secondsElapsed / 60).floor().toString().padLeft(2, '0');
    final seconds = (_secondsElapsed % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.access_time, size: 14, color: kTextMedium),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Login', style: TextStyle(fontSize: 9, color: kTextMedium, fontWeight: FontWeight.w600)),
              Text(_formatElapsedTime(), style: const TextStyle(fontSize: 12, color: kTextDark, fontWeight: FontWeight.w700, height: 1.1)),
            ],
          ),
        ),
      ],
    );
  }
}
