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

  static Future<Map<String, dynamic>> startCalibration(String mode, {required String sensorId}) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/calibration/start?sensor_id=$sensorId'),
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

  static Future<Map<String, dynamic>> captureBuffer(int step, double bufferPh, {required String sensorId}) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/calibration/capture?sensor_id=$sensorId'),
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

  static Future<Map<String, dynamic>> finalizeCalibration({required String sensorId}) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/calibration/finalize?sensor_id=$sensorId'),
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
    String? sensorId,  // NEW: sensor_id parameter
  }) async {
    try {
      final headers = await _getHeaders();

      print('📤 Saving calibration history...');
      print('📤 URL: $baseUrl/api/calibration/history');
      print('📤 Sensor ID: $sensorId');
      print('📤 Headers: $headers');
      print('📤 Body: ${jsonEncode({
        'device_id': deviceId,
        'mode': mode,
        'temperature': temperature,
        'slope_average': slopeAverage,
        'points': points,
        'notes': notes,
        'sensor_id': sensorId,  // NEW: Include sensor_id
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
          'sensor_id': sensorId,  // NEW: Include sensor_id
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

  static Future<List<dynamic>> getCalibrationHistory({String? deviceId, String? sensorId}) async {
    try {
      final headers = await _getHeaders();
      var url = '$baseUrl/api/calibration/history';
      final queryParams = <String>[];
      if (deviceId != null) {
        queryParams.add('device_id=$deviceId');
      }
      if (sensorId != null) {
        queryParams.add('sensor_id=$sensorId');
      }
      if (queryParams.isNotEmpty) {
        url += '?${queryParams.join('&')}';
      }

      print('📡 Fetching calibration history: $url');

      final response = await http.get(
        Uri.parse(url),
        headers: headers,
      );

      print('📥 History response status: ${response.statusCode}');
      print('📥 History response body: ${response.body}');

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return [];
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        // Handle response properly - backend returns {"calibrations": [...]}
        if (data is Map && data.containsKey('calibrations')) {
          final calibrations = data['calibrations'];
          if (calibrations is List) {
            return calibrations;
          }
        }

        return [];
      }
      return [];
    } catch (e) {
      print('❌ Get calibration history error: $e');
      return [];
    }
  }

  static Future<Map<String, dynamic>?> getLastCalibration({String? deviceId, String? sensorId}) async {
    try {
      final headers = await _getHeaders();
      var url = '$baseUrl/api/calibration/history/last';
      final queryParams = <String>[];
      if (deviceId != null) {
        queryParams.add('device_id=$deviceId');
      }
      if (sensorId != null) {
        queryParams.add('sensor_id=$sensorId');
      }
      if (queryParams.isNotEmpty) {
        url += '?${queryParams.join('&')}';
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
        final data = jsonDecode(response.body);
        return data['calibration'];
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
        throw Exception('Failed to delete calibration');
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

  // ==================== SENSOR MANAGEMENT ====================

  /// Get all registered sensors
  /// Returns: List of sensor objects with sensor_id, friendly_name, etc.
  static Future<List<Map<String, dynamic>>> getAllSensors() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/api/sensors'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return [];
      }

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        // Convert LinkedMap to Map<String, dynamic>
        final data = decoded is Map ? Map<String, dynamic>.from(decoded) : decoded as Map<String, dynamic>;
        final sensorsList = data['sensors'] ?? [];
        
        // Convert each sensor from LinkedMap to Map<String, dynamic>
        return sensorsList.map<Map<String, dynamic>>((sensor) {
          if (sensor is Map) {
            return Map<String, dynamic>.from(sensor);
          }
          return sensor as Map<String, dynamic>;
        }).toList();
      }

      return [];
    } catch (e) {
      print('Get all sensors error: $e');
      return [];
    }
  }

  /// Scan hardware and detect connected sensors
  /// Returns: Map with detected_count and sensors list
  static Future<Map<String, dynamic>> scanSensors() async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/sensors/scan'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to scan sensors: ${response.statusCode}');
      }

      return jsonDecode(response.body);
    } catch (e) {
      print('Scan sensors error: $e');
      rethrow;
    }
  }

  /// Get specific sensor details
  /// Returns: Sensor object with all details
  static Future<Map<String, dynamic>?> getSensor(String sensorId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/api/sensors/$sensorId'),
        headers: headers,
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        return null;
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['sensor'] as Map<String, dynamic>?;
      }

      return null;
    } catch (e) {
      print('Get sensor error: $e');
      return null;
    }
  }

  /// Update sensor settings (batch_number, capture_timer)
  static Future<void> updateSensorSettings({
    required String sensorId,
    String? batchNumber,
    int? captureTimer,
  }) async {
    try {
      final headers = await _getHeaders();
      final body = <String, dynamic>{};
      if (batchNumber != null) {
        body['batch_number'] = batchNumber;
      }
      if (captureTimer != null) {
        body['capture_timer'] = captureTimer;
      }

      final response = await http.put(
        Uri.parse('$baseUrl/api/sensors/$sensorId/settings'),
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to update sensor settings: ${response.statusCode}');
      }
    } catch (e) {
      print('Update sensor settings error: $e');
      rethrow;
    }
  }

  /// Update sensor friendly name
  static Future<void> updateSensorName(String sensorId, String friendlyName) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/api/sensors/$sensorId/name'),
        headers: headers,
        body: jsonEncode({'friendly_name': friendlyName}),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to update sensor name: ${response.statusCode}');
      }
    } catch (e) {
      print('Update sensor name error: $e');
      rethrow;
    }
  }

  /// Get sensor device_id
  static Future<String> getSensorDeviceId(String sensorId) async {
    try {
      final sensor = await getSensor(sensorId);
      if (sensor != null) {
        return sensor['device_id']?.toString() ?? 'EPT2006';
      }
      return 'EPT2006';
    } catch (e) {
      print('Get sensor device_id error: $e');
      return 'EPT2006';
    }
  }

  /// Update sensor device_id (per-sensor)
  static Future<void> updateSensorDeviceId(String sensorId, String deviceId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/api/sensors/$sensorId/device-id'),
        headers: headers,
        body: jsonEncode({'device_id': deviceId}),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to update sensor device_id: ${response.statusCode}');
      }
    } catch (e) {
      print('Update sensor device_id error: $e');
      rethrow;
    }
  }

  /// Remap sensor to different hardware port
  static Future<void> remapSensor(String sensorId, String newPort) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/api/sensors/$sensorId/remap'),
        headers: headers,
        body: jsonEncode({'new_port': newPort}),
      );

      if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to remap sensor: ${response.statusCode}');
      }
    } catch (e) {
      print('Remap sensor error: $e');
      rethrow;
    }
  }

  /// Get sensors status (detailed status for all sensors)
  static Future<Map<String, dynamic>?> getSensorsStatus() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/api/sensors/status'),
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
      print('Get sensors status error: $e');
      return null;
    }
  }
}