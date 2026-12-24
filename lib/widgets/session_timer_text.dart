import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../utils/session_manager.dart';

const TextStyle _defaultTimerStyle = TextStyle(
  fontSize: 13,
  color: AppColors.textDark,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.3,
  height: 1.1,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// Time left in the session (`MM:SS`, or `HH:MM:SS` above an hour).
class SessionRemainingText extends StatefulWidget {
  const SessionRemainingText({super.key, this.style});

  final TextStyle? style;

  @override
  State<SessionRemainingText> createState() => _SessionRemainingTextState();
}

class _SessionRemainingTextState extends State<SessionRemainingText> {
  final _session = SessionManager();
  StreamSubscription<int>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = _session.onRemainingTimeChanged.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _session.isActive ? _session.getFormattedRemainingTime() : '--:--',
      style: widget.style ?? _defaultTimerStyle,
    );
  }
}

/// Time since the user logged in. Based on the real login time kept by
/// [SessionManager], so it does not restart when the widget is rebuilt.
class LoginElapsedText extends StatefulWidget {
  const LoginElapsedText({super.key, this.style});

  final TextStyle? style;

  @override
  State<LoginElapsedText> createState() => _LoginElapsedTextState();
}

class _LoginElapsedTextState extends State<LoginElapsedText> {
  final _session = SessionManager();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _session.loginAt == null ? '--:--' : _session.getFormattedLoginElapsed(),
      style: widget.style ?? _defaultTimerStyle,
    );
  }
}
