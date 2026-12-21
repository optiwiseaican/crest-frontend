import 'package:crest_ui/screens/alert/alert_screen.dart';
import 'package:crest_ui/screens/audit_trail/audit_trail.dart';
import 'package:crest_ui/screens/dashboard_screen/dashboard_screen.dart';
import 'package:crest_ui/screens/devices/devices_page.dart';
import 'package:crest_ui/screens/user_management/users_management_screen.dart';
import 'package:crest_ui/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validators', () {
    test('username', () {
      expect(Validators.username(''), isNotNull);
      expect(Validators.username('  '), isNotNull);
      expect(Validators.username('lab.tech_1'), isNull);
    });

    test('email', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('nobody'), isNotNull);
      expect(Validators.email('a@b'), isNotNull);
      expect(Validators.email('tech@lab.example'), isNull);
    });

    test('password and confirmation', () {
      expect(Validators.password('1234567'), isNotNull);
      expect(Validators.password('12345678'), isNull);
      expect(Validators.passwordConfirmation('12345678', '1234567x'), isNotNull);
      expect(Validators.passwordConfirmation('12345678', '12345678'), isNull);
    });

    test('session timeout limits', () {
      expect(Validators.sessionTimeout(59), isNotNull);
      expect(Validators.sessionTimeout(60), isNull);
      expect(Validators.sessionTimeout(86400), isNull);
      expect(Validators.sessionTimeout(86401), isNotNull);
      expect(Validators.sessionTimeoutSeconds('abc'), isNotNull);
      expect(Validators.sessionTimeoutSeconds('3600'), isNull);
    });

    test('role names', () {
      expect(Validators.roleNameFrom('  Data Entry-Clerk! '), 'data_entry_clerk');
      expect(Validators.roleName('data_entry_clerk'), isNull);
      expect(Validators.roleName('1st'), isNotNull);
      expect(Validators.roleName(''), isNotNull);
    });
  });

  group('validateThresholds', () {
    test('both limits must be present, in range and ordered', () {
      expect(validateThresholds(mode: 'Both', minText: '6', maxText: '8').isValid, isTrue);
      expect(validateThresholds(mode: 'Both', minText: '', maxText: '8').minError, isNotNull);
      expect(validateThresholds(mode: 'Both', minText: '6', maxText: 'x').maxError, isNotNull);
      expect(validateThresholds(mode: 'Both', minText: '8', maxText: '6').isValid, isFalse);
      expect(validateThresholds(mode: 'Both', minText: '7', maxText: '7').isValid, isFalse);
      expect(validateThresholds(mode: 'Both', minText: '-1', maxText: '8').minError, isNotNull);
      expect(validateThresholds(mode: 'Both', minText: '6', maxText: '14.5').maxError, isNotNull);
    });

    test('an unused limit is not checked', () {
      final minOnly = validateThresholds(mode: 'Min Only', minText: '6', maxText: '');
      expect(minOnly.isValid, isTrue);
      expect(minOnly.min, 6);
      expect(validateThresholds(mode: 'Max Only', minText: '', maxText: '9').isValid, isTrue);
      expect(validateThresholds(mode: 'Max Only', minText: '', maxText: '').maxError, isNotNull);
    });

    test('custom range for temperature', () {
      const target = ThresholdTarget('temperature');
      final check = validateThresholds(
        mode: 'Both',
        minText: '-5',
        maxText: '40',
        lowest: target.lowest,
        highest: target.highest,
      );
      expect(check.isValid, isTrue);
    });
  });

  group('Paging', () {
    test('page count, offset and clamping', () {
      expect(Paging.pageCount(0, 25), 1);
      expect(Paging.pageCount(25, 25), 1);
      expect(Paging.pageCount(26, 25), 2);
      expect(Paging.offset(1, 25), 0);
      expect(Paging.offset(3, 25), 50);
      expect(Paging.clampPage(9, 26, 25), 2);
      expect(Paging.clampPage(0, 26, 25), 1);
    });

    test('range label', () {
      expect(Paging.rangeLabel(1, 25, 0), '0 of 0');
      expect(Paging.rangeLabel(1, 25, 95), '1-25 of 95');
      expect(Paging.rangeLabel(4, 25, 95), '76-95 of 95');
    });
  });

  group('audit helpers', () {
    test('action label', () {
      expect(auditActionLabel('login_failed'), 'Login failed');
      expect(auditActionLabel(''), 'Unknown');
    });

    test('user label never shows a null id', () {
      expect(auditUserLabel({'username': 'admin', 'user_id': 1}), 'admin');
      expect(
        auditUserLabel({'user_id': null, 'entity_type': 'user', 'entity_id': 'mallory'}),
        'mallory (not signed in)',
      );
      expect(auditUserLabel({'user_id': null}), 'Unknown user');
      expect(auditUserLabel({'user_id': 7, 'entity_type': 'user', 'entity_id': '7'}),
          'Deleted user #7');
    });
  });

  group('models', () {
    test('threshold target labels and equality', () {
      expect(const ThresholdTarget('ph').label, 'pH - all sensors (default)');
      expect(const ThresholdTarget('ph', 'PH-002').label, 'pH - PH-002');
      expect(const ThresholdTarget('ph', 'PH-002'), const ThresholdTarget('ph', 'PH-002'));
      expect(const ThresholdTarget('ph') == const ThresholdTarget('temperature'), isFalse);
    });

    test('alert item reads backend booleans and severity', () {
      final alert = AlertItem.fromJson({
        'id': 4,
        'title': 'pH high',
        'message': 'Current: 9.10 pH',
        'severity': 'Critical',
        'sensor_id': 'PH-001',
        'is_active': 1,
        'acknowledged': false,
        'created_at': 'not a date',
      });
      expect(alert.id, '4');
      expect(alert.severity, 'critical');
      expect(alert.isActive, isTrue);
      expect(alert.acknowledged, isFalse);
      expect(alert.timeAgo(), '');
    });

    test('device and connection history use the backend field names', () {
      final device = Device.fromJson({
        'id': 2,
        'device_id': 'PH-002',
        'sensor_id': 'PH-002',
        'name': 'pH Sensor PH-002',
        'type': 'pH Sensor',
        'connection_type': 'I2C',
        'status': 'Disconnected',
        'last_connected': null,
        'firmware_version': null,
        'battery_level': null,
        'hardware_port': 'I2C-0x48-A1',
      });
      expect(device.sensorId, 'PH-002');
      expect(device.isConnected, isFalse);
      expect(device.lastConnected, isNull);
      expect(device.matches('a1'), isTrue);
      expect(device.matches('bluetooth'), isFalse);

      final entry = ConnectionHistory.fromJson({
        'sensor_id': 'PH-001',
        'sensor_name': 'Tank A',
        'action': 'manual_remap',
        'timestamp': null,
      });
      expect(entry.sensorName, 'Tank A');
      expect(entry.actionLabel, 'Manual remap');
      expect(entry.timestamp, isNull);
    });

    test('session timeout text', () {
      expect(formatSessionTimeout(120), '2 min');
      expect(formatSessionTimeout(3600), '1 hr');
      expect(formatSessionTimeout(5400), '1 hr 30 min');
    });

    test('pages without a permission entry are open to everyone', () {
      expect(kPagePermissions.containsKey('/audit'), isFalse);
      expect(kPagePermissions.containsKey('/settings'), isFalse);
      expect(kPagePermissions['/users'], ['manage_users']);
    });
  });
}
