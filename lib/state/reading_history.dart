import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';
import 'device_store.dart';

/// One point of a sensor's live trace.
@immutable
class ReadingSample {
  final DateTime time;
  final double ph;

  /// Null when the instrument had no measured temperature at that moment.
  final double? temperature;

  const ReadingSample(this.time, this.ph, [this.temperature]);
}

/// Fixed-size history of readings: the oldest sample is dropped when full, so
/// memory use is constant however long the instrument runs.
class ReadingBuffer {
  ReadingBuffer(this.capacity) : assert(capacity > 0);

  final int capacity;
  final List<ReadingSample> _samples = <ReadingSample>[];

  int get length => _samples.length;
  bool get isEmpty => _samples.isEmpty;
  ReadingSample? get last => _samples.isEmpty ? null : _samples.last;

  /// Samples oldest first (read-only view).
  List<ReadingSample> get samples => List<ReadingSample>.unmodifiable(_samples);

  void add(ReadingSample sample) {
    _samples.add(sample);
    final overflow = _samples.length - capacity;
    if (overflow > 0) _samples.removeRange(0, overflow);
  }

  /// Samples taken during the last [window] before [now], oldest first.
  List<ReadingSample> within(Duration window, {DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(window);
    return [
      for (final s in _samples)
        if (!s.time.isBefore(cutoff)) s
    ];
  }

  void clear() => _samples.clear();
}

/// Records every sensor's numeric readings once a second, independently of
/// which page is open, so a live graph keeps its trace across tab switches.
///
/// Non-numeric states (`CAL`, `NOT_CAL`, `ERR`, offline) are skipped - they are
/// never recorded as 0.
class ReadingHistory {
  ReadingHistory._();
  static final ReadingHistory I = ReadingHistory._();

  /// Ten minutes at one sample per second.
  static const int capacityPerSensor = 600;
  static const Duration sampleInterval = Duration(seconds: 1);

  final Map<String, ReadingBuffer> _buffers = {};
  Timer? _timer;

  /// Increases by one after each sampling pass; listen to redraw at ~1 Hz.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  bool get isRunning => _timer != null;

  ReadingBuffer bufferFor(String sensorId) =>
      _buffers.putIfAbsent(sensorId, () => ReadingBuffer(capacityPerSensor));

  /// Starts sampling if it is not running. Safe to call from every page.
  void ensureRunning() {
    // Logout clears the device store; that also drops the recorded traces.
    DeviceStore.I.addClearListener(stopAll);
    _timer ??= Timer.periodic(sampleInterval, (_) => _sample());
  }

  void _sample() {
    if (!AuthService.isAuthenticated) {
      stopAll();
      return;
    }
    final now = DateTime.now();
    DeviceStore.I.sensors.value.forEach((sensorId, data) {
      final ph = data.phValue;
      if (ph == null) return;
      bufferFor(sensorId)
          .add(ReadingSample(now, ph, data.tempIsFallback ? null : data.tempValue));
    });
    revision.value++;
  }

  /// Stops sampling and forgets all traces. Runs automatically on logout
  /// (through `DeviceStore.clear`); pages restart it with [ensureRunning].
  void stopAll() {
    _timer?.cancel();
    _timer = null;
    _buffers.clear();
    revision.value++;
  }
}
