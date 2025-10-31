import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class CalibrationFileService {
  static const String _fileName = 'calibrations_history.json';

  static Future<String> _getFilePath() async {
    final directory = await getApplicationDocumentsDirectory();
    final calibrationsDir = Directory('${directory.path}/calibrations');
    if (!await calibrationsDir.exists()) {
      await calibrationsDir.create(recursive: true);
    }
    return '${calibrationsDir.path}/$_fileName';
  }

  static Future<File> _getFile() async {
    final path = await _getFilePath();
    return File(path);
  }

  static Future<CalibrationHistory> loadHistory() async {
    try {
      final file = await _getFile();
      if (!await file.exists()) {
        return CalibrationHistory(calibrations: []);
      }
      final contents = await file.readAsString();
      final json = jsonDecode(contents);
      return CalibrationHistory.fromJson(json);
    } catch (e) {
      print('Error loading history: $e');
      return CalibrationHistory(calibrations: []);
    }
  }

  static Future<void> saveCalibration(CalibrationData data) async {
    try {
      final history = await loadHistory();
      history.calibrations.insert(0, data);
      await _saveHistory(history);
    } catch (e) {
      print('Error saving calibration: $e');
    }
  }

  static Future<void> _saveHistory(CalibrationHistory history) async {
    try {
      final file = await _getFile();
      final json = jsonEncode(history.toJson());
      await file.writeAsString(json);
    } catch (e) {
      print('Error writing file: $e');
    }
  }

  static Future<CalibrationData?> getLastCalibration() async {
    try {
      final history = await loadHistory();
      if (history.calibrations.isEmpty) return null;
      return history.calibrations.first;
    } catch (e) {
      print('Error getting last calibration: $e');
      return null;
    }
  }

  static Future<List<CalibrationData>> getAllCalibrations() async {
    final history = await loadHistory();
    return history.calibrations;
  }

  static Future<void> deleteCalibration(String id) async {
    try {
      final history = await loadHistory();
      history.calibrations.removeWhere((cal) => cal.id == id);
      await _saveHistory(history);
    } catch (e) {
      print('Error deleting calibration: $e');
    }
  }

  static Future<void> clearAllHistory() async {
    try {
      final file = await _getFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      print('Error clearing history: $e');
    }
  }
}

class CalibrationHistory {
  List<CalibrationData> calibrations;

  CalibrationHistory({required this.calibrations});

  factory CalibrationHistory.fromJson(Map<String, dynamic> json) {
    return CalibrationHistory(
      calibrations: (json['calibrations'] as List)
          .map((cal) => CalibrationData.fromJson(cal))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'calibrations': calibrations.map((cal) => cal.toJson()).toList(),
  };
}

class CalibrationData {
  final String id;
  final String deviceId;
  final String mode;
  final String timestamp;
  final double temperature;
  final double slopeAverage;
  final List<CalibrationPoint> points;

  CalibrationData({
    required this.id,
    required this.deviceId,
    required this.mode,
    required this.timestamp,
    required this.temperature,
    required this.slopeAverage,
    required this.points,
  });

  factory CalibrationData.fromJson(Map<String, dynamic> json) {
    return CalibrationData(
      id: json['id'],
      deviceId: json['device_id'],
      mode: json['mode'],
      timestamp: json['timestamp'],
      temperature: json['temperature'].toDouble(),
      slopeAverage: json['slope_average'].toDouble(),
      points: (json['points'] as List)
          .map((p) => CalibrationPoint.fromJson(p))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'device_id': deviceId,
    'mode': mode,
    'timestamp': timestamp,
    'temperature': temperature,
    'slope_average': slopeAverage,
    'points': points.map((p) => p.toJson()).toList(),
  };
}

class CalibrationPoint {
  final int step;
  final double bufferPh;
  final String bufferName;
  final double capturedVoltage;
  final String datetime;

  CalibrationPoint({
    required this.step,
    required this.bufferPh,
    required this.bufferName,
    required this.capturedVoltage,
    required this.datetime,
  });

  factory CalibrationPoint.fromJson(Map<String, dynamic> json) {
    return CalibrationPoint(
      step: json['step'],
      bufferPh: json['buffer_ph'].toDouble(),
      bufferName: json['buffer_name'],
      capturedVoltage: json['captured_voltage'].toDouble(),
      datetime: json['datetime'],
    );
  }

  Map<String, dynamic> toJson() => {
    'step': step,
    'buffer_ph': bufferPh,
    'buffer_name': bufferName,
    'captured_voltage': capturedVoltage,
    'datetime': datetime,
  };
}