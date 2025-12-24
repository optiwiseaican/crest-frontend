// import '../models/calibration_row.dart';
// import 'api_service.dart';
//
// class CalibrationHistoryService {
//   /// Get all calibrations from history
//   static Future<List<CalibrationData>> getAllCalibrations() async {
//     try {
//       print('🔍 CalibrationHistoryService: Getting all calibrations...');
//
//       // ApiService.getCalibrationHistory() returns List<dynamic>
//       final historyList = await ApiService.getCalibrationHistory();
//
//       print('✅ Received ${historyList.length} calibrations');
//
//       // Convert each item to CalibrationData
//       return historyList.map((item) {
//         try {
//           return CalibrationData.fromJson(item);
//         } catch (e) {
//           print('❌ Error parsing calibration: $e');
//           print('❌ Item data: $item');
//           rethrow;
//         }
//       }).toList();
//
//     } catch (e, stackTrace) {
//       print('❌ Error in getAllCalibrations: $e');
//       print('❌ Stack trace: $stackTrace');
//       return [];
//     }
//   }
//
//   /// Get the most recent calibration
//   static Future<CalibrationData?> getLastCalibration() async {
//     try {
//       print('🔍 CalibrationHistoryService: Getting last calibration...');
//
//       final lastCalData = await ApiService.getLastCalibration();
//
//       if (lastCalData == null) {
//         print('ℹ️ No last calibration found');
//         return null;
//       }
//
//       print('✅ Last calibration received');
//       return CalibrationData.fromJson(lastCalData);
//
//     } catch (e, stackTrace) {
//       print('❌ Error in getLastCalibration: $e');
//       print('❌ Stack trace: $stackTrace');
//       return null;
//     }
//   }
//
//   /// Save a new calibration to history
//   static Future<bool> saveCalibration({
//     required String deviceId,
//     required String mode,
//     required double temperature,
//     required double slopeAverage,
//     required List<CalibrationRow> points,
//     String? notes,
//   }) async {
//     try {
//       print('💾 Saving calibration to history...');
//
//       // Convert CalibrationRow objects to Map
//       final pointsData = points.map((row) => {
//         'step': row.index,
//         'buffer_ph': row.bufferPh,
//         'buffer_name': 'pH ${row.bufferPh}',
//         'captured_voltage': row.capturedVoltage ?? 0.0,
//         'datetime': row.dateTime ?? DateTime.now().toIso8601String(),
//       }).toList();
//
//       await ApiService.saveCalibrationHistory(
//         deviceId: deviceId,
//         mode: mode,
//         temperature: temperature,
//         slopeAverage: slopeAverage,
//         points: pointsData,
//         notes: notes,
//       );
//
//       print('✅ Calibration saved successfully');
//       return true;
//
//     } catch (e) {
//       print('❌ Error saving calibration: $e');
//       return false;
//     }
//   }
//
//   /// Delete a calibration by ID
//   static Future<bool> deleteCalibration(int calibrationId) async {
//     try {
//       await ApiService.deleteCalibration(calibrationId);
//       return true;
//     } catch (e) {
//       print('Error deleting calibration: $e');
//       return false;
//     }
//   }
//
//   /// Clear all calibration history (Admin only)
//   static Future<bool> clearAllHistory() async {
//     try {
//       // This would need a backend endpoint
//       // For now, return false
//       print('Clear all history not implemented yet');
//       return false;
//     } catch (e) {
//       print('Error clearing history: $e');
//       return false;
//     }
//   }
// }
//
// /// Model class for calibration data
// class CalibrationData {
//   final int id;
//   final String calibrationId;
//   final String deviceId;
//   final String mode;
//   final String timestamp;
//   final double temperature;
//   final double slopeAverage;
//   final List<CalibrationPoint> points;
//   final String? performedBy;
//   final String? notes;
//
//   CalibrationData({
//     required this.id,
//     required this.calibrationId,
//     required this.deviceId,
//     required this.mode,
//     required this.timestamp,
//     required this.temperature,
//     required this.slopeAverage,
//     required this.points,
//     this.performedBy,
//     this.notes,
//   });
//
//   factory CalibrationData.fromJson(Map<String, dynamic> json) {
//     try {
//       // Handle points - can be either List or null
//       List<CalibrationPoint> pointsList = [];
//
//       if (json['points'] != null) {
//         if (json['points'] is List) {
//           pointsList = (json['points'] as List)
//               .map((p) => CalibrationPoint.fromJson(p))
//               .toList();
//         } else if (json['points'] is String) {
//           // If points is stored as JSON string, parse it
//           final pointsData = json['points'];
//           // You might need to parse this based on your backend format
//         }
//       }
//
//       return CalibrationData(
//         id: json['id'] ?? 0,
//         calibrationId: json['calibration_id']?.toString() ?? '',
//         deviceId: json['device_id'] ?? '',
//         mode: json['mode'] ?? '5_point',
//         timestamp: json['timestamp'] ?? DateTime.now().toIso8601String(),
//         temperature: (json['temperature'] ?? 25.0).toDouble(),
//         slopeAverage: (json['slope_average'] ?? 0.0).toDouble(),
//         points: pointsList,
//         performedBy: json['performed_by_username'],
//         notes: json['notes'],
//       );
//     } catch (e) {
//       print('❌ Error parsing CalibrationData: $e');
//       print('❌ JSON: $json');
//       rethrow;
//     }
//   }
// }
//
// /// Model class for a single calibration point
// class CalibrationPoint {
//   final int step;
//   final double bufferPh;
//   final String bufferName;
//   final double capturedVoltage;
//   final String datetime;
//
//   CalibrationPoint({
//     required this.step,
//     required this.bufferPh,
//     required this.bufferName,
//     required this.capturedVoltage,
//     required this.datetime,
//   });
//
//   factory CalibrationPoint.fromJson(Map<String, dynamic> json) {
//     return CalibrationPoint(
//       step: json['step'] ?? 0,
//       bufferPh: (json['buffer_ph'] ?? 0.0).toDouble(),
//       bufferName: json['buffer_name'] ?? '',
//       capturedVoltage: (json['captured_voltage'] ?? 0.0).toDouble(),
//       datetime: json['datetime'] ?? DateTime.now().toIso8601String(),
//     );
//   }
//
//   Map<String, dynamic> toJson() {
//     return {
//       'step': step,
//       'buffer_ph': bufferPh,
//       'buffer_name': bufferName,
//       'captured_voltage': capturedVoltage,
//       'datetime': datetime,
//     };
//   }
// }