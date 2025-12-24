import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/constants.dart';
import 'auth_service.dart';

class ApiService {
  static const String baseUrl = 'http://localhost:8000';

  // Keys for SharedPreferences
  static const String _tokenKey = 'auth_token';
  static const String _userKey = 'user_data';


  static Future<Map<String, dynamic>?> getLogsByDateRange(
      String startDate,
      String endDate,
      ) async {
    try {
      final uri = Uri.parse('$baseUrl/api/logs/date-range')
          .replace(queryParameters: {
        'start_date': startDate,
        'end_date': endDate,
        'limit': '10000',
      });

      final response = await http.get(
        uri,
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        debugPrint('Failed to get logs by date range: ${response.statusCode}');
        return null;
      }
    } catch (e) {
      debugPrint('Error getting logs by date range: $e');
      return null;
    }
  }

  /// Get detailed calibration information
  static Future<Map<String, dynamic>> getCalibrationInfo() async {
    final response = await http.get(
      Uri.parse('$baseUrl/api/calibration/info'),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to get calibration info: ${response.body}');
    }
  }

  /// Get calibration status
  static Future<Map<String, dynamic>> getCalibrationStatus() async {
    final response = await http.get(
      Uri.parse('$baseUrl/api/calibration/status'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to get calibration status: ${response.body}');
    }
  }

  /// Reset/Cancel calibration
  static Future<Map<String, dynamic>> resetCalibration() async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/calibration/reset'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to reset calibration: ${response.body}');
    }
  }

  /// Cancel ongoing calibration
  static Future<Map<String, dynamic>> cancelCalibration() async {
    final token = await AuthService.getToken();

    final response = await http.post(
      Uri.parse('$baseUrl/api/calibration/cancel'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to cancel calibration: ${response.body}');
    }
  }

  /// Get stored authentication token
  static Future<String?> getToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_tokenKey);
    } catch (e) {
      print('Error getting token: $e');
      return null;
    }
  }

  /// Save authentication token
  static Future<bool> saveToken(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(_tokenKey, token);
    } catch (e) {
      print('Error saving token: $e');
      return false;
    }
  }

  /// Get headers with authentication token
  static Future<Map<String, String>> _getHeaders() async {
    final token = await AuthService.getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Handle 401 responses (token expired)
  static Future<void> _handleUnauthorized() async {
    await AuthService.logout();
    // Navigation will be handled by the app
  }

  // ==================== CALIBRATION ====================

  static Future<Map<String, dynamic>> startCalibration2(String mode) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/calibration/start'),
        headers: headers,
        body: jsonEncode({'mode': mode}),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      return jsonDecode(response.body);
    } catch (e) {
      print('Start calibration error: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> captureBuffer2(int step, double bufferPh) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/calibration/capture'),
        headers: headers,
        body: jsonEncode({
          'buffer_index': step,
          'buffer_ph': bufferPh,
        }),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      return jsonDecode(response.body);
    } catch (e) {
      print('Capture buffer error: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> finalizeCalibration2() async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/calibration/finalize'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      return jsonDecode(response.body);
    } catch (e) {
      print('Finalize calibration error: $e');
      rethrow;
    }
  }

  // ==================== CALIBRATION HISTORY ====================

  static Future<void> saveCalibrationHistory({
    required String deviceId,
    required String mode,
    required double temperature,
    required double slopeAverage,
    required List<Map<String, dynamic>> points,
    String? notes,
  }) async {
    try {
      final headers = await _getHeaders();

      print('📤 Saving calibration history...');
      print('📤 URL: $baseUrl/api/calibration/history');
      print('📤 Headers: $headers');
      print('📤 Body: ${jsonEncode({
        'device_id': deviceId,
        'mode': mode,
        'temperature': temperature,
        'slope_average': slopeAverage,
        'points': points,
        'notes': notes,
      })}');

      final response = await http.post(
        Uri.parse('$baseUrl/api/calibration/history'),
        headers: headers,
        body: jsonEncode({
          'device_id': deviceId,
          'mode': mode,
          'temperature': temperature,
          'slope_average': slopeAverage,
          'points': points,
          'notes': notes,
        }),
      );

      print('📥 Response status: ${response.statusCode}');
      print('📥 Response body: ${response.body}');

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception('Failed to save calibration history: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ Save calibration history error: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> getCalibrationHistory({
    String? deviceId,
    String? sensorId,
    int limit = 50,
  }) async {
    try {
      final headers = await _getHeaders();
      final queryParams = <String, String>{
        'limit': limit.toString(),
      };

      if (deviceId != null) {
        queryParams['device_id'] = deviceId;
      }
      if (sensorId != null) {
        queryParams['sensor_id'] = sensorId;
      }

      final uri = Uri.parse('$baseUrl/api/calibration/history').replace(
        queryParameters: queryParams,
      );

      print('📡 Fetching calibration history: $uri');

      final response = await http.get(uri, headers: headers);

      print('📥 History response status: ${response.statusCode}');
      print('📥 History response body: ${response.body}');

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return {'calibrations': []};
      }

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }

      return {'calibrations': []};
    } catch (e) {
      print('❌ Get calibration history error: $e');
      return {'calibrations': []};
    }
  }

  static Future<Map<String, dynamic>?> getLastCalibration({String? deviceId}) async {
    try {
      final headers = await _getHeaders();
      var url = '$baseUrl/api/calibration/history/last';
      if (deviceId != null) {
        url += '?device_id=$deviceId';
      }

      final response = await http.get(
        Uri.parse(url),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return null;
      }

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      print('Get last calibration error: $e');
      return null;
    }
  }

  static Future<void> deleteCalibration(int calibrationId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('$baseUrl/api/calibration/history/$calibrationId'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to delete calibration: ${response.statusCode}');
      }
    } catch (e) {
      print('Delete calibration error: $e');
      rethrow;
    }
  }

  // ==================== AUDIT LOGS ====================

  static Future<List<dynamic>> getAuditLogs({
    int? userId,
    String? action,
    int limit = 50,
  }) async {
    try {
      final headers = await _getHeaders();
      var url = '$baseUrl/api/audit/logs?limit=$limit';
      if (userId != null) url += '&user_id=$userId';
      if (action != null) url += '&action=$action';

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
        return data['logs'] ?? [];
      }
      return [];
    } catch (e) {
      print('Get audit logs error: $e');
      return [];
    }
  }

  static Future<Map<String, dynamic>?> getMyActivity({int days = 7}) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/api/audit/my-activity?days=$days'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return null;
      }

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      print('Get my activity error: $e');
      return null;
    }
  }

  // ==================== SENSOR MODE ====================

  /// Set sensor mode (dummy data or real sensor)
  /// Returns: {'message': String, 'use_dummy_data': bool, 'data_source': String}
  static Future<Map<String, dynamic>> setSensorMode(bool useDummyData) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/sensor/mode'),
        headers: headers,
        body: jsonEncode({'use_dummy_data': useDummyData}),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to set sensor mode: ${response.statusCode}');
      }

      return jsonDecode(response.body);
    } catch (e) {
      print('Set sensor mode error: $e');
      rethrow;
    }
  }

  /// Get current sensor mode
  /// Returns: {'use_dummy_data': bool, 'data_source': String}
  static Future<Map<String, dynamic>> getSensorMode() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/api/sensor/mode'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to get sensor mode: ${response.statusCode}');
      }

      return jsonDecode(response.body);
    } catch (e) {
      print('Get sensor mode error: $e');
      rethrow;
    }
  }

  // ==================== MULTI-SENSOR SUPPORT ====================

  /// Get all sensors
  static Future<Map<String, dynamic>> getSensors() async {
    final response = await http.get(
      Uri.parse('$baseUrl/api/sensors'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to load sensors');
    }
  }

  /// Scan for sensors
  static Future<Map<String, dynamic>> scanSensors() async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/sensors/scan'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to scan sensors');
    }
  }

  /// Update sensor name
  static Future<void> updateSensorName(String sensorId, String friendlyName) async {
    final response = await http.put(
      Uri.parse('$baseUrl/api/sensors/$sensorId/name'),
      headers: await _getHeaders(),
      body: json.encode({'friendly_name': friendlyName}),
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to update sensor name');
    }
  }

  /// Start calibration with sensor_id
  static Future<Map<String, dynamic>> startCalibration(String mode, String sensorId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/calibration/start?sensor_id=$sensorId'),
      headers: await _getHeaders(),
      body: json.encode({'mode': mode}),
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to start calibration');
    }
  }

  /// Capture buffer with sensor_id
  static Future<Map<String, dynamic>> captureBuffer(
      int bufferIndex,
      double bufferPh,
      String sensorId,
      ) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/calibration/capture?sensor_id=$sensorId'),
      headers: await _getHeaders(),
      body: json.encode({
        'buffer_index': bufferIndex,
        'buffer_ph': bufferPh,
      }),
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to capture buffer');
    }
  }

  /// Finalize calibration with sensor_id
  static Future<Map<String, dynamic>> finalizeCalibration(String sensorId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/calibration/finalize?sensor_id=$sensorId'),
      headers: await _getHeaders(),
    );

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to finalize calibration');
    }
  }

  // ==================== LOGS (MULTI-SENSOR) ====================

  /// Get logs with optional sensor filtering
  static Future<Map<String, dynamic>> getLogs({
    String? sensorId,
    int limit = 100,
    int offset = 0,
  }) async {
    final queryParams = <String, String>{
      'limit': limit.toString(),
      'offset': offset.toString(),
    };

    if (sensorId != null) {
      queryParams['sensor_id'] = sensorId;
    }

    final uri = Uri.parse('$baseUrl/api/logs/all').replace(
      queryParameters: queryParams,
    );

    final response = await http.get(uri, headers: await _getHeaders());

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to load logs');
    }
  }

  /// Create log with sensor_id
  static Future<Map<String, dynamic>> createLog({
    required double ph,
    required double temperature,
    required String field1,
    required String field2,
    required String field3,
    required String customField1,
    required String customField2,
    required String sensorId,
    String mode = '',
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/logs?sensor_id=$sensorId'),
      headers: await _getHeaders(),
      body: json.encode({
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

    if (response.statusCode == 200 || response.statusCode == 201) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to create log');
    }
  }

  /// Create log and print with sensor_id
  static Future<Map<String, dynamic>> createLogAndPrint({
    required double ph,
    required double temperature,
    required String field1,
    required String field2,
    required String field3,
    required String customField1,
    required String customField2,
    required String sensorId,
    String mode = '',
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/logs/create-and-print?sensor_id=$sensorId'),
      headers: await _getHeaders(),
      body: json.encode({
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

    if (response.statusCode == 200 || response.statusCode == 201) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to create and print log');
    }
  }

  /// Export logs with optional sensor filtering
  static Future<Map<String, dynamic>> exportLogs({
    bool temporary = false,
    String? sensorId,
  }) async {
    final queryParams = <String, String>{
      'temporary': temporary.toString(),
    };

    if (sensorId != null) {
      queryParams['sensor_id'] = sensorId;
    }

    final uri = Uri.parse('$baseUrl/api/logs/export').replace(
      queryParameters: queryParams,
    );

    final response = await http.get(uri, headers: await _getHeaders());

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to export logs');
    }
  }

  /// Clear temporary logs with optional sensor filtering
  static Future<Map<String, dynamic>> clearTemporaryLogs({
    String? sensorId,
  }) async {
    final queryParams = <String, String>{};

    if (sensorId != null) {
      queryParams['sensor_id'] = sensorId;
    }

    final uri = Uri.parse('$baseUrl/api/logs/temporary').replace(
      queryParameters: queryParams,
    );

    final response = await http.delete(uri, headers: await _getHeaders());

    if (response.statusCode == 200) {
      return json.decode(response.body);
    } else {
      throw Exception('Failed to clear temporary logs');
    }
  }

  // ==================== DEVICE ID ====================

  /// Update device ID
  static Future<Map<String, dynamic>> updateDeviceId(String deviceId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/api/devices/device-id'),
        headers: headers,
        body: jsonEncode({'device_id': deviceId}),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to update device ID: ${response.statusCode}');
      }

      return jsonDecode(response.body);
    } catch (e) {
      print('Update device ID error: $e');
      rethrow;
    }
  }

  /// Get current device ID
  static Future<String> getDeviceId() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/api/devices/device-id'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return 'EPT2006'; // Default fallback
      }

      if (response.statusCode != 200) {
        return 'EPT2006'; // Default fallback
      }

      final data = jsonDecode(response.body);
      return data['device_id'] ?? 'EPT2006';
    } catch (e) {
      print('Get device ID error: $e');
      return 'EPT2006'; // Default fallback
    }
  }
}