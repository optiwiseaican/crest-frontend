import 'package:flutter/foundation.dart';

import '../models/device_data.dart';

/// System-wide numbers shown on the dashboard.
@immutable
class GlobalStats {
  final int activeSensors;
  final int logsToday;
  final int activeAlerts;
  final String lastCalibration;

  /// Instrument id, `--` until the backend has reported one.
  final String device;

  const GlobalStats({
    this.activeSensors = 0,
    this.logsToday = 0,
    this.activeAlerts = 0,
    this.lastCalibration = 'Never',
    this.device = '--',
  });

  GlobalStats copyWith({
    int? activeSensors,
    int? logsToday,
    int? activeAlerts,
    String? lastCalibration,
    String? device,
  }) {
    return GlobalStats(
      activeSensors: activeSensors ?? this.activeSensors,
      logsToday: logsToday ?? this.logsToday,
      activeAlerts: activeAlerts ?? this.activeAlerts,
      lastCalibration: lastCalibration ?? this.lastCalibration,
      device: device ?? this.device,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GlobalStats &&
          activeSensors == other.activeSensors &&
          logsToday == other.logsToday &&
          activeAlerts == other.activeAlerts &&
          lastCalibration == other.lastCalibration &&
          device == other.device;

  @override
  int get hashCode => Object.hash(activeSensors, logsToday, activeAlerts, lastCalibration, device);
}

/// Holds the latest reading of every sensor.
///
/// Widgets that show ONE sensor should listen to [sensorListenable] for that
/// sensor id: it only fires when that sensor's data actually changes, so a
/// page is not rebuilt five times a second by frames that changed nothing.
class DeviceStore {
  DeviceStore._();
  static final DeviceStore I = DeviceStore._();

  /// sensor id -> latest data. Fires when any sensor changes or the set of
  /// sensors changes.
  final ValueNotifier<Map<String, DeviceData>> sensors = ValueNotifier(const {});

  /// Sensor currently open in the detail view.
  final ValueNotifier<String?> selectedSensorId = ValueNotifier(null);

  final ValueNotifier<GlobalStats> stats = ValueNotifier(const GlobalStats());

  final Map<String, ValueNotifier<DeviceData?>> _perSensor = {};

  /// Latest data of one sensor (null until the first frame, and again after
  /// logout). The same notifier is returned for the same id, so it is safe to
  /// use directly in a `ValueListenableBuilder`.
  ValueListenable<DeviceData?> sensorListenable(String sensorId) => _notifierFor(sensorId);

  ValueNotifier<DeviceData?> _notifierFor(String sensorId) =>
      _perSensor.putIfAbsent(sensorId, () => ValueNotifier<DeviceData?>(sensors.value[sensorId]));

  /// Data of one sensor, or null when it is unknown.
  DeviceData? getSensor(String sensorId) => sensors.value[sensorId];

  /// All known sensor ids, sorted.
  List<String> getSensorIds() => sensors.value.keys.toList()..sort();

  List<DeviceData> getAllSensors() => [for (final id in getSensorIds()) sensors.value[id]!];

  /// First sensor id in sorted order, or null when there are none.
  String? get firstSensorId {
    final ids = getSensorIds();
    return ids.isEmpty ? null : ids.first;
  }

  /// Data of the selected sensor, or null when nothing is selected.
  DeviceData? get selected {
    final id = selectedSensorId.value;
    return id == null ? null : sensors.value[id];
  }

  /// The selected sensor id, falling back to the first known sensor.
  String? get selectedOrFirstSensorId => selectedSensorId.value ?? firstSensorId;

  void selectSensor(String? sensorId) => selectedSensorId.value = sensorId;

  /// Stores one sensor's data. Does nothing when it equals the current data.
  void updateSensor(String sensorId, DeviceData sensorData) {
    if (sensors.value[sensorId] == sensorData) return;
    final next = Map<String, DeviceData>.from(sensors.value);
    next[sensorId] = sensorData;
    sensors.value = Map.unmodifiable(next);
    _perSensor[sensorId]?.value = sensorData;
  }

  /// Stores several sensors at once with a single notification.
  ///
  /// With [replace] the given map becomes the full set (sensors missing from
  /// it are removed); otherwise it is merged into the current set.
  void updateSensors(Map<String, DeviceData> newSensors, {bool replace = false}) {
    final current = sensors.value;
    final next = replace ? <String, DeviceData>{} : Map<String, DeviceData>.from(current);
    next.addAll(newSensors);

    var changed = next.length != current.length;
    if (!changed) {
      for (final entry in next.entries) {
        if (current[entry.key] != entry.value) {
          changed = true;
          break;
        }
      }
    }
    if (!changed) return;

    sensors.value = Map.unmodifiable(next);
    for (final entry in _perSensor.entries) {
      entry.value.value = next[entry.key];
    }
  }

  /// Stores the global statistics. Does nothing when they are unchanged.
  void updateStats(GlobalStats newStats) {
    if (stats.value != newStats) stats.value = newStats;
  }

  final List<void Function()> _clearListeners = [];

  /// Registers [listener] to run whenever [clear] is called (logout), so
  /// per-session services can stop themselves. Registering twice is a no-op.
  void addClearListener(void Function() listener) {
    if (!_clearListeners.contains(listener)) _clearListeners.add(listener);
  }

  /// Forgets everything. Called on logout so the next user starts clean.
  void clear() {
    for (final listener in List.of(_clearListeners)) {
      listener();
    }
    if (sensors.value.isNotEmpty) sensors.value = const {};
    selectedSensorId.value = null;
    stats.value = const GlobalStats();
    for (final notifier in _perSensor.values) {
      notifier.value = null;
    }
  }
}
