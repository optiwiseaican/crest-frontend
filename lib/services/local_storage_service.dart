import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Service for persisting calibration data and device state locally
class LocalStorageService {
  static const String _keyCalibrationData = 'calibration_data';
  static const String _keyDeviceData = 'device_data';
  static const String _keyCalibrationHistory = 'calibration_history';
  static const String _keyLastSync = 'last_sync_timestamp';

  static LocalStorageService? _instance;
  static SharedPreferences? _prefs;

  LocalStorageService._();

  /// Get singleton instance
  static Future<LocalStorageService> getInstance() async {
    if (_instance == null) {
      _instance = LocalStorageService._();
      _prefs = await SharedPreferences.getInstance();
    }
    return _instance!;
  }

  // ==================== Calibration Data ====================

  /// Save current calibration data
  Future<bool> saveCalibrationData(CalibrationData data) async {
    try {
      final jsonString = jsonEncode(data.toJson());
      await _prefs!.setString(_keyCalibrationData, jsonString);

      // Also save to history
      await _addToCalibrationHistory(data);

      return true;
    } catch (e) {
      print('Error saving calibration data: $e');
      return false;
    }
  }

  /// Get current calibration data
  CalibrationData? getCalibrationData() {
    try {
      final jsonString = _prefs!.getString(_keyCalibrationData);
      if (jsonString == null) return null;

      final json = jsonDecode(jsonString);
      return CalibrationData.fromJson(json);
    } catch (e) {
      print('Error loading calibration data: $e');
      return null;
    }
  }

  /// Clear calibration data
  Future<bool> clearCalibrationData() async {
    return await _prefs!.remove(_keyCalibrationData);
  }

  // ==================== Calibration History ====================

  /// Add calibration to history (keeps last 10)
  Future<void> _addToCalibrationHistory(CalibrationData data) async {
    try {
      final history = getCalibrationHistory();

      // Add new entry with timestamp
      history.insert(0, {
        'data': data.toJson(),
        'timestamp': DateTime.now().toIso8601String(),
      });

      // Keep only last 10 calibrations
      if (history.length > 10) {
        history.removeRange(10, history.length);
      }

      await _prefs!.setString(_keyCalibrationHistory, jsonEncode(history));
    } catch (e) {
      print('Error saving calibration history: $e');
    }
  }

  /// Get calibration history
  List<Map<String, dynamic>> getCalibrationHistory() {
    try {
      final jsonString = _prefs!.getString(_keyCalibrationHistory);
      if (jsonString == null) return [];

      final List<dynamic> history = jsonDecode(jsonString);
      return history.cast<Map<String, dynamic>>();
    } catch (e) {
      print('Error loading calibration history: $e');
      return [];
    }
  }

  /// Clear calibration history
  Future<bool> clearCalibrationHistory() async {
    return await _prefs!.remove(_keyCalibrationHistory);
  }

  // ==================== Device Data ====================

  /// Save device data (sensor readings, battery, etc.)
  Future<bool> saveDeviceData(Map<String, dynamic> data) async {
    try {
      final jsonString = jsonEncode(data);
      await _prefs!.setString(_keyDeviceData, jsonString);
      await _updateLastSyncTimestamp();
      return true;
    } catch (e) {
      print('Error saving device data: $e');
      return false;
    }
  }

  /// Get device data
  Map<String, dynamic>? getDeviceData() {
    try {
      final jsonString = _prefs!.getString(_keyDeviceData);
      if (jsonString == null) return null;

      return jsonDecode(jsonString);
    } catch (e) {
      print('Error loading device data: $e');
      return null;
    }
  }

  // ==================== Settings & Preferences ====================

  /// Save user preference
  Future<bool> savePreference(String key, dynamic value) async {
    try {
      if (value is String) {
        return await _prefs!.setString(key, value);
      } else if (value is int) {
        return await _prefs!.setInt(key, value);
      } else if (value is double) {
        return await _prefs!.setDouble(key, value);
      } else if (value is bool) {
        return await _prefs!.setBool(key, value);
      } else {
        return await _prefs!.setString(key, jsonEncode(value));
      }
    } catch (e) {
      print('Error saving preference: $e');
      return false;
    }
  }

  /// Get user preference
  T? getPreference<T>(String key) {
    try {
      return _prefs!.get(key) as T?;
    } catch (e) {
      print('Error loading preference: $e');
      return null;
    }
  }

  // ==================== Sync Status ====================

  /// Update last sync timestamp
  Future<void> _updateLastSyncTimestamp() async {
    await _prefs!.setString(_keyLastSync, DateTime.now().toIso8601String());
  }

  /// Get last sync timestamp
  DateTime? getLastSyncTimestamp() {
    try {
      final timestamp = _prefs!.getString(_keyLastSync);
      if (timestamp == null) return null;
      return DateTime.parse(timestamp);
    } catch (e) {
      return null;
    }
  }

  // ==================== Utility ====================

  /// Clear all stored data
  Future<bool> clearAllData() async {
    return await _prefs!.clear();
  }

  /// Get all keys
  Set<String> getAllKeys() {
    return _prefs!.getKeys();
  }
}

// ==================== Data Models ====================

class CalibrationData {
  final String mode; // "5_point" or "3_point"
  final List<CalibrationPoint> points;
  final List<double> coefficients;
  final List<double> slopes;
  final double slopeAverage;
  final String deviceId;
  final DateTime timestamp;

  CalibrationData({
    required this.mode,
    required this.points,
    required this.coefficients,
    required this.slopes,
    required this.slopeAverage,
    required this.deviceId,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'points': points.map((p) => p.toJson()).toList(),
    'coefficients': coefficients,
    'slopes': slopes,
    'slope_average': slopeAverage,
    'device_id': deviceId,
    'timestamp': timestamp.toIso8601String(),
  };

  factory CalibrationData.fromJson(Map<String, dynamic> json) => CalibrationData(
    mode: json['mode'],
    points: (json['points'] as List)
        .map((p) => CalibrationPoint.fromJson(p))
        .toList(),
    coefficients: (json['coefficients'] as List).cast<double>(),
    slopes: (json['slopes'] as List).cast<double>(),
    slopeAverage: json['slope_average'],
    deviceId: json['device_id'],
    timestamp: DateTime.parse(json['timestamp']),
  );
}

class CalibrationPoint {
  final int index;
  final double bufferPh;
  final double capturedVoltage;
  final String dateTime;

  CalibrationPoint({
    required this.index,
    required this.bufferPh,
    required this.capturedVoltage,
    required this.dateTime,
  });

  Map<String, dynamic> toJson() => {
    'index': index,
    'buffer_ph': bufferPh,
    'captured_voltage': capturedVoltage,
    'date_time': dateTime,
  };

  factory CalibrationPoint.fromJson(Map<String, dynamic> json) =>
      CalibrationPoint(
        index: json['index'],
        bufferPh: json['buffer_ph'],
        capturedVoltage: json['captured_voltage'],
        dateTime: json['date_time'],
      );
}