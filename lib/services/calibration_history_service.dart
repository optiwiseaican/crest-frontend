import '../models/calibration_data.dart';
import '../utils/json_parse.dart';
import 'api_service.dart';

export '../models/calibration_data.dart';

/// Stored calibrations. Methods throw [ApiException]; show `e.userMessage`.
class CalibrationHistoryService {
  const CalibrationHistoryService._();

  /// Calibrations of a sensor, newest first. A malformed entry is skipped
  /// instead of emptying the list.
  static Future<List<CalibrationData>> getAllCalibrations({String? sensorId}) async {
    final history = await ApiService.getCalibrationHistory(sensorId: sensorId);
    return parseList(history, CalibrationData.fromJson, label: 'calibration');
  }

  /// The most recent calibration of a sensor, or null when there is none.
  static Future<CalibrationData?> getLastCalibration({String? sensorId}) async {
    final last = await ApiService.getLastCalibration(sensorId: sensorId);
    return last == null ? null : CalibrationData.fromJson(last);
  }

  /// One record, read fresh. Throws [ApiException] (404 when unknown).
  static Future<CalibrationData> getCalibration(String calibrationId) async =>
      CalibrationData.fromJson(await ApiService.getCalibration(calibrationId));

  /// Takes a record out of use (records are never deleted). Call through
  /// `Reauth.run`: the backend asks for a recent password confirmation.
  static Future<void> invalidateCalibration(String calibrationId, String reason) async {
    await ApiService.invalidateCalibration(calibrationId, reason);
  }
}
