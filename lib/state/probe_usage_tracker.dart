import 'dart:async';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/records_service.dart';
import '../utils/app_log.dart';
import 'device_store.dart';

/// Records how long the probe of a sensor is in use: a session runs while the
/// sensor's page is open and starts again when another probe is fitted. The
/// instrument closes a session that is no longer kept alive.
///
/// Usage is bookkeeping: a failure is logged and tried again, never shown.
class ProbeUsageTracker {
  ProbeUsageTracker(this.sensorId);

  static const _retryAfter = Duration(seconds: 50);

  final String sensorId;
  int? _sessionId;
  String? _probeId;
  Timer? _timer;
  bool _starting = false;
  bool _closed = false;

  String? get _liveProbeId => DeviceStore.I.sensorListenable(sensorId).value?.probeId;

  void open() {
    if (!AuthService.can('view_live_data') &&
        !AuthService.can('view_sensor_details') &&
        !AuthService.can('create_manual_logs') &&
        !AuthService.can('perform_calibration')) {
      return;
    }
    DeviceStore.I.sensorListenable(sensorId).addListener(_onLive);
    _onLive();
  }

  void close() {
    _closed = true;
    _timer?.cancel();
    DeviceStore.I.sensorListenable(sensorId).removeListener(_onLive);
    _end();
  }

  void _onLive() {
    if (_liveProbeId != _probeId) _start();
  }

  Future<void> _start() async {
    if (_starting || _closed) return;
    _starting = true;
    _timer?.cancel();
    _probeId = _liveProbeId;
    // The instrument itself ends the session of the probe that was taken off.
    _sessionId = null;
    var next = _retryAfter;
    try {
      if (_probeId != null) {
        final (session, heartbeat) = await ProbeService.startUsage(sensorId);
        _sessionId = session;
        next = heartbeat;
      }
    } on ApiException catch (e) {
      AppLog.w('Usage of $sensorId not recorded: ${e.userMessage}');
    } finally {
      _starting = false;
    }
    if (_closed) {
      await _end();
    } else if (_liveProbeId != _probeId) {
      await _start();
    } else if (_probeId != null) {
      _timer = Timer(next, () => _keepAlive(next));
    }
  }

  Future<void> _keepAlive(Duration interval) async {
    final session = _sessionId;
    var open = false;
    if (session != null) {
      try {
        open = await ProbeService.touchUsage(session);
      } on ApiException catch (e) {
        AppLog.w('Usage of $sensorId not kept alive: ${e.userMessage}');
        open = e.isNetwork; // still the same session once the service answers
      }
    }
    if (_closed || _starting || session != _sessionId) return;
    if (open) {
      _timer = Timer(interval, () => _keepAlive(interval));
    } else {
      await _start();
    }
  }

  Future<void> _end() async {
    final session = _sessionId;
    _sessionId = null;
    if (session == null) return;
    try {
      await ProbeService.touchUsage(session, end: true);
    } on ApiException catch (e) {
      AppLog.w('Usage of $sensorId not closed: ${e.userMessage}');
    }
  }
}
