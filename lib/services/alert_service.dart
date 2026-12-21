import '../utils/json_parse.dart';
import 'api_client.dart';

/// Alerts and alert thresholds.
///
/// Methods return `{'success': true, ...}` on success (so existing screens
/// keep working) and throw [ApiException] on failure; show `e.userMessage`.
class AlertService {
  const AlertService._();

  /// `{success, alerts: List}`. Needs `view_alert_history`.
  static Future<Map<String, dynamic>> getAlerts({
    bool? activeOnly,
    String? severity,
    String? sensorId,
    int limit = 50,
  }) async {
    final data = await ApiClient.getMap('/api/alerts', query: {
      'active_only': activeOnly,
      'severity': severity,
      'sensor_id': sensorId,
      'limit': limit,
    });
    return {'success': true, 'alerts': asJsonList(data['alerts'])};
  }

  /// `{success, summary: Map}`.
  static Future<Map<String, dynamic>> getAlertSummary() async {
    final data = await ApiClient.getMap('/api/alerts/summary');
    return {'success': true, 'summary': data['summary']};
  }

  /// Needs `acknowledge_alerts`.
  static Future<Map<String, dynamic>> acknowledgeAlert(String alertId) async {
    await ApiClient.post('/api/alerts/${Uri.encodeComponent(alertId)}/acknowledge');
    return {'success': true};
  }

  /// Needs `acknowledge_alerts`.
  static Future<Map<String, dynamic>> dismissAlert(String alertId) async {
    await ApiClient.post('/api/alerts/${Uri.encodeComponent(alertId)}/dismiss');
    return {'success': true};
  }

  /// `{success, count}`. Ids that are not numbers are ignored.
  static Future<Map<String, dynamic>> bulkAcknowledgeAlerts(List<String> alertIds) async {
    final ids = [for (final id in alertIds) if (int.tryParse(id) != null) int.parse(id)];
    final data = asJsonMap(
      await ApiClient.post('/api/alerts/bulk-acknowledge', body: {'alert_ids': ids}),
    );
    return {'success': true, 'count': parseInt(data['count'])};
  }

  /// Thresholds for one sensor: `{success, settings: Map?}`. `settings` is
  /// null when the sensor has none of its own (a 404 from the backend), in
  /// which case the global thresholds apply.
  ///
  /// [sensorId] must be a real sensor id such as `PH-001`.
  static Future<Map<String, dynamic>> getSensorAlertSettings(String sensorType, String sensorId) async {
    try {
      final data = await ApiClient.getMap(
        '/api/alerts/settings/${Uri.encodeComponent(sensorType)}',
        query: {'sensor_id': sensorId},
      );
      return {'success': true, 'settings': data['settings']};
    } on ApiException catch (e) {
      if (e.isNotFound) return {'success': true, 'settings': null};
      rethrow;
    }
  }

  /// Saves thresholds for one sensor (needs `configure_alerts`). The backend
  /// validates mode and min < max and answers 400/422 with the reason.
  /// A controlled change: [reason] is mandatory on the backend. With a null
  /// [sensorId] the thresholds of the whole sensor type are saved.
  static Future<Map<String, dynamic>> updateSensorAlertSettings(
    String sensorType,
    String? sensorId,
    Map<String, dynamic> settings, {
    String? reason,
  }) async {
    await ApiClient.put(
      '/api/alerts/settings/${Uri.encodeComponent(sensorType)}',
      query: {'sensor_id': sensorId},
      body: settings,
      reason: reason,
    );
    return {'success': true};
  }
}
