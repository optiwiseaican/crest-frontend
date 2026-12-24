import 'package:http/http.dart' as http;

import '../utils/json_parse.dart';
import 'api_client.dart';

/// Sensors, calibration and audit endpoints.
///
/// Every method throws [ApiException] on failure; show `e.userMessage`.
class ApiService {
  const ApiService._();

  // ==================== STATUS ====================

  /// System status: global counters plus a `sensors` map (same shape as a
  /// WebSocket frame).
  static Future<Map<String, dynamic>> getSystemStatus() => ApiClient.getMap('/api/status');

  // ==================== CALIBRATION ====================

  /// Buffer sets and calibration-in-progress state for a sensor.
  static Future<Map<String, dynamic>> getCalibrationStatus({String? sensorId}) =>
      ApiClient.getMap('/api/calibration/status', query: {'sensor_id': sensorId});

  /// Saves the buffer set of a sensor. A controlled change: [reason] is
  /// mandatory on the backend (10-500 characters). [mode] is `3_point` or `5_point`;
  /// the backend validates range and ordering and answers 400 with the reason.
  static Future<Map<String, dynamic>> updateCalibrationBuffers({
    required String sensorId,
    required String mode,
    required List<double> buffers,
    String? reason,
  }) async =>
      asJsonMap(await ApiClient.post(
        '/api/calibration/buffers',
        query: {'sensor_id': sensorId},
        body: {'mode': mode, 'buffers': buffers},
        reason: reason,
      ));

  /// 409 when another sensor is being calibrated.
  static Future<Map<String, dynamic>> startCalibration(String mode, {required String sensorId}) async =>
      asJsonMap(await ApiClient.post(
        '/api/calibration/start',
        query: {'sensor_id': sensorId},
        body: {'mode': mode},
      ));

  /// Captures the buffer at [step] (0-based). 409 when the reading is not
  /// stable yet - ask the user to wait and try again.
  static Future<Map<String, dynamic>> captureBuffer(
    int step, {
    required String sensorId,
  }) async =>
      asJsonMap(await ApiClient.post(
        '/api/calibration/capture',
        query: {'sensor_id': sensorId},
        body: {'buffer_index': step},
        timeout: const Duration(seconds: 20),
      ));

  /// Computes and stores the calibration. 400 with the reason when it cannot
  /// be completed - the calibration stays active so the user can retry or
  /// cancel. The result has `accepted`, `result` (PASS / FAIL),
  /// `failure_reasons`, `calibration_id`, `slope_average`, `offset_mv`,
  /// `max_deviation_ph`, `next_due_at`, `acceptance` and `points`. A FAIL is
  /// stored but not applied to the sensor.
  static Future<Map<String, dynamic>> finalizeCalibration({required String sensorId}) async =>
      asJsonMap(await ApiClient.post(
        '/api/calibration/finalize',
        query: {'sensor_id': sensorId},
        timeout: const Duration(seconds: 20),
      ));

  /// Abandons the calibration in progress on [sensorId].
  static Future<Map<String, dynamic>> cancelCalibration(String sensorId) async =>
      asJsonMap(await ApiClient.post('/api/calibration/cancel', query: {'sensor_id': sensorId}));

  /// Prints a stored calibration on the thermal printer. Returns the backend
  /// answer; check `printed` to know whether paper actually came out.
  static Future<Map<String, dynamic>> printCalibration(String calibrationId) async =>
      asJsonMap(await ApiClient.post(
        '/api/calibration/print',
        body: {'calibration_id': calibrationId},
        timeout: const Duration(seconds: 20),
      ));

  // ==================== CALIBRATION HISTORY ====================

  static Future<List<dynamic>> getCalibrationHistory({String? deviceId, String? sensorId}) async {
    final data = await ApiClient.getMap(
      '/api/calibration/history',
      query: {'device_id': deviceId, 'sensor_id': sensorId},
    );
    return asJsonList(data['calibrations']);
  }

  /// Null when the sensor has never been calibrated.
  static Future<Map<String, dynamic>?> getLastCalibration({String? deviceId, String? sensorId}) async {
    final data = await ApiClient.getMap(
      '/api/calibration/history/last',
      query: {'device_id': deviceId, 'sensor_id': sensorId},
    );
    final calibration = data['calibration'];
    return calibration is Map ? asJsonMap(calibration) : null;
  }

  /// One stored calibration by its `CAL-...` id (or numeric row id), with
  /// points, verdict, acceptance profile and review stage. 404 when unknown.
  static Future<Map<String, dynamic>> getCalibration(String calibrationId) async {
    final data = await ApiClient.getMap(
        '/api/calibration/history/${Uri.encodeComponent(calibrationId)}');
    return asJsonMap(data['calibration']);
  }

  /// Takes a calibration out of use; the record stays (records are permanent
  /// and cannot be deleted). Needs `delete_logs`, a reason of 10-500
  /// characters and a recent password confirmation - call it through
  /// `Reauth.run`. 409 when it is already invalidated.
  static Future<Map<String, dynamic>> invalidateCalibration(
    String calibrationId,
    String reason,
  ) async =>
      asJsonMap(await ApiClient.post(
        '/api/calibration/history/${Uri.encodeComponent(calibrationId)}/invalidate',
        body: {'reason': reason.trim()},
      ));

  // ==================== CALIBRATION COMPLIANCE ====================

  /// Whether each sensor is calibrated, due soon, overdue or failed:
  /// `{sensors: [{sensor_id, status, label, message, due_at, ...}]}`.
  static Future<Map<String, dynamic>> getCalibrationDueStatus({String? sensorId}) =>
      ApiClient.getMap('/api/calibration/due-status', query: {'sensor_id': sensorId});

  /// The acceptance limits and recalibration frequency: `{settings, limits}`.
  static Future<Map<String, dynamic>> getCalibrationAcceptance() =>
      ApiClient.getMap('/api/calibration/acceptance');

  /// Changes acceptance values (needs `configure_device`). Send only the keys
  /// that changed; [reason] is mandatory (10-500 characters). Applies to
  /// future calibrations only. Returns the settings now in force.
  static Future<Map<String, dynamic>> updateCalibrationAcceptance({
    required String reason,
    required Map<String, dynamic> settings,
  }) async {
    final data = asJsonMap(await ApiClient.put('/api/calibration/acceptance', body: {
      'reason': reason.trim(),
      'settings': settings,
    }));
    return asJsonMap(data['settings']);
  }

  // ==================== ELECTRONIC SIGNATURES ====================

  /// Workflow stage, signatures and what the caller may sign next.
  static Future<Map<String, dynamic>> getSignatures({
    required String recordType,
    required String recordId,
    String? versionId,
  }) =>
      ApiClient.getMap('/api/signatures', query: {
        'record_type': recordType,
        'record_id': recordId,
        'version_id': versionId,
      });

  /// `{meanings: [{key, label, permission, remarks_required}], record_types}`.
  static Future<Map<String, dynamic>> getSignatureMeanings() =>
      ApiClient.getMap('/api/signatures/meanings');

  /// Applies an electronic signature. The signer types their own user name
  /// and password again. Returns the record's new signature status; refusals
  /// are 400 / 403 / 404 / 409 with a message to show.
  static Future<Map<String, dynamic>> signRecord({
    required String recordType,
    required String recordId,
    String? versionId,
    required String meaning,
    required String username,
    required String password,
    String? remarks,
  }) async =>
      asJsonMap(await ApiClient.post('/api/signatures', body: {
        'record_type': recordType,
        'record_id': recordId,
        if (versionId != null && versionId.isNotEmpty) 'version_id': versionId,
        'meaning': meaning,
        'username': username.trim(),
        'password': password,
        if (remarks != null && remarks.trim().isNotEmpty) 'remarks': remarks.trim(),
      }));

  /// `format` is `csv` or `pdf`. Returns the file response (`bodyBytes`).
  static Future<http.Response> exportCalibrationHistory({
    String format = 'csv',
    String? sensorId,
  }) =>
      ApiClient.download(
        format == 'pdf' ? '/api/calibration/history/export-pdf' : '/api/calibration/history/export',
        // Without `format=csv` the backend wraps the CSV in a JSON object.
        query: {'sensor_id': sensorId, if (format != 'pdf') 'format': 'csv'},
      );

  // ==================== AUDIT ====================

  /// The logged-in user's own activity: `{logs|activities, total, ...}`.
  static Future<Map<String, dynamic>> getMyActivity({
    int days = 7,
    int? limit,
    int? offset,
  }) =>
      ApiClient.getMap(
        '/api/audit/my-activity',
        query: {'days': days, 'limit': limit, 'offset': offset},
      );

  /// Everyone's activity (needs `manage_users`): `{logs, total, ...}`.
  /// [filters] are the audit query parameters (`user_id`, `action`, `module`,
  /// `result`, `date_from`, `date_to`, `search`, `days`); null values are dropped.
  static Future<Map<String, dynamic>> getAllActivity({
    int limit = 50,
    int offset = 0,
    String? sort,
    Map<String, dynamic> filters = const {},
  }) =>
      ApiClient.getMap('/api/audit/all',
          query: {...filters, 'sort': sort, 'limit': limit, 'offset': offset});

  /// Values present in the trail, for the filter lists:
  /// `{modules, categories, results, actions, roles, sensors, probes, users}`.
  static Future<Map<String, dynamic>> getAuditFilters() => ApiClient.getMap('/api/audit/filters');

  /// Checks every record against the hash chain (needs `manage_users`):
  /// `{valid, verified_records, failed_record_id, failed_sequence, reason, checked_at}`.
  static Future<Map<String, dynamic>> verifyAudit() =>
      ApiClient.getMap('/api/audit/verify', timeout: ApiClient.exportTimeout);

  /// One audit trail file from an export [path] such as `/api/audit/export`
  /// (exports need `export_data`, printing needs `print_reports`). [filters]
  /// are the same query parameters as [getAllActivity], so the file matches
  /// what is on screen; [ids] narrows it to the selected records.
  static Future<http.Response> exportAudit({
    String path = '/api/audit/export',
    Map<String, dynamic> filters = const {},
    Iterable<int> ids = const [],
  }) =>
      ApiClient.download(path, query: {...filters, 'ids': ids.isEmpty ? null : ids.join(',')});

  // ==================== SENSORS ====================

  static Future<List<Map<String, dynamic>>> getAllSensors() async {
    final data = await ApiClient.getMap('/api/sensors');
    return [for (final s in asJsonList(data['sensors'])) if (s is Map) asJsonMap(s)];
  }

  /// Null when the backend answers without a sensor object.
  static Future<Map<String, dynamic>?> getSensor(String sensorId) async {
    final data = await ApiClient.getMap('/api/sensors/${Uri.encodeComponent(sensorId)}');
    final sensor = data['sensor'];
    return sensor is Map ? asJsonMap(sensor) : null;
  }

  /// The three sensor updates below are controlled changes: the backend
  /// answers 400 (`X-Reason: CHANGE_REASON_REQUIRED`) without a [reason].
  static Future<void> updateSensorSettings({
    required String sensorId,
    String? batchNumber,
    int? captureTimer,
    String? reason,
  }) async {
    await ApiClient.put(
      '/api/sensors/${Uri.encodeComponent(sensorId)}/settings',
      body: {
        if (batchNumber != null) 'batch_number': batchNumber,
        if (captureTimer != null) 'capture_timer': captureTimer,
      },
      reason: reason,
    );
  }

  static Future<void> updateSensorName(String sensorId, String friendlyName,
      {String? reason}) async {
    await ApiClient.put(
      '/api/sensors/${Uri.encodeComponent(sensorId)}/name',
      body: {'friendly_name': friendlyName},
      reason: reason,
    );
  }

  /// The device id stored for a sensor, or null when it has none / cannot be
  /// read. Never returns a placeholder id.
  static Future<String?> getSensorDeviceId(String sensorId) async {
    final sensor = await getSensor(sensorId);
    return parseStringOrNull(sensor?['device_id']);
  }

  static Future<void> updateSensorDeviceId(String sensorId, String deviceId,
      {String? reason}) async {
    await ApiClient.put(
      '/api/sensors/${Uri.encodeComponent(sensorId)}/device-id',
      body: {'device_id': deviceId},
      reason: reason,
    );
  }
}
