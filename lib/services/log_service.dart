import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../config/constants.dart';
import '../models/log_entry.dart';
import 'api_service.dart';
import 'auth_service.dart';

class LogService {
  static const String _fieldConfigKey = 'log_field_config';
  static const String _logIntervalKey = 'log_interval';

  static Future<List<LogEntry>> getLogsByDateRange(
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      // Format dates for API (YYYY-MM-DD)
      final startDateStr =
          '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}';
      final endDateStr =
          '${endDate.year}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}';

      debugPrint('📅 Fetching logs from API: $startDateStr to $endDateStr');

      // Call backend API
      final response = await ApiService.getLogsByDateRange(
        startDateStr,
        endDateStr,
      );

      if (response == null || response['logs'] == null) {
        debugPrint('❌ No logs data in response');
        return [];
      }

      final logsData = response['logs'] as List;
      debugPrint('✅ Received ${logsData.length} logs from API');

      final logs = logsData.map((json) => LogEntry.fromJson(json)).toList();

      return logs;
    } catch (e) {
      debugPrint('❌ Error loading logs by date range: $e');
      return [];
    }
  }

  static Future<Map<String, LogFieldConfig>> loadFieldConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final configJson = prefs.getString(_fieldConfigKey);

    if (configJson == null) {
      return {
        'field1': LogFieldConfig(label: 'Product', value: ''),
        'field2': LogFieldConfig(label: 'Batch No', value: ''),
        'field3': LogFieldConfig(label: 'Batch No', value: ''),
        'customField1': LogFieldConfig(label: '', value: ''),
        'customField2': LogFieldConfig(label: '', value: ''),
        'mode': LogFieldConfig(label: 'Mode', value: ''),
      };
    }

    final Map<String, dynamic> json = jsonDecode(configJson);
    return json.map(
      (key, value) => MapEntry(key, LogFieldConfig.fromJson(value)),
    );
  }

  static Future<void> saveFieldConfig(
    Map<String, LogFieldConfig> config,
  ) async {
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

  static Future<Map<String, String>> _getHeaders() async {
    final token = await AuthService.getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<void> _handleUnauthorized() async {
    await AuthService.logout();
  }

  static Future<LogEntry> createLog({
    required double ph,
    required double temperature,
    required String field1,
    required String field2,
    required String field3,
    required String customField1,
    required String customField2,
    required String mode,
    required String sensorId,  // NEW: Required sensor_id
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/logs?sensor_id=$sensorId'),  // NEW: Add sensor_id query param
        headers: headers,
        body: jsonEncode({
          'ph': ph,
          'temperature': temperature,
          'field1': field1,
          'field2': field2,
          'field3': field3,
          'custom_field_1': customField1,
          'custom_field_2': customField2,
          'mode': mode,
        }),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception('Failed to create log: ${response.statusCode}');
      }

      final data = jsonDecode(response.body);
      return LogEntry.fromJson(data['log']);
    } catch (e) {
      print('Create log error: $e');
      rethrow;
    }
  }

  // frontend/lib/services/log_service.dart
// Add this new method to LogService class

  static Future<Map<String, dynamic>> createLogAndPrint({
    required double ph,
    required double temperature,
    required String field1,
    required String field2,
    required String field3,
    required String customField1,
    required String customField2,
    required String mode,
    required String sensorId,  // NEW: Required sensor_id
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/logs/create-and-print?sensor_id=$sensorId'),  // NEW: Add sensor_id query param
        headers: headers,
        body: jsonEncode({
          'ph': ph,
          'temperature': temperature,
          'field1': field1,
          'field2': field2,
          'field3': field3,
          'custom_field_1': customField1,
          'custom_field_2': customField2,
          'mode': mode,
        }),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception('Failed to create and print log: ${response.statusCode}');
      }

      final data = jsonDecode(response.body);
      return {
        'log': LogEntry.fromJson(data['log']),
        'printed': data['printed'] ?? false,
        'message': data['message'] ?? 'Log created',
      };
    } catch (e) {
      print('Create and print log error: $e');
      rethrow;
    }
  }

  static Future<List<LogEntry>> getTemporaryLogs({String? sensorId}) async {
    try {
      final headers = await _getHeaders();
      var url = '${AppConstants.baseUrl}/api/logs/temporary';
      if (sensorId != null) {
        url += '?sensor_id=$sensorId';
      }
      final response = await http.get(
        Uri.parse(url),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return [];
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['logs'] as List)
            .map((log) => LogEntry.fromJson(log))
            .toList();
      }
      return [];
    } catch (e) {
      print('Get temporary logs error: $e');
      return [];
    }
  }

  static Future<List<LogEntry>> getAllLogs({
    int limit = 100,
    int offset = 0,
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse(
          '${AppConstants.baseUrl}/api/logs/all?limit=$limit&offset=$offset',
        ),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return [];
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['logs'] as List)
            .map((log) => LogEntry.fromJson(log))
            .toList();
      }
      return [];
    } catch (e) {
      print('Get all logs error: $e');
      return [];
    }
  }

  static Future<void> clearTemporaryLogs() async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('${AppConstants.baseUrl}/api/logs/temporary'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to clear logs: ${response.statusCode}');
      }
    } catch (e) {
      print('Clear temporary logs error: $e');
      rethrow;
    }
  }

  static Future<String> exportLogsAsCsv({bool temporaryOnly = false}) async {
    try {
      final headers = await _getHeaders();
      final url = temporaryOnly
          ? '${AppConstants.baseUrl}/api/logs/export?temporary=true'
          : '${AppConstants.baseUrl}/api/logs/export';

      final response = await http.get(Uri.parse(url), headers: headers);

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode == 200) {
        return response.body;
      }
      throw Exception('Failed to export logs: ${response.statusCode}');
    } catch (e) {
      print('Export logs error: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> getLogStats() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/logs/stats'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return {};
      }

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {};
    } catch (e) {
      print('Get log stats error: $e');
      return {};
    }
  }
}
