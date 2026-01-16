import 'package:flutter/material.dart';
import 'dart:async';
import '../utils/session_manager.dart';

// Theme constants
const Color kTextDark = Color(0xFF0F172A);
const Color kTextLight = Color(0xFF94A3B8);
const Color kTextMedium = Color(0xFF64748B);

class SessionHeader extends StatelessWidget {
  final Map<String, dynamic>? user;

  const SessionHeader({Key? key, this.user}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final username = user?['username'] ?? user?['full_name'] ?? 'User';
    final role = user?['role'] ?? 'viewer';
    
    // Format role for display
    String displayRole = role;
    if (role == 'system_administrator') {
      displayRole = 'System Admin';
    } else if (role == 'lab_manager') {
      displayRole = 'Lab Manager';
    } else if (role == 'operator') {
      displayRole = 'Operator';
    } else if (role == 'viewer') {
      displayRole = 'Viewer';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.95),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // Session Timer
          _buildTimerItem(
            label: 'Session Timer',
            icon: Icons.timer_outlined,
            child: const _SessionTimerText(),
          ),
          const SizedBox(width: 24),
          
          // Login Time
          _buildTimerItem(
            label: 'Login Time',
            icon: Icons.access_time,
            child: const _LoggedInTimerText(),
          ),
          const SizedBox(width: 24),
          
          // Vertical Divider
          Container(
            width: 1,
            height: 32,
            color: kTextLight.withOpacity(0.3),
          ),
          const SizedBox(width: 24),
          
          // Username and User Type
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                username,
                style: const TextStyle(
                  color: kTextDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                displayRole,
                style: TextStyle(
                  color: kTextMedium,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                  height: 1.0,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          
          // User Avatar
          CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFF0F50D6).withOpacity(0.1),
            child: Text(
              username.isNotEmpty ? username[0].toUpperCase() : 'U',
              style: const TextStyle(
                color: Color(0xFF0F50D6),
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimerItem({
    required String label,
    required IconData icon,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: kTextMedium),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: kTextMedium,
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
  void dispose() {
    _timeSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _remainingTime,
      style: const TextStyle(
        fontSize: 13,
        color: kTextDark,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
        height: 1.1,
      ),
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
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatElapsedTime() {
    final hours = (_secondsElapsed / 3600).floor();
    final minutes = ((_secondsElapsed % 3600) / 60).floor();
    final seconds = _secondsElapsed % 60;
    
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _formatElapsedTime(),
      style: const TextStyle(
        fontSize: 13,
        color: kTextDark,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
        height: 1.1,
      ),
    );
  }
}
