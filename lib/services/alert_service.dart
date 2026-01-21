import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/constants.dart';
import 'auth_service.dart';

/// Alert Service - Centralized API integration for alert management
class AlertService {
  static const String _baseUrl = AppConstants.baseUrl;

  /// Get all alerts with optional filters
  static Future<Map<String, dynamic>> getAlerts({
    bool? activeOnly,
    String? severity,
    String? sensorId,
    int limit = 50,
  }) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final queryParams = <String, String>{};
      if (activeOnly != null) queryParams['active_only'] = activeOnly.toString();
      if (severity != null) queryParams['severity'] = severity;
      if (sensorId != null) queryParams['sensor_id'] = sensorId;
      queryParams['limit'] = limit.toString();

      final uri = Uri.parse('$_baseUrl/api/alerts').replace(queryParameters: queryParams);
      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'success': true, 'alerts': data['alerts']};
      } else {
        return {'success': false, 'error': 'Failed to load alerts'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Get alert summary for dashboard
  static Future<Map<String, dynamic>> getAlertSummary() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.get(
        Uri.parse('$_baseUrl/api/alerts/summary'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'success': true, 'summary': data['summary']};
      } else {
        return {'success': false, 'error': 'Failed to load summary'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Get unacknowledged alerts
  static Future<Map<String, dynamic>> getUnacknowledgedAlerts({int limit = 50}) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.get(
        Uri.parse('$_baseUrl/api/alerts/unacknowledged?limit=$limit'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'success': true, 'alerts': data['alerts']};
      } else {
        return {'success': false, 'error': 'Failed to load unacknowledged alerts'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Acknowledge an alert
  static Future<Map<String, dynamic>> acknowledgeAlert(String alertId) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/api/alerts/$alertId/acknowledge'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {'success': false, 'error': 'Failed to acknowledge alert'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Dismiss/resolve an alert
  static Future<Map<String, dynamic>> dismissAlert(String alertId) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/api/alerts/$alertId/dismiss'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {'success': false, 'error': 'Failed to dismiss alert'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Bulk acknowledge multiple alerts
  static Future<Map<String, dynamic>> bulkAcknowledgeAlerts(List<String> alertIds) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/api/alerts/bulk-acknowledge'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'alert_ids': alertIds.map((id) => int.parse(id)).toList()}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'success': true, 'count': data['count']};
      } else {
        return {'success': false, 'error': 'Failed to acknowledge alerts'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Get alert threshold settings
  static Future<Map<String, dynamic>> getAlertSettings() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.get(
        Uri.parse('$_baseUrl/api/alerts/settings'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'success': true, 'settings': data['settings']};
      } else {
        return {'success': false, 'error': 'Failed to load settings'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Save alert threshold settings
  static Future<Map<String, dynamic>> saveAlertSettings(Map<String, dynamic> settings) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final response = await http.post(
        Uri.parse('$_baseUrl/api/alerts/settings'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'settings': settings}),
      );

      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {'success': false, 'error': 'Failed to save settings'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Get alert settings for a specific sensor
  static Future<Map<String, dynamic>> getSensorAlertSettings(String sensorType, String sensorId) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final uri = Uri.parse('$_baseUrl/api/alerts/settings/$sensorType').replace(
        queryParameters: {'sensor_id': sensorId},
      );

      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'success': true, 'settings': data['settings']};
      } else {
        return {'success': false, 'error': 'Failed to load sensor settings'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  /// Update alert settings for a specific sensor
  static Future<Map<String, dynamic>> updateSensorAlertSettings(
    String sensorType,
    String sensorId,
    Map<String, dynamic> settings,
  ) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) {
        return {'success': false, 'error': 'Not authenticated'};
      }

      final uri = Uri.parse('$_baseUrl/api/alerts/settings/$sensorType').replace(
        queryParameters: {'sensor_id': sensorId},
      );

      final response = await http.put(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(settings),
      );

      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {'success': false, 'error': 'Failed to update sensor settings'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }
}
