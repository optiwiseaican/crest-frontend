import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../utils/session_manager.dart';

/// "Your session is about to expire" dialog.
///
/// The countdown comes from [SessionManager], so it always matches the real
/// expiry. The dialog never navigates: when the session runs out the app root
/// replaces the whole stack with the login screen (which removes this dialog),
/// and when the session is extended the dialog closes itself.
class SessionWarningDialog extends StatefulWidget {
  /// Kept for existing call sites; the live value is read from [SessionManager].
  final int remainingSeconds;

  /// Called after the dialog has closed because the user chose to stay.
  final VoidCallback onContinueSession;

  /// Called after the dialog has closed because the user chose to log out.
  final VoidCallback onLogout;

  const SessionWarningDialog({
    super.key,
    required this.remainingSeconds,
    required this.onContinueSession,
    required this.onLogout,
  });

  @override
  State<SessionWarningDialog> createState() => _SessionWarningDialogState();
}

class _SessionWarningDialogState extends State<SessionWarningDialog> {
  final _session = SessionManager();
  StreamSubscription<int>? _subscription;
  late int _remainingSeconds;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = _session.isActive ? _session.remainingSeconds : widget.remainingSeconds;
    _subscription = _session.onRemainingTimeChanged.listen(_onTick);
  }

  void _onTick(int remaining) {
    if (!mounted || _closed) return;
    // Extended elsewhere (the warning flag is cleared on refresh): close.
    if (!_session.isWarningActive && remaining > 0) {
      _close();
      return;
    }
    setState(() => _remainingSeconds = remaining);
    // At 0 the session manager ends the session and the app root navigates;
    // nothing to do here.
  }

  /// Pops this dialog only if it is still the top route.
  bool _close() {
    if (_closed || !mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && route.isCurrent) {
      _closed = true;
      Navigator.of(context).pop();
      return true;
    }
    return false;
  }

  void _stay() {
    if (_close()) widget.onContinueSession();
  }

  void _logout() {
    if (_close()) widget.onLogout();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timeText = SessionMath.format(_remainingSeconds);

    return PopScope(
      canPop: false,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    tooltip: 'Stay logged in',
                    onPressed: _stay,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Session About to Expire',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textDark,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                const Text(
                  'For your security, your session will end soon due to inactivity.',
                  style: TextStyle(fontSize: 13, color: AppColors.textMedium),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFECACA), width: 1),
                  ),
                  child: Text(
                    timeText,
                    style: const TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: AppColors.error,
                      height: 1.0,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'You will be logged out automatically in $timeText.\n'
                  'Choose "Continue Session" to stay logged in.',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'This measure ensures data security and compliance with 21 CFR Part 11 and GMP standards.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textLight,
                    fontStyle: FontStyle.italic,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _logout,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text(
                          'Logout',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMedium,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _stay,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Continue Session',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
