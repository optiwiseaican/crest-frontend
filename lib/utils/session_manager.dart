import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';
import 'app_log.dart';
import 'json_parse.dart';

/// Pure session arithmetic, kept separate so it can be unit tested.
class SessionMath {
  const SessionMath._();

  /// Whole seconds left until [expiresAt]; never negative.
  static int remainingSeconds(DateTime expiresAt, DateTime now) {
    final ms = expiresAt.difference(now).inMilliseconds;
    if (ms <= 0) return 0;
    return (ms / 1000).ceil();
  }

  /// When the "about to expire" warning should appear: 30 s before the end, or
  /// 20% of the timeout for very short sessions (never less than 5 s).
  static int warningThreshold(int timeoutSeconds) {
    if (timeoutSeconds <= 0) return 0;
    final twentyPercent = (timeoutSeconds * 0.2).round();
    final threshold = twentyPercent < 30 ? twentyPercent : 30;
    return threshold < 5 ? (timeoutSeconds < 5 ? timeoutSeconds : 5) : threshold;
  }

  /// A silent refresh is due once less than half of the timeout is left.
  static bool shouldRefreshOnActivity(int remaining, int timeoutSeconds) =>
      timeoutSeconds > 0 && remaining > 0 && remaining * 2 < timeoutSeconds;

  /// `HH:MM:SS` above an hour, otherwise `MM:SS`.
  static String format(int totalSeconds) {
    final s = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = s ~/ 3600;
    final minutes = (s % 3600) ~/ 60;
    final seconds = s % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return hours > 0 ? '${two(hours)}:${two(minutes)}:${two(seconds)}' : '${two(minutes)}:${two(seconds)}';
  }
}

/// Tracks the logged-in session: countdown, expiry warning, silent refresh
/// while the user is active, and periodic validation against the backend.
///
/// The session is inactivity based: every pointer/keyboard event calls
/// [registerActivity], which extends the session once less than half of the
/// timeout remains. Without activity the session runs out and the user is
/// sent to the login screen.
class SessionManager {
  static final SessionManager _instance = SessionManager._internal();
  factory SessionManager() => _instance;
  SessionManager._internal();

  /// Why the last session ended; shown on the login screen by the app root.
  static String? lastEndMessage;

  /// Clock, replaceable in tests.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static const Duration _serverCheckInterval = Duration(seconds: 90);
  static const Duration _refreshRetryGap = Duration(seconds: 30);

  Timer? _ticker;
  Timer? _checkTimer;
  DateTime? _expiresAt;
  DateTime? _loginAt;
  int _timeoutSeconds = 0;
  bool _isActive = false;
  bool _warningShown = false;
  bool _refreshing = false;
  DateTime? _lastRefreshAttempt;

  final _sessionExpiredController = StreamController<bool>.broadcast();
  final _remainingTimeController = StreamController<int>.broadcast();
  final _sessionWarningController = StreamController<int>.broadcast();

  /// Emits `true` when the session has ended (expiry, 401 or server-side logout).
  Stream<bool> get onSessionExpired => _sessionExpiredController.stream;

  /// Emits the seconds left, once per second while a session is active.
  Stream<int> get onRemainingTimeChanged => _remainingTimeController.stream;

  /// Emits once when the session is about to expire (see [warningThreshold]).
  Stream<int> get onSessionWarning => _sessionWarningController.stream;

  bool get isActive => _isActive;
  int get timeoutSeconds => _timeoutSeconds;
  int get warningThreshold => SessionMath.warningThreshold(_timeoutSeconds);

  /// True between the expiry warning being raised and the session being
  /// extended or ended.
  bool get isWarningActive => _isActive && _warningShown;

  /// Seconds left, always computed from the expiry timestamp (no tick drift).
  int get remainingSeconds {
    final expiresAt = _expiresAt;
    if (!_isActive || expiresAt == null) return 0;
    return SessionMath.remainingSeconds(expiresAt, clock());
  }

  /// When the user logged in (unchanged by session refreshes).
  DateTime? get loginAt => _loginAt;

  /// Time since login.
  Duration get loginElapsed {
    final loginAt = _loginAt;
    if (loginAt == null) return Duration.zero;
    final elapsed = clock().difference(loginAt);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  /// Starts (or, with [isRefresh], extends) the session. Called by
  /// `AuthService` after login / refresh - screens do not need to call it.
  void startSession({
    required int sessionTimeout,
    required String expiresAt,
    bool isRefresh = false,
  }) {
    _cancelTimers();

    final now = clock();
    final timeout = sessionTimeout > 0 ? sessionTimeout : 3600;
    _timeoutSeconds = timeout;
    // The countdown starts from the timeout the server granted; the server's
    // remaining time is re-synced by the periodic status check, so a small
    // clock difference between the two cannot shorten the session.
    final parsed = parseDateTime(expiresAt);
    final fromTimeout = now.add(Duration(seconds: timeout));
    _expiresAt = (parsed != null && parsed.isAfter(now) && parsed.isBefore(fromTimeout))
        ? parsed
        : fromTimeout;

    if (!isRefresh || _loginAt == null) _loginAt = now;
    _isActive = true;
    _warningShown = false;

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _checkTimer = Timer.periodic(_serverCheckInterval, (_) => _checkSessionValidity());
    _remainingTimeController.add(remainingSeconds);
  }

  void _tick() {
    if (!_isActive) return;
    final remaining = remainingSeconds;
    _remainingTimeController.add(remaining);

    if (remaining <= 0) {
      _expire();
      return;
    }
    if (!_warningShown && remaining <= warningThreshold) {
      _warningShown = true;
      _sessionWarningController.add(remaining);
    }
  }

  /// Call on any user input. Cheap; safe to call on every pointer event.
  void registerActivity() {
    if (!_isActive || _refreshing || _warningShown) return;
    if (!SessionMath.shouldRefreshOnActivity(remainingSeconds, _timeoutSeconds)) return;

    final last = _lastRefreshAttempt;
    final now = clock();
    if (last != null && now.difference(last) < _refreshRetryGap) return;

    refreshSession();
  }

  /// Extends the session. Returns false when the backend refused or could not
  /// be reached (the current session keeps running in that case).
  Future<bool> refreshSession() async {
    if (!_isActive || _refreshing) return false;
    _refreshing = true;
    _lastRefreshAttempt = clock();
    try {
      final result = await AuthService.refreshSession();
      // AuthService restarts the session on success.
      return result['success'] == true;
    } catch (e) {
      AppLog.w('Session refresh failed', e);
      return false;
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _checkSessionValidity() async {
    if (!_isActive) return;
    try {
      final status = await AuthService.getSessionStatus();
      if (!_isActive) return;

      if (status == null) return; // could not reach the backend: keep going

      if (status['valid'] != true) {
        _expire();
        return;
      }

      final serverRemaining = parseIntOrNull(status['remaining_seconds']);
      if (serverRemaining != null && serverRemaining > 0) {
        _expiresAt = clock().add(Duration(seconds: serverRemaining));
        _remainingTimeController.add(remainingSeconds);
      }
    } catch (e) {
      // A failed check is not an expired session.
      AppLog.w('Session check failed', e);
    }
  }

  void _expire() {
    if (!_isActive) return;
    // AuthService clears state, stops this manager and notifies listeners.
    AuthService.handleSessionEnded(
      message: 'Your session expired due to inactivity. Please log in again.',
    );
  }

  /// Tells listeners the session is over. Called by `AuthService`.
  void notifySessionEnded() {
    _remainingTimeController.add(0);
    _sessionExpiredController.add(true);
  }

  /// Stops all timers and forgets the session. Called on logout.
  void stopSession() {
    _cancelTimers();
    _isActive = false;
    _expiresAt = null;
    _loginAt = null;
    _timeoutSeconds = 0;
    _warningShown = false;
    _refreshing = false;
    _lastRefreshAttempt = null;
  }

  void _cancelTimers() {
    _ticker?.cancel();
    _checkTimer?.cancel();
    _ticker = null;
    _checkTimer = null;
  }

  /// `MM:SS`, or `HH:MM:SS` above an hour.
  String getFormattedRemainingTime() => SessionMath.format(remainingSeconds);

  String getFormattedLoginElapsed() => SessionMath.format(loginElapsed.inSeconds);

  bool isAboutToExpire() {
    final remaining = remainingSeconds;
    return remaining > 0 && remaining <= 60;
  }
}
