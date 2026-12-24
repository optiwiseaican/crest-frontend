import 'package:flutter/foundation.dart';

import '../utils/json_parse.dart';

/// Live state of one sensor, as sent by the backend over REST and WebSocket.
///
/// Instances are value objects: two frames with the same content compare
/// equal, which lets `DeviceStore` skip notifications for unchanged data.
@immutable
class DeviceData {
  /// `PH-001` etc. Null only for data built by older call sites.
  final String? sensorId;
  final String? friendlyName;

  /// Device / instrument id shown on reports; `--` when unknown.
  final String device;
  final String status;

  /// Display string: a number, or `CAL` / `NOT_CAL` / `ERR`. Use [phValue]
  /// when a number is needed.
  final String pH;
  final String temp;

  /// True when [temp] is the backend's 25.0 fallback, not a real measurement.
  final bool tempIsFallback;
  final String bat;
  final String voltageDisplay;
  final bool calibrationActive;
  final String? calibrationStep;

  /// Buffer expected at the current calibration step; null when there is none.
  final double? expectedBufferPh;
  final int calMode;
  final int currentBufferIndex;
  final List<double> bufferValue;
  final List<double> phCalValue;
  final List<double> phCalCoeff;
  final List<double> bufSlope;
  final double slopeTotal;
  final AdcData adc;
  final SensorsConnected sensorsConnected;
  final String dataSource;
  final bool isCalibrated;
  final String? lastCalibrationTimestamp;
  final String? connectionStatus;

  /// True when recent samples agree closely enough to capture or log.
  final bool isStable;

  /// Spread of the recent samples in mV; null when unknown.
  final double? stabilityMv;

  /// True when the reading lies outside the calibrated range (extrapolated).
  final bool phOutOfRange;

  /// True when the pH was corrected for the measured temperature.
  final bool tempCompensated;

  /// Slope (percent) of the calibration in use; null when not calibrated.
  final double? slopeAverage;

  /// `NOT_CALIBRATED`, `VALID`, `DUE_SOON`, `OVERDUE` or `FAILED`; null when
  /// the backend did not report it.
  final String? calibrationStatus;
  final String? calibrationStatusLabel;

  /// When the next calibration is due (naive local time).
  final String? calibrationDueAt;
  final int? calibrationDaysUntilDue;

  /// Why a measurement may not be recorded right now; null when it may.
  final String? calibrationBlockReason;

  /// The probe in service on this sensor (`probe_id` of the probe registry);
  /// null when none is in service or the backend did not report it.
  final String? probeId;

  /// `Active` or `Restricted` for the probe in service; null without one.
  final String? probeStatus;

  /// Why the probe in service may not be used; null when it may.
  final String? probeBlockReason;

  /// True when an authorised user can go on with the blocked (expired) probe.
  final bool probeOverridable;

  // Summary fields (system wide, repeated on each sensor by the dashboard)
  final int activeSensors;
  final int logsToday;
  final int activeAlerts;
  final String lastCalibration;

  const DeviceData({
    this.sensorId,
    this.friendlyName,
    required this.device,
    required this.status,
    required this.pH,
    required this.temp,
    this.tempIsFallback = false,
    required this.bat,
    required this.voltageDisplay,
    required this.calibrationActive,
    this.calibrationStep,
    this.expectedBufferPh,
    required this.calMode,
    required this.currentBufferIndex,
    required this.bufferValue,
    required this.phCalValue,
    required this.phCalCoeff,
    required this.bufSlope,
    required this.slopeTotal,
    required this.adc,
    required this.sensorsConnected,
    required this.dataSource,
    required this.isCalibrated,
    this.lastCalibrationTimestamp,
    this.connectionStatus,
    this.isStable = false,
    this.stabilityMv,
    this.phOutOfRange = false,
    this.tempCompensated = false,
    this.slopeAverage,
    this.calibrationStatus,
    this.calibrationStatusLabel,
    this.calibrationDueAt,
    this.calibrationDaysUntilDue,
    this.calibrationBlockReason,
    this.probeId,
    this.probeStatus,
    this.probeBlockReason,
    this.probeOverridable = false,
    this.activeSensors = 0,
    this.logsToday = 0,
    this.activeAlerts = 0,
    this.lastCalibration = 'Never',
  });

  /// Placeholder for "no data yet" - shows dashes, never made-up readings.
  factory DeviceData.empty({String? sensorId}) => DeviceData(
        sensorId: sensorId,
        device: '--',
        status: 'OFFLINE',
        pH: '--',
        temp: '--',
        bat: '--',
        voltageDisplay: '--',
        calibrationActive: false,
        calMode: 5,
        currentBufferIndex: 0,
        bufferValue: const [],
        phCalValue: const [],
        phCalCoeff: const [],
        bufSlope: const [],
        slopeTotal: 0.0,
        adc: const AdcData(ain0Samples: [], ain0Avg: 0, volt: 0.0),
        sensorsConnected: const SensorsConnected(ph: false, ec: false, doSensor: false),
        dataSource: 'none',
        isCalibrated: false,
        connectionStatus: 'offline',
      );

  factory DeviceData.fromJson(Map<String, dynamic> json) {
    final connection = parseStringOrNull(json['connection_status']);
    final sensors = json['sensors_connected'];
    return DeviceData(
      sensorId: parseStringOrNull(json['sensor_id']),
      friendlyName: parseStringOrNull(json['friendly_name']),
      device: parseStringOrNull(json['device_id']) ?? parseStringOrNull(json['device']) ?? '--',
      status: parseString(json['status'], fallback: 'INIT'),
      pH: parseString(json['pH'], fallback: '--'),
      temp: parseString(json['temp'], fallback: '--'),
      tempIsFallback: parseBool(json['temp_is_fallback']),
      bat: parseString(json['bat'], fallback: '--'),
      voltageDisplay: parseString(json['voltage_mv'], fallback: '--'),
      calibrationActive: parseBool(json['calibration_active']),
      calibrationStep: parseStringOrNull(json['calibration_step']),
      expectedBufferPh: parseDoubleOrNull(json['expected_buffer_ph']),
      calMode: parseInt(json['cal_mode'], fallback: 5),
      currentBufferIndex: parseInt(json['current_buffer_index']),
      bufferValue: parseDoubleList(json['bufferValue']),
      phCalValue: parseDoubleList(json['phCalValue']),
      phCalCoeff: parseDoubleList(json['phCalCoeff']),
      bufSlope: parseDoubleList(json['buf_slope']),
      slopeTotal: parseDouble(json['slope_total']),
      adc: AdcData.fromJson(asJsonMap(json['adc'])),
      // Per-sensor frames carry no `sensors_connected`; derive it from the
      // connection status so the sensor does not look unplugged.
      sensorsConnected: sensors is Map
          ? SensorsConnected.fromJson(asJsonMap(sensors))
          : SensorsConnected(ph: _isOnlineStatus(connection), ec: false, doSensor: false),
      dataSource: parseString(json['data_source'], fallback: 'real_sensor'),
      isCalibrated: parseBool(json['is_calibrated']),
      lastCalibrationTimestamp: parseStringOrNull(json['last_calibration_timestamp']),
      connectionStatus: connection,
      isStable: parseBool(json['is_stable']),
      stabilityMv: parseDoubleOrNull(json['stability_mv']),
      phOutOfRange: parseBool(json['ph_out_of_range']),
      tempCompensated: parseBool(json['temp_compensated']),
      slopeAverage: parseDoubleOrNull(json['slope_average']),
      calibrationStatus: _text(json['calibration_status'])?.toUpperCase(),
      calibrationStatusLabel: _text(json['calibration_status_label']),
      calibrationDueAt: _text(json['calibration_due_at']),
      calibrationDaysUntilDue: parseIntOrNull(json['calibration_days_until_due']),
      calibrationBlockReason: _text(json['calibration_block_reason']),
      probeId: _text(json['probe_id']),
      probeStatus: _text(json['probe_status']),
      probeBlockReason: _text(json['probe_block_reason']),
      probeOverridable: parseBool(json['probe_overridable']),
      activeSensors: parseInt(json['active_sensors']),
      logsToday: parseInt(json['logs_today']),
      activeAlerts: parseInt(json['active_alerts']),
      lastCalibration: parseString(json['last_calibration'], fallback: 'Never'),
    );
  }

  /// Trimmed text, or null when missing or blank.
  static String? _text(dynamic value) {
    final text = parseStringOrNull(value)?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  static bool _isOnlineStatus(String? status) => status == 'online' || status == 'connected';

  /// True when the backend reports the probe as present (whatever its
  /// calibration state).
  bool get isOnline => _isOnlineStatus(connectionStatus);

  /// True when the backend explicitly reports the probe as absent.
  bool get isOffline =>
      connectionStatus == 'offline' || connectionStatus == 'disconnected' || status == 'OFFLINE';

  /// The reading as a number, or null for `CAL`, `NOT_CAL`, `ERR`, `--` or
  /// when the sensor is offline. Never substitute 0 for null in a record.
  double? get phValue => isOffline ? null : parseDoubleOrNull(pH);

  /// The temperature as a number, or null when there is none.
  double? get tempValue => parseDoubleOrNull(temp);

  double? get voltageMv => parseDoubleOrNull(voltageDisplay);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceData &&
          sensorId == other.sensorId &&
          friendlyName == other.friendlyName &&
          device == other.device &&
          status == other.status &&
          pH == other.pH &&
          temp == other.temp &&
          tempIsFallback == other.tempIsFallback &&
          bat == other.bat &&
          voltageDisplay == other.voltageDisplay &&
          calibrationActive == other.calibrationActive &&
          calibrationStep == other.calibrationStep &&
          expectedBufferPh == other.expectedBufferPh &&
          calMode == other.calMode &&
          currentBufferIndex == other.currentBufferIndex &&
          listEquals(bufferValue, other.bufferValue) &&
          listEquals(phCalValue, other.phCalValue) &&
          listEquals(phCalCoeff, other.phCalCoeff) &&
          listEquals(bufSlope, other.bufSlope) &&
          slopeTotal == other.slopeTotal &&
          adc == other.adc &&
          sensorsConnected == other.sensorsConnected &&
          dataSource == other.dataSource &&
          isCalibrated == other.isCalibrated &&
          lastCalibrationTimestamp == other.lastCalibrationTimestamp &&
          connectionStatus == other.connectionStatus &&
          isStable == other.isStable &&
          stabilityMv == other.stabilityMv &&
          phOutOfRange == other.phOutOfRange &&
          tempCompensated == other.tempCompensated &&
          slopeAverage == other.slopeAverage &&
          calibrationStatus == other.calibrationStatus &&
          calibrationStatusLabel == other.calibrationStatusLabel &&
          calibrationDueAt == other.calibrationDueAt &&
          calibrationDaysUntilDue == other.calibrationDaysUntilDue &&
          calibrationBlockReason == other.calibrationBlockReason &&
          probeId == other.probeId &&
          probeStatus == other.probeStatus &&
          probeBlockReason == other.probeBlockReason &&
          probeOverridable == other.probeOverridable &&
          activeSensors == other.activeSensors &&
          logsToday == other.logsToday &&
          activeAlerts == other.activeAlerts &&
          lastCalibration == other.lastCalibration;

  @override
  int get hashCode => Object.hash(
        sensorId,
        device,
        status,
        pH,
        temp,
        voltageDisplay,
        calibrationActive,
        calibrationStep,
        currentBufferIndex,
        isCalibrated,
        connectionStatus,
        lastCalibrationTimestamp,
      );
}

@immutable
class AdcData {
  final List<int> ain0Samples;
  final int ain0Avg;
  final double volt;

  const AdcData({
    required this.ain0Samples,
    required this.ain0Avg,
    required this.volt,
  });

  factory AdcData.fromJson(Map<String, dynamic> json) {
    final samples = json['ain0_samples'];
    return AdcData(
      ain0Samples: samples is List ? [for (final e in samples) parseInt(e)] : const [],
      ain0Avg: parseInt(json['ain0_avg']),
      volt: parseDouble(json['volt']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdcData &&
          ain0Avg == other.ain0Avg &&
          volt == other.volt &&
          listEquals(ain0Samples, other.ain0Samples);

  @override
  int get hashCode => Object.hash(ain0Avg, volt, ain0Samples.length);
}

@immutable
class SensorsConnected {
  final bool ph;
  final bool ec;
  final bool doSensor;

  const SensorsConnected({
    required this.ph,
    required this.ec,
    required this.doSensor,
  });

  factory SensorsConnected.fromJson(Map<String, dynamic> json) => SensorsConnected(
        ph: parseBool(json['ph']),
        ec: parseBool(json['ec']),
        doSensor: parseBool(json['do']),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SensorsConnected && ph == other.ph && ec == other.ec && doSensor == other.doSensor;

  @override
  int get hashCode => Object.hash(ph, ec, doSensor);
}
