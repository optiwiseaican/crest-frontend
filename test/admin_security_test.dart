import 'dart:convert';

import 'package:crest_ui/config/app_theme.dart';
import 'package:crest_ui/models/password_policy.dart';
import 'package:crest_ui/screens/audit_trail/audit_models.dart';
import 'package:crest_ui/screens/audit_trail/audit_trail.dart';
import 'package:crest_ui/screens/settings/password_policy_screen.dart';
import 'package:crest_ui/screens/user_management/users_management_screen.dart';
import 'package:crest_ui/services/api_client.dart';
import 'package:crest_ui/services/api_service.dart';
import 'package:crest_ui/services/auth_service.dart';
import 'package:crest_ui/widgets/reason_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<String, dynamic> _policyJson = {
  'settings': {
    'password_min_length': 8,
    'password_require_uppercase': true,
    'password_require_lowercase': true,
    'password_require_digit': true,
    'password_require_special': false,
    'password_history_count': 3,
    'password_expiry_days': 365,
    'password_expiry_warning_days': 7,
    'password_minimum_age_days': 0,
    'temporary_password_expiry_hours': 24,
    'lock_attempt_threshold': 5,
    'failed_attempt_monitoring_minutes': 15,
    'lockout_duration_minutes': 30,
    'automatic_unlock_enabled': true,
  },
  'limits': {
    'password_min_length': {'default': 8, 'min': 8, 'max': 64},
    'password_require_uppercase': {'default': true, 'min': null, 'max': null},
    'password_require_lowercase': {'default': true, 'min': null, 'max': null},
    'password_require_digit': {'default': true, 'min': null, 'max': null},
    'password_require_special': {'default': true, 'min': null, 'max': null},
    'password_history_count': {'default': 3, 'min': 0, 'max': 24},
    'password_expiry_days': {'default': 365, 'min': 1, 'max': 3650},
    'password_expiry_warning_days': {'default': 7, 'min': 0, 'max': 365},
    'password_minimum_age_days': {'default': 0, 'min': 0, 'max': 365},
    'temporary_password_expiry_hours': {'default': 24, 'min': 1, 'max': 8760},
    'lock_attempt_threshold': {'default': 5, 'min': 1, 'max': 20},
    'failed_attempt_monitoring_minutes': {'default': 15, 'min': 1, 'max': 1440},
    'lockout_duration_minutes': {'default': 30, 'min': 1, 'max': 10080},
    'automatic_unlock_enabled': {'default': true, 'min': null, 'max': null},
  },
  'description': 'Password must have at least 8 characters, an uppercase letter.',
};

Widget _app(Widget child) => MaterialApp(
      builder: OnscreenKeyboard.builder(),
      home: Scaffold(body: child),
    );

void main() {
  group('ReasonRules', () {
    test('a required reason must be 10-500 characters after trimming', () {
      expect(ReasonRules.validate(''), isNotNull);
      expect(ReasonRules.validate('   '), isNotNull);
      expect(ReasonRules.validate('too short'), isNotNull);
      expect(ReasonRules.validate('  123456789  '), isNotNull);
      expect(ReasonRules.validate('1234567890'), isNull);
      expect(ReasonRules.validate('x' * 500), isNull);
      expect(ReasonRules.validate('x' * 501), isNotNull);
    });

    test('an optional reason may be empty but not short', () {
      expect(ReasonRules.validate('', required: false), isNull);
      expect(ReasonRules.validate('  ', required: false), isNull);
      expect(ReasonRules.validate('short', required: false), isNotNull);
      expect(ReasonRules.validate('long enough reason', required: false), isNull);
    });

    test('clean, counter and helper text', () {
      expect(ReasonRules.clean('   '), isNull);
      expect(ReasonRules.clean('  probe replaced '), 'probe replaced');
      expect(ReasonRules.counter('  abc '), '3 / 500');
      expect(ReasonRules.helper(), 'Required; 10–500 characters');
    });
  });

  group('AuditFilters', () {
    final now = DateTime(2026, 3, 10, 15, 30);

    test('the default is the last 7 local days and nothing else', () {
      const filters = AuditFilters();
      expect(filters.isDefault, isTrue);
      expect(filters.toQuery(now: now)..removeWhere((_, value) => value == null), {
        'date_from': '2026-03-04',
        'date_to': '2026-03-10',
      });
    });

    test('ranges map to inclusive days', () {
      Map<String, dynamic> query(AuditRange range) => AuditFilters(range: range).toQuery(now: now);
      expect(query(AuditRange.all)['date_from'], isNull);
      expect(query(AuditRange.all)['date_to'], isNull);
      expect(query(AuditRange.today)['date_from'], '2026-03-10');
      expect(query(AuditRange.today)['date_to'], '2026-03-10');
      expect(query(AuditRange.last30)['date_from'], '2026-02-09');
      expect(query(AuditRange.last90)['date_from'], '2025-12-11');
    });

    test('a custom range may be open at either end', () {
      final filters = AuditFilters(range: AuditRange.custom, customFrom: DateTime(2026, 1, 5));
      final query = filters.toQuery(now: now);
      expect(query['date_from'], '2026-01-05');
      expect(query['date_to'], isNull);
    });

    test('copyWith sets and clears values; search is trimmed', () {
      final filters = const AuditFilters()
          .copyWith(module: () => 'CALIBRATION', result: () => 'FAILED', search: '  AUID-07 ');
      expect(filters.isDefault, isFalse);
      final query = filters.toQuery(now: now);
      expect(query['module'], 'CALIBRATION');
      expect(query['result'], 'FAILED');
      expect(query['search'], 'AUID-07');
      expect(filters.copyWith(module: () => null).module, isNull);
      expect(filters.copyWith(module: () => null).result, 'FAILED');
    });

    test('tabs, record, probe and sequence are sent; unused options are not', () {
      final query = const AuditFilters(range: AuditRange.all)
          .copyWith(
            tab: AuditTab.device,
            role: () => 'admin',
            sensorId: () => 'PH-001',
            probeId: () => 'PRB-0001',
            recordId: ' CAL-1 ',
            recordExact: true,
            sequence: 'auid-07',
          )
          .toQuery()
        ..removeWhere((_, value) => value == null);
      expect(query, {
        'category': 'DEVICE,PROBE,MACHINE',
        'role': 'admin',
        'sensor_id': 'PH-001',
        'probe_id': 'PRB-0001',
        'record_id': 'CAL-1',
        'record_exact': true,
        'sequence': 7,
      });
      expect(const AuditFilters(recordExact: true).toQuery()['record_exact'], isNull);
    });

    test('sequence numbers and tab counts', () {
      expect(auditSequence('AUID-07'), 7);
      expect(auditSequence(' 12 '), 12);
      expect(auditSequence('AU'), isNull);
      expect(auditSequence('0'), isNull);
      const counts = {'DEVICE': 2, 'PROBE': 3, 'USER': 4};
      expect(AuditTab.device.count(counts), 5);
      expect(AuditTab.all.count(counts), 9);
      expect(AuditTab.alarm.count(counts), 0);
    });

    test('null filters never reach the URL', () {
      final uri = ApiClient.uri('/api/audit/all', const AuditFilters(range: AuditRange.all).toQuery());
      expect(uri.hasQuery, isFalse);
    });
  });

  group('audit rows', () {
    test('result wins over status and is upper case', () {
      expect(auditResultLabel({'result': 'denied', 'status': 'failed'}), 'DENIED');
      expect(auditResultLabel({'result': null, 'status': 'failed'}), 'FAILED');
      expect(auditResultLabel({}), 'SUCCESS');
    });

    test('every result has a colour', () {
      expect(auditResultColor('SUCCESS'), AppColors.success);
      expect(auditResultColor('failed'), AppColors.error);
      expect(auditResultColor('REJECTED'), AppColors.error);
      expect(auditResultColor('WARNING'), AppColors.warning);
      expect(auditResultColor('CANCELLED'), AppColors.textMedium);
      expect(auditResultColor('DENIED'), auditResultColor('BLOCKED'));
      expect(auditResultColor('DENIED'), isNot(AppColors.success));
    });

    test('module label', () {
      expect(auditModuleLabel('SYSTEM_SETTINGS'), 'SYSTEM SETTINGS');
      expect(auditModuleLabel(null), '-');
    });

    test('changes are parsed tolerantly', () {
      final changes = auditChanges({
        'changes': [
          {'field': 'lockout_duration_minutes', 'old': 30, 'new': 60, 'unit': 'min'},
          {'field': 'role', 'old': null, 'new': 'viewer'},
          'garbage',
        ],
      });
      expect(changes, hasLength(2));
      expect(changes[0].oldValue, '30 min');
      expect(changes[0].newValue, '60 min');
      expect(changes[1].oldValue, '-');
      expect(changes[1].newValue, 'viewer');
      expect(auditChanges({'changes': null}), isEmpty);
    });
  });

  group('AuditVerifyResult', () {
    test('a valid trail reports the record count', () {
      final result = AuditVerifyResult.fromJson({
        'valid': true,
        'verified_records': 128,
        'failed_record_id': null,
        'failed_sequence': null,
        'reason': null,
        'checked_at': '2026-03-10T15:30:00',
      });
      expect(result.valid, isTrue);
      expect(result.message, '128 records verified');
      expect(result.checkedAt, DateTime(2026, 3, 10, 15, 30));
    });

    test('a failure names the record and the reason', () {
      final result = AuditVerifyResult.fromJson({
        'valid': false,
        'verified_records': 6,
        'failed_record_id': 7,
        'failed_sequence': 'AUID-07',
        'reason': 'Record hash does not match',
      });
      expect(result.valid, isFalse);
      expect(result.message, 'Integrity failure at AUID-07: Record hash does not match');
    });

    test('a missing "valid" is never read as success', () {
      expect(AuditVerifyResult.fromJson({'verified_records': 3}).valid, isFalse);
    });
  });

  group('PasswordPolicy', () {
    final policy = PasswordPolicy.fromJson(_policyJson);

    test('parses settings, limits and the description', () {
      expect(policy.intValue('password_min_length'), 8);
      expect(policy.boolValue('password_require_special'), isFalse);
      expect(policy.defaultBool('password_require_special'), isTrue);
      expect(policy.defaultInt('lockout_duration_minutes'), 30);
      expect(policy.rangeLabel('password_min_length'), '8–64');
      expect(policy.rangeLabel('automatic_unlock_enabled'), isNull);
      expect(policy.description, startsWith('Password must have'));
    });

    test('every field on the screen is known to the backend', () {
      final keys = [
        for (final section in kPasswordPolicySections)
          for (final field in section.fields) field.key,
      ];
      expect(keys.toSet(), (_policyJson['settings'] as Map).keys.toSet());
      expect(keys.toSet().length, keys.length);
    });

    test('numbers are checked against the limits', () {
      expect(policy.validateNumber('password_min_length', ''), isNotNull);
      expect(policy.validateNumber('password_min_length', 'abc'), isNotNull);
      expect(policy.validateNumber('password_min_length', '8.5'), isNotNull);
      expect(policy.validateNumber('password_min_length', '7'), isNotNull);
      expect(policy.validateNumber('password_min_length', '65'), isNotNull);
      expect(policy.validateNumber('password_min_length', ' 12 '), isNull);
      expect(policy.validateNumber('password_minimum_age_days', '0'), isNull);
    });

    test('only changed keys are sent', () {
      final edited = Map<String, dynamic>.from(_policyJson['settings'] as Map);
      expect(policy.changedFrom(edited), isEmpty);
      edited['lockout_duration_minutes'] = 60;
      edited['password_require_special'] = true;
      expect(policy.changedFrom(edited), {
        'lockout_duration_minutes': 60,
        'password_require_special': true,
      });
    });

    test('a malformed answer gives an empty policy', () {
      final empty = PasswordPolicy.fromJson(const {});
      expect(empty.settings, isEmpty);
      expect(empty.description, '');
      expect(empty.validateNumber('anything', '5'), isNull);
    });
  });

  group('user account state', () {
    test('badges follow the flags from the users API', () {
      expect(userAccountBadges({'is_locked': false}), isEmpty);
      expect(
        userAccountBadges({'is_locked': true, 'password_expired': true, 'must_change_password': 1}),
        [kBadgeLocked, kBadgePasswordExpired, kBadgeMustChangePassword],
      );
    });

    test('the locked tooltip tells attempts and end of the lock', () {
      final tip = userBadgeTooltip(kBadgeLocked, {
        'failed_login_attempts': 5,
        'locked_until': '2026-03-10T16:00:00',
      });
      expect(tip, 'Locked: 5 failed login attempts, locked until 10/03/2026 16:00');
      expect(userBadgeTooltip(kBadgeLocked, {}), 'This account is locked');
    });

    test('lock event labels', () {
      expect(lockEventLabel('account_locked'), 'Account locked');
      expect(lockEventLabel(''), 'Event');
    });
  });

  group('requests', () {
    late List<http.Request> sent;
    late http.Response Function(http.Request request) respond;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      sent = [];
      respond = (_) => http.Response('{}', 200);
      ApiClient.httpClient = MockClient((request) async {
        sent.add(request);
        return respond(request);
      });
      ApiClient.authToken = 'test-token';
    });

    tearDown(() => ApiClient.authToken = null);

    test('unlock posts the reason', () async {
      await AuthService.unlockUser(4, '  Identity confirmed by phone ');
      expect(sent.single.method, 'POST');
      expect(sent.single.url.path, '/api/auth/users/4/unlock');
      expect(jsonDecode(sent.single.body), {'reason': 'Identity confirmed by phone'});
    });

    test('a refused unlock surfaces the backend detail', () async {
      respond = (_) => http.Response('{"detail":"Reason must contain at least 10 characters"}', 400);
      expect(
        () => AuthService.unlockUser(4, 'short'),
        throwsA(isA<ApiException>()
            .having((e) => e.userMessage, 'userMessage', 'Reason must contain at least 10 characters')),
      );
    });

    test('lock events are read from "events"', () async {
      respond = (_) => http.Response(
          '{"events":[{"event_type":"locked","attempt_count":5,"reason":null,'
          '"created_at":"2026-03-10 15:00:00","performed_by_username":null}]}',
          200);
      final events = await AuthService.getLockEvents(4);
      expect(sent.single.url.path, '/api/auth/users/4/lock-events');
      expect(events.single['event_type'], 'locked');
    });

    test('reset password omits an empty reason', () async {
      await AuthService.adminResetPassword(4, 'N3w-Secret!', identity: ' asha@lab.example ', reason: '  ');
      expect(sent.single.method, 'PUT');
      expect(sent.single.url.path, '/api/auth/users/4/password');
      expect(jsonDecode(sent.single.body), {'new_password': 'N3w-Secret!', 'identity_verification': 'asha@lab.example'});

      await AuthService.adminResetPassword(4, 'N3w-Secret!',
          identity: 'Asha Rao', reason: 'User forgot the password');
      expect(jsonDecode(sent.last.body),
          {
        'new_password': 'N3w-Secret!',
        'identity_verification': 'Asha Rao',
        'reason': 'User forgot the password',
      });
    });

    test('status change carries the reason as a query parameter', () async {
      await AuthService.updateUserStatus(4, false, reason: 'Left the company');
      expect(sent.single.url.path, '/api/auth/users/4/status');
      expect(sent.single.url.queryParameters, {'is_active': 'false', 'reason': 'Left the company'});

      await AuthService.updateUserStatus(4, true);
      expect(sent.last.url.queryParameters, {'is_active': 'true'});
    });

    test('user update carries the reason in the body', () async {
      await AuthService.updateUser(userId: 4, fullName: 'Ada', reason: 'Name corrected by HR');
      expect(jsonDecode(sent.single.body), {'full_name': 'Ada', 'reason': 'Name corrected by HR'});
    });

    test('policy update sends the reason and only the given settings', () async {
      respond = (_) => http.Response('{"message":"ok","settings":{"lockout_duration_minutes":60}}', 200);
      final settings = await AuthService.updatePasswordPolicy(
        reason: 'Longer lock after the audit finding',
        settings: {'lockout_duration_minutes': 60},
      );
      expect(sent.single.method, 'PUT');
      expect(sent.single.url.path, '/api/auth/password-policy');
      expect(jsonDecode(sent.single.body), {
        'reason': 'Longer lock after the audit finding',
        'settings': {'lockout_duration_minutes': 60},
      });
      expect(settings, {'lockout_duration_minutes': 60});
    });

    test('the policy description is null when it cannot be loaded', () async {
      respond = (_) => http.Response('{"detail":"nope"}', 500);
      expect(await AuthService.getPasswordPolicyDescription(), isNull);
      respond = (_) => http.Response(jsonEncode(_policyJson), 200);
      expect(await AuthService.getPasswordPolicyDescription(), startsWith('Password must have'));
    });

    test('login passes the expiry warning through', () async {
      respond = (_) => http.Response(
          jsonEncode({
            'access_token': 'abc',
            'token_type': 'bearer',
            'session_timeout': 3600,
            'expires_at': '2099-01-01T00:00:00.000Z',
            'must_change_password': false,
            'password_expires_in_days': 3,
            'password_expiry_warning': 'Your password will expire in 3 day(s).',
            'user': {'id': 1, 'username': 'admin', 'permissions': <String>[]},
          }),
          200);
      final result = await AuthService.login('admin', 'secret');
      expect(result['success'], isTrue);
      expect(result['password_expiry_warning'], 'Your password will expire in 3 day(s).');
      await AuthService.logout();
    });

    test('audit list and exports send the same filters', () async {
      final filters = const AuditFilters(range: AuditRange.today, module: 'SECURITY', search: 'lock')
          .toQuery(now: DateTime(2026, 3, 10));
      await ApiService.getAllActivity(limit: 25, offset: 50, filters: filters);
      await ApiService.exportAudit(filters: filters);
      await ApiService.exportAudit(path: AuditFile.pdf.path, filters: filters);
      await ApiService.exportAudit(path: AuditFile.excel.path, filters: filters, ids: {7, 9});

      const expected = {
        'module': 'SECURITY',
        'date_from': '2026-03-10',
        'date_to': '2026-03-10',
        'search': 'lock',
      };
      expect(sent[0].url.path, '/api/audit/all');
      expect(sent[0].url.queryParameters, {...expected, 'limit': '25', 'offset': '50'});
      expect(sent[1].url.path, '/api/audit/export');
      expect(sent[1].url.queryParameters, expected);
      expect(sent[2].url.path, '/api/audit/export-pdf');
      expect(sent[2].url.queryParameters, expected);
      expect(sent[3].url.path, '/api/audit/export-xlsx');
      expect(sent[3].url.queryParameters, {...expected, 'ids': '7,9'});
    });
  });

  group('widgets', () {
    late List<http.Request> sent;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      sent = [];
      ApiClient.httpClient = MockClient((request) async {
        sent.add(request);
        final path = request.url.path;
        if (path == '/api/auth/me') {
          return http.Response(
              jsonEncode({
                'id': 1,
                'username': 'admin',
                'permissions': ['manage_users', 'export_data', 'print_reports'],
              }),
              200);
        }
        if (path == '/api/auth/password-policy') {
          return http.Response(jsonEncode(_policyJson), 200);
        }
        if (path == '/api/audit/all') {
          return http.Response(
              jsonEncode({
                'logs': [
                  {
                    'id': 7,
                    'sequence': 'AUID-07',
                    'username': 'admin',
                    'performed_by_role': 'admin',
                    'module': 'USER_MANAGEMENT',
                    'action': 'user_unlocked',
                    'result': 'DENIED',
                    'status': 'failed',
                    'reason': 'Identity confirmed by phone',
                    'timestamp': '2026-03-10T15:30:00',
                    'timestamp_utc': '2026-03-10T10:00:00Z',
                    'integrity': 'SEALED',
                    'changes': [
                      {'field': 'failed_login_attempts', 'old': 5, 'new': 0},
                    ],
                  },
                ],
                'total': 1,
                'category_counts': {'USER': 1},
              }),
              200);
        }
        if (path == '/api/audit/print') {
          return http.Response.bytes([37, 80, 68, 70], 200, headers: {'x-omitted-count': '0'});
        }
        if (path == '/api/audit/filters') {
          return http.Response(
              jsonEncode({
                'modules': ['SECURITY', 'USER_MANAGEMENT'],
                'categories': <String>[],
                'results': ['DENIED', 'SUCCESS'],
                'actions': ['user_unlocked'],
                'roles': ['admin'],
                'sensors': ['PH-001'],
                'probes': ['PRB-0001'],
                'users': [
                  {'id': 1, 'username': 'admin'},
                ],
              }),
              200);
        }
        if (path == '/api/audit/verify') {
          return http.Response(
              jsonEncode({
                'valid': false,
                'verified_records': 6,
                'failed_record_id': 7,
                'failed_sequence': 'AUID-07',
                'reason': 'Record hash does not match',
                'checked_at': '2026-03-10T15:31:00',
              }),
              200);
        }
        if (path == '/api/auth/users') {
          return http.Response(
              jsonEncode({
                'users': [
                  {
                    'id': 1,
                    'username': 'admin',
                    'email': 'admin@lab.example',
                    'role': 'admin',
                    'is_active': true,
                    'session_timeout': 3600,
                    'is_locked': false,
                    'password_expired': false,
                    'must_change_password': false,
                  },
                  {
                    'id': 4,
                    'username': 'tech',
                    'full_name': 'Lab Technician',
                    'email': 'tech@lab.example',
                    'role': 'viewer',
                    'is_active': true,
                    'session_timeout': 3600,
                    'is_locked': true,
                    'locked_until': '2026-03-10T16:00:00',
                    'failed_login_attempts': 5,
                    'password_expired': true,
                    'password_expires_in_days': 0,
                    'must_change_password': true,
                  },
                ],
              }),
              200);
        }
        if (path == '/api/auth/users/stats') {
          return http.Response(
              '{"total_users":2,"active_users":2,"biometric_enrolled":0,"admins":1}', 200);
        }
        if (path == '/api/auth/users/4/lock-events') {
          return http.Response(
              jsonEncode({
                'events': [
                  {
                    'event_type': 'locked',
                    'attempt_count': 5,
                    'reason': 'Too many failed login attempts',
                    'created_at': '2026-03-10 15:30:00',
                    'performed_by_username': null,
                  },
                ],
              }),
              200);
        }
        return http.Response('{}', 200);
      });
      ApiClient.authToken = 'test-token';
      await AuthService.getUser();
    });

    tearDown(() => ApiClient.authToken = null);

    // Writes to the field's controller, as the on-screen keyboard does, without
    // opening that keyboard over the page.
    void type(WidgetTester tester, Finder field, String text) {
      tester.widget<EditableText>(field).controller.text = text;
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    testWidgets('reason dialog refuses a short reason and returns a valid one', (tester) async {
      String? result = 'unset';
      await tester.pumpWidget(_app(Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await ReasonDialog.show(context),
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Reason for Change'), findsOneWidget);
      expect(find.text('Explain why this controlled value is being changed.'), findsOneWidget);
      expect(find.text('Required; 10–500 characters'), findsOneWidget);
      expect(find.text('0 / 500'), findsOneWidget);

      type(tester, find.byType(EditableText), 'too short');
      await tester.pump();
      expect(find.text('9 / 500'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('The reason must be at least 10 characters.'), findsOneWidget);
      expect(result, 'unset');

      type(tester, find.byType(EditableText), ' Probe replaced after drift ');
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(result, 'Probe replaced after drift');
    });

    for (final size in const [Size(800, 480), Size(1024, 600)]) {
      testWidgets('audit trail lays out at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(_app(const Padding(
          padding: EdgeInsets.all(12),
          child: AuditTrailPage(),
        )));
        await settle(tester);
        // Everyone's records are what an administrator sees first.
        expect(sent.any((r) => r.url.path == '/api/audit/my-activity'), isFalse);

        expect(find.text('AUID-07'), findsOneWidget);
        expect(find.text('DENIED'), findsOneWidget);
        expect(find.text('Reason: Identity confirmed by phone'), findsOneWidget);
        final narrow = size.width < 900;
        for (final button in narrow
            ? ['CSV', 'PDF', 'Excel', 'Print']
            : ['Export CSV', 'Export PDF', 'Export Excel', 'Print']) {
          expect(find.text(button), findsOneWidget);
        }
        final list = sent.lastWhere((r) => r.url.path == '/api/audit/all');
        expect(list.url.queryParameters.keys,
            containsAll(['date_from', 'date_to', 'limit', 'offset']));

        // Search is debounced and sent as `search`.
        type(tester, find.byType(EditableText), 'unlock');
        await tester.pump(const Duration(milliseconds: 100));
        expect(sent.last.url.queryParameters.containsKey('search'), isFalse);
        await settle(tester);
        expect(sent.last.url.path, '/api/audit/all');
        expect(sent.last.url.queryParameters['search'], 'unlock');

        // A tab, the extra filters and the sequence order.
        await tester.tap(find.text('User Activity (1)'));
        await settle(tester);
        expect(sent.last.url.queryParameters['category'], 'USER');
        await tester.tap(find.text('More filters'));
        await settle(tester);
        await tester.tap(find.text('All roles'));
        await settle(tester);
        await tester.tap(find.text('Admin').last);
        await settle(tester);
        expect(sent.last.url.queryParameters['role'], 'admin');
        expect(find.text('More filters (1)'), findsOneWidget);
        await tester.tap(find.text('Sequence'));
        await settle(tester);
        expect(sent.last.url.queryParameters['sort'], 'sequence_asc');

        // A ticked row narrows the print; the dialog gets the PDF.
        final printed = <List<int>>[];
        final systemPrinter = auditPrinter;
        addTearDown(() => auditPrinter = systemPrinter);
        auditPrinter = (pdf, name) async {
          printed.add(pdf);
          return true;
        };
        await tester.tap(find.byType(Checkbox).last);
        await tester.tap(find.byType(Checkbox).last); // off again, before a new frame
        await tester.tap(find.byType(Checkbox).last);
        await settle(tester);
        expect(find.textContaining('1 selected for export'), findsOneWidget);
        await tester.tap(find.text('Print'));
        await settle(tester);
        expect(sent.last.url.path, '/api/audit/print');
        expect(sent.last.url.queryParameters['ids'], '7');
        expect(sent.last.url.queryParameters['role'], 'admin');
        expect(printed.single, [37, 80, 68, 70]);

        // Reset clears everything, the selection included.
        await tester.tap(find.text('Reset all'));
        await settle(tester);
        expect(find.textContaining('selected for export'), findsNothing);
        expect(sent.last.url.queryParameters.keys,
            unorderedEquals(['date_from', 'date_to', 'sort', 'limit', 'offset']));

        await tester.tap(find.text(narrow ? 'Verify' : 'Verify integrity'));
        await settle(tester);
        expect(
          find.textContaining('Integrity failure at AUID-07: Record hash does not match'),
          findsOneWidget,
        );

        // Even with every filter row and the banner open there is a usable list.
        expect(tester.getSize(find.byType(ListView).last).height, greaterThan(70));
        await tester.ensureVisible(find.text('AUID-07'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('AUID-07'));
        await settle(tester);
        expect(find.text('Timestamp (UTC)'), findsOneWidget);
        expect(find.text('2026-03-10T10:00:00Z'), findsOneWidget);
        expect(find.text('SEALED'), findsOneWidget);
        expect(find.text('failed_login_attempts'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final size in const [Size(800, 480), Size(1024, 600), Size(700, 380)]) {
      testWidgets('users: badges, unlock and lock history at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(_app(const Padding(
          padding: EdgeInsets.all(12),
          child: UsersManagementScreen(),
        )));
        await settle(tester);

        expect(find.text('Locked'), findsOneWidget);
        expect(find.text('Password expired'), findsOneWidget);
        expect(find.text('Must change password'), findsOneWidget);

        // Lock history.
        await tester.tap(find.byIcon(Icons.lock_rounded));
        await settle(tester);
        await tester.tap(find.text('Lock history'));
        await settle(tester);
        expect(find.text('Lock History'), findsOneWidget);
        expect(find.text('Too many failed login attempts'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await settle(tester);

        // Unlock needs a reason and posts it.
        await tester.tap(find.byIcon(Icons.lock_rounded));
        await settle(tester);
        await tester.tap(find.text('Unlock'));
        await settle(tester);
        expect(find.text('Required; 10–500 characters'), findsOneWidget);
        type(tester, find.byType(EditableText), 'Identity confirmed by phone');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Unlock'));
        await settle(tester);
        final unlock = sent.singleWhere((r) => r.url.path == '/api/auth/users/4/unlock');
        expect(jsonDecode(unlock.body), {'reason': 'Identity confirmed by phone'});

        // Reset password explains the temporary password and shows the rules.
        await tester.tap(find.byIcon(Icons.key_rounded).last);
        await settle(tester);
        expect(find.textContaining('expires in 24 hours'), findsOneWidget);
        expect(find.text(_policyJson['description'] as String), findsOneWidget);
        expect(find.text('Required; 10–500 characters'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('password policy screen validates and resets to defaults', (tester) async {
      tester.view.physicalSize = const Size(800, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(Padding(
        padding: const EdgeInsets.all(12),
        child: PasswordPolicyScreen(onBack: () {}),
      )));
      await settle(tester);

      expect(find.text('Password Policy'), findsOneWidget);
      expect(find.text('Minimum length'), findsOneWidget);

      // Out of range: nothing is sent.
      type(tester, find.byType(EditableText).first, '4');
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(find.text('Must be between 8 and 64.'), findsOneWidget);
      expect(sent.where((r) => r.method == 'PUT'), isEmpty);

      await tester.tap(find.text('Reset to defaults'));
      await settle(tester);
      expect(find.text('Must be between 8 and 64.'), findsNothing);
      expect(sent.where((r) => r.method == 'PUT'), isEmpty);

      // The defaults differ in one switch, so Save asks for the reason.
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(find.text('Reason for Change'), findsOneWidget);
      type(tester, find.byType(EditableText).last, 'Back to the validated defaults');
      await tester.tap(find.text('Continue'));
      await settle(tester);

      final put = sent.singleWhere((r) => r.method == 'PUT');
      expect(jsonDecode(put.body), {
        'reason': 'Back to the validated defaults',
        'settings': {'password_require_special': true},
      });
      expect(tester.takeException(), isNull);
    });
  });
}
