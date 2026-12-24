import 'package:crest_ui/models/calibration_data.dart';
import 'package:crest_ui/models/device_data.dart';
import 'package:crest_ui/models/log_entry.dart';
import 'package:crest_ui/models/role.dart';
import 'package:crest_ui/utils/json_parse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LogEntry', () {
    final good = {
      'id': 7,
      'user_id': 1,
      'user_name': 'admin',
      'sensor_id': 'PH-002',
      'date_time': '2026-12-20T09:05:03',
      'ph': 7.012,
      'temperature': 24.96,
      'field1': 'Buffer',
      'mode': 'manual',
    };

    test('parses a normal row', () {
      final log = LogEntry.fromJson(good);
      expect(log.displayId, 'ID-007');
      expect(log.sensorId, 'PH-002');
      expect(log.formattedPh, '7.01');
      expect(log.formattedTemp, '25.0');
      expect(log.formattedDate, '20/12/2026');
      expect(log.formattedTime, '09:05:03');
      expect(log.field2, '');
    });

    test('a missing or short timestamp never throws', () {
      final log = LogEntry.fromJson({...good, 'date_time': null});
      expect(log.dateTime, '');
      expect(log.formattedDate, '--');
      expect(log.formattedTime, '--');
      expect(LogEntry.fromJson({...good, 'date_time': '2026'}).formattedTime, isNotNull);
    });

    test('one bad row does not empty the list', () {
      final rows = [
        good,
        {...good, 'id': 8, 'ph': null},
        'not a row',
        {...good, 'id': 9, 'ph': '6.5'},
      ];
      final logs = parseList(rows, LogEntry.fromJson, label: 'log');
      expect(logs.map((l) => l.id), [7, 9]);
      expect(logs.last.ph, 6.5);
    });
  });

  group('DeviceData', () {
    Map<String, dynamic> frame({String pH = '7.02', String connection = 'online'}) => {
          'sensor_id': 'PH-001',
          'friendly_name': 'Tank A',
          'pH': pH,
          'temp': '25.1',
          'voltage_mv': 12.5,
          'status': 'RUN',
          'connection_status': connection,
          'is_calibrated': 1,
          'calibration_active': 'false',
          'phCalCoeff': [0, '1.5', 2],
        };

    test('parses a sensor frame with tolerant types', () {
      final d = DeviceData.fromJson(frame());
      expect(d.sensorId, 'PH-001');
      expect(d.friendlyName, 'Tank A');
      expect(d.isCalibrated, isTrue);
      expect(d.calibrationActive, isFalse);
      expect(d.phCalCoeff, [0.0, 1.5, 2.0]);
      expect(d.phValue, 7.02);
      expect(d.tempValue, 25.1);
      expect(d.isOnline, isTrue);
      expect(d.sensorsConnected.ph, isTrue, reason: 'derived from connection_status');
      expect(d.expectedBufferPh, isNull);
      expect(d.tempIsFallback, isFalse);
    });

    test('non-numeric and offline readings have no numeric value', () {
      expect(DeviceData.fromJson(frame(pH: 'CAL')).phValue, isNull);
      expect(DeviceData.fromJson(frame(pH: 'NOT_CAL')).phValue, isNull);
      expect(DeviceData.fromJson(frame(pH: '0.00', connection: 'offline')).phValue, isNull);
    });

    test('never invents a device id', () {
      expect(DeviceData.fromJson(frame()).device, '--');
      expect(DeviceData.fromJson({...frame(), 'device_id': 'EPT2001'}).device, 'EPT2001');
      expect(DeviceData.empty().device, '--');
    });

    test('survives a completely empty or wrongly typed payload', () {
      final d = DeviceData.fromJson({'adc': 'x', 'bufferValue': 3, 'temp_is_fallback': 1});
      expect(d.pH, '--');
      expect(d.bufferValue, isEmpty);
      expect(d.tempIsFallback, isTrue);
    });

    test('equal content compares equal, a changed reading does not', () {
      expect(DeviceData.fromJson(frame()), DeviceData.fromJson(frame()));
      expect(DeviceData.fromJson(frame()) == DeviceData.fromJson(frame(pH: '7.03')), isFalse);
    });
  });

  group('Role / Permission', () {
    test('missing optional fields do not throw', () {
      final role = Role.fromJson({'id': 4, 'name': 'qa_lead', 'is_predefined': 0});
      expect(role.displayName, 'qa_lead');
      expect(role.isPredefined, isFalse);
      expect(role.isActive, isTrue);
      expect(role.createdAt, '');
      expect(role.permissions, isEmpty);

      final permission = Permission.fromJson({'key': 'export_data'});
      expect(permission.label, 'export_data');
      expect(permission.category, 'Other');
    });

    test('rows without identity are rejected and skipped', () {
      final roles = parseList([
        {'name': 'no_id'},
        {'id': 1, 'name': 'admin'},
      ], Role.fromJson);
      expect(roles.single.name, 'admin');
    });
  });

  test('CalibrationData tolerates missing fields and bad points', () {
    final cal = CalibrationData.fromJson({
      'id': '12',
      'calibration_id': 'CAL-1',
      'slope_average': '98.4',
      'points': [
        {'step': 1, 'buffer_ph': 4.01, 'captured_voltage': 170},
        'bad',
      ],
    });
    expect(cal.id, 12);
    expect(cal.slopeAverage, 98.4);
    expect(cal.temperatureOrNull, isNull);
    expect(cal.offsetMv, isNull);
    expect(cal.points.single.capturedVoltage, 170.0);
    expect(cal.performedAt, isNull);
  });
}
