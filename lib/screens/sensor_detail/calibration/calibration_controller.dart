import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../models/calibration_compliance.dart';
import '../../../services/api_client.dart';
import '../../../services/api_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/calibration_history_service.dart';
import '../../../utils/app_log.dart';
import '../../../utils/buffer_validation.dart';
import '../../../utils/json_parse.dart';

enum CalibrationPhase {
  /// The state has not been read from the instrument yet.
  loading,

  /// The state could not be read; see [CalibrationController.loadError].
  unavailable,

  /// No calibration in progress on this sensor.
  idle,

  /// Buffers are being captured.
  active,

  /// A calibration was just completed; [CalibrationController.result] is set.
  completed,
}

/// One captured point as reported by the instrument.
@immutable
class CalibrationResultPoint {
  final int step;
  final double? bufferPh;
  final double? capturedVoltage;

  /// The pH this buffer reads with the new calibration.
  final double? backCalculatedPh;

  /// Distance between [backCalculatedPh] and [bufferPh].
  final double? deviationPh;

  const CalibrationResultPoint({
    required this.step,
    this.bufferPh,
    this.capturedVoltage,
    this.backCalculatedPh,
    this.deviationPh,
  });
}

/// What the instrument answered when a calibration was completed. Every value
/// is the backend's; nothing is computed on the client.
@immutable
class CalibrationResult {
  final String? calibrationId;
  final String mode;
  final double? slopeAverage;
  final String? slopeStatus;
  final double? offsetMv;
  final double? temperature;
  final String? message;
  final List<CalibrationResultPoint> points;

  /// True when the calibration met the acceptance limits and is now used by
  /// the sensor. A calibration that is not accepted is stored but NOT applied.
  final bool accepted;

  /// `PASS` or `FAIL`.
  final String result;
  final List<String> failureReasons;
  final double? maxDeviationPh;

  /// When the sensor must be calibrated again; null after a FAIL.
  final String? nextDueAt;

  /// The limits it was judged against (`slope_min_pct`, `slope_max_pct`,
  /// `offset_limit_mv`, `max_deviation_ph`, ...).
  final Map<String, dynamic> acceptance;

  const CalibrationResult({
    required this.calibrationId,
    required this.mode,
    required this.slopeAverage,
    required this.slopeStatus,
    required this.offsetMv,
    required this.temperature,
    required this.message,
    required this.points,
    this.accepted = true,
    this.result = 'PASS',
    this.failureReasons = const [],
    this.maxDeviationPh,
    this.nextDueAt,
    this.acceptance = const {},
  });

  factory CalibrationResult.fromJson(Map<String, dynamic> json) {
    final verdict = parseStringOrNull(json['result'])?.trim().toUpperCase();
    // `accepted` decides; `result` is used when it is missing.
    final accepted =
        json['accepted'] == null ? verdict != 'FAIL' : parseBool(json['accepted']);
    return CalibrationResult(
        accepted: accepted,
        result: accepted ? 'PASS' : 'FAIL',
        failureReasons: parseStringList(json['failure_reasons']),
        maxDeviationPh: parseDoubleOrNull(json['max_deviation_ph']),
        nextDueAt: parseStringOrNull(json['next_due_at']),
        acceptance: asJsonMap(json['acceptance']),
        calibrationId: parseStringOrNull(json['calibration_id']),
        mode: parseString(json['mode']),
        slopeAverage: parseDoubleOrNull(json['slope_average']),
        slopeStatus: parseStringOrNull(json['slope_status']),
        offsetMv: parseDoubleOrNull(json['offset_mv']),
        temperature: parseDoubleOrNull(json['temperature']),
        message: parseStringOrNull(json['message']),
        points: [
          for (final p in asJsonList(json['points']))
            if (p is Map)
              CalibrationResultPoint(
                step: parseInt(p['step']),
                bufferPh: parseDoubleOrNull(p['buffer_ph']),
                capturedVoltage: parseDoubleOrNull(p['captured_voltage']),
                backCalculatedPh: parseDoubleOrNull(p['back_calculated_ph']),
                deviationPh: parseDoubleOrNull(p['deviation_ph']),
              )
        ],
      );
  }

  DateTime? get nextDue => parseDateTime(nextDueAt);

  /// "Slope 90-105 %   Offset ±30 mV   Deviation ≤ 0.05 pH", from the limits
  /// the backend sent; empty when it sent none.
  String get acceptanceSummary => acceptanceSummaryOf(acceptance);
}

String _plain(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toString();

/// One line describing an acceptance profile; empty for null / empty.
String acceptanceSummaryOf(Map<String, dynamic>? profile) {
  if (profile == null || profile.isEmpty) return '';
  final slopeMin = parseDoubleOrNull(profile['slope_min_pct']);
  final slopeMax = parseDoubleOrNull(profile['slope_max_pct']);
  final offset = parseDoubleOrNull(profile['offset_limit_mv']);
  final deviation = parseDoubleOrNull(profile['max_deviation_ph']);
  return [
    if (slopeMin != null && slopeMax != null) 'Slope ${_plain(slopeMin)}-${_plain(slopeMax)} %',
    if (offset != null) 'Offset ±${_plain(offset)} mV',
    if (deviation != null) 'Deviation ≤ ${_plain(deviation)} pH',
  ].join('   ');
}

/// A slope quality band as configured on the instrument.
@immutable
class SlopeBand {
  final String name;
  final double min;
  final double max;

  const SlopeBand(this.name, this.min, this.max);
}

/// Calibration state of ONE sensor.
///
/// It is owned by the sensor page (not by the Calibration tab), so switching
/// tabs keeps it, and it is rebuilt from `/api/calibration/status` when the
/// page is opened again, so a calibration left in progress is resumed.
///
/// Action methods return null on success or the message to show.
class CalibrationController extends ChangeNotifier {
  CalibrationController(this.sensorId);

  final String sensorId;

  CalibrationPhase _phase = CalibrationPhase.loading;
  String? _loadError;
  String _mode = '3_point';
  List<double> _buffers3 = const [];
  List<double> _buffers5 = const [];
  List<double> _activeBuffers = const [];
  List<double?> _captured = const [];
  int _currentIndex = 0;
  String? _otherActiveSensorId;
  String? _startedBy;
  List<SlopeBand> _slopeBands = const [];
  String? _busy;
  CalibrationResult? _result;

  int _captureDelaySeconds = 0;
  int _soakRemaining = 0;
  Timer? _soakTimer;

  List<CalibrationData> _history = const [];
  bool _historyLoading = false;
  String? _historyError;
  CalibrationDueStatus? _dueStatus;

  bool _disposed = false;

  // ---- state ---------------------------------------------------------------

  CalibrationPhase get phase => _phase;
  String? get loadError => _loadError;

  /// `3_point` or `5_point`.
  String get mode => _mode;
  List<double> get buffers3 => _buffers3;
  List<double> get buffers5 => _buffers5;

  /// The buffer set of the selected mode (idle) or of the running calibration.
  List<double> get buffers => _phase == CalibrationPhase.active
      ? _activeBuffers
      : (_mode == '3_point' ? _buffers3 : _buffers5);

  /// Captured voltage per buffer; null where nothing was captured yet.
  List<double?> get captured => _captured;
  int get capturedCount => _captured.where((v) => v != null).length;
  bool get allCaptured => _captured.isNotEmpty && _captured.every((v) => v != null);

  /// The buffer the operator is working on.
  int get currentIndex => _currentIndex;

  /// Set when ANOTHER sensor is being calibrated (this one cannot start).
  String? get otherActiveSensorId => _otherActiveSensorId;
  String? get startedBy => _startedBy;
  List<SlopeBand> get slopeBands => _slopeBands;

  /// Name of the request in flight (`start`, `capture`, ...), or null.
  String? get busy => _busy;
  bool get isBusy => _busy != null;
  CalibrationResult? get result => _result;
  bool get isActive => _phase == CalibrationPhase.active;

  /// Seconds the electrode should still rest in the current buffer.
  int get soakRemaining => _soakRemaining;
  int get captureDelaySeconds => _captureDelaySeconds;

  List<CalibrationData> get history => _history;
  bool get historyLoading => _historyLoading;
  String? get historyError => _historyError;

  /// The most recent stored calibration that is actually usable (accepted
  /// and not invalidated).
  CalibrationData? get lastCalibration {
    for (final c in _history) {
      if (c.usable) return c;
    }
    return null;
  }

  /// Valid / due soon / overdue / failed, with the backend's explanation.
  /// Null until it was read or when it could not be read.
  CalibrationDueStatus? get dueStatus => _dueStatus;

  bool get canCalibrate => AuthService.can('perform_calibration');

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---- loading -------------------------------------------------------------

  /// Reads the calibration state, the capture delay and the history.
  Future<void> load() async {
    await Future.wait([refreshStatus(), _loadCaptureDelay(), loadHistory(), loadDueStatus()]);
  }

  /// Reads whether the sensor's calibration is valid, due or overdue. A
  /// failure keeps the previous answer: the live chip still shows the state.
  Future<void> loadDueStatus() async {
    try {
      final answer = await ApiService.getCalibrationDueStatus(sensorId: sensorId);
      if (_disposed) return;
      final statuses = CalibrationDueStatus.listFromJson(answer);
      for (final status in statuses) {
        if (status.sensorId == null || status.sensorId == sensorId) {
          _dueStatus = status;
          break;
        }
      }
      _notify();
    } on ApiException catch (e) {
      AppLog.w('Calibration due status of $sensorId not available: ${e.userMessage}');
    } catch (e) {
      AppLog.w('Calibration due status of $sensorId not available', e);
    }
  }

  /// Re-reads everything a stored record influences (after an invalidation
  /// or a signature).
  Future<void> refreshRecords() async {
    await Future.wait([loadHistory(), loadDueStatus()]);
  }

  Future<void> refreshStatus() async {
    try {
      final status = await ApiService.getCalibrationStatus(sensorId: sensorId);
      if (_disposed) return;
      _applyStatus(status);
      _loadError = null;
    } on ApiException catch (e) {
      if (_disposed) return;
      _loadError = e.userMessage;
      if (_phase == CalibrationPhase.loading) _phase = CalibrationPhase.unavailable;
    } catch (e) {
      AppLog.e('Reading calibration status failed', e);
      if (_disposed) return;
      _loadError = 'The calibration state could not be read.';
      if (_phase == CalibrationPhase.loading) _phase = CalibrationPhase.unavailable;
    }
    _notify();
  }

  static List<double> _doubles(Object? raw) => [
        for (final v in asJsonList(raw))
          if (parseDoubleOrNull(v) != null) parseDoubleOrNull(v)!
      ];

  void _applyStatus(Map<String, dynamic> status) {
    _buffers3 = _doubles(status['buffer_values_3pt']);
    _buffers5 = _doubles(status['buffer_values_5pt']);

    final bands = status['slope_bands'];
    if (bands is Map) {
      _slopeBands = [
        for (final entry in bands.entries)
          if (entry.value is Map &&
              parseDoubleOrNull((entry.value as Map)['min']) != null &&
              parseDoubleOrNull((entry.value as Map)['max']) != null)
            SlopeBand(
              entry.key.toString(),
              parseDoubleOrNull((entry.value as Map)['min'])!,
              parseDoubleOrNull((entry.value as Map)['max'])!,
            )
      ];
    }

    final active = parseBool(status['calibration_active']);
    final activeSensor = parseStringOrNull(status['active_sensor_id']);
    _startedBy = parseStringOrNull(status['started_by']);

    if (active && (activeSensor == null || activeSensor == sensorId)) {
      _otherActiveSensorId = null;
      final wasActive = _phase == CalibrationPhase.active;
      _activeBuffers = _doubles(status['active_buffers']);
      _mode = _activeBuffers.length == 3 ? '3_point' : '5_point';
      final voltages = asJsonList(status['captured_voltages']);
      _captured = [
        for (var i = 0; i < _activeBuffers.length; i++)
          i < voltages.length ? parseDoubleOrNull(voltages[i]) : null
      ];
      final next = _captured.indexWhere((v) => v == null);
      _currentIndex = next == -1 ? _activeBuffers.length - 1 : next;
      _phase = CalibrationPhase.active;
      _result = null;
      if (!wasActive && !allCaptured) _startSoak();
    } else {
      _otherActiveSensorId = active ? activeSensor : null;
      if (_phase == CalibrationPhase.active ||
          _phase == CalibrationPhase.loading ||
          _phase == CalibrationPhase.unavailable) {
        // An active calibration that is gone was cancelled elsewhere.
        _stopSoak();
        _phase = CalibrationPhase.idle;
        _captured = const [];
        _activeBuffers = const [];
      }
    }
  }

  Future<void> _loadCaptureDelay() async {
    try {
      final sensor = await ApiService.getSensor(sensorId);
      if (_disposed) return;
      _captureDelaySeconds = parseInt(sensor?['capture_timer']).clamp(0, 300);
    } on ApiException catch (e) {
      AppLog.w('Capture delay of $sensorId not available: ${e.userMessage}');
    } catch (e) {
      AppLog.w('Capture delay of $sensorId not available', e);
    }
  }

  /// Called by the Settings tab after the delay was saved on the instrument.
  void setCaptureDelay(int seconds) {
    _captureDelaySeconds = seconds.clamp(0, 300);
    _notify();
  }

  Future<void> loadHistory() async {
    // The backend key is `view_calibration_reports`; the other is the name an
    // older role definition used.
    if (!AuthService.canAny(const ['view_calibration_reports', 'view_calibration_history'])) {
      _history = const [];
      _historyError = 'Your role cannot view the calibration history.';
      _notify();
      return;
    }
    _historyLoading = true;
    _notify();
    try {
      final rows = await CalibrationHistoryService.getAllCalibrations(sensorId: sensorId);
      if (_disposed) return;
      rows.sort((a, b) {
        final at = a.performedAt, bt = b.performedAt;
        if (at == null && bt == null) return b.id.compareTo(a.id);
        if (at == null) return 1;
        if (bt == null) return -1;
        return bt.compareTo(at);
      });
      _history = rows;
      _historyError = null;
    } on ApiException catch (e) {
      if (_disposed) return;
      _historyError = e.userMessage;
    } catch (e) {
      AppLog.e('Loading calibration history failed', e);
      if (_disposed) return;
      _historyError = 'The calibration history could not be loaded.';
    }
    _historyLoading = false;
    _notify();
  }

  // ---- soak countdown ------------------------------------------------------

  void _startSoak() {
    _soakTimer?.cancel();
    _soakRemaining = _captureDelaySeconds;
    if (_soakRemaining <= 0) return;
    _soakTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _soakRemaining--;
      if (_soakRemaining <= 0) {
        _soakRemaining = 0;
        timer.cancel();
      }
      _notify();
    });
  }

  void _stopSoak() {
    _soakTimer?.cancel();
    _soakTimer = null;
    _soakRemaining = 0;
  }

  // ---- actions -------------------------------------------------------------

  void selectMode(String mode) {
    if (_phase == CalibrationPhase.active || isBusy || mode == _mode) return;
    _mode = mode;
    _notify();
  }

  /// Chooses which buffer to (re)capture.
  void selectStep(int index) {
    if (!isActive || isBusy || index < 0 || index >= _activeBuffers.length) return;
    if (index == _currentIndex) return;
    _currentIndex = index;
    _startSoak();
    _notify();
  }

  /// Runs one request with the busy flag set; maps failures to a message.
  Future<String?> _run(String name, Future<void> Function() action) async {
    if (isBusy) return 'Please wait for the current step to finish.';
    if (!canCalibrate) return 'Your role cannot perform calibrations.';
    _busy = name;
    _notify();
    try {
      await action();
      return null;
    } on ApiException catch (e) {
      // The instrument's view may differ from ours (cancelled elsewhere,
      // another sensor started): re-read it so the page tells the truth.
      if (e.isConflict || e.isNotFound || e.statusCode == 400) {
        _busy = null;
        await refreshStatus();
      }
      return e.userMessage;
    } catch (e) {
      AppLog.e('Calibration $name failed', e);
      return 'The request failed unexpectedly. Please try again.';
    } finally {
      _busy = null;
      _notify();
    }
  }

  /// Validates and stores the buffer set of [mode]. A controlled change: the
  /// instrument refuses it without a [reason] (10-500 characters).
  Future<String?> saveBuffers(String mode, List<String> inputs, {String? reason}) async {
    final check = BufferValidation.validateText(mode, inputs);
    if (!check.isValid) return check.error;
    return _run('buffers', () async {
      final answer = await ApiService.updateCalibrationBuffers(
        sensorId: sensorId,
        mode: mode,
        buffers: check.values!,
        reason: reason,
      );
      if (_disposed) return;
      final saved = _doubles(answer['saved_values']);
      final values = saved.length == check.values!.length ? saved : check.values!;
      if (mode == '3_point') {
        _buffers3 = values;
      } else {
        _buffers5 = values;
      }
    });
  }

  Future<String?> start() => _run('start', () async {
        final answer = await ApiService.startCalibration(_mode, sensorId: sensorId);
        if (_disposed) return;
        final buffers = _doubles(answer['buffers']);
        _activeBuffers = buffers.isNotEmpty ? buffers : List<double>.of(this.buffers);
        _captured = List<double?>.filled(_activeBuffers.length, null);
        _currentIndex = 0;
        _otherActiveSensorId = null;
        _startedBy = parseStringOrNull(AuthService.currentUser?['username']);
        _result = null;
        _phase = CalibrationPhase.active;
        _startSoak();
      });

  /// Captures the buffer at [currentIndex].
  Future<String?> capture() {
    final index = _currentIndex;
    return _run('capture', () async {
      final answer = await ApiService.captureBuffer(index, sensorId: sensorId);
      if (_disposed) return;
      final voltage = parseDoubleOrNull(answer['captured_voltage']);
      if (voltage == null || index >= _captured.length) {
        // Do not invent a value: read what the instrument stored.
        _busy = null;
        await refreshStatus();
        return;
      }
      _captured = List<double?>.of(_captured)..[index] = voltage;
      final next = _captured.indexWhere((v) => v == null);
      if (next != -1) {
        _currentIndex = next;
        _startSoak();
      } else {
        _stopSoak();
      }
    });
  }

  /// Computes and stores the calibration. On failure the calibration stays
  /// active, so the operator can recapture a buffer and try again.
  Future<String?> finalize() => _run('finalize', () async {
        final answer = await ApiService.finalizeCalibration(sensorId: sensorId);
        if (_disposed) return;
        _result = CalibrationResult.fromJson(answer);
        _stopSoak();
        _phase = CalibrationPhase.completed;
        unawaited(refreshRecords());
      });

  /// Abandons the running calibration on the instrument.
  Future<String?> cancel() => _run('cancel', () async {
        await ApiService.cancelCalibration(sensorId);
        if (_disposed) return;
        _stopSoak();
        _captured = const [];
        _activeBuffers = const [];
        _currentIndex = 0;
        _phase = CalibrationPhase.idle;
      });

  /// Leaves the result screen.
  void acknowledgeResult() {
    if (_phase != CalibrationPhase.completed) return;
    _phase = CalibrationPhase.idle;
    _result = null;
    _captured = const [];
    _activeBuffers = const [];
    _notify();
  }

  /// Prints a stored calibration. Returns (printed, message).
  Future<(bool, String)> printCalibration(String calibrationId) async {
    if (!AuthService.can('print_reports')) {
      return (false, 'Your role cannot print reports.');
    }
    try {
      final answer = await ApiService.printCalibration(calibrationId);
      final printed = parseBool(answer['printed']);
      final message = parseStringOrNull(answer['message']);
      return (
        printed,
        message ?? (printed ? 'Calibration report printed.' : 'The printer did not print the report.')
      );
    } on ApiException catch (e) {
      return (false, e.userMessage);
    } catch (e) {
      AppLog.e('Printing calibration failed', e);
      return (false, 'The report could not be printed.');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _soakTimer?.cancel();
    super.dispose();
  }
}
