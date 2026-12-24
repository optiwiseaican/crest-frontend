import 'dart:convert';

import 'package:crest_ui/models/calibration_compliance.dart';
import 'package:crest_ui/models/calibration_data.dart';
import 'package:crest_ui/models/device_data.dart';
import 'package:crest_ui/models/esignature.dart';
import 'package:crest_ui/screens/home/widgets/sensor_card.dart';
import 'package:crest_ui/screens/sensor_detail/calibration/calibration_controller.dart';
import 'package:crest_ui/screens/sensor_detail/calibration/calibration_history_panel.dart';
import 'package:crest_ui/screens/sensor_detail/new_sensor_details_page.dart';
import 'package:crest_ui/screens/settings/calibration_acceptance_screen.dart';
import 'package:crest_ui/services/api_client.dart';
import 'package:crest_ui/services/api_service.dart';
import 'package:crest_ui/services/auth_service.dart';
import 'package:crest_ui/state/device_store.dart';
import 'package:crest_ui/state/reading_history.dart';
import 'package:crest_ui/widgets/esign_dialog.dart';
import 'package:crest_ui/widgets/reauth_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _permissions = [
  'view_historical_data', 'export_data', 'create_manual_logs', 'print_reports',
  'perform_calibration', 'view_calibration_reports', 'delete_logs', 'configure_device',
  'edit_sensor_settings', 'view_device_status', 'esign_prepare', 'esign_reject',
];

const _reauthBody = '{"detail":"Please confirm your password to continue."}';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response _reauthRequired() => http.Response(_reauthBody, 403,
    headers: {'content-type': 'application/json', 'x-reason': 'REAUTHENTICATION_REQUIRED'});

Map<String, dynamic> _signatureStatus({
  String stage = 'PENDING',
  List<Map<String, dynamic>> signatures = const [],
  List<String> allowed = const ['PREPARED_BY'],
  Map<String, String> blocked = const {},
}) =>
    {
      'record_type': 'calibration',
      'record_id': 'CAL-20260131-001',
      'version_id': 'V1',
      'stage': stage,
      'stage_label': SignatureStatus.labelOf(stage),
      'return_stage': null,
      'effective_stage': stage,
      'locked': stage == 'APPROVED',
      'signatures': signatures,
      'allowed_meanings': allowed,
      'blocked_meanings': blocked,
    };

const Map<String, dynamic> _preparedSignature = {
  'id': 1,
  'user_id': 2,
  'username': 'ada',
  'full_name': 'Ada Lovelace',
  'role': 'lab_manager',
  'meaning': 'PREPARED_BY',
  'meaning_label': 'Prepared By',
  'outcome_status': 'PREPARED',
  'remarks': 'Checked against buffer lot 42',
  'created_at': '2026-01-31 10:15:30.123',
  'rejected_from_stage': null,
};

const Map<String, dynamic> _meaningsJson = {
  'meanings': [
    {'key': 'PREPARED_BY', 'label': 'Prepared By', 'permission': 'esign_prepare', 'remarks_required': false},
    {'key': 'REVIEWED_BY', 'label': 'Checked/Reviewed By', 'permission': 'esign_review', 'remarks_required': false},
    {'key': 'APPROVED_BY', 'label': 'Approved By', 'permission': 'esign_approve', 'remarks_required': false},
    {'key': 'REJECTED_BY', 'label': 'Rejected By', 'permission': 'esign_reject', 'remarks_required': true},
  ],
  'record_types': [
    {'key': 'calibration', 'label': 'Calibration'},
  ],
};

const Map<String, dynamic> _acceptanceJson = {
  'settings': {
    'slope_min_pct': 90.0,
    'slope_max_pct': 105.0,
    'offset_limit_mv': 30.0,
    'max_deviation_ph': 0.05,
    'frequency_days': 30,
    'due_warning_days': 7,
    'block_measurement_when_invalid': true,
  },
  'limits': {
    'slope_min_pct': {'default': 90.0, 'min': 50.0, 'max': 100.0},
    'slope_max_pct': {'default': 105.0, 'min': 100.0, 'max': 150.0},
    'offset_limit_mv': {'default': 30.0, 'min': 0.0, 'max': 200.0},
    'max_deviation_ph': {'default': 0.05, 'min': 0.01, 'max': 1.0},
    'frequency_days': {'default': 30, 'min': 1, 'max': 3650},
    'due_warning_days': {'default': 7, 'min': 0, 'max': 90},
    'block_measurement_when_invalid': {'default': true, 'min': null, 'max': null},
  },
};

Map<String, dynamic> _record(int i) {
  final failed = i == 2;
  final invalidated = i == 3;
  final old = i == 4;
  return {
    'id': i,
    'calibration_id': 'CAL-20260131-00$i',
    'sensor_id': 'PH-001',
    'device_id': 'DEV-01',
    'mode': '3_point',
    'timestamp': '2026-01-${10 + i}T09:00:00',
    'slope_average': failed ? 84.2 : 97.5,
    'slope_status': failed ? 'Poor' : 'Excellent',
    'offset_mv': 3.2,
    'status': failed ? 'failed' : 'completed',
    'result': old ? null : (failed ? 'FAIL' : 'PASS'),
    'failure_reasons': failed
        ? ['Slope 84.2 % is outside 90-105 %.', 'Buffer pH 10.01 reads 9.93 (deviation 0.080 pH, limit 0.05).']
        : <String>[],
    'max_deviation_ph': old ? null : (failed ? 0.08 : 0.012),
    'next_due_at': (failed || old) ? null : '2026-02-${10 + i} 09:00:00.000',
    'acceptance_profile': old
        ? null
        : {
            'slope_min_pct': 90.0,
            'slope_max_pct': 105.0,
            'offset_limit_mv': 30.0,
            'max_deviation_ph': 0.05,
            'frequency_days': 30,
            'due_warning_days': 7,
            'block_measurement_when_invalid': true,
          },
    'invalidated': invalidated,
    'invalidation_reason': invalidated ? 'Wrong buffer lot was used for pH 7' : null,
    'invalidated_at': invalidated ? '2026-01-20 11:00:00' : null,
    'invalidated_by_username': invalidated ? 'qa.manager' : null,
    'usable': !failed && !invalidated,
    'review_stage': i == 1 ? 'PREPARED' : 'PENDING',
    'review_stage_label': i == 1 ? 'Prepared' : 'Pending',
    'performed_by_username': 'operator.with.long.name',
    'points': [
      {
        'step': 1,
        'buffer_ph': 4.01,
        'buffer_name': 'pH 4.01',
        'captured_voltage': 2100.0,
        'back_calculated_ph': old ? null : 4.012,
        'deviation_ph': old ? null : 0.002,
      },
      {
        'step': 2,
        'buffer_ph': 10.01,
        'buffer_name': 'pH 10.01',
        'captured_voltage': 1750.5,
        'back_calculated_ph': old ? null : (failed ? 9.93 : 10.02),
        'deviation_ph': old ? null : (failed ? 0.08 : 0.01),
      },
    ],
  };
}

const Map<String, dynamic> _finalizeFail = {
  'success': true,
  'accepted': false,
  'result': 'FAIL',
  'failure_reasons': ['Slope 84.2 % is outside 90-105 %.'],
  'max_deviation_ph': 0.08,
  'acceptance': {
    'slope_min_pct': 90.0,
    'slope_max_pct': 105.0,
    'offset_limit_mv': 30.0,
    'max_deviation_ph': 0.05,
    'frequency_days': 30,
    'due_warning_days': 7,
    'block_measurement_when_invalid': true,
  },
  'next_due_at': null,
  'calibration_id': 'CAL-20260201-009',
  'mode': '3_point',
  'slope_average': 84.2,
  'slope_status': 'Poor',
  'offset_mv': -4.5,
  'temperature': 25.0,
  'points': [
    {'step': 1, 'buffer_ph': 4.01, 'captured_voltage': 2100.0, 'back_calculated_ph': 4.02, 'deviation_ph': 0.01},
    {'step': 2, 'buffer_ph': 10.01, 'captured_voltage': 1750.5, 'back_calculated_ph': 9.93, 'deviation_ph': 0.08},
  ],
  'message': 'Calibration FAILED acceptance and was not applied to PH-001.',
};

DeviceData _live({String? calibrationStatus, bool online = true}) => DeviceData.fromJson({
      'sensor_id': 'PH-001',
      'friendly_name': 'Fermenter tank number one',
      'pH': '6.48',
      'temp': '25.0',
      'voltage_mv': '1650.25',
      'status': online ? 'RUN' : 'OFFLINE',
      'connection_status': online ? 'connected' : 'offline',
      'is_calibrated': true,
      'is_stable': true,
      'calibration_status': calibrationStatus,
      'calibration_status_label':
          calibrationStatus == null ? null : CalibrationDueStatus.labelOf(calibrationStatus),
      'calibration_due_at': calibrationStatus == null ? null : '2026-02-11 09:00:00.000',
      'calibration_days_until_due': calibrationStatus == null ? null : -3,
      'calibration_block_reason': calibrationStatus == 'OVERDUE'
          ? 'Calibration was due on 2026-02-11 09:00. Recalibrate before measuring.'
          : null,
    });

Widget _app(Widget child) => MaterialApp(
      builder: OnscreenKeyboard.builder(),
      home: Scaffold(body: child),
    );

/// Writes to the field's controller, as the on-screen keyboard does, without
/// opening that keyboard over the page.
void _type(WidgetTester tester, Finder field, String text) {
  tester.widget<EditableText>(field).controller.text = text;
}

String _text(WidgetTester tester, Finder field) =>
    tester.widget<EditableText>(field).controller.text;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  const sizes = [Size(800, 480), Size(1024, 600), Size(700, 380)];

  group('electronic signature models', () {
    test('a status is parsed with its signatures and what may be signed', () {
      final status = SignatureStatus.fromJson(_signatureStatus(
        stage: 'PREPARED',
        signatures: [_preparedSignature],
        allowed: ['REJECTED_BY'],
        blocked: {'REVIEWED_BY': 'You are not authorised to apply this signature.'},
      ));
      expect(status.stage, 'PREPARED');
      expect(status.stageLabel, 'Prepared');
      expect(status.locked, isFalse);
      expect(status.canSign, isTrue);
      expect(status.blockedHint, isNull);

      final signature = status.signatures.single;
      expect(signature.signer, 'Ada Lovelace (ada)');
      expect(signature.meaningLabel, 'Prepared By');
      expect(signature.remarks, 'Checked against buffer lot 42');
      expect(signature.signedAt, DateTime(2026, 1, 31, 10, 15, 30, 123));
      expect(signature.isRejection, isFalse);
    });

    test('missing and malformed values never throw', () {
      final empty = SignatureStatus.fromJson(const {});
      expect(empty.stage, 'PENDING');
      expect(empty.stageLabel, 'Pending');
      expect(empty.signatures, isEmpty);
      expect(empty.canSign, isFalse);
      expect(empty.blockedHint, isNull);

      final odd = SignatureStatus.fromJson({
        'stage': 'approved',
        'signatures': ['nonsense', {'username': 'bob', 'meaning': 'approved_by', 'outcome_status': 'approved'}],
        'allowed_meanings': 'nope',
        'blocked_meanings': ['nope'],
      });
      expect(odd.stage, 'APPROVED');
      expect(odd.locked, isTrue);
      expect(odd.signatures.single.meaningLabel, 'Approved By');
      expect(odd.signatures.single.signer, 'bob');
    });

    test('the blocked hint is the reason for the signature the record waits for', () {
      const all = {
        'PREPARED_BY': "This record is Prepared; 'Prepared By' needs it to be Pending.",
        'REVIEWED_BY': 'The same person cannot sign more than one stage of a record: you '
            "already signed it as 'Prepared By'.",
        'APPROVED_BY': "This record is Prepared; 'Approved By' needs it to be Reviewed.",
        'REJECTED_BY': 'You are not authorised to apply this signature.',
      };
      final prepared = SignatureStatus.fromJson(
          _signatureStatus(stage: 'PREPARED', allowed: const [], blocked: all));
      expect(prepared.blockedHint, startsWith('The same person cannot sign'));

      final locked = SignatureStatus.fromJson(_signatureStatus(
        stage: 'APPROVED',
        allowed: const [],
        blocked: {
          for (final key in all.keys) key: 'Approved records are locked for further signing changes.',
        },
      ));
      expect(locked.blockedHint, 'Approved records are locked for further signing changes.');
    });

    test('a rejected record continues from its effective stage', () {
      final status = SignatureStatus.fromJson({
        ..._signatureStatus(stage: 'REJECTED', allowed: const [], blocked: const {
          'PREPARED_BY': 'You are not authorised to apply this signature.',
          'APPROVED_BY': 'Something else.',
        }),
        'effective_stage': 'PENDING',
      });
      expect(status.stageLabel, 'Rejected');
      expect(status.blockedHint, 'You are not authorised to apply this signature.');
    });

    test('meaning labels, remark rules and stage labels', () {
      final meanings = SignatureMeaning.listFromJson(_meaningsJson);
      expect(meanings, hasLength(4));
      expect(SignatureMeanings.label('REVIEWED_BY', meanings), 'Checked/Reviewed By');
      expect(SignatureMeanings.label('REVIEWED_BY'), 'Checked/Reviewed By');
      expect(SignatureMeanings.label('WITNESSED_BY'), 'Witnessed By');
      expect(SignatureMeanings.remarksRequired('REJECTED_BY', meanings), isTrue);
      expect(SignatureMeanings.remarksRequired('REJECTED_BY'), isTrue);
      expect(SignatureMeanings.remarksRequired('APPROVED_BY', meanings), isFalse);
      expect(SignatureMeanings.remarksRequired(null), isFalse);

      expect(SignatureMeanings.validateRemarks('  ', required: true), isNotNull);
      expect(SignatureMeanings.validateRemarks('  ', required: false), isNull);
      expect(SignatureMeanings.validateRemarks('ok', required: true), isNull);
      expect(SignatureMeanings.validateRemarks('x' * 500, required: false), isNull);
      expect(SignatureMeanings.validateRemarks('x' * 501, required: false), isNotNull);

      expect(SignatureStatus.labelOf('REVIEWED'), 'Reviewed');
      expect(SignatureStatus.labelOf(null), 'Pending');
      expect(SignatureMeanings.nextFor('PREPARED'), 'REVIEWED_BY');
      expect(SignatureMeanings.nextFor('APPROVED'), isNull);
    });
  });

  group('calibration compliance models', () {
    test('a failed record carries its verdict and deviations', () {
      final cal = CalibrationData.fromJson(_record(2));
      expect(cal.result, 'FAIL');
      expect(cal.resultLabel, 'FAIL');
      expect(cal.failed, isTrue);
      expect(cal.recordStatus, 'failed');
      expect(cal.failureReasons, hasLength(2));
      expect(cal.maxDeviationPh, 0.08);
      expect(cal.usable, isFalse);
      expect(cal.nextDueAt, isNull);
      expect(cal.reviewStage, 'PENDING');
      expect(cal.acceptanceProfile?['slope_min_pct'], 90.0);
      expect(cal.points.last.deviationPh, 0.08);
      expect(cal.points.last.backCalculatedPh, 9.93);
    });

    test('an invalidated record is not usable', () {
      final cal = CalibrationData.fromJson(_record(3));
      expect(cal.invalidated, isTrue);
      expect(cal.usable, isFalse);
      expect(cal.invalidationReason, 'Wrong buffer lot was used for pH 7');
      expect(cal.invalidatedByUsername, 'qa.manager');
      expect(cal.resultLabel, 'PASS');
    });

    test('an old record without the new keys shows a dash and stays usable', () {
      final cal = CalibrationData.fromJson({
        'id': 9,
        'calibration_id': 'CAL-OLD',
        'device_id': 'DEV-01',
        'mode': '5_point',
        'timestamp': '2025-06-01T08:00:00',
        'slope_average': 98.0,
        'status': 'completed',
        'points': [
          {'step': 1, 'buffer_ph': 7.0, 'buffer_name': 'pH 7', 'captured_voltage': 1650.0},
        ],
      });
      expect(cal.result, isNull);
      expect(cal.resultLabel, '—');
      expect(cal.failureReasons, isEmpty);
      expect(cal.invalidated, isFalse);
      expect(cal.usable, isTrue);
      expect(cal.reviewStage, isNull);
      expect(cal.acceptanceProfile, isNull);
      expect(cal.points.single.deviationPh, isNull);

      // `invalidated_at` alone marks a record as invalidated.
      final gone = CalibrationData.fromJson(
          {'id': 1, 'status': 'completed', 'invalidated_at': '2026-01-01 10:00:00'});
      expect(gone.invalidated, isTrue);
      expect(gone.usable, isFalse);
    });

    test('a finalize answer is PASS or FAIL', () {
      final fail = CalibrationResult.fromJson(_finalizeFail);
      expect(fail.accepted, isFalse);
      expect(fail.result, 'FAIL');
      expect(fail.failureReasons.single, startsWith('Slope 84.2'));
      expect(fail.nextDue, isNull);
      expect(fail.points.last.deviationPh, 0.08);
      expect(fail.acceptanceSummary, 'Slope 90-105 %   Offset ±30 mV   Deviation ≤ 0.05 pH');

      final pass = CalibrationResult.fromJson({
        'accepted': true,
        'result': 'PASS',
        'failure_reasons': <String>[],
        'next_due_at': '2026-03-03 09:30:00.000',
        'calibration_id': 'CAL-1',
        'mode': '3_point',
        'points': <Object>[],
      });
      expect(pass.accepted, isTrue);
      expect(pass.nextDue, DateTime(2026, 3, 3, 9, 30));

      // An answer from before acceptance checks counts as accepted.
      final legacy = CalibrationResult.fromJson({'calibration_id': 'CAL-0', 'mode': '5_point'});
      expect(legacy.accepted, isTrue);
      expect(legacy.result, 'PASS');
      expect(legacy.acceptanceSummary, '');
      // `result` alone decides when `accepted` is missing.
      expect(CalibrationResult.fromJson({'result': 'fail'}).accepted, isFalse);
    });

    test('due status levels and labels', () {
      expect(CalibrationDueStatus.levelOf('VALID'), CalibrationLevel.ok);
      expect(CalibrationDueStatus.levelOf('DUE_SOON'), CalibrationLevel.warning);
      for (final status in ['OVERDUE', 'FAILED', 'NOT_CALIBRATED']) {
        expect(CalibrationDueStatus.levelOf(status), CalibrationLevel.bad, reason: status);
      }
      expect(CalibrationDueStatus.levelOf(null), CalibrationLevel.unknown);
      expect(CalibrationDueStatus.levelOf('SOMETHING_NEW'), CalibrationLevel.unknown);
      expect(CalibrationDueStatus.labelOf('OVERDUE'), 'Calibration overdue');
      expect(CalibrationDueStatus.labelOf('OVERDUE', 'Overdue since Monday'), 'Overdue since Monday');
      expect(CalibrationDueStatus.shortLabelOf('DUE_SOON', 'Calibration due soon'), 'Cal. due soon');

      final statuses = CalibrationDueStatus.listFromJson({
        'sensors': [
          {
            'sensor_id': 'PH-001',
            'status': 'DUE_SOON',
            'label': 'Calibration due soon',
            'message': 'Calibration is due on 2026-02-11 09:00.',
            'due_at': '2026-02-11 09:00:00.000',
            'days_until_due': 2,
            'usable': true,
            'block_reason': null,
          },
          {'sensor_id': 'PH-002'},
          'nonsense',
        ],
      });
      final status = statuses.single;
      expect(status.level, CalibrationLevel.warning);
      expect(status.usable, isTrue);
      expect(status.daysUntilDue, 2);
      expect(status.dueDate, DateTime(2026, 2, 11, 9));
      expect(status.blockReason, isNull);
    });

    test('live frames carry the calibration status defensively', () {
      final overdue = _live(calibrationStatus: 'OVERDUE');
      expect(overdue.calibrationStatus, 'OVERDUE');
      expect(overdue.calibrationStatusLabel, 'Calibration overdue');
      expect(overdue.calibrationDaysUntilDue, -3);
      expect(overdue.calibrationBlockReason, contains('Recalibrate'));
      expect(overdue == _live(calibrationStatus: 'VALID'), isFalse);

      final none = _live();
      expect(none.calibrationStatus, isNull);
      expect(none.calibrationDueAt, isNull);
      expect(none.calibrationBlockReason, isNull);

      final odd = DeviceData.fromJson(
          {'calibration_status': '', 'calibration_days_until_due': 'soon', 'calibration_due_at': 5});
      expect(odd.calibrationStatus, isNull);
      expect(odd.calibrationDaysUntilDue, isNull);
      expect(odd.calibrationDueAt, '5');
    });

    test('acceptance values are validated against the limits', () {
      final acceptance = CalibrationAcceptance.fromJson(_acceptanceJson);
      const slopeMin = AcceptanceField('slope_min_pct', 'Minimum slope', unit: '%');
      const frequency =
          AcceptanceField('frequency_days', 'Recalibrate every', unit: 'days', isInteger: true);

      expect(acceptance.textValue('slope_min_pct'), '90');
      expect(acceptance.textValue('max_deviation_ph'), '0.05');
      expect(acceptance.rangeLabel('slope_min_pct'), '50–100');
      expect(acceptance.rangeLabel('max_deviation_ph'), '0.01–1');
      expect(acceptance.rangeLabel('block_measurement_when_invalid'), isNull);
      expect(acceptance.defaultText('frequency_days'), '30');

      expect(acceptance.validateNumber(slopeMin, ''), 'Enter a value.');
      expect(acceptance.validateNumber(slopeMin, 'abc'), 'Enter a number.');
      expect(acceptance.validateNumber(slopeMin, '49.9'), 'Must be between 50 and 100.');
      expect(acceptance.validateNumber(slopeMin, '92.5'), isNull);
      expect(acceptance.validateNumber(frequency, '30.5'), 'Enter a whole number.');
      expect(acceptance.validateNumber(frequency, '0'), 'Must be between 1 and 3650.');
      expect(acceptance.validateNumber(frequency, '14'), isNull);

      expect(CalibrationAcceptance.validateWarning(30, 7), isNull);
      expect(CalibrationAcceptance.validateWarning(7, 7), isNotNull);
      expect(CalibrationAcceptance.validateWarning(null, 7), isNull);
      expect(CalibrationAcceptance.parseNumber(frequency, ' 14 '), 14);
      expect(CalibrationAcceptance.parseNumber(slopeMin, '92.5'), 92.5);
    });

    test('only changed acceptance values are sent', () {
      final acceptance = CalibrationAcceptance.fromJson(_acceptanceJson);
      expect(
        acceptance.changedFrom({
          'slope_min_pct': 90.0,
          'slope_max_pct': 105,
          'offset_limit_mv': 25.0,
          'max_deviation_ph': 0.05,
          'frequency_days': 14,
          'due_warning_days': 7,
          'block_measurement_when_invalid': true,
        }),
        {'offset_limit_mv': 25.0, 'frequency_days': 14},
      );
      expect(acceptance.changedFrom({'block_measurement_when_invalid': false}),
          {'block_measurement_when_invalid': false});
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

    test('the X-Reason header marks a password confirmation request', () async {
      respond = (_) => _reauthRequired();
      await expectLater(
        ApiService.invalidateCalibration('CAL-1', 'Wrong buffer lot used'),
        throwsA(isA<ApiException>()
            .having((e) => e.reason, 'reason', 'REAUTHENTICATION_REQUIRED')
            .having((e) => e.needsReauthentication, 'needsReauthentication', isTrue)
            .having((e) => e.userMessage, 'userMessage', 'Please confirm your password to continue.')),
      );

      // Without the header the exact text still identifies it ...
      respond = (_) => http.Response(_reauthBody, 403);
      await expectLater(
        ApiService.invalidateCalibration('CAL-1', 'Wrong buffer lot used'),
        throwsA(isA<ApiException>().having((e) => e.needsReauthentication, 'needs', isTrue)),
      );
      // ... and an ordinary 403 is not one.
      respond = (_) => http.Response('{"detail":"Permission denied"}', 403);
      await expectLater(
        ApiService.invalidateCalibration('CAL-1', 'Wrong buffer lot used'),
        throwsA(isA<ApiException>().having((e) => e.needsReauthentication, 'needs', isFalse)),
      );
    });

    test('invalidate posts the reason to the record', () async {
      await ApiService.invalidateCalibration('CAL-20260131-001', '  Wrong buffer lot used ');
      expect(sent.single.method, 'POST');
      expect(sent.single.url.path, '/api/calibration/history/CAL-20260131-001/invalidate');
      expect(jsonDecode(sent.single.body), {'reason': 'Wrong buffer lot used'});
    });

    test('reauthenticate posts the password', () async {
      await AuthService.reauthenticate('S3cret!');
      expect(sent.single.method, 'POST');
      expect(sent.single.url.path, '/api/auth/reauthenticate');
      expect(jsonDecode(sent.single.body), {'password': 'S3cret!'});
    });

    test('signature requests', () async {
      await ApiService.getSignatures(recordType: 'calibration', recordId: 'CAL-1');
      expect(sent.last.url.path, '/api/signatures');
      expect(sent.last.url.queryParameters, {'record_type': 'calibration', 'record_id': 'CAL-1'});

      await ApiService.getSignatures(recordType: 'calibration', recordId: 'CAL-1', versionId: 'V2');
      expect(sent.last.url.queryParameters['version_id'], 'V2');

      await ApiService.signRecord(
        recordType: 'calibration',
        recordId: 'CAL-1',
        meaning: 'PREPARED_BY',
        username: ' ada ',
        password: ' pass word ',
        remarks: '   ',
      );
      expect(sent.last.method, 'POST');
      expect(sent.last.url.path, '/api/signatures');
      expect(jsonDecode(sent.last.body), {
        'record_type': 'calibration',
        'record_id': 'CAL-1',
        'meaning': 'PREPARED_BY',
        'username': 'ada',
        'password': ' pass word ',
      });
    });

    test('acceptance update sends the reason and only the given settings', () async {
      respond = (_) => _json({'message': 'ok', 'settings': {'frequency_days': 14}});
      final settings = await ApiService.updateCalibrationAcceptance(
        reason: 'Shorter interval after the audit',
        settings: {'frequency_days': 14},
      );
      expect(sent.single.method, 'PUT');
      expect(sent.single.url.path, '/api/calibration/acceptance');
      expect(jsonDecode(sent.single.body), {
        'reason': 'Shorter interval after the audit',
        'settings': {'frequency_days': 14},
      });
      expect(settings, {'frequency_days': 14});
    });

    test('due status and record detail', () async {
      await ApiService.getCalibrationDueStatus(sensorId: 'PH-001');
      expect(sent.last.url.path, '/api/calibration/due-status');
      expect(sent.last.url.queryParameters, {'sensor_id': 'PH-001'});
      await ApiService.getCalibrationDueStatus();
      expect(sent.last.url.hasQuery, isFalse);

      respond = (_) => _json({'calibration': _record(1)});
      final record = await ApiService.getCalibration('CAL-20260131-001');
      expect(sent.last.url.path, '/api/calibration/history/CAL-20260131-001');
      expect(record['review_stage'], 'PREPARED');
    });
  });

  group('widgets', () {
    late List<http.Request> sent;

    /// Replaceable per test; null falls through to the default backend.
    http.Response? Function(http.Request request)? override;

    /// What the mocked instrument holds.
    late bool reauthenticated;
    late Map<String, dynamic> signatures;
    late Set<int> invalidatedIds;

    Future<http.Response> backend(http.Request request) async {
      sent.add(request);
      final custom = override?.call(request);
      if (custom != null) return custom;
      final path = request.url.path;
      if (path == '/api/auth/me') {
        return _json({'id': 1, 'username': 'admin', 'permissions': _permissions});
      }
      if (path == '/api/auth/reauthenticate') {
        if (jsonDecode(request.body)['password'] != 'right') {
          return _json({'detail': 'Incorrect password.'}, 400);
        }
        reauthenticated = true;
        return _json({'message': 'Password confirmed', 'valid_for_seconds': 300});
      }
      if (path == '/api/signatures/meanings') return _json(_meaningsJson);
      if (path == '/api/signatures' && request.method == 'GET') return _json(signatures);
      if (path == '/api/signatures' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['username'] != 'admin') {
          return _json({'detail': 'Users cannot sign on behalf of another account.'}, 403);
        }
        if (body['password'] != 'right') {
          return _json({'detail': 'Incorrect password. The record was not signed.'}, 400);
        }
        signatures = _signatureStatus(
          stage: 'PREPARED',
          signatures: [
            {..._preparedSignature, 'username': 'admin', 'full_name': null, 'remarks': body['remarks']},
          ],
          allowed: const [],
          blocked: const {
            'REVIEWED_BY': 'The same person cannot sign more than one stage of a record: you '
                "already signed it as 'Prepared By'.",
          },
        );
        return _json(signatures);
      }
      if (path == '/api/calibration/status') {
        return _json({
          'calibration_active': false,
          'active_sensor_id': null,
          'buffer_values_3pt': [4.01, 7.0, 10.01],
          'buffer_values_5pt': [1.68, 4.01, 7.0, 10.01, 12.45],
          'slope_bands': <String, Object>{},
        });
      }
      Map<String, dynamic> record(int i) {
        final row = _record(i);
        if (invalidatedIds.contains(i)) {
          row
            ..['invalidated'] = true
            ..['usable'] = false
            ..['invalidation_reason'] = 'Wrong buffer lot was used'
            ..['invalidated_at'] = '2026-02-01 10:00:00'
            ..['invalidated_by_username'] = 'admin';
        }
        return row;
      }

      if (path == '/api/calibration/history') {
        return _json({'calibrations': [for (var i = 1; i <= 4; i++) record(i)]});
      }
      final invalidate =
          RegExp(r'^/api/calibration/history/CAL-20260131-00(\d)/invalidate$').firstMatch(path);
      if (invalidate != null) {
        if (!reauthenticated) return _reauthRequired();
        invalidatedIds.add(int.parse(invalidate.group(1)!));
        return _json({'message': 'Calibration invalidated', 'sensor_id': 'PH-001'});
      }
      final detail = RegExp(r'^/api/calibration/history/CAL-20260131-00(\d)$').firstMatch(path);
      if (detail != null) return _json({'calibration': record(int.parse(detail.group(1)!))});
      if (path == '/api/calibration/due-status') {
        return _json({
          'sensors': [
            {
              'sensor_id': 'PH-001',
              'status': 'OVERDUE',
              'label': 'Calibration overdue',
              'message': 'Calibration was due on 2026-02-11 09:00. Recalibrate before measuring.',
              'due_at': '2026-02-11 09:00:00.000',
              'days_until_due': -3,
              'usable': false,
              'block_reason':
                  'Calibration was due on 2026-02-11 09:00. Recalibrate before measuring.',
            },
          ],
        });
      }
      if (path == '/api/calibration/acceptance' && request.method == 'GET') {
        return _json(_acceptanceJson);
      }
      if (path == '/api/calibration/acceptance') {
        return _json({'message': 'Calibration acceptance updated', 'settings': _acceptanceJson['settings']!});
      }
      if (path == '/api/sensors/PH-001') {
        return _json({
          'sensor': {'sensor_id': 'PH-001', 'device_id': 'DEVICE-ID-0001', 'capture_timer': 0},
        });
      }
      if (path == '/api/logs/temporary' || path == '/api/logs/all') {
        return _json({'logs': <Object>[], 'count': 0, 'total': 0});
      }
      return http.Response('{"detail":"not found"}', 404);
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      sent = [];
      override = null;
      reauthenticated = false;
      invalidatedIds = {};
      signatures = _signatureStatus();
      ApiClient.httpClient = MockClient(backend);
      ApiClient.authToken = 'test-token';
      await AuthService.getUser();
      sent.clear();
    });

    tearDown(() {
      ApiClient.authToken = null;
      DeviceStore.I.clear();
    });

    // ---- password confirmation -------------------------------------------

    Widget reauthHarness(Future<void> Function(BuildContext context) onPressed) =>
        _app(Builder(
          builder: (context) => TextButton(
            onPressed: () => onPressed(context),
            child: const Text('go'),
          ),
        ));

    testWidgets('reauth: asks for the password, retries a wrong one, then repeats the call once',
        (tester) async {
      Object? outcome;
      await tester.pumpWidget(reauthHarness((context) async {
        try {
          outcome = await Reauth.run(
            context,
            () => ApiService.invalidateCalibration('CAL-20260131-001', 'Wrong buffer lot used'),
          );
        } catch (e) {
          outcome = e;
        }
      }));
      await tester.tap(find.text('go'));
      await _settle(tester);

      expect(find.text('Confirm Your Password'), findsOneWidget);
      expect(find.textContaining('password of admin'), findsOneWidget);

      // Nothing typed: nothing is sent.
      await tester.tap(find.text('Confirm'));
      await _settle(tester);
      expect(find.text('Enter your password.'), findsOneWidget);
      expect(sent.where((r) => r.url.path == '/api/auth/reauthenticate'), isEmpty);

      _type(tester, find.byType(EditableText), 'wrong');
      await tester.tap(find.text('Confirm'));
      await _settle(tester);
      expect(find.text('Incorrect password.'), findsOneWidget);
      expect(find.text('Confirm Your Password'), findsOneWidget);
      expect(_text(tester, find.byType(EditableText)), isEmpty);
      expect(outcome, isNull);

      _type(tester, find.byType(EditableText), 'right');
      await tester.tap(find.text('Confirm'));
      await _settle(tester);
      expect(find.text('Confirm Your Password'), findsNothing);
      expect((outcome as Map)['message'], 'Calibration invalidated');

      expect(sent.map((r) => r.url.path).toList(), [
        '/api/calibration/history/CAL-20260131-001/invalidate',
        '/api/auth/reauthenticate',
        '/api/auth/reauthenticate',
        '/api/calibration/history/CAL-20260131-001/invalidate',
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reauth: cancelling raises ReauthCancelled and does not repeat the call',
        (tester) async {
      Object? outcome;
      await tester.pumpWidget(reauthHarness((context) async {
        try {
          outcome = await Reauth.run(
            context,
            () => ApiService.invalidateCalibration('CAL-20260131-001', 'Wrong buffer lot used'),
          );
        } catch (e) {
          outcome = e;
        }
      }));
      await tester.tap(find.text('go'));
      await _settle(tester);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);

      expect(outcome, isA<ReauthCancelled>());
      expect(sent, hasLength(1));
    });

    testWidgets('reauth: no dialog when the call succeeds or fails for another reason',
        (tester) async {
      reauthenticated = true;
      final outcomes = <Object?>[];
      await tester.pumpWidget(reauthHarness((context) async {
        try {
          outcomes.add(await Reauth.run(
            context,
            () => ApiService.invalidateCalibration('CAL-20260131-001', 'Wrong buffer lot used'),
          ));
        } catch (e) {
          outcomes.add(e);
        }
      }));
      await tester.tap(find.text('go'));
      await _settle(tester);
      expect(find.text('Confirm Your Password'), findsNothing);
      expect(outcomes.single, isA<Map>());

      override = (r) => r.url.path.endsWith('/invalidate')
          ? _json({'detail': 'This calibration is already invalidated'}, 409)
          : null;
      await tester.tap(find.text('go'));
      await _settle(tester);
      expect(find.text('Confirm Your Password'), findsNothing);
      expect((outcomes.last as ApiException).userMessage, 'This calibration is already invalidated');
    });

    // ---- signature panel and dialog --------------------------------------

    Widget panel() => _app(const SingleChildScrollView(
          padding: EdgeInsets.all(12),
          child: SignaturePanel(recordType: 'calibration', recordId: 'CAL-20260131-001'),
        ));

    testWidgets('signature panel: stage, history and the blocked reason', (tester) async {
      signatures = _signatureStatus(
        stage: 'PREPARED',
        signatures: [_preparedSignature],
        allowed: const [],
        blocked: const {
          'PREPARED_BY': "This record is Prepared; 'Prepared By' needs it to be Pending.",
          'REVIEWED_BY': 'You are not authorised to apply this signature.',
        },
      );
      await tester.pumpWidget(panel());
      await _settle(tester);

      final get = sent.firstWhere((r) => r.url.path == '/api/signatures');
      expect(get.url.queryParameters, {'record_type': 'calibration', 'record_id': 'CAL-20260131-001'});

      expect(find.text('Electronic signatures'), findsOneWidget);
      expect(find.text('Prepared'), findsOneWidget);
      expect(find.text('Prepared By'), findsOneWidget);
      expect(find.text('Ada Lovelace (ada) - Lab User'), findsOneWidget);
      expect(find.text('31/01/2026 10:15:30'), findsOneWidget);
      expect(find.text('Remarks: Checked against buffer lot 42'), findsOneWidget);
      expect(find.text('Sign'), findsNothing);
      expect(find.text('You are not authorised to apply this signature.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('signature panel: a load error can be retried', (tester) async {
      override = (r) => r.url.path == '/api/signatures' ? _json({'detail': 'Database is busy'}, 500) : null;
      await tester.pumpWidget(panel());
      await _settle(tester);
      expect(find.text('Database is busy'), findsOneWidget);

      override = null;
      await tester.tap(find.text('Retry'));
      await _settle(tester);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('This record has not been signed yet.'), findsOneWidget);
      expect(find.text('Sign'), findsOneWidget);
    });

    for (final size in sizes) {
      testWidgets(
          'sign dialog: empty user name, inline errors, then signs at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        _size(tester, size);
        SignatureStatus? changed;
        await tester.pumpWidget(_app(SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: SignaturePanel(
            recordType: 'calibration',
            recordId: 'CAL-20260131-001',
            onChanged: (status) => changed = status,
          ),
        )));
        await _settle(tester);
        expect(find.text('Pending'), findsOneWidget);

        await tester.tap(find.text('Sign'));
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Electronic Signature'), findsOneWidget);
        expect(find.text(SignatureMeanings.statement), findsOneWidget);
        expect(find.text('Prepared By'), findsOneWidget); // the only allowed meaning

        final fields = find.byType(EditableText);
        expect(fields, findsNWidgets(3));
        // The signer is never prefilled, although "admin" is logged in.
        expect(_text(tester, fields.at(0)), isEmpty);
        expect(_text(tester, fields.at(1)), isEmpty);

        Future<void> submit() async {
          await tester.ensureVisible(find.text('Sign Record'));
          await tester.pump();
          await tester.tap(find.text('Sign Record'));
          await _settle(tester);
        }

        // Nothing typed: nothing is sent.
        await submit();
        expect(find.text('Enter your user name.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);
        expect(sent.where((r) => r.method == 'POST'), isEmpty);

        // Somebody else's name: the backend refuses, the dialog stays open.
        _type(tester, fields.at(0), 'ada');
        _type(tester, fields.at(1), 'right');
        await submit();
        expect(find.text('Users cannot sign on behalf of another account.'), findsOneWidget);
        expect(find.text('Electronic Signature'), findsOneWidget);
        expect(_text(tester, fields.at(1)), isEmpty, reason: 'password cleared');
        expect(_text(tester, fields.at(0)), 'ada');

        // Wrong password.
        _type(tester, fields.at(0), 'admin');
        _type(tester, fields.at(1), 'wrong');
        await submit();
        expect(find.text('Incorrect password. The record was not signed.'), findsOneWidget);
        expect(_text(tester, fields.at(1)), isEmpty, reason: 'password cleared');
        expect(changed, isNull);

        _type(tester, fields.at(1), 'right');
        _type(tester, fields.at(2), ' Buffers verified ');
        await submit();
        expect(find.text('Electronic Signature'), findsNothing);

        final post = sent.lastWhere((r) => r.method == 'POST');
        expect(jsonDecode(post.body), {
          'record_type': 'calibration',
          'record_id': 'CAL-20260131-001',
          'meaning': 'PREPARED_BY',
          'username': 'admin',
          'password': 'right',
          'remarks': 'Buffers verified',
        });
        expect(changed?.stage, 'PREPARED');
        expect(find.text('Prepared'), findsOneWidget);
        expect(find.text('Remarks: Buffers verified'), findsOneWidget);
        expect(find.text('Sign'), findsNothing);
        expect(find.textContaining('The same person cannot sign'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('sign dialog: a rejection needs its reason', (tester) async {
      _size(tester, const Size(800, 480));
      SignatureStatus? result;
      await tester.pumpWidget(_app(Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await EsignDialog.show(
            context,
            recordType: 'calibration',
            recordId: 'CAL-20260131-001',
            allowedMeanings: const ['REVIEWED_BY', 'REJECTED_BY'],
          ),
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await _settle(tester);

      // Built-in labels, limited to what is allowed.
      expect(find.text('Checked/Reviewed By'), findsOneWidget);
      expect(find.text('Optional; up to 500 characters'), findsOneWidget);
      await tester.tap(find.text('Checked/Reviewed By'));
      await _settle(tester);
      expect(find.text('Prepared By'), findsNothing);
      expect(find.text('Approved By'), findsNothing);
      await tester.tap(find.text('Rejected By').last);
      await _settle(tester);
      expect(find.text('Required; up to 500 characters'), findsOneWidget);
      expect(find.text('Reason for rejection'), findsOneWidget);

      final fields = find.byType(EditableText);
      _type(tester, fields.at(0), 'admin');
      _type(tester, fields.at(1), 'right');
      await tester.ensureVisible(find.text('Sign Record'));
      await tester.tap(find.text('Sign Record'));
      await _settle(tester);
      expect(find.text('Enter the reason for the rejection.'), findsOneWidget);
      expect(sent.where((r) => r.method == 'POST'), isEmpty);

      _type(tester, fields.at(2), 'x' * 501);
      await tester.pump();
      expect(find.text('501 / 500'), findsOneWidget);
      await tester.tap(find.text('Sign Record'));
      await _settle(tester);
      expect(find.text('Remarks cannot exceed 500 characters.'), findsOneWidget);
      expect(sent.where((r) => r.method == 'POST'), isEmpty);

      _type(tester, fields.at(2), 'Slope drifted since the last check');
      await tester.pump();
      await tester.tap(find.text('Sign Record'));
      await _settle(tester);
      final post = sent.singleWhere((r) => r.method == 'POST');
      expect(jsonDecode(post.body)['meaning'], 'REJECTED_BY');
      expect(jsonDecode(post.body)['remarks'], 'Slope drifted since the last check');
      expect(result, isNotNull);
      expect(tester.takeException(), isNull);
    });

    // ---- calibration ------------------------------------------------------

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      ReadingHistory.I.stopAll();
      await tester.pump(const Duration(seconds: 2));
    }

    for (final size in sizes) {
      testWidgets(
          'calibration tab: due status, pills and record detail at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        _size(tester, size);
        DeviceStore.I.updateSensors({'PH-001': _live(calibrationStatus: 'OVERDUE')}, replace: true);

        await tester.pumpWidget(_app(SensorDetailWithTabs(sensorId: 'PH-001', onBack: () {})));
        await _settle(tester);
        // Header chip (short wording).
        expect(find.text('Cal. overdue'), findsOneWidget);

        await tester.tap(find.widgetWithText(Tab, 'Calibration'));
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Calibration overdue'), findsOneWidget);
        expect(
          find.text('Calibration was due on 2026-02-11 09:00. Recalibrate before measuring.'),
          findsOneWidget,
        );

        // No delete anywhere; invalidate only for records still in force.
        expect(find.byTooltip('Delete'), findsNothing);
        expect(find.byIcon(Icons.delete_outline), findsNothing);
        await tester.tap(find.text('13/01/2026 09:00'));
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Calibration CAL-20260131-003'), findsOneWidget);
        expect(find.text('Acceptance profile', skipOffstage: false), findsOneWidget);
        expect(find.text('90–105 %', skipOffstage: false), findsOneWidget);
        expect(find.text('Electronic signatures', skipOffstage: false), findsOneWidget);
        expect(
          sent.where((r) => r.url.path == '/api/calibration/history/CAL-20260131-003'),
          hasLength(1),
        );
        expect(
          sent.where((r) =>
              r.url.path == '/api/signatures' &&
              r.url.queryParameters['record_type'] == 'calibration' &&
              r.url.queryParameters['record_id'] == 'CAL-20260131-003'),
          hasLength(1),
        );
        await tester.tap(find.text('Close'));
        await _settle(tester);
        expect(tester.takeException(), isNull);
        await finish(tester);
      });
    }

    testWidgets('history: result, review stage and invalidated pills; old records show a dash',
        (tester) async {
      _size(tester, const Size(1024, 1400));
      final controller = CalibrationController('PH-001');
      addTearDown(controller.dispose);
      await tester.pumpWidget(_app(ListenableBuilder(
        listenable: controller,
        builder: (_, __) => CalibrationHistoryPanel(controller: controller),
      )));
      await tester.runAsync(controller.loadHistory);
      await _settle(tester);

      expect(find.text('PASS'), findsNWidgets(2)); // records 1 and 3
      expect(find.text('FAIL'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('Prepared'), findsOneWidget);
      expect(find.text('Pending'), findsNWidgets(3));
      expect(find.text('Invalidated'), findsOneWidget);
      expect(find.byTooltip('Invalidate'), findsNWidgets(3));
      expect(find.byTooltip('Delete'), findsNothing);
      // The newest record in use: the old one (4); never the invalidated (3)
      // or the failed (2) one.
      expect(controller.lastCalibration?.calibrationId, 'CAL-20260131-004');
      expect(tester.takeException(), isNull);
    });

    testWidgets('invalidate: reason, password confirmation, then the list refreshes',
        (tester) async {
      _size(tester, const Size(1024, 1400));
      final controller = CalibrationController('PH-001');
      addTearDown(controller.dispose);
      await tester.pumpWidget(_app(ListenableBuilder(
        listenable: controller,
        builder: (_, __) => CalibrationHistoryPanel(controller: controller),
      )));
      await tester.runAsync(controller.loadHistory);
      await _settle(tester);
      sent.clear();

      // Newest first: record 4 is the first row.
      await tester.tap(find.byTooltip('Invalidate').first);
      await _settle(tester);
      expect(find.text('Invalidate Calibration'), findsOneWidget);

      // The reason is mandatory.
      await tester.tap(find.widgetWithText(ElevatedButton, 'Invalidate'));
      await _settle(tester);
      expect(find.text('Enter a reason.'), findsOneWidget);
      expect(sent, isEmpty);

      _type(tester, find.byType(EditableText), 'Wrong buffer lot was used');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Invalidate'));
      await _settle(tester);

      expect(find.text('Confirm Your Password'), findsOneWidget);
      _type(tester, find.byType(EditableText), 'right');
      await tester.tap(find.text('Confirm'));
      await _settle(tester);
      expect(find.text('Calibration invalidated.'), findsOneWidget);

      final posts = sent.where((r) => r.url.path.endsWith('/invalidate')).toList();
      expect(posts, hasLength(2), reason: 'once refused, once after the confirmation');
      expect(posts.last.url.path, '/api/calibration/history/CAL-20260131-004/invalidate');
      expect(jsonDecode(posts.last.body), {'reason': 'Wrong buffer lot was used'});
      expect(sent.where((r) => r.method == 'DELETE'), isEmpty);
      expect(sent.last.url.path, anyOf('/api/calibration/history', '/api/calibration/due-status'));

      expect(find.text('Invalidated'), findsNWidgets(2));
      expect(find.byTooltip('Invalidate'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    for (final size in sizes) {
      testWidgets(
          'record detail: failed and invalidated records at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        _size(tester, size);
        for (final i in [2, 3, 4]) {
          await tester.pumpWidget(_app(Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) =>
                    CalibrationDetailDialog(calibration: CalibrationData.fromJson(_record(i))),
              ),
              child: Text('open $i'),
            ),
          )));
          await tester.tap(find.text('open $i'));
          await _settle(tester);
          expect(tester.takeException(), isNull, reason: 'record $i');
          expect(find.text('Calibration CAL-20260131-00$i'), findsOneWidget);
          if (i == 2) {
            expect(find.text('FAIL'), findsWidgets);
            expect(find.textContaining('recorded, not applied to the sensor'), findsOneWidget);
            expect(find.text('• Slope 84.2 % is outside 90-105 %.'), findsOneWidget);
            expect(find.text('Invalidate'), findsOneWidget);
          }
          if (i == 3) {
            expect(find.text('This record was invalidated and is not in use.'), findsOneWidget);
            expect(find.text('Wrong buffer lot was used for pH 7'), findsOneWidget);
            expect(find.text('qa.manager'), findsOneWidget);
            expect(find.text('Invalidate'), findsNothing);
          }
          if (i == 4) {
            expect(find.text('—'), findsWidgets);
            expect(find.text('No acceptance profile is stored with this record.',
                skipOffstage: false), findsOneWidget);
          }
          await tester.tap(find.text('Close'));
          await _settle(tester);
        }
      });
    }

    testWidgets('finalize: a FAIL is shown in red with its reasons and is not applied',
        (tester) async {
      _size(tester, const Size(800, 480));
      var active = true;
      override = (r) {
        final path = r.url.path;
        if (path == '/api/calibration/status') {
          return _json({
            'calibration_active': active,
            'active_sensor_id': active ? 'PH-001' : null,
            'started_by': active ? 'admin' : null,
            'active_buffers': active ? [4.01, 7.0, 10.01] : <double>[],
            'captured_voltages': active ? [2100.0, 1925.0, 1750.5] : <double>[],
            'buffer_values_3pt': [4.01, 7.0, 10.01],
            'buffer_values_5pt': [1.68, 4.01, 7.0, 10.01, 12.45],
            'slope_bands': <String, Object>{},
          });
        }
        if (path == '/api/calibration/finalize') {
          active = false;
          return _json(_finalizeFail);
        }
        return null;
      };
      DeviceStore.I.updateSensors({'PH-001': _live(calibrationStatus: 'VALID')}, replace: true);

      await tester.pumpWidget(_app(SensorDetailWithTabs(sensorId: 'PH-001', onBack: () {})));
      await _settle(tester);
      await tester.tap(find.widgetWithText(Tab, 'Calibration'));
      await _settle(tester);
      await tester.ensureVisible(find.text('Complete calibration'));
      await tester.tap(find.text('Complete calibration'));
      await _settle(tester);

      expect(find.text('Calibration failed'), findsOneWidget);
      expect(
        find.text('FAIL - the calibration was recorded but NOT applied to the sensor.'),
        findsOneWidget,
      );
      expect(find.text('• Slope 84.2 % is outside 90-105 %.'), findsOneWidget);
      expect(find.textContaining('Next calibration due'), findsNothing);
      expect(find.text('Δ 0.080 pH', skipOffstage: false), findsOneWidget);
      expect(find.text('Δ 0.010 pH', skipOffstage: false), findsOneWidget);
      expect(
        find.text('Acceptance limits: Slope 90-105 %   Offset ±30 mV   Deviation ≤ 0.05 pH',
            skipOffstage: false),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('finalize: a PASS is shown in green with the next due date', (tester) async {
      _size(tester, const Size(800, 480));
      var active = true;
      override = (r) {
        final path = r.url.path;
        if (path == '/api/calibration/status') {
          return _json({
            'calibration_active': active,
            'active_sensor_id': active ? 'PH-001' : null,
            'active_buffers': active ? [4.01, 7.0, 10.01] : <double>[],
            'captured_voltages': active ? [2100.0, 1925.0, 1750.5] : <double>[],
            'buffer_values_3pt': [4.01, 7.0, 10.01],
            'buffer_values_5pt': [1.68, 4.01, 7.0, 10.01, 12.45],
            'slope_bands': <String, Object>{},
          });
        }
        if (path == '/api/calibration/finalize') {
          active = false;
          return _json({
            ..._finalizeFail,
            'accepted': true,
            'result': 'PASS',
            'failure_reasons': <String>[],
            'slope_average': 98.4,
            'slope_status': 'Excellent',
            'max_deviation_ph': 0.012,
            'next_due_at': '2026-03-03 09:30:00.000',
            'message': 'Calibration completed for PH-001. Slope: 98.4% (Excellent)',
          });
        }
        return null;
      };
      DeviceStore.I.updateSensors({'PH-001': _live(calibrationStatus: 'VALID')}, replace: true);

      await tester.pumpWidget(_app(SensorDetailWithTabs(sensorId: 'PH-001', onBack: () {})));
      await _settle(tester);
      await tester.tap(find.widgetWithText(Tab, 'Calibration'));
      await _settle(tester);
      await tester.ensureVisible(find.text('Complete calibration'));
      await tester.tap(find.text('Complete calibration'));
      await _settle(tester);

      expect(find.text('Calibration passed'), findsOneWidget);
      expect(find.textContaining('PASS - the calibration met the acceptance limits'), findsOneWidget);
      expect(find.text('Next calibration due: 03/03/2026 09:30'), findsOneWidget);
      expect(find.textContaining('NOT applied'), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('sensor card shows the calibration status next to Offline', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final width in [180.0, 220.0, 320.0]) ...[
                SensorCard(
                  width: width,
                  height: 230,
                  sensorId: 'PH-001',
                  sensorData: _live(calibrationStatus: 'VALID'),
                ),
                SensorCard(
                  width: width,
                  height: 230,
                  sensorId: 'PH-002',
                  sensorData: _live(calibrationStatus: 'NOT_CALIBRATED', online: false),
                ),
              ],
              SensorCard(width: 200, height: 230, sensorId: 'PH-003', sensorData: _live()),
              SensorCard(
                width: 200,
                height: 230,
                sensorId: 'PH-004',
                sensorData: _live(calibrationStatus: 'DUE_SOON'),
              ),
            ],
          ),
        ),
      ));
      expect(find.text('Calibrated'), findsNWidgets(3));
      expect(find.text('Not calibrated'), findsNWidgets(3));
      expect(find.text('Offline'), findsNWidgets(3));
      expect(find.text('Cal. due soon'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // ---- acceptance settings ---------------------------------------------

    for (final size in sizes) {
      testWidgets(
          'acceptance screen validates and saves only what changed at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        _size(tester, size);
        await tester.pumpWidget(_app(Padding(
          padding: const EdgeInsets.all(12),
          child: CalibrationAcceptanceScreen(onBack: () {}),
        )));
        await _settle(tester);
        expect(tester.takeException(), isNull);

        expect(find.text('Calibration Acceptance'), findsOneWidget);
        expect(find.textContaining('Changes apply to future calibrations only'), findsOneWidget);
        expect(find.text('Minimum slope'), findsOneWidget);
        expect(find.text('Allowed: 50–100, default 90'), findsOneWidget);

        // Out of range: nothing is sent.
        final first = find.byType(EditableText).first;
        expect(_text(tester, first), '90');
        _type(tester, first, '40');
        await tester.tap(find.text('Save'));
        await _settle(tester);
        expect(find.text('Must be between 50 and 100.'), findsOneWidget);
        expect(sent.where((r) => r.method == 'PUT'), isEmpty);

        _type(tester, first, '92.5');
        await tester.tap(find.text('Save'));
        await _settle(tester);
        expect(find.text('Reason for Change'), findsOneWidget);
        expect(find.textContaining('applies to future calibrations only'), findsOneWidget);
        _type(tester, find.byType(EditableText).last, 'Tighter limit after the audit');
        await tester.tap(find.text('Continue'));
        await _settle(tester);

        final put = sent.singleWhere((r) => r.method == 'PUT');
        expect(put.url.path, '/api/calibration/acceptance');
        expect(jsonDecode(put.body), {
          'reason': 'Tighter limit after the audit',
          'settings': {'slope_min_pct': 92.5},
        });
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('acceptance screen: the warning must be shorter than the frequency',
        (tester) async {
      _size(tester, const Size(1024, 1400));
      await tester.pumpWidget(_app(Padding(
        padding: const EdgeInsets.all(12),
        child: CalibrationAcceptanceScreen(onBack: () {}),
      )));
      await _settle(tester);

      final fields = find.byType(EditableText);
      expect(fields, findsNWidgets(6));
      _type(tester, fields.at(4), '5'); // frequency
      await tester.tap(find.text('Save'));
      await _settle(tester);
      expect(find.text('Must be shorter than the calibration frequency.'), findsOneWidget);
      expect(sent.where((r) => r.method == 'PUT'), isEmpty);

      await tester.tap(find.text('Reset to defaults'));
      await _settle(tester);
      expect(find.text('Must be shorter than the calibration frequency.'), findsNothing);
      await tester.tap(find.text('Save'));
      await _settle(tester);
      expect(find.text('Reason for Change'), findsNothing); // nothing changed
      expect(sent.where((r) => r.method == 'PUT'), isEmpty);
    });
  });
}
