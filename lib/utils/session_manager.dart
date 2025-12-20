import 'dart:async';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';

class SessionManager {
  static final SessionManager _instance = SessionManager._internal();
  factory SessionManager() => _instance;
  SessionManager._internal();

  Timer? _sessionTimer;
  Timer? _checkTimer;
  int _remainingSeconds = 0;
  DateTime? _expiresAt;
  bool _isActive = false;

  final _sessionExpiredController = StreamController<bool>.broadcast();
  final _remainingTimeController = StreamController<int>.broadcast();

  Stream<bool> get onSessionExpired => _sessionExpiredController.stream;
  Stream<int> get onRemainingTimeChanged => _remainingTimeController.stream;

  int get remainingSeconds => _remainingSeconds;
  bool get isActive => _isActive;

  /// Initialize session timer after successful login
  void startSession({
    required int sessionTimeout,
    required String expiresAt,
  }) {
    print('🕒 Starting session: timeout=${sessionTimeout}s, expires=$expiresAt');

    // --- FIX: Stop any existing timers FIRST ---
    // This prevents the old timer from clearing the new session's remaining time.
    stopSession();

    _isActive = true;
    _remainingSeconds = sessionTimeout;

    // --- FIX: Removed .replaceAll('Z', '') as it's no longer needed ---
    _expiresAt = DateTime.parse(expiresAt);

    // Start countdown timer (updates every second)
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        _remainingSeconds--;
        _remainingTimeController.add(_remainingSeconds);

        // Show warning at 1 minute remaining
        if (_remainingSeconds == 60) {
          print('⚠️ Session expiring in 1 minute!');
        }

        // Show warning at 30 seconds remaining
        if (_remainingSeconds == 30) {
          print('⚠️ Session expiring in 30 seconds!');
        }
      } else {
        // Session expired
        print('❌ Session expired!');
        _handleSessionExpired();
      }
    });

    // Start periodic session check (every 10 seconds)
    _checkTimer = Timer.periodic(const Duration(seconds: 90), (timer) async {
      await _checkSessionValidity();
    });

    print('✅ Session timer started successfully');
  }

  /// Check session validity with backend
  Future<void> _checkSessionValidity() async {
    try {
      final status = await AuthService.getSessionStatus();

      if (status == null || status['valid'] != true) {
        print('❌ Session check failed: Session invalid');
        _handleSessionExpired();
        return;
      }

      // Update remaining time from server
      final serverRemaining = status['remaining_seconds'] as int?;
      if (serverRemaining != null) {
        // Sync with server time
        _remainingSeconds = serverRemaining;
        _remainingTimeController.add(_remainingSeconds);
      }
    } catch (e) {
      print('⚠️ Session check error: $e');
      // Don't logout on network errors, just log
    }
  }

  /// Handle session expiration
  void _handleSessionExpired() {
    print('🔒 Handling session expiration...');

    _isActive = false;
    _remainingSeconds = 0;

    // Stop all timers
    _sessionTimer?.cancel();
    _checkTimer?.cancel();
    _sessionTimer = null;
    _checkTimer = null;

    // Notify listeners
    _remainingTimeController.add(0);
    _sessionExpiredController.add(true);

    // Logout user
    _performLogout();
  }

  /// Perform logout
  Future<void> _performLogout() async {
    try {
      await AuthService.logout();
      print('✅ Auto-logout completed');
    } catch (e) {
      print('❌ Auto-logout error: $e');
    }
  }

  /// Stop session timer
  void stopSession() {
    print('🛑 Stopping session timer');

    _sessionTimer?.cancel();
    _checkTimer?.cancel();
    _sessionTimer = null;
    _checkTimer = null;
    _isActive = false;
    _remainingSeconds = 0;
    _expiresAt = null;
  }

  /// Format remaining time as MM:SS
  String getFormattedRemainingTime() {
    final minutes = (_remainingSeconds / 60).floor();
    final seconds = _remainingSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// Check if session is about to expire (less than 1 minute)
  bool isAboutToExpire() {
    return _remainingSeconds > 0 && _remainingSeconds <= 60;
  }

  /// Dispose resources
  void dispose() {
    stopSession();
    _sessionExpiredController.close();
    _remainingTimeController.close();
  }
}

/// Session Timer Widget - Shows countdown in app bar
class SessionTimerWidget extends StatefulWidget {
  const SessionTimerWidget({Key? key}) : super(key: key);

  @override
  State<SessionTimerWidget> createState() => _SessionTimerWidgetState();
}

class _SessionTimerWidgetState extends State<SessionTimerWidget> {
  final _sessionManager = SessionManager();
  late StreamSubscription<int> _timeSubscription;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = _sessionManager.remainingSeconds;
    _timeSubscription = _sessionManager.onRemainingTimeChanged.listen((seconds) {
      if (mounted) {
        setState(() => _remainingSeconds = seconds);
      }
    });
  }

  @override
  void dispose() {
    _timeSubscription.cancel();
    super.dispose();
  }

  Color _getTimerColor() {
    if (_remainingSeconds <= 30) {
      return Colors.red;
    } else if (_remainingSeconds <= 60) {
      return Colors.orange;
    } else {
      return Colors.green;
    }
  }

  IconData _getTimerIcon() {
    if (_remainingSeconds <= 30) {
      return Icons.timer_off;
    } else if (_remainingSeconds <= 60) {
      return Icons.timer;
    } else {
      return Icons.access_time;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_sessionManager.isActive || _remainingSeconds == 0) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      margin: const EdgeInsets.only(right: 8),
      decoration: BoxDecoration(
        color: _getTimerColor().withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _getTimerColor(),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _getTimerIcon(),
            size: 18,
            color: _getTimerColor(),
          ),
          const SizedBox(width: 6),
          Text(
            _sessionManager.getFormattedRemainingTime(),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: _getTimerColor(),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Session Expired Dialog
class SessionExpiredDialog extends StatelessWidget {
  const SessionExpiredDialog({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.timer_off, color: Colors.red.shade700, size: 28),
          ),
          const SizedBox(width: 12),
          const Text('Session Expired'),
        ],
      ),
      content: const Text(
        'Your session has expired due to inactivity. Please login again to continue.',
        style: TextStyle(fontSize: 15),
      ),
      actions: [
        ElevatedButton(
          onPressed: () {
            Navigator.of(context).pop();
            // Navigate to login
            Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
          child: const Text('Login Again'),
        ),
      ],
    );
  }
}

/// Session Warning Dialog (shown at 1 minute remaining)
class SessionWarningDialog extends StatelessWidget {
  final int remainingSeconds;

  const SessionWarningDialog({
    Key? key,
    required this.remainingSeconds,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final minutes = (remainingSeconds / 60).floor();
    final seconds = remainingSeconds % 60;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.warning, color: Colors.orange.shade700, size: 28),
          ),
          const SizedBox(width: 12),
          const Text('Session Expiring Soon'),
        ],
      ),
      content: Text(
        'Your session will expire in ${minutes}:${seconds.toString().padLeft(2, '0')}. Any unsaved work will be lost.',
        style: const TextStyle(fontSize: 15),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    );
  }
}