import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/log_entry.dart';
import '../state/device_store.dart';
import '../state/project_setup.dart';
import '../utils/app_log.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'log_service.dart';

/// Fires whenever a measurement log was created or the on-screen table was
/// cleared, so log tables on any page can refresh.
class LogEvents {
  const LogEvents._();

  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static void notifyChanged() => revision.value++;
}

/// Records one log of a sensor and returns it.
typedef IntervalLogFunction = Future<LogEntry> Function(String sensorId);

/// Timed logging of ONE sensor. It lives outside the widget tree, so it keeps
/// running when the operator switches tabs or pages, and stops on logout.
///
/// * the first log is taken immediately
/// * the next log is only scheduled after the previous attempt has finished,
///   so attempts never overlap
/// * after a failure it waits longer each time (up to [maxBackoff]) and keeps
///   one error in [lastError] instead of reporting every tick
class IntervalLogger extends ChangeNotifier {
  IntervalLogger(
    this.sensorId, {
    IntervalLogFunction? logFunction,
    bool Function()? isSessionActive,
  })  : _log = logFunction ?? _defaultLog,
        _isSessionActive = isSessionActive ?? (() => AuthService.isAuthenticated);

  static const Duration minInterval = Duration(seconds: 1);
  static const Duration maxInterval = Duration(hours: 24);
  static const Duration maxBackoff = Duration(minutes: 5);

  final String sensorId;
  final IntervalLogFunction _log;
  final bool Function() _isSessionActive;

  Timer? _timer;
  bool _running = false;
  bool _inFlight = false;
  bool _disposed = false;
  Duration _interval = const Duration(seconds: 30);
  int _successCount = 0;
  int _consecutiveFailures = 0;
  String? _lastError;
  LogEntry? _lastLog;
  DateTime? _nextRunAt;

  bool get isRunning => _running;
  Duration get interval => _interval;

  /// Logs recorded since [start].
  int get successCount => _successCount;
  int get consecutiveFailures => _consecutiveFailures;

  /// Why the last attempt failed; null while logging is healthy.
  String? get lastError => _lastError;

  /// The most recent record as stored by the server.
  LogEntry? get lastLog => _lastLog;

  /// When the next attempt is due; null when stopped or while one is running.
  DateTime? get nextRunAt => _nextRunAt;

  static Future<LogEntry> _defaultLog(String sensorId) {
    final setup = ProjectSetupStore.current(sensorId);
    return LogService.createLog(
      field1: setup.batchNumber,
      field2: setup.productName,
      field3: setup.plantCompany,
      mode: 'Interval',
      sensorId: sensorId,
    );
  }

  /// Limits an interval to the supported range.
  static Duration clampInterval(Duration value) {
    if (value < minInterval) return minInterval;
    if (value > maxInterval) return maxInterval;
    return value;
  }

  /// Delay before the next attempt after [failures] consecutive failures.
  static Duration backoffDelay(Duration interval, int failures) {
    if (failures <= 0) return interval;
    final factor = 1 << (failures > 10 ? 10 : failures);
    final delay = interval * factor;
    if (delay > maxBackoff) return interval > maxBackoff ? interval : maxBackoff;
    return delay;
  }

  /// Starts logging every [interval]; the first log is taken right away.
  void start(Duration interval) {
    if (_disposed) return;
    _timer?.cancel();
    _interval = clampInterval(interval);
    _running = true;
    _successCount = 0;
    _consecutiveFailures = 0;
    _lastError = null;
    _nextRunAt = null;
    notifyListeners();
    unawaited(_tick());
  }

  /// Stops logging. [reason] is kept in [lastError] when given.
  void stop({String? reason}) {
    _timer?.cancel();
    _timer = null;
    _nextRunAt = null;
    if (!_running && reason == null) return;
    _running = false;
    if (reason != null) _lastError = reason;
    if (!_disposed) notifyListeners();
  }

  Future<void> _tick() async {
    if (!_running || _inFlight || _disposed) return;
    if (!_isSessionActive()) {
      stop();
      return;
    }

    _inFlight = true;
    _nextRunAt = null;
    try {
      final log = await _log(sensorId);
      _lastLog = log;
      _successCount++;
      _consecutiveFailures = 0;
      _lastError = null;
      LogEvents.notifyChanged();
    } on ApiException catch (e) {
      _consecutiveFailures++;
      _lastError = e.userMessage;
      if (e.isUnauthorized || e.isForbidden) {
        _inFlight = false;
        stop(reason: e.userMessage);
        return;
      }
    } catch (e) {
      _consecutiveFailures++;
      _lastError = 'Interval logging failed unexpectedly.';
      AppLog.e('Interval log of $sensorId failed', e);
    } finally {
      _inFlight = false;
    }

    if (!_running || _disposed) return;
    final delay = backoffDelay(_interval, _consecutiveFailures);
    _nextRunAt = DateTime.now().add(delay);
    _timer = Timer(delay, _tick);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _running = false;
    super.dispose();
  }
}

/// The interval loggers of all sensors.
class IntervalLoggers {
  const IntervalLoggers._();

  static final Map<String, IntervalLogger> _loggers = {};

  /// The logger of a sensor (created on first use, then reused).
  static IntervalLogger of(String sensorId) {
    // Logout clears the device store; that stops every logger at once.
    DeviceStore.I.addClearListener(stopAll);
    return _loggers.putIfAbsent(sensorId, () => IntervalLogger(sensorId));
  }

  static bool get anyRunning => _loggers.values.any((l) => l.isRunning);

  /// Stops every sensor's interval logging. Runs automatically on logout
  /// (through `DeviceStore.clear`).
  static void stopAll() {
    for (final logger in _loggers.values) {
      logger.stop();
    }
  }
}
