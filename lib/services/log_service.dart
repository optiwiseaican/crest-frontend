import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/log_entry.dart';
import '../utils/app_log.dart';
import '../utils/json_parse.dart';
import 'api_client.dart';

/// Measurement logs. Network methods throw [ApiException]; show `e.userMessage`.
class LogService {
  const LogService._();

  static const String _fieldConfigKey = 'log_field_config';
  static const String _logIntervalKey = 'log_interval';

  // ---------------------------------------------------------------------------
  // Local preferences
  // ---------------------------------------------------------------------------

  static Map<String, LogFieldConfig> _defaultFieldConfig() => {
        'field1': LogFieldConfig(label: 'Product', value: ''),
        'field2': LogFieldConfig(label: 'Batch No', value: ''),
        'field3': LogFieldConfig(label: 'Sample ID', value: ''),
        'customField1': LogFieldConfig(label: '', value: ''),
        'customField2': LogFieldConfig(label: '', value: ''),
        'mode': LogFieldConfig(label: 'Mode', value: ''),
      };

  static Future<Map<String, LogFieldConfig>> loadFieldConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final configJson = prefs.getString(_fieldConfigKey);
    if (configJson == null) return _defaultFieldConfig();

    try {
      final decoded = jsonDecode(configJson);
      if (decoded is! Map) return _defaultFieldConfig();
      final config = _defaultFieldConfig();
      decoded.forEach((key, value) {
        if (value is Map) config[key.toString()] = LogFieldConfig.fromJson(asJsonMap(value));
      });
      return config;
    } catch (e) {
      AppLog.w('Stored log field config was unreadable; using defaults', e);
      return _defaultFieldConfig();
    }
  }

  static Future<void> saveFieldConfig(Map<String, LogFieldConfig> config) async {
    final prefs = await SharedPreferences.getInstance();
    final json = config.map((key, value) => MapEntry(key, value.toJson()));
    await prefs.setString(_fieldConfigKey, jsonEncode(json));
  }

  static Future<double> loadLogInterval() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_logIntervalKey) ?? 0.1;
  }

  static Future<void> saveLogInterval(double interval) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_logIntervalKey, interval);
  }

  // ---------------------------------------------------------------------------
  // Create
  // ---------------------------------------------------------------------------

  /// Records the CURRENT reading of [sensorId]. The backend takes pH and
  /// temperature from the sensor itself, so [ph] / [temperature] are ignored
  /// (kept only so existing call sites compile). A 409 means the sensor has no
  /// valid reading right now (offline, calibrating or not calibrated) or may
  /// not be used: its `detail` is the sensor's `calibration_block_reason`
  /// (probe not in service, calibration overdue, failed or missing).
  static Future<LogEntry> createLog({
    double? ph,
    double? temperature,
    String field1 = '',
    String field2 = '',
    String field3 = '',
    String customField1 = '',
    String customField2 = '',
    required String mode,
    required String sensorId,
  }) async {
    final data = asJsonMap(await ApiClient.post(
      '/api/logs',
      query: {'sensor_id': sensorId},
      body: _logBody(field1, field2, field3, customField1, customField2, mode),
    ));
    return LogEntry.fromJson(asJsonMap(data['log']));
  }

  /// Like [createLog] and also prints a receipt. The result has `log`
  /// ([LogEntry]), `printed` (bool - whether paper actually came out) and
  /// `message`.
  static Future<Map<String, dynamic>> createLogAndPrint({
    double? ph,
    double? temperature,
    String field1 = '',
    String field2 = '',
    String field3 = '',
    String customField1 = '',
    String customField2 = '',
    required String mode,
    required String sensorId,
  }) async {
    final data = asJsonMap(await ApiClient.post(
      '/api/logs/create-and-print',
      query: {'sensor_id': sensorId},
      body: _logBody(field1, field2, field3, customField1, customField2, mode),
      timeout: const Duration(seconds: 20),
    ));
    return {
      'log': LogEntry.fromJson(asJsonMap(data['log'])),
      'printed': parseBool(data['printed']),
      'message': parseString(data['message'], fallback: 'Log created'),
    };
  }

  static Map<String, dynamic> _logBody(
    String field1,
    String field2,
    String field3,
    String customField1,
    String customField2,
    String mode,
  ) =>
      {
        'field1': field1,
        'field2': field2,
        'field3': field3,
        'custom_field_1': customField1,
        'custom_field_2': customField2,
        'mode': mode,
      };

  // ---------------------------------------------------------------------------
  // Read
  // ---------------------------------------------------------------------------

  /// The on-screen (temporary) table, newest first. Malformed rows are skipped.
  static Future<List<LogEntry>> getTemporaryLogs({
    String? sensorId,
    int limit = 100,
    int offset = 0,
  }) async {
    final data = await ApiClient.getMap(
      '/api/logs/temporary',
      query: {'sensor_id': sensorId, 'limit': limit, 'offset': offset},
    );
    return parseList(data['logs'], LogEntry.fromJson, label: 'log');
  }

  /// One page of the on-screen (temporary) table: `{logs: List<LogEntry>, total: int}`.
  static Future<Map<String, dynamic>> getTemporaryLogsPage({
    String? sensorId,
    int limit = 100,
    int offset = 0,
  }) async {
    final data = await ApiClient.getMap(
      '/api/logs/temporary',
      query: {'sensor_id': sensorId, 'limit': limit, 'offset': offset},
    );
    final logs = parseList(data['logs'], LogEntry.fromJson, label: 'log');
    return {'logs': logs, 'total': parseInt(data['total'], fallback: logs.length)};
  }

  /// One page of the permanent log. Returns `{logs: List<LogEntry>, total: int}`
  /// (`total` is the page size when the backend sends no total).
  static Future<Map<String, dynamic>> getLogsPage({
    String? sensorId,
    int limit = 100,
    int offset = 0,
  }) async {
    final data = await ApiClient.getMap(
      '/api/logs/all',
      query: {'sensor_id': sensorId, 'limit': limit, 'offset': offset},
    );
    final logs = parseList(data['logs'], LogEntry.fromJson, label: 'log');
    return {'logs': logs, 'total': parseInt(data['total'], fallback: logs.length)};
  }

  /// Logs from [startDate] to [endDate], both days inclusive.
  static Future<List<LogEntry>> getLogsByDateRange(
    DateTime startDate,
    DateTime endDate, {
    String? sensorId,
  }) async {
    final data = await ApiClient.getMap(
      '/api/logs/date-range',
      query: {
        'start_date': _day(startDate),
        'end_date': _day(endDate),
        'sensor_id': sensorId,
        'limit': 10000,
      },
      timeout: const Duration(seconds: 30),
    );
    return parseList(data['logs'], LogEntry.fromJson, label: 'log');
  }

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ---------------------------------------------------------------------------
  // Delete / export
  // ---------------------------------------------------------------------------

  /// Clears the temporary table (the permanent copy is kept). Without the
  /// `delete_logs` permission only the user's own rows are cleared.
  static Future<void> clearTemporaryLogs({String? sensorId}) async {
    await ApiClient.delete('/api/logs/temporary', query: {'sensor_id': sensorId});
  }

  /// Re-hashes every permanent measurement record (needs `export_data`).
  static Future<LogVerification> verifyRecords() async => LogVerification.fromJson(
      await ApiClient.getMap('/api/logs/verify', timeout: ApiClient.exportTimeout));

  /// CSV or PDF export (needs `export_data`). Returns the file response.
  static Future<http.Response> exportLogs({
    String format = 'csv',
    String? sensorId,
    bool temporaryOnly = false,
  }) =>
      ApiClient.download(
        format == 'pdf' ? '/api/logs/export-pdf' : '/api/logs/export',
        query: {
          'sensor_id': sensorId,
          if (temporaryOnly) 'temporary': true,
          // Without this the backend wraps the CSV in a JSON object.
          if (format != 'pdf') 'format': 'csv',
        },
      );
}
