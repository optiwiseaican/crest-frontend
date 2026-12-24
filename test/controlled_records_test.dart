import 'dart:convert';

import 'package:crest_ui/models/backup.dart';
import 'package:crest_ui/models/calibration_data.dart';
import 'package:crest_ui/models/device_data.dart';
import 'package:crest_ui/models/log_entry.dart';
import 'package:crest_ui/models/managed_file.dart';
import 'package:crest_ui/models/probe.dart';
import 'package:crest_ui/models/system_health.dart';
import 'package:crest_ui/screens/alert/alert_screen.dart';
import 'package:crest_ui/screens/devices/devices_page.dart';
import 'package:crest_ui/screens/file_manager/file_manager_screen.dart';
import 'package:crest_ui/screens/login_screen/first_run_setup_form.dart';
import 'package:crest_ui/screens/login_screen/login_screen.dart';
import 'package:crest_ui/screens/probes/probe_picker_dialog.dart';
import 'package:crest_ui/screens/probes/probes_screen.dart';
import 'package:crest_ui/screens/roles/create_edit_role_screen.dart';
import 'package:crest_ui/screens/roles/roles_management_screen.dart';
import 'package:crest_ui/screens/sensor_detail/calibration/calibration_history_panel.dart';
import 'package:crest_ui/screens/sensor_detail/new_sensor_details_page.dart';
import 'package:crest_ui/screens/sensor_detail/widgets/log_detail_dialog.dart';
import 'package:crest_ui/screens/sensor_detail/widgets/logging_controls_card.dart';
import 'package:crest_ui/screens/sensor_detail/widgets/ui_kit.dart' show KioskTextField;
import 'package:crest_ui/screens/settings/backup_screen.dart';
import 'package:crest_ui/screens/settings/settings_page.dart';
import 'package:crest_ui/screens/settings/system_health_screen.dart';
import 'package:crest_ui/services/alert_service.dart';
import 'package:crest_ui/services/api_client.dart';
import 'package:crest_ui/services/api_service.dart';
import 'package:crest_ui/services/auth_service.dart';
import 'package:crest_ui/services/log_service.dart';
import 'package:crest_ui/services/records_service.dart';
import 'package:crest_ui/services/role_service.dart';
import 'package:crest_ui/state/device_store.dart';
import 'package:crest_ui/state/reading_history.dart';
import 'package:crest_ui/widgets/change_reason.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _allPermissions = [
  'view_historical_data', 'export_data', 'create_manual_logs', 'print_reports',
  'perform_calibration', 'view_calibration_history', 'delete_logs', 'configure_device',
  'edit_sensor_settings', 'view_device_status', 'manage_probes', 'retire_probes',
  'override_probe_restriction', 'manage_roles',
  'assign_roles', 'manage_users', 'configure_alerts', 'view_alert_history',
  'file_manager_view', 'file_manager_download', 'file_manager_manage',
  'backup_restore_data', 'view_system_logs', 'esign_prepare',
];

const _reasonRequiredDetail = 'A reason for this change is required (10 to 500 characters).';
const _blockReason =
    'No probe is in service on PH-001. Register and activate a probe before calibrating or measuring.';

http.Response _json(Object body, [int status = 200, Map<String, String> headers = const {}]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json', ...headers});

http.Response _reauthRequired() => _json(
    {'detail': 'Please confirm your password to continue.'},
    403,
    {'x-reason': 'REAUTHENTICATION_REQUIRED'});

http.Response _reasonRequired([String detail = _reasonRequiredDetail]) =>
    _json({'detail': detail}, 400, {'x-reason': 'CHANGE_REASON_REQUIRED'});

/// The reason a request carried in its `X-Change-Reason` header, decoded.
String? _reasonOf(http.Request request) {
  final raw = request.headers['x-change-reason'];
  return raw == null ? null : Uri.decodeComponent(raw);
}

Widget _app(Widget child) => MaterialApp(
      builder: OnscreenKeyboard.builder(),
      home: Scaffold(body: child),
    );

/// Writes to the field's controller, as the on-screen keyboard does.
void _type(WidgetTester tester, Finder field, String text) {
  tester.widget<EditableText>(field).controller.text = text;
}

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

/// A button of type [T] (including its `.icon` variant) showing [label].
Finder _button<T extends ButtonStyleButton>(String label, {bool skipOffstage = true}) =>
    find.ancestor(
      of: find.text(label, skipOffstage: skipOffstage),
      matching: find.byWidgetPredicate((widget) => widget is T, skipOffstage: skipOffstage),
    );

/// Fails with the full description (including the widget at fault) when a
/// layout or build error was reported.
void _noError(WidgetTester tester) {
  final error = tester.takeException();
  if (error is FlutterError) fail(error.toStringDeep());
  expect(error, isNull);
}

String _label(Size size) => '${size.width.toInt()}x${size.height.toInt()}';

/// Types a reason into the reason dialog on top and confirms it.
Future<void> _giveReason(WidgetTester tester, String reason, {String confirm = 'Continue'}) async {
  _type(tester, find.byType(EditableText).last, reason);
  await tester.tap(_button<ElevatedButton>(confirm).last);
  await _settle(tester);
}

/// Confirms the password in the re-authentication dialog on top.
Future<void> _confirmPassword(WidgetTester tester) async {
  expect(find.text('Confirm Your Password'), findsOneWidget);
  _type(tester, find.byType(EditableText).last, 'right');
  await tester.tap(_button<ElevatedButton>('Confirm'));
  await _settle(tester);
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _settle(tester);
}

/// Like [_tapVisible] inside a tab: only the nearest vertical list is
/// scrolled, never the tab view itself.
Future<void> _tapInTab(WidgetTester tester, Finder finder) async {
  await _scrollInTab(tester, finder);
  await tester.pump();
  await tester.tap(finder);
  await _settle(tester);
}

Future<void> _scrollInTab(WidgetTester tester, Finder finder) async {
  // A lazily built list may not have built the target yet: look from any
  // widget of the tab that is on screen.
  final anchor = finder.evaluate().isEmpty ? find.text('Interval') : finder;
  final scrollables = find.ancestor(of: anchor, matching: find.byType(Scrollable));
  for (final element in scrollables.evaluate()) {
    final scrollable = element.widget as Scrollable;
    if (axisDirectionToAxis(scrollable.axisDirection) != Axis.vertical) break;
    // Not scrollUntilVisible: it would also move the tab view sideways.
    for (var i = 0; i < 40 && finder.hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(find.byWidget(scrollable), const Offset(0, -40));
      await tester.pump();
    }
    break;
  }
  await tester.pump();
}

// ---- fixtures ---------------------------------------------------------------

Map<String, dynamic> _probe(
  String id, {
  String status = 'Active',
  String? sensorId = 'PH-001',
  Map<String, dynamic> extra = const {},
}) {
  const transitions = {
    'Registered': ['Active', 'Retired'],
    'Active': ['Restricted', 'Inactive', 'Retired'],
    'Restricted': ['Active', 'Inactive', 'Retired'],
    'Inactive': ['Active', 'Retired'],
    'Retired': <String>[],
  };
  return {
    'probe_id': id,
    'name': 'Bench probe $id',
    'probe_type': 'Combination glass',
    'measurement_type': 'PH',
    'operational_life_months': 12,
    'calibration_interval_days': 0,
    'serial_number': 'SN-$id-0001',
    'manufacturer': 'Mettler Toledo',
    'model': 'InLab Expert Pro-ISM',
    'sensor_id': sensorId,
    'status': status,
    'notes': 'Glass electrode, 3 mol/L KCl',
    'registered_at': '2026-01-10 09:00:00',
    'registered_by_username': 'admin',
    'activated_at': status == 'Registered' ? null : '2026-01-11 09:00:00',
    'retired_at': null,
    'allowed_transitions': transitions[status],
    'status_meaning': _statusMeanings[status],
    'condition': status,
    'fitted_sensor_id': status == 'Active' ? sensorId : null,
    'has_photo': false,
    'use': {
      'allowed': status == 'Active',
      'overridable': false,
      'message': status == 'Active' ? '' : 'Probe $id is $status.',
    },
    'expiry': {'expiry_date': '2027-01-10', 'days_remaining': 200},
    'calibration': {'count': 3, 'failed_count': 1, 'status': 'VALID', 'label': 'Valid'},
    'trend': {
      'status': 'WARNING',
      'label': 'Warning',
      'summary': 'Slope has fallen 5.1% from the baseline 99.0%. Schedule an inspection.',
      'baseline_slope': 99.0,
      'latest_slope': 94.0,
      'change_from_previous': -5.0,
    },
    'usage': {'sessions': 2, 'readings': 14, 'duration_seconds': 7500, 'last_used_by': 'admin'},
    ...extra,
  };
}

const _statusMeanings = {
  'Registered': 'Recorded but not yet in service.',
  'Active': 'Available for calibration and measurement.',
  'Restricted': 'Blocked until it is activated again.',
  'Inactive': 'Taken out of service. Can be activated again.',
  'Retired': 'Permanently out of service.',
};

Map<String, dynamic> _probesJson() => {
      'probes': [
        _probe('PRB-001'),
        _probe('PRB-002', status: 'Registered', sensorId: null),
        _probe('PRB-003', status: 'Retired', sensorId: null),
      ],
      'statuses': [
        for (final entry in _statusMeanings.entries)
          {'key': entry.key, 'meaning': entry.value, 'allowed_transitions': <String>[]},
      ],
    };

Map<String, dynamic> _file(int i, {String status = 'ACTIVE', int version = 1}) => {
      'file_id': 'FILE-CAL-20260131-00$i',
      'file_name': 'calibration_report_CAL-20260131-001_v$version.pdf',
      'file_type': 'pdf',
      'category': 'CALIBRATION_REPORT',
      'category_label': 'Calibration report',
      'report_type': 'calibration_record_pdf',
      'file_size': 48213 + i,
      'checksum': 'a3f5' * 16,
      'created_by_username': 'operator.with.long.name',
      'created_by_role': 'lab_manager',
      'created_at': '2026-01-31 10:15:30',
      'related_record_id': 'CAL-20260131-001',
      'sensor_id': 'PH-001',
      'version': version,
      'file_status': status,
      'status_reason': status == 'ACTIVE' ? null : 'Replaced after the review',
    };

Map<String, dynamic> _filesJson(List<Map<String, dynamic>> files, {int? total}) => {
      'files': files,
      'total': total ?? files.length,
      'categories': [
        {'key': 'CALIBRATION_REPORT', 'label': 'Calibration report'},
        {'key': 'MEASUREMENT_REPORT', 'label': 'Measurement report'},
        {'key': 'AUDIT_EXPORT', 'label': 'Audit trail export'},
        {'key': 'SYSTEM_EXPORT', 'label': 'System export'},
      ],
      'statuses': ['ACTIVE', 'ARCHIVED', 'SUPERSEDED', 'DELETED'],
    };

Map<String, dynamic> _backup(int i, {String type = 'FULL_MANUAL'}) => {
      'backup_id': 'BKP-20260131-10150$i',
      'file_name': 'BKP-20260131-10150$i.labbackup.zip',
      'backup_type': type,
      'created_at': '2026-01-31 10:15:0$i',
      'created_by': 'admin',
      'size_bytes': 5 * 1024 * 1024 + i,
      'schema_version': 12,
      'file_count': 14,
      'checksum': 'b7c1' * 16,
      'status': 'VERIFIED',
      'safety_copy': type == 'PRE_RESTORE_SAFETY',
    };

Map<String, dynamic> _backupJson() => {
      'backups': [
        _backup(1),
        _backup(2, type: 'FULL_SCHEDULED'),
        _backup(3, type: 'PRE_RESTORE_SAFETY'),
      ],
      'schedule': {
        'enabled': true,
        'frequency': 'DAILY',
        'start_time': '02:00',
        'keep_count': 7,
        'directory': '',
        'effective_directory': '/home/pi/crest-backend/data/backups',
        'last_scheduled_run': '2026-01-31 02:00:00',
        'next_run': '2026-02-01 02:00:00',
        'frequencies': ['DAILY', 'WEEKLY', 'MONTHLY'],
      },
      'backup_in_progress': false,
      'restore_in_progress': false,
      'encrypted': false,
    };

Map<String, dynamic> _healthJson({String overall = 'Warning'}) => {
      'overall': overall,
      'affected': overall == 'Healthy' ? <String>[] : ['Storage', 'Backup'],
      'issue_count': overall == 'Healthy' ? 0 : 2,
      'components': [
        {
          'key': 'application',
          'name': 'Application',
          'status': 'Healthy',
          'message': 'Running.',
          'details': {'version': '2.4.0', 'uptime_seconds': 86400},
        },
        {
          'key': 'database',
          'name': 'Database',
          'status': 'Healthy',
          'message': 'Responding and consistent.',
          'details': {'size_bytes': 1048576, 'journal_mode': 'wal'},
        },
        {
          'key': 'storage',
          'name': 'Storage',
          'status': overall == 'Healthy' ? 'Healthy' : 'Warning',
          'message': overall == 'Healthy' ? 'Enough free space.' : 'Free space is running low.',
          'details': {'free_percent': 8.25, 'free_bytes': 900000000, 'path': '/home/pi/data'},
        },
        {
          'key': 'backup',
          'name': 'Backup',
          'status': overall == 'Healthy' ? 'Healthy' : 'Critical',
          'message': overall == 'Healthy'
              ? 'Backups are up to date.'
              : 'The last backup failed: disk full',
          'details': {'scheduled': true, 'frequency': 'DAILY', 'last_success': null},
        },
        {
          'key': 'sensors',
          'name': 'Sensors',
          'status': 'Healthy',
          'message': 'All sensors online and fit for use.',
          'details': {'configured': 3, 'online': 3, 'offline': 0, 'blocked': <String>[]},
        },
      ],
      'checked_at': '2026-01-31 10:15:30',
    };

Map<String, dynamic> _logRow(int i) => {
      'id': i,
      'user_id': 2,
      'user_name': 'operator.with.long.name',
      'date_time': '2026-01-31T10:15:${(i % 60).toString().padLeft(2, '0')}',
      'ph': 7.0 + i / 100,
      'temperature': 25.0,
      'temp_is_fallback': false,
      'field1': 'BATCH-2026-00$i',
      'field2': 'Product $i',
      'field3': 'Plant',
      'mode': 'Manual',
      'sensor_id': 'PH-001',
      'record_id': 'MEAS-20260131-1015${(i % 60).toString().padLeft(2, '0')}-ab12c$i',
      'timestamp_utc': '2026-01-31T04:45:00.000Z',
      'voltage_mv': 1650.25,
      'calibration_id': 'CAL-20260131-001',
      'probe_id': 'PRB-001',
      'user_role': 'lab_manager',
      'record_hash': '9f2c' * 16,
    };

DeviceData _live({String? blockReason, String? probeId, String? probeStatus}) =>
    DeviceData.fromJson({
      'sensor_id': 'PH-001',
      'friendly_name': 'Fermenter tank number one',
      'pH': '6.48',
      'temp': '25.0',
      'voltage_mv': '1650.25',
      'status': 'RUN',
      'connection_status': 'connected',
      'is_calibrated': true,
      'is_stable': true,
      'calibration_status': blockReason == null ? 'VALID' : 'NOT_CALIBRATED',
      'calibration_status_label': blockReason == null ? 'Calibrated' : 'Not calibrated',
      'calibration_block_reason': blockReason,
      'probe_id': probeId,
      'probe_status': probeStatus,
    });

void main() {
  const sizes = [Size(800, 480), Size(1024, 600), Size(700, 380)];

  // ==========================================================================
  // Models and pure helpers
  // ==========================================================================

  group('models', () {
    test('live frames carry the probe and the measurement gate, parsed defensively', () {
      final blocked = _live(blockReason: _blockReason);
      expect(blocked.calibrationBlockReason, _blockReason);
      expect(blocked.probeId, isNull);
      expect(blocked.probeStatus, isNull);

      final fitted = _live(probeId: 'PRB-001', probeStatus: 'Active');
      expect(fitted.calibrationBlockReason, isNull);
      expect(fitted.probeId, 'PRB-001');
      expect(fitted.probeStatus, 'Active');
      expect(fitted == _live(probeId: 'PRB-001', probeStatus: 'Active'), isTrue);
      expect(fitted == _live(probeId: 'PRB-001', probeStatus: 'Restricted'), isFalse);

      // Blank or wrongly typed values become null instead of throwing.
      final odd = DeviceData.fromJson(
          {'sensor_id': 'PH-001', 'probe_id': '  ', 'probe_status': 7, 'calibration_block_reason': ''});
      expect(odd.probeId, isNull);
      expect(odd.probeStatus, '7');
      expect(odd.calibrationBlockReason, isNull);
      expect(LoggingGuard.complianceBlock(odd), isNull);
      expect(LoggingGuard.complianceBlock(blocked), _blockReason);
      expect(LoggingGuard.complianceBlock(null), isNull);
    });

    test('a log row carries its record fields; old rows have none', () {
      final log = LogEntry.fromJson(_logRow(7));
      expect(log.recordId, 'MEAS-20260131-101507-ab12c7');
      expect(log.timestampUtc, '2026-01-31T04:45:00.000Z');
      expect(log.voltageMv, 1650.25);
      expect(log.calibrationId, 'CAL-20260131-001');
      expect(log.probeId, 'PRB-001');
      expect(log.userRole, 'lab_manager');
      expect(log.recordHash, hasLength(64));
      expect(LogEntry.fromJson(log.toJson()).recordId, log.recordId);

      final old = LogEntry.fromJson({'id': 1, 'ph': 7.0, 'date_time': '2025-01-01T10:00:00'});
      expect(old.recordId, isNull);
      expect(old.voltageMv, isNull);
      expect(old.recordHash, isNull);

      final rows = {for (final (label, value) in logDetailRows(log)) label: value};
      expect(rows['Record ID'], log.recordId);
      expect(rows['Recorded (UTC)'], '2026-01-31T04:45:00.000Z');
      expect(rows['Voltage'], '1650.25 mV');
      expect(rows['Calibration'], 'CAL-20260131-001');
      expect(rows['Probe'], 'PRB-001');
      expect(rows['Role'], 'Lab User');
      expect(rows['Record hash (SHA-256)'], log.recordHash);
      final oldRows = {for (final (label, value) in logDetailRows(old)) label: value};
      expect(oldRows['Record ID'], '--');
      expect(oldRows['Voltage'], '--');
    });

    test('record verification: valid, failed and legacy rows', () {
      final ok = LogVerification.fromJson({
        'valid': true,
        'verified_records': 120,
        'failed_record_ids': <String>[],
        'legacy_records_without_hash': 4,
      });
      expect(ok.valid, isTrue);
      expect(ok.headline, 'All 120 measurement records are unchanged.');
      expect(ok.legacyNote, contains('4 older records'));

      final bad = LogVerification.fromJson({
        'valid': false,
        'verified_records': 120,
        'failed_record_ids': ['MEAS-1', 'MEAS-2'],
        'legacy_records_without_hash': 0,
      });
      expect(bad.valid, isFalse);
      expect(bad.headline, startsWith('2 of 120'));
      expect(bad.legacyNote, isNull);

      // A contradictory answer is never shown as valid.
      expect(
        LogVerification.fromJson({'valid': true, 'failed_record_ids': ['MEAS-1']}).valid,
        isFalse,
      );
    });

    test('probes: statuses, allowed actions and events', () {
      final active = Probe.fromJson(_probe('PRB-001'));
      expect(active.allowedTransitions, ['Restricted', 'Inactive', 'Retired']);
      expect(active.makeAndModel, 'Mettler Toledo InLab Expert Pro-ISM');
      expect(active.expiryText, 'Expires 2027-01-10 (200 days left)');
      expect(active.canAssign, isTrue);
      expect(active.matches('toledo'), isTrue);
      expect(active.matches('ph-001'), isTrue);
      expect(active.matches('ph-002'), isFalse);
      expect(ProbeFilter.active.accepts(active), isTrue);

      final expired = Probe.fromJson(_probe('PRB-001', extra: {
        'condition': 'Expired',
        'use': {'allowed': false, 'overridable': true, 'message': 'Expired.'},
      }));
      expect(ProbeFilter.active.accepts(expired), isFalse);
      expect(ProbeFilter.expired.accepts(expired), isTrue);

      final retired = Probe.fromJson(_probe('PRB-003', status: 'Retired'));
      expect(retired.canAssign, isFalse);
      expect(retired.canEdit, isFalse);
      // A sparse row (no derived sections) is still readable.
      expect(Probe.fromJson({'probe_id': 'X'}).usable, isFalse);
      expect(() => Probe.fromJson({'serial_number': 'x'}), throwsFormatException);

      final event = ProbeEvent.fromJson({
        'event': 'status_changed',
        'old_status': 'Registered',
        'new_status': 'Active',
        'sensor_id': 'PH-001',
        'reason': 'Fitted after delivery check',
        'performed_by_username': 'admin',
        'created_at': '2026-01-11 09:00:00',
      });
      expect(event.label, 'Status changed');
      expect(event.transition, 'Registered → Active');
      expect(ProbeEvent.fromJson({'event': 'assigned', 'old_status': 'Inactive', 'new_status': 'Inactive'})
          .transition, isNull);

      expect(ProbeValidation.probeId(' '), isNull); // the instrument numbers it
      expect(ProbeValidation.probeId('PRB-9'), isNull);
      expect(ProbeValidation.probeId('PRB/9'), isNotNull);
      expect(ProbeValidation.probeId('x' * 61), isNotNull);
      expect(ProbeValidation.required('', 'the make', 80), 'Enter the make.');
      expect(ProbeValidation.optional('x' * 81, 80), isNotNull);
      expect(ProbeValidation.number('', 600), isNull);
      expect(ProbeValidation.number('601', 600), isNotNull);
      expect(ProbeValidation.number('1.5', 600), isNotNull);
    });

    test('managed files: actions follow the status', () {
      ManagedFile file(String status) => ManagedFile.fromJson(_file(1, status: status));
      expect(file('ACTIVE').canArchive, isTrue);
      expect(file('ACTIVE').canRestore, isFalse);
      expect(file('ACTIVE').canDelete, isTrue);
      expect(file('SUPERSEDED').canArchive, isTrue);
      expect(file('ARCHIVED').canArchive, isFalse);
      expect(file('ARCHIVED').canRestore, isTrue);
      expect(file('ARCHIVED').canDelete, isTrue);
      expect(file('DELETED').canRestore, isTrue);
      expect(file('DELETED').canDelete, isFalse);
      expect(file('DELETED').canDownload, isFalse);
      expect(file('ACTIVE').statusLabel, 'Active');
      expect(file('ACTIVE').sizeLabel, '47.1 KB');

      expect(formatBytes(0), '0 B');
      expect(formatBytes(812), '812 B');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
      expect(formatBytes(null), '--');

      final page = FileListPage.fromJson(_filesJson([_file(1), {'file_name': 'no id'}], total: 91));
      expect(page.files, hasLength(1)); // the malformed row is skipped
      expect(page.total, 91);
      expect(page.categories.map((c) => c.label), contains('Audit trail export'));
      expect(page.statuses, ['ACTIVE', 'ARCHIVED', 'SUPERSEDED', 'DELETED']);

      final verdict = FileVerification.fromJson(
          {'valid': false, 'verified_files': 12, 'failed_file_ids': ['FILE-1']});
      expect(verdict.valid, isFalse);
      expect(verdict.headline, '1 of 12 stored files are changed or missing.');
    });

    test('backup schedule: validation and only the changed keys', () {
      final overview = BackupOverview.fromJson(_backupJson());
      expect(overview.encrypted, isFalse);
      expect(overview.backups.map((b) => b.typeLabel), ['Manual', 'Scheduled', 'Safety copy']);
      expect(overview.backups.last.safetyCopy, isTrue);
      expect(overview.backups.first.saveName, ('BKP-20260131-101501.labbackup', 'zip'));

      final schedule = overview.schedule;
      expect(schedule.frequencies, ['DAILY', 'WEEKLY', 'MONTHLY']);
      expect(BackupSchedule.frequencyLabel('WEEKLY'), 'Weekly');

      expect(BackupSchedule.validateStartTime('02:00'), isNull);
      expect(BackupSchedule.validateStartTime('23:59'), isNull);
      expect(BackupSchedule.validateStartTime('24:00'), isNotNull);
      expect(BackupSchedule.validateStartTime('2:5'), isNotNull);
      expect(BackupSchedule.validateStartTime('two'), isNotNull);
      expect(BackupSchedule.normaliseStartTime('2:05'), '02:05');
      expect(BackupSchedule.validateKeepCount('1'), isNull);
      expect(BackupSchedule.validateKeepCount('999'), isNull);
      expect(BackupSchedule.validateKeepCount('0'), isNotNull);
      expect(BackupSchedule.validateKeepCount('1000'), isNotNull);
      expect(BackupSchedule.validateKeepCount('7.5'), isNotNull);

      Map<String, dynamic> changed({
        bool enabled = true,
        String frequency = 'DAILY',
        String startTime = '02:00',
        int keepCount = 7,
        String directory = '',
      }) =>
          schedule.changedFrom(
            enabled: enabled,
            frequency: frequency,
            startTime: startTime,
            keepCount: keepCount,
            directory: directory,
          );
      expect(changed(), isEmpty);
      expect(changed(startTime: '2:00'), isEmpty);
      expect(changed(enabled: false, keepCount: 14), {'enabled': false, 'keep_count': 14});
      expect(changed(frequency: 'WEEKLY', startTime: '3:30', directory: ' /mnt/usb '),
          {'frequency': 'WEEKLY', 'start_time': '03:30', 'directory': '/mnt/usb'});

      final verdict = BackupVerification.fromJson({'valid': true, 'problems': ['checksum mismatch']});
      expect(verdict.valid, isFalse);
    });

    test('system health: components, details and the summary', () {
      final health = SystemHealth.fromJson(_healthJson());
      expect(health.overall, 'Warning');
      expect(health.issueCount, 2);
      expect(health.summary, '2 parts need attention: Storage, Backup.');
      final storage = health.components.firstWhere((c) => c.key == 'storage');
      expect(storage.details, [
        ('Free percent', '8.25'),
        ('Free bytes', '900000000'),
        ('Path', '/home/pi/data'),
      ]);
      final backup = health.components.firstWhere((c) => c.key == 'backup');
      // Null details are left out; booleans read as Yes / No.
      expect(backup.details, [('Scheduled', 'Yes'), ('Frequency', 'DAILY')]);
      expect(HealthComponent.detailValue(<String>[]), '--');
      expect(HealthComponent.detailValue(['a', 'b']), 'a, b');
      expect(HealthComponent.detailValue(3.0), '3');

      final healthy = SystemHealth.fromJson(_healthJson(overall: 'Healthy'));
      expect(healthy.summary, 'Every part of the system is working normally.');
      expect(SystemHealth.fromJson(const {}).overall, 'Unknown');
    });

    test('first-run form checks', () {
      expect(FirstRunSetupValidation.username('ab'), isNotNull);
      expect(FirstRunSetupValidation.username(' abc '), isNull);
      expect(FirstRunSetupValidation.username('x' * 51), isNotNull);
      expect(FirstRunSetupValidation.fullName('  '), isNotNull);
      expect(FirstRunSetupValidation.fullName('Ada Lovelace'), isNull);
      expect(FirstRunSetupValidation.password(''), isNotNull);
      expect(FirstRunSetupValidation.password('x'), isNull);
    });
  });

  // ==========================================================================
  // Request shapes
  // ==========================================================================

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

    test('a change reason travels percent-encoded in X-Change-Reason', () async {
      const reason = 'Probe réplaced – 50 % drift, see CAPA #12';
      await ApiClient.put('/api/x', body: {'a': 1}, reason: '  $reason ');
      await ApiClient.post('/api/x', reason: reason);
      await ApiClient.delete('/api/x', reason: reason);
      for (final request in sent) {
        final header = request.headers['x-change-reason']!;
        expect(header, Uri.encodeComponent(reason));
        expect(header.codeUnits.every((c) => c < 128), isTrue, reason: 'headers must be ASCII');
        expect(_reasonOf(request), reason);
      }
      expect(sent.map((r) => r.method), ['PUT', 'POST', 'DELETE']);
    });

    test('without a reason no header is sent', () async {
      await ApiClient.put('/api/x', body: {'a': 1});
      await ApiClient.put('/api/x', body: {'a': 1}, reason: '   ');
      await ApiClient.get('/api/x');
      for (final request in sent) {
        expect(request.headers.containsKey('x-change-reason'), isFalse);
      }
    });

    test('the X-Reason header marks a missing change reason', () async {
      respond = (_) => _reasonRequired();
      await expectLater(
        ApiService.updateSensorName('PH-001', 'Tank 1'),
        throwsA(isA<ApiException>()
            .having((e) => e.needsChangeReason, 'needsChangeReason', isTrue)
            .having((e) => e.needsReauthentication, 'needsReauthentication', isFalse)
            .having((e) => e.userMessage, 'userMessage', _reasonRequiredDetail)),
      );
      respond = (_) => _json({'detail': 'Device ID cannot be empty'}, 400);
      await expectLater(
        ApiService.updateSensorDeviceId('PH-001', ''),
        throwsA(isA<ApiException>().having((e) => e.needsChangeReason, 'needs', isFalse)),
      );
    });

    test('every controlled sensor, buffer, alert and role change carries its reason', () async {
      const reason = 'Corrected after the audit';
      await ApiService.updateSensorName('PH-001', 'Tank 1', reason: reason);
      await ApiService.updateSensorDeviceId('PH-001', 'DEV-9', reason: reason);
      await ApiService.updateSensorSettings(sensorId: 'PH-001', captureTimer: 20, reason: reason);
      await ApiService.updateCalibrationBuffers(
          sensorId: 'PH-001', mode: '3_point', buffers: [4.0, 7.0, 10.0], reason: reason);
      await AlertService.updateSensorAlertSettings('ph', 'PH-001', {'min_value': 6.0}, reason: reason);
      await AlertService.updateSensorAlertSettings('ph', null, {'min_value': 6.0}, reason: reason);
      await RoleService.updateRole(roleId: 5, displayName: 'QA', reason: reason);
      await RoleService.updateRolePermissions(roleId: 5, permissions: ['export_data'], reason: reason);
      await RoleService.deleteRole(5, reason: reason);

      expect([for (final r in sent) '${r.method} ${r.url.path}'], [
        'PUT /api/sensors/PH-001/name',
        'PUT /api/sensors/PH-001/device-id',
        'PUT /api/sensors/PH-001/settings',
        'POST /api/calibration/buffers',
        'PUT /api/alerts/settings/ph',
        'PUT /api/alerts/settings/ph',
        'PUT /api/roles/5',
        'PUT /api/roles/5/permissions',
        'DELETE /api/roles/5',
      ]);
      for (final request in sent) {
        expect(_reasonOf(request), reason, reason: '${request.method} ${request.url.path}');
      }
      expect(jsonDecode(sent[0].body), {'friendly_name': 'Tank 1'});
      expect(jsonDecode(sent[2].body), {'capture_timer': 20});
      expect(sent[3].url.queryParameters, {'sensor_id': 'PH-001'});
      expect(sent[4].url.queryParameters, {'sensor_id': 'PH-001'});
      expect(sent[5].url.hasQuery, isFalse);
      expect(jsonDecode(sent[7].body), {'permissions': ['export_data']});
    });

    test('first-run setup needs no login', () async {
      ApiClient.authToken = null;
      respond = (request) => request.method == 'GET'
          ? _json({'setup_required': true, 'password_rules': 'At least 8 characters.'})
          : _json({'message': 'Administrator account created. You can now log in.', 'username': 'ada'});

      final status = await AuthService.getSetupStatus();
      expect(status, {'setup_required': true, 'password_rules': 'At least 8 characters.'});
      expect(sent.single.url.path, '/api/auth/setup-status');
      expect(sent.single.headers.containsKey('authorization'), isFalse);

      final answer = await AuthService.createFirstAdministrator(
        username: ' ada ',
        fullName: ' Ada Lovelace ',
        email: ' ada@lab.example ',
        password: ' S3cret-pass ',
      );
      expect(answer['username'], 'ada');
      expect(sent.last.method, 'POST');
      expect(sent.last.url.path, '/api/auth/setup');
      expect(sent.last.headers.containsKey('authorization'), isFalse);
      expect(jsonDecode(sent.last.body), {
        'username': 'ada',
        'email': 'ada@lab.example',
        'full_name': 'Ada Lovelace',
        'password': ' S3cret-pass ', // a password is never trimmed
      });
    });

    test('probe requests', () async {
      respond = (request) => request.method == 'GET' && request.url.path == '/api/probes'
          ? _json(_probesJson())
          : request.method == 'GET'
              ? _json({
                  'probe': _probe('PRB/1'),
                  'events': [
                    {'event': 'registered', 'new_status': 'Registered', 'created_at': '2026-01-10 09:00:00'},
                  ],
                })
              : _json({'message': 'Probe is now Active', 'probe': _probe('PRB/1')});

      final (probes, statuses) = await ProbeService.list();
      expect(probes, hasLength(3));
      expect(statuses.map((s) => s.key), _statusMeanings.keys);

      final profile = await ProbeService.get('PRB/1');
      expect(sent.last.url.toString(), endsWith('/api/probes/PRB%2F1'));
      expect(profile.probe.probeId, 'PRB/1');
      expect(profile.events.single.label, 'Registered');

      await ProbeService.register(
          {'probe_id': '', 'serial_number': 'SN-9', 'model': 'InLab', 'notes': null});
      expect(sent.last.method, 'POST');
      expect(sent.last.url.path, '/api/probes');
      expect(jsonDecode(sent.last.body), {'serial_number': 'SN-9', 'model': 'InLab'});

      expect(await ProbeService.changeStatus('PRB-9', 'Active', ' Fitted to the sensor '),
          'Probe is now Active');
      expect(sent.last.method, 'PUT');
      expect(sent.last.url.path, '/api/probes/PRB-9/status');
      expect(jsonDecode(sent.last.body), {'status': 'Active', 'reason': 'Fitted to the sensor'});

      await ProbeService.assign('PRB-9', null, 'Removed for cleaning');
      expect(sent.last.url.path, '/api/probes/PRB-9/assignment');
      expect(jsonDecode(sent.last.body), {'sensor_id': null, 'reason': 'Removed for cleaning'});
      await ProbeService.assign('PRB-9', 'PH-002', 'Moved to the second channel');
      expect(jsonDecode(sent.last.body),
          {'sensor_id': 'PH-002', 'reason': 'Moved to the second channel'});
    });

    test('file manager requests', () async {
      respond = (request) => request.url.path == '/api/files'
          ? _json(_filesJson([_file(1)], total: 91))
          : http.Response('{}', 200);

      final page = await FileService.list(
          category: 'AUDIT_EXPORT', status: 'ARCHIVED', search: ' CAL-1 ', limit: 50, offset: 50);
      expect(page.total, 91);
      expect(sent.last.url.queryParameters, {
        'category': 'AUDIT_EXPORT',
        'status': 'ARCHIVED',
        'search': 'CAL-1',
        'limit': '50',
        'offset': '50',
      });
      await FileService.list(includeDeleted: true, search: '  ');
      expect(sent.last.url.queryParameters, {'include_deleted': 'true', 'limit': '50', 'offset': '0'});

      await FileService.download('FILE-1', ' Sent to the customer ');
      expect(sent.last.method, 'GET');
      expect(sent.last.url.path, '/api/files/FILE-1/download');
      expect(sent.last.url.queryParameters, {'reason': 'Sent to the customer'});

      for (final action in ['archive', 'restore', 'delete']) {
        await FileService.changeStatus('FILE-1', action, 'No longer the current report');
        expect(sent.last.method, 'POST');
        expect(sent.last.url.path, '/api/files/FILE-1/$action');
        expect(jsonDecode(sent.last.body), {'reason': 'No longer the current report'});
      }

      await FileService.verifyAll();
      expect(sent.last.url.path, '/api/files/verify');
      await FileService.calibrationReport('CAL-20260131-001');
      expect(sent.last.url.path, '/api/calibration/history/CAL-20260131-001/report');
      await LogService.verifyRecords();
      expect(sent.last.url.path, '/api/logs/verify');
    });

    test('backup and health requests', () async {
      respond = (request) => request.url.path == '/api/backup/schedule'
          ? _json({'message': 'Backup schedule updated', 'schedule': _backupJson()['schedule']})
          : http.Response('{"message":"done"}', 200);

      await BackupService.create();
      expect('${sent.last.method} ${sent.last.url.path}', 'POST /api/backup');
      await BackupService.verify('BKP-1');
      expect('${sent.last.method} ${sent.last.url.path}', 'GET /api/backup/BKP-1/verify');
      await BackupService.download('BKP-1', 'Off-site copy for the quarter');
      expect(sent.last.url.path, '/api/backup/BKP-1/download');
      expect(sent.last.url.queryParameters, {'reason': 'Off-site copy for the quarter'});
      await BackupService.delete('BKP-1', 'Superseded by the newer backup');
      expect('${sent.last.method} ${sent.last.url.path}', 'POST /api/backup/BKP-1/delete');
      expect(jsonDecode(sent.last.body), {'reason': 'Superseded by the newer backup'});
      expect(await BackupService.restore('BKP-1', 'Database damaged by power loss'), 'done');
      expect('${sent.last.method} ${sent.last.url.path}', 'POST /api/backup/BKP-1/restore');
      expect(jsonDecode(sent.last.body), {'reason': 'Database damaged by power loss'});

      final schedule = await BackupService.updateSchedule(
          reason: ' Keep two weeks of backups ', settings: {'keep_count': 14});
      expect('${sent.last.method} ${sent.last.url.path}', 'PUT /api/backup/schedule');
      expect(jsonDecode(sent.last.body), {
        'reason': 'Keep two weeks of backups',
        'settings': {'keep_count': 14},
      });
      expect(schedule.keepCount, 7);

      await HealthService.get(refresh: false);
      expect(sent.last.url.path, '/api/system/health');
      expect(sent.last.url.queryParameters, {'refresh': 'false'});
      await HealthService.get();
      expect(sent.last.url.hasQuery, isFalse);
    });
  });

  // ==========================================================================
  // Widgets
  // ==========================================================================

  group('widgets', () {
    late List<http.Request> sent;
    late bool reauthenticated;
    late bool setupRequired;
    late String? blockReason;
    late Map<String, dynamic> filesAnswer;
    var currentProbe = <String, dynamic>{};
    http.Response? Function(http.Request request)? override;

    Future<http.Response> backend(http.Request request) async {
      sent.add(request);
      final custom = override?.call(request);
      if (custom != null) return custom;
      final path = request.url.path;
      final method = request.method;

      if (path == '/api/auth/me') {
        return _json({'id': 1, 'username': 'admin', 'role': 'admin', 'permissions': _allPermissions});
      }
      if (path == '/api/auth/reauthenticate') {
        if (jsonDecode(request.body)['password'] != 'right') {
          return _json({'detail': 'Incorrect password.'}, 400);
        }
        reauthenticated = true;
        return _json({'message': 'Password confirmed'});
      }
      if (path == '/api/auth/setup-status') {
        return _json({
          'setup_required': setupRequired,
          'password_rules': 'At least 8 characters with an uppercase letter and a digit.',
        });
      }
      if (path == '/api/auth/setup') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['password'] == 'weak') {
          return _json({'detail': 'Password must contain at least 8 characters.'}, 400);
        }
        return _json({
          'message': 'Administrator account created. You can now log in.',
          'username': body['username'],
        });
      }

      // ---- signatures (file detail) ----
      if (path == '/api/signatures/meanings') {
        return _json({
          'meanings': [
            {'key': 'PREPARED_BY', 'label': 'Prepared By', 'permission': 'esign_prepare', 'remarks_required': false},
          ],
          'record_types': [
            {'key': 'file', 'label': 'File'},
          ],
        });
      }
      if (path == '/api/signatures') {
        return _json({
          'record_type': request.url.queryParameters['record_type'],
          'record_id': request.url.queryParameters['record_id'],
          'version_id': 'V1',
          'stage': 'PENDING',
          'stage_label': 'Pending',
          'return_stage': null,
          'effective_stage': 'PENDING',
          'locked': false,
          'signatures': <Object>[],
          'allowed_meanings': ['PREPARED_BY'],
          'blocked_meanings': <String, String>{},
        });
      }

      // ---- probes ----
      if (path == '/api/probes' && method == 'GET') return _json(_probesJson());
      if (path == '/api/probes' && method == 'POST') {
        return _json({'message': 'Probe registered', 'probe': _probe('PRB-009', status: 'Registered')});
      }
      if (path == '/api/probes/selectable') {
        return _json({
          'probes': [
            _probe('PRB-001', extra: {'is_current': true, ...currentProbe}),
            _probe('PRB-007', sensorId: null),
          ],
        });
      }
      if (path == '/api/probes/select') return _json({'message': 'Probe recorded', 'switched': true});
      if (path == '/api/probes/override') return _json({'message': 'Override recorded.'});
      if (path == '/api/probes/usage') {
        return _json({'session_id': 41, 'probe_id': 'PRB-001', 'heartbeat_seconds': 50});
      }
      if (path == '/api/probes/usage/41') return _json({'open': true});
      if (path.endsWith('/audit') && path.startsWith('/api/probes/')) {
        return _json({
          'rows': [
            {
              'action': 'probe_updated',
              'timestamp': '2026-02-01 09:00:00',
              'performed_by_name': 'Admin',
              'old_value': 'name=Old',
              'new_value': 'name=New',
              'reason': 'Corrected the label',
            },
          ],
          'page': int.parse(request.url.queryParameters['page'] ?? '0'),
          'page_size': 20,
          'total': 21,
        });
      }
      if (path.startsWith('/api/probes/') && method == 'PUT' && path.split('/').length == 4) {
        return _json({'message': 'Probe updated'});
      }
      if (path.startsWith('/api/probes/') && method == 'GET') {
        return _json({
          'probe': _probe('PRB-001'),
          'calibrations': [
            for (final (i, slope) in const [94.0, 60.0, 99.0].indexed)
              {
                'calibration_id': 'CAL-$i',
                'timestamp': '2026-0${3 - i}-01 10:00:00',
                'sensor_id': 'PH-001',
                'mode': '3_point',
                'slope_average': slope,
                'offset_mv': 2.0 + i,
                'result_label': slope == 60 ? 'FAIL' : 'PASS',
                'accepted': slope != 60,
                'failure_reasons': slope == 60 ? ['Slope is too low.'] : <String>[],
              },
          ],
          'assignments': [
            {'sensor_id': 'PH-001', 'assigned_at': '2026-01-11 09:00:00', 'reason': 'First fitting'},
          ],
          'sessions': [
            {
              'sensor_id': 'PH-001',
              'username': 'admin',
              'started_at': '2026-02-01 09:00:00',
              'in_progress': true,
              'duration_seconds': 3900,
            },
          ],
          'events': [
            {
              'event': 'status_changed',
              'old_status': 'Registered',
              'new_status': 'Active',
              'sensor_id': 'PH-001',
              'reason': 'Fitted after the delivery check',
              'performed_by_username': 'admin',
              'created_at': '2026-01-11 09:00:00',
            },
            {
              'event': 'registered',
              'old_status': null,
              'new_status': 'Registered',
              'sensor_id': 'PH-001',
              'detail': 'serial_number=SN-PRB-001-0001',
              'performed_by_username': 'admin',
              'created_at': '2026-01-10 09:00:00',
            },
          ],
        });
      }
      if (path.endsWith('/status') && path.startsWith('/api/probes/')) {
        return _json({'message': 'Probe is now ${jsonDecode(request.body)['status']}'});
      }
      if (path.endsWith('/assignment')) return _json({'message': 'Probe assignment updated'});

      // ---- files ----
      if (path == '/api/files') return _json(filesAnswer);
      if (path == '/api/files/verify') {
        return _json({'valid': false, 'verified_files': 12, 'failed_file_ids': ['FILE-CAL-20260131-007']});
      }
      if (path.startsWith('/api/files/') && method == 'GET' && !path.endsWith('/download')) {
        return _json({
          'file': _file(2, version: 2),
          'versions': [_file(2, version: 2), _file(1, status: 'SUPERSEDED')],
          'review_stage': 'PENDING',
          'review_stage_label': 'Pending',
          'signatures': <Object>[],
        });
      }
      if (path.startsWith('/api/files/')) {
        // download, archive, restore, delete: password confirmation first
        if (!reauthenticated) return _reauthRequired();
        if (method == 'GET') return http.Response.bytes([37, 80, 68, 70], 200);
        return _json({'message': 'File is now ARCHIVED', 'file': _file(2, status: 'ARCHIVED')});
      }

      // ---- backup / health ----
      if (path == '/api/backup' && method == 'GET') return _json(_backupJson());
      if (path == '/api/backup' && method == 'POST') {
        return _json({'message': 'Backup created and verified', 'backup': _backup(4)});
      }
      if (path == '/api/backup/schedule') {
        return _json({'message': 'Backup schedule updated', 'schedule': _backupJson()['schedule']});
      }
      if (path.endsWith('/verify') && path.startsWith('/api/backup/')) {
        return _json({'backup_id': 'x', 'valid': true, 'problems': <String>[]});
      }
      if (path.startsWith('/api/backup/')) {
        if (!reauthenticated) return _reauthRequired();
        if (path.endsWith('/restore')) {
          return _json({
            'backup_id': 'x',
            'message': 'Restore completed. Everyone has been signed out; log in again.',
          });
        }
        return _json({'message': 'Backup deleted'});
      }
      if (path == '/api/system/health') {
        final cached = request.url.queryParameters['refresh'] == 'false';
        return _json(_healthJson(overall: cached ? 'Warning' : 'Healthy'));
      }

      // ---- roles / alerts ----
      if (path == '/api/roles/permissions/available') {
        return _json({
          'permissions': [
            {'key': 'export_data', 'label': 'Export data', 'description': 'CSV and PDF', 'category': 'Data'},
            {'key': 'esign_prepare', 'label': 'Sign as preparer', 'description': '', 'category': 'Electronic Signature'},
            {'key': 'file_manager_view', 'label': 'View files', 'description': '', 'category': 'File Manager'},
            {'key': 'file_manager_manage', 'label': 'Manage files', 'description': '', 'category': 'File Manager'},
            {'key': 'brand_new_key', 'label': 'Something new', 'description': '', 'category': 'A Future Category'},
          ],
        });
      }
      if (path == '/api/roles' && method == 'GET') {
        return _json({
          'roles': [
            {
              'id': 5,
              'name': 'qa_reviewer',
              'display_name': 'QA Reviewer',
              'description': 'Reviews records',
              'is_predefined': false,
              'is_active': true,
              'permissions': ['export_data'],
            },
          ],
        });
      }
      if (path == '/api/roles/5/permissions' && method == 'PUT') {
        if (_reasonOf(request) == null) return _reasonRequired();
        if (!reauthenticated) return _reauthRequired();
        return _json({'message': 'Permissions updated successfully'});
      }
      if (path == '/api/roles/5' && (method == 'PUT' || method == 'DELETE')) {
        if (_reasonOf(request) == null) return _reasonRequired();
        return _json({'message': 'ok'});
      }
      if (path.startsWith('/api/alerts/settings/')) {
        if (method == 'GET') {
          return _json({
            'settings': {'mode': 'Both', 'min_value': 6.0, 'max_value': 8.0, 'enabled': true, 'severity': 'Warning'},
          });
        }
        if (_reasonOf(request) == null) return _reasonRequired();
        return _json({'message': 'saved'});
      }

      // ---- sensor page ----
      if (path == '/api/calibration/status') {
        return _json({
          'calibration_active': false,
          'buffer_values_3pt': [4.01, 7.0, 10.01],
          'buffer_values_5pt': [1.68, 4.01, 7.0, 10.01, 12.45],
        });
      }
      if (path == '/api/calibration/history') return _json({'calibrations': <Object>[]});
      if (path.endsWith('/report')) {
        return http.Response.bytes([37, 80, 68, 70], 200, headers: {
          'content-type': 'application/pdf',
          'x-report-id': 'CAL-20260131-001-V3',
          'x-file-id': 'FILE-CAL-20260131-003',
        });
      }
      if (path.startsWith('/api/calibration/history/')) {
        return _json({
          'calibration': {
            'id': 1,
            'calibration_id': 'CAL-20260131-001',
            'sensor_id': 'PH-001',
            'mode': '3_point',
            'timestamp': '2026-01-31T09:00:00',
            'status': 'completed',
            'result': 'PASS',
          },
        });
      }
      if (path == '/api/sensors/PH-001' && method == 'GET') {
        return _json({
          'sensor': {
            'sensor_id': 'PH-001',
            'friendly_name': 'Fermenter tank number one',
            'device_id': 'DEVICE-ID-0001',
            'capture_timer': 30,
          },
        });
      }
      if (path.startsWith('/api/sensors/PH-001/') && method == 'PUT') {
        if (_reasonOf(request) == null) return _reasonRequired();
        return _json({'message': 'ok'});
      }
      if (path == '/api/logs/temporary') {
        return _json({'logs': [for (var i = 1; i <= 4; i++) _logRow(i)], 'count': 4, 'total': 4});
      }
      if (path == '/api/logs/all') {
        return _json({'logs': [for (var i = 1; i <= 30; i++) _logRow(i)], 'count': 30, 'total': 30});
      }
      if (path == '/api/logs/verify') {
        return _json({
          'valid': true,
          'verified_records': 30,
          'failed_record_ids': <String>[],
          'legacy_records_without_hash': 2,
        });
      }
      if (path == '/api/logs' && method == 'POST') {
        return _json({'detail': blockReason ?? 'blocked'}, 409);
      }
      if (path == '/api/devices') return _json({'devices': <Object>[]});
      if (path == '/api/devices/connection-history') return _json({'history': <Object>[]});
      return http.Response('{"detail":"not found"}', 404);
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      sent = [];
      override = null;
      reauthenticated = false;
      setupRequired = false;
      blockReason = null;
      currentProbe = {};
      filesAnswer = _filesJson([
        _file(1),
        _file(2, status: 'ARCHIVED', version: 2),
        _file(3, status: 'SUPERSEDED'),
        _file(4, status: 'DELETED'),
      ], total: 91);
      ApiClient.httpClient = MockClient(backend);
      ApiClient.authToken = 'test-token';
      await AuthService.getUser();
      DeviceStore.I.updateSensors({'PH-001': _live(probeId: 'PRB-001', probeStatus: 'Active')},
          replace: true);
      sent.clear();
    });

    tearDown(() {
      ApiClient.authToken = null;
      DeviceStore.I.clear();
    });

    Iterable<http.Request> requests(String method, String path) =>
        sent.where((r) => r.method == method && r.url.path == path);

    // ---- ChangeReason.run -------------------------------------------------

    Widget harness(Future<void> Function(BuildContext context) onPressed) => _app(Builder(
          builder: (context) => TextButton(
            onPressed: () => onPressed(context),
            child: const Text('go'),
          ),
        ));

    testWidgets('change reason: asked first, then sent with the call', (tester) async {
      _size(tester, const Size(800, 480));
      Object? outcome;
      await tester.pumpWidget(harness((context) async {
        try {
          await ChangeReason.run(
            context,
            (reason) => ApiService.updateSensorName('PH-001', 'Tank 1', reason: reason),
            message: 'Explain why the name changes.',
          );
          outcome = 'done';
        } catch (e) {
          outcome = e;
        }
      }));
      await tester.tap(find.text('go'));
      await _settle(tester);
      expect(find.text('Reason for Change'), findsOneWidget);
      expect(find.text('Explain why the name changes.'), findsOneWidget);
      expect(sent, isEmpty, reason: 'nothing is sent before the reason is given');

      // A short reason is refused in the dialog.
      await _giveReason(tester, 'too short');
      expect(find.text('The reason must be at least 10 characters.'), findsOneWidget);
      expect(sent, isEmpty);

      await _giveReason(tester, 'Renamed after the tank swap');
      expect(outcome, 'done');
      expect(_reasonOf(sent.single), 'Renamed after the tank swap');
      _noError(tester);
    });

    testWidgets('change reason: a refusal by the backend prompts again and retries once',
        (tester) async {
      _size(tester, const Size(800, 480));
      var refusals = 0;
      override = (request) {
        if (request.url.path != '/api/sensors/PH-001/name') return null;
        if (_reasonOf(request) == null) {
          refusals++;
          return _reasonRequired();
        }
        return null;
      };
      Object? outcome;
      await tester.pumpWidget(harness((context) async {
        try {
          // A call site that forgot the reason: `reason` is given but the
          // call drops it the first time.
          var attempt = 0;
          await ChangeReason.run(
            context,
            (reason) => ApiService.updateSensorName('PH-001', 'Tank 1',
                reason: attempt++ == 0 ? null : reason),
            reason: 'Renamed after the tank swap',
          );
          outcome = 'done';
        } catch (e) {
          outcome = e;
        }
      }));
      await tester.tap(find.text('go'));
      await _settle(tester);
      expect(refusals, 1);
      // The backend's explanation is the dialog's message.
      expect(find.text(_reasonRequiredDetail), findsOneWidget);
      await _giveReason(tester, 'Second, accepted reason');
      expect(outcome, 'done');
      expect(sent, hasLength(2));
      expect(_reasonOf(sent.last), 'Second, accepted reason');
    });

    testWidgets('change reason: cancelling sends nothing', (tester) async {
      _size(tester, const Size(800, 480));
      Object? outcome;
      await tester.pumpWidget(harness((context) async {
        try {
          await ChangeReason.run(context, (reason) => RoleService.deleteRole(5, reason: reason));
          outcome = 'done';
        } catch (e) {
          outcome = e;
        }
      }));
      await tester.tap(find.text('go'));
      await _settle(tester);
      await tester.tap(_button<OutlinedButton>('Cancel'));
      await _settle(tester);
      expect(outcome, isA<ChangeReasonCancelled>());
      expect(sent, isEmpty);
    });

    // ---- call sites --------------------------------------------------------

    testWidgets('role editor: one reason for details and permissions, then the password',
        (tester) async {
      _size(tester, const Size(1024, 600));
      final role = Role.fromJson({
        'id': 5,
        'name': 'qa_reviewer',
        'display_name': 'QA Reviewer',
        'is_predefined': false,
        'permissions': ['export_data'],
      });
      await tester.pumpWidget(MaterialApp(
        builder: OnscreenKeyboard.builder(),
        home: CreateEditRoleScreen(role: role),
      ));
      await _settle(tester);

      // Categories come from the backend, including ones this app never saw.
      for (final category in ['Data', 'Electronic Signature', 'File Manager', 'A Future Category']) {
        expect(find.textContaining(category), findsWidgets, reason: category);
      }
      expect(find.text('Something new'), findsOneWidget);

      await tester.tap(_button<ElevatedButton>('Save Changes'));
      await _settle(tester);
      expect(find.text('Reason for Change'), findsOneWidget);
      expect(sent.where((r) => r.method == 'PUT'), isEmpty);
      await _giveReason(tester, 'Scope reduced after the review');

      // The permissions also need the password.
      await _confirmPassword(tester);
      _noError(tester);

      final details = requests('PUT', '/api/roles/5').single;
      expect(_reasonOf(details), 'Scope reduced after the review');
      final permissions = requests('PUT', '/api/roles/5/permissions').toList();
      expect(permissions, hasLength(2), reason: 'once refused, once after the password');
      for (final request in permissions) {
        expect(_reasonOf(request), 'Scope reduced after the review');
      }
    });

    testWidgets('roles list: deleting a role asks for the reason', (tester) async {
      _size(tester, const Size(1024, 600));
      await tester.pumpWidget(_app(const RolesManagementScreen()));
      await _settle(tester);
      await tester.tap(find.text('Delete'));
      await _settle(tester);
      await tester.tap(_button<TextButton>('Delete').last);
      await _settle(tester);
      expect(find.text('Reason for Deleting'), findsOneWidget);
      expect(requests('DELETE', '/api/roles/5'), isEmpty);
      await _giveReason(tester, 'Role is no longer used');
      expect(_reasonOf(requests('DELETE', '/api/roles/5').single), 'Role is no longer used');
      _noError(tester);
    });

    testWidgets('alert thresholds: saving asks for the reason', (tester) async {
      _size(tester, const Size(1024, 700));
      await tester.pumpWidget(_app(const ThresholdPanel()));
      await _settle(tester);
      await _tapVisible(tester, find.text('Save Thresholds'));
      expect(find.text('Reason for Change'), findsOneWidget);
      expect(sent.where((r) => r.method == 'PUT'), isEmpty);
      await _giveReason(tester, 'Tighter limits for the new product');
      final put = sent.singleWhere((r) => r.method == 'PUT');
      expect(put.url.path, '/api/alerts/settings/ph');
      expect(_reasonOf(put), 'Tighter limits for the new product');
      _noError(tester);
    });

    testWidgets('sensor settings: one reason covers every part that changed', (tester) async {
      _size(tester, const Size(1024, 600));
      await tester.pumpWidget(_app(SensorDetailWithTabs(sensorId: 'PH-001', onBack: () {})));
      await _settle(tester);
      await tester.tap(find.widgetWithText(Tab, 'Settings'));
      await _settle(tester);

      Finder field(String label) => find.descendant(
          of: find.widgetWithText(KioskTextField, label), matching: find.byType(EditableText));
      _type(tester, field('Sensor name'), 'Tank 1');
      _type(tester, field('Device ID'), 'DEVICE-ID-0002');
      // The keyboard reports each key; a direct write to the controller does not.
      tester.widget<KioskTextField>(find.widgetWithText(KioskTextField, 'Sensor name'))
          .onChanged!('Tank 1');
      await _settle(tester);
      await _tapInTab(tester, _button<ElevatedButton>('Save'));
      expect(find.text('Reason for Change'), findsOneWidget);
      expect(sent.where((r) => r.method == 'PUT'), isEmpty);
      await _giveReason(tester, 'Instrument moved to tank 1');

      final puts = sent.where((r) => r.method == 'PUT').toList();
      expect(puts.map((r) => r.url.path),
          ['/api/sensors/PH-001/name', '/api/sensors/PH-001/device-id']);
      for (final put in puts) {
        expect(_reasonOf(put), 'Instrument moved to tank 1');
      }
      _noError(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      ReadingHistory.I.stopAll();
      await tester.pump(const Duration(seconds: 2));
    });

    // ---- first-run setup ---------------------------------------------------

    for (final size in sizes) {
      testWidgets('login: the first administrator is created at ${_label(size)}', (tester) async {
        _size(tester, size);
        ApiClient.authToken = null;
        setupRequired = true;
        await tester.pumpWidget(MaterialApp(
          builder: OnscreenKeyboard.builder(),
          home: const LoginScreen(),
        ));
        await _settle(tester);
        _noError(tester);

        expect(find.text('Create administrator account'), findsOneWidget);
        expect(find.text('Login'), findsNothing);
        expect(find.text('At least 8 characters with an uppercase letter and a digit.'),
            findsOneWidget);

        // Nothing is sent while the form is incomplete.
        await _tapVisible(tester, find.text('Create account'));
        expect(find.text('Enter a user name of at least 3 characters.'), findsOneWidget);
        expect(requests('POST', '/api/auth/setup'), isEmpty);

        final fields = find.byType(EditableText);
        expect(fields, findsNWidgets(5));
        _type(tester, fields.at(0), 'ada');
        _type(tester, fields.at(1), 'Ada Lovelace');
        _type(tester, fields.at(2), 'ada@lab.example');
        _type(tester, fields.at(3), 'weak');
        _type(tester, fields.at(4), 'weak');
        await _tapVisible(tester, find.text('Create account'));
        // The backend's refusal is shown as it is.
        expect(find.text('Password must contain at least 8 characters.'), findsOneWidget);

        _type(tester, fields.at(3), 'S3cret-Pass');
        _type(tester, fields.at(4), 'S3cret-Pass');
        await _tapVisible(tester, find.text('Create account'));
        expect(jsonDecode(requests('POST', '/api/auth/setup').last.body), {
          'username': 'ada',
          'email': 'ada@lab.example',
          'full_name': 'Ada Lovelace',
          'password': 'S3cret-Pass',
        });

        // Back on the normal login form, user name filled in.
        expect(find.text('Administrator account created. You can now log in.'), findsOneWidget);
        expect(find.text('Create administrator account'), findsNothing);
        expect(find.text('Login'), findsOneWidget);
        expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, 'ada');
        _noError(tester);
      });
    }

    testWidgets('login: the normal form when set up, or when the instrument is unreachable',
        (tester) async {
      _size(tester, const Size(800, 480));
      ApiClient.authToken = null;
      await tester.pumpWidget(MaterialApp(
        builder: OnscreenKeyboard.builder(),
        home: const LoginScreen(),
      ));
      await _settle(tester);
      expect(requests('GET', '/api/auth/setup-status'), hasLength(1));
      expect(find.text('Login'), findsOneWidget);
      expect(find.text('Create administrator account'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      override = (request) => throw http.ClientException('connection refused');
      await tester.pumpWidget(MaterialApp(
        builder: OnscreenKeyboard.builder(),
        home: const LoginScreen(),
      ));
      await _settle(tester);
      expect(find.text('Login'), findsOneWidget);
      expect(find.text('Create administrator account'), findsNothing);
      _noError(tester);
    });

    // ---- measurement gate and records --------------------------------------

    for (final size in sizes) {
      testWidgets('sensor page: a blocked sensor cannot be logged at ${_label(size)}',
          (tester) async {
        _size(tester, size);
        blockReason = _blockReason;
        DeviceStore.I.updateSensors({'PH-001': _live(blockReason: _blockReason)}, replace: true);
        await tester.pumpWidget(_app(SensorDetailWithTabs(sensorId: 'PH-001', onBack: () {})));
        await _settle(tester);
        _noError(tester);

        // The header names the missing probe next to the calibration status.
        expect(find.text('No probe'), findsOneWidget);

        expect(find.text('Measurements are blocked'), findsOneWidget);
        expect(find.text(_blockReason), findsOneWidget);
        ElevatedButton record() =>
            tester.widget(_button<ElevatedButton>('Record log'));
        OutlinedButton print() =>
            tester.widget(_button<OutlinedButton>('Record & print'));
        expect(record().onPressed, isNull);
        expect(print().onPressed, isNull);

        // Interval logging cannot be started either.
        await _tapInTab(tester, find.text('Interval'));
        await _scrollInTab(tester, find.text('Start interval logging'));
        final start = tester.widget<ElevatedButton>(
            _button<ElevatedButton>('Start interval logging'));
        expect(start.onPressed, isNull);
        expect(requests('POST', '/api/logs'), isEmpty);
        await _tapInTab(
          tester,
          find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.text('Manual')),
        );

        // Once a probe is active and the calibration valid, logging is offered.
        DeviceStore.I.updateSensors(
            {'PH-001': _live(probeId: 'PRB-001-WITH-A-LONG-ID', probeStatus: 'Active')});
        await _settle(tester);
        expect(find.text('Measurements are blocked'), findsNothing);
        expect(record().onPressed, isNotNull);
        expect(find.text('PRB-001-WITH-A-LONG-ID · Active'), findsOneWidget);
        _noError(tester);

        await tester.pumpWidget(const SizedBox.shrink());
        ReadingHistory.I.stopAll();
        await tester.pump(const Duration(seconds: 2));
      });
    }

    testWidgets('data log: record ids, the row detail and record verification', (tester) async {
      _size(tester, const Size(1024, 600));
      await tester.pumpWidget(_app(SensorDetailWithTabs(sensorId: 'PH-001', onBack: () {})));
      await _settle(tester);
      await tester.tap(find.widgetWithText(Tab, 'Data Log'));
      await _settle(tester);

      expect(find.text('Record ID'), findsOneWidget);
      expect(find.text('MEAS-20260131-101501-ab12c1'), findsOneWidget);

      await tester.tap(find.text('MEAS-20260131-101501-ab12c1'));
      await _settle(tester);
      expect(find.text('Measurement Record'), findsOneWidget);
      for (final text in [
        '2026-01-31T04:45:00.000Z',
        '1650.25 mV',
        'CAL-20260131-001',
        'PRB-001',
        'Lab User',
        '9f2c' * 16,
      ]) {
        expect(find.text(text), findsWidgets, reason: text);
      }
      await tester.tap(_button<TextButton>('Close'));
      await _settle(tester);

      await _tapInTab(tester, find.text('Verify records'));
      expect(requests('GET', '/api/logs/verify'), hasLength(1));
      expect(find.text('Records verified'), findsOneWidget);
      expect(find.text('All 30 measurement records are unchanged.'), findsOneWidget);
      expect(find.textContaining('2 older records'), findsOneWidget);
      final title = tester.widget<Text>(find.text('Records verified'));
      expect(title.style!.color, const Color(0xFF15803D));

      await tester.tap(_button<TextButton>('Close'));
      await _settle(tester);
      override = (request) => request.url.path == '/api/logs/verify'
          ? _json({
              'valid': false,
              'verified_records': 30,
              'failed_record_ids': ['MEAS-20260131-101507-ab12c7'],
              'legacy_records_without_hash': 0,
            })
          : null;
      await _tapInTab(tester, find.text('Verify records'));
      expect(find.text('Verification FAILED'), findsOneWidget);
      expect(find.text('MEAS-20260131-101507-ab12c7'), findsWidgets);
      expect(tester.widget<Text>(find.text('Verification FAILED')).style!.color,
          const Color(0xFFDC2626));
      _noError(tester);

      await tester.tap(_button<TextButton>('Close'));
      await tester.pumpWidget(const SizedBox.shrink());
      ReadingHistory.I.stopAll();
      await tester.pump(const Duration(seconds: 2));
    });

    // ---- probes -----------------------------------------------------------

    for (final size in sizes) {
      testWidgets('probes: list, allowed actions and history at ${_label(size)}', (tester) async {
        _size(tester, size);
        await tester.pumpWidget(_app(ProbesScreen(onBack: () {})));
        await _settle(tester);
        _noError(tester);

        expect(find.text('Probes'), findsOneWidget);
        expect(find.text(ProbesScreen.explanation), findsOneWidget);
        expect(ProbesScreen.explanation, contains('needs an Active probe'));
        expect(ProbesScreen.explanation, contains('requires a new calibration'));
        expect(find.text('PRB-001'), findsOneWidget);

        // Scroll through the whole list: nothing overflows.
        await tester.drag(find.byType(ListView).first, const Offset(0, -600));
        await _settle(tester);
        _noError(tester);
        await tester.drag(find.byType(ListView).first, const Offset(0, 900));
        await _settle(tester);

        // The list is lazy: check the first card's actions, then every tab.
        expect(find.text('Assign to sensor', skipOffstage: false), findsWidgets);
        expect(find.text('Change status', skipOffstage: false), findsWidgets);
        await _tapVisible(tester, find.text('Details', skipOffstage: false).first);
        expect(requests('GET', '/api/probes/PRB-001'), hasLength(1));
        expect(find.text('Identification'), findsOneWidget);
        _noError(tester);
        for (final (tab, content) in const [
          ('Usage', '2 h 5 min'),
          ('Calibration History', '3 calibrations, 1 not accepted'),
          ('Performance Trends', 'Slope trend'),
          ('Lifecycle', 'Status and expiry'),
          ('Audit Trail', '21 entries'),
        ]) {
          await _tapVisible(tester, find.text(tab));
          await _settle(tester);
          expect(find.text(content), findsOneWidget, reason: tab);
          _noError(tester);
          await tester.drag(find.byType(ListView).last, const Offset(0, -500));
          await _settle(tester);
          _noError(tester);
        }
        await tester.tap(find.byTooltip('Older entries'));
        await _settle(tester);
        expect(requests('GET', '/api/probes/PRB-001/audit').last.url.query, 'page=1');
        await tester.tap(find.byTooltip('Back to probes'));
        await _settle(tester);

        // Register dialog lays out too.
        await _tapVisible(tester, find.text('Register probe'));
        expect(find.text('Register Probe'), findsOneWidget);
        _noError(tester);
      });
    }

    testWidgets('probes: a status change offers only the allowed targets and needs a reason',
        (tester) async {
      _size(tester, const Size(1024, 600));
      await tester.pumpWidget(_app(ProbesScreen(onBack: () {})));
      await _settle(tester);

      await _tapVisible(tester, find.text('Change status').first);
      expect(find.text('Change Status of PRB-001'), findsOneWidget);
      expect(find.text('Current status: Active'), findsOneWidget);
      // The first allowed target is preselected and explained.
      expect(
        find.text('Restricted: Blocked until it is activated again.'),
        findsOneWidget,
      );

      // Only the allowed transitions are offered ("Registered" is not one).
      final dropdown = tester.widget<DropdownButtonFormField<String>>(
          find.byType(DropdownButtonFormField<String>));
      expect(dropdown.initialValue, 'Restricted');
      final behind = find.text('Registered').evaluate().length;
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await _settle(tester);
      expect(find.text('Inactive'), findsWidgets);
      expect(find.text('Retired'), findsWidgets);
      expect(find.text('Registered').evaluate().length, behind,
          reason: 'not an allowed transition');
      await tester.tap(find.text('Inactive').last);
      await _settle(tester);
      expect(find.text('Inactive: Taken out of service. Can be activated again.'), findsOneWidget);

      await tester.tap(_button<ElevatedButton>('Set Inactive'));
      await _settle(tester);
      expect(find.text('Enter a reason.'), findsOneWidget);
      expect(sent.where((r) => r.method == 'PUT'), isEmpty);

      _type(tester, find.byType(EditableText).last, 'Removed for cleaning and storage');
      await tester.tap(_button<ElevatedButton>('Set Inactive'));
      await _settle(tester);
      final put = sent.singleWhere((r) => r.method == 'PUT');
      expect(put.url.path, '/api/probes/PRB-001/status');
      expect(jsonDecode(put.body),
          {'status': 'Inactive', 'reason': 'Removed for cleaning and storage'});
      expect(find.text('Probe is now Inactive'), findsOneWidget);
      _noError(tester);
    });

    testWidgets('probes: registering and assigning', (tester) async {
      _size(tester, const Size(1024, 600));
      await tester.pumpWidget(_app(ProbesScreen(onBack: () {})));
      await _settle(tester);

      await tester.tap(find.text('Register probe'));
      await _settle(tester);
      await _tapVisible(tester, _button<ElevatedButton>('Register'));
      await _settle(tester);
      expect(find.text('Enter the probe name.'), findsOneWidget);
      expect(find.text('Enter the serial number.'), findsOneWidget);
      expect(requests('POST', '/api/probes'), isEmpty);

      final fields = find.descendant(
          of: find.byType(Dialog), matching: find.byType(EditableText));
      for (final (i, text) in const ['PRB-009', 'Bench', 'SN-0009', 'Glass', 'Acme'].indexed) {
        _type(tester, fields.at(i), text);
      }
      await _tapVisible(tester, _button<ElevatedButton>('Register'));
      await _settle(tester);
      expect(jsonDecode(requests('POST', '/api/probes').single.body), {
        'probe_id': 'PRB-009',
        'name': 'Bench',
        'serial_number': 'SN-0009',
        'probe_type': 'Glass',
        'manufacturer': 'Acme',
        'measurement_type': 'PH',
        'operational_life_months': 0,
        'calibration_interval_days': 0,
      });
      expect(find.text('Probe PRB-009 registered'), findsOneWidget);

      // Assign the registered probe to the sensor.
      _type(tester, find.byType(EditableText).first, 'prb-002');
      await _settle(tester);
      expect(find.text('PRB-001'), findsNothing);
      await _tapVisible(tester, find.text('Assign to sensor'));
      expect(find.text('Assign PRB-002'), findsOneWidget);
      await tester.tap(_button<ElevatedButton>('Assign'));
      await _settle(tester);
      expect(find.text('The probe is already assigned there.'), findsOneWidget);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await _settle(tester);
      await tester.tap(find.text('PH-001').last);
      await _settle(tester);
      _type(tester, find.byType(EditableText).last, 'Spare probe fitted to channel one');
      await tester.tap(_button<ElevatedButton>('Assign'));
      await _settle(tester);
      final put = requests('PUT', '/api/probes/PRB-002/assignment').single;
      expect(jsonDecode(put.body),
          {'sensor_id': 'PH-001', 'reason': 'Spare probe fitted to channel one'});
      _noError(tester);
    });

    testWidgets('probes: without manage_probes the registry is read-only', (tester) async {
      _size(tester, const Size(800, 480));
      override = (request) => request.url.path == '/api/auth/me'
          ? _json({'id': 2, 'username': 'viewer', 'permissions': ['view_device_status']})
          : null;
      await AuthService.getUser();
      await tester.pumpWidget(_app(ProbesScreen(onBack: () {})));
      await _settle(tester);
      expect(find.text('PRB-001'), findsOneWidget);
      expect(find.text('Register probe'), findsNothing);
      expect(find.text('Change status', skipOffstage: false), findsNothing);
      expect(find.text('Assign to sensor', skipOffstage: false), findsNothing);
      expect(find.text('Details', skipOffstage: false), findsWidgets);
      await _tapVisible(tester, find.text('Details').first);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Choose photo', skipOffstage: false), findsNothing);
      expect(find.byTooltip('PDF report'), findsNothing);
    });

    testWidgets('probes: an edit sends only what changed, with a reason', (tester) async {
      _size(tester, const Size(1024, 600));
      await tester.pumpWidget(_app(ProbesScreen(onBack: () {})));
      await _settle(tester);
      await _tapVisible(tester, find.text('Details').first);
      await tester.tap(find.text('Edit'));
      await _settle(tester);
      final fields = find.descendant(
          of: find.byType(Dialog), matching: find.byType(EditableText));
      _type(tester, fields.last, 'Label corrected after check');
      await _tapVisible(tester, _button<ElevatedButton>('Save'));
      await _settle(tester);
      expect(find.text('Nothing was changed.'), findsOneWidget);
      _type(tester, fields.first, 'Line 2 probe');
      await _tapVisible(tester, _button<ElevatedButton>('Save'));
      await _settle(tester);
      expect(jsonDecode(requests('PUT', '/api/probes/PRB-001').single.body),
          {'name': 'Line 2 probe', 'reason': 'Label corrected after check'});
      _noError(tester);
    });

    for (final size in sizes) {
      testWidgets('probe picker: switching to another probe at ${_label(size)}', (tester) async {
        _size(tester, size);
        String? answer;
        await tester.pumpWidget(_app(Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                answer = await ProbePickerDialog.show(context, 'PH-001', forCalibration: true),
            child: const Text('open'),
          ),
        )));
        await tester.tap(find.text('open'));
        await _settle(tester);
        expect(find.text('PRB-001 (fitted now)'), findsOneWidget);
        await _tapVisible(tester, find.text('PRB-007'));
        await tester.tap(find.text('Continue'));
        await _settle(tester);
        expect(jsonDecode(requests('POST', '/api/probes/select').single.body),
            {'sensor_id': 'PH-001', 'probe_id': 'PRB-007', 'for_calibration': true});
        expect(answer, 'Probe recorded');
        _noError(tester);
      });
    }

    testWidgets('probe picker: an expired probe needs an override with a reason', (tester) async {
      _size(tester, const Size(1024, 600));
      currentProbe = {
        'condition': 'Expired',
        'use': {'allowed': false, 'overridable': true, 'message': 'Probe PRB-001 expired.'},
      };
      await tester.pumpWidget(_app(Builder(
        builder: (context) => TextButton(
          onPressed: () => ProbePickerDialog.show(context, 'PH-001', forCalibration: true),
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await _settle(tester);
      expect(find.text('Probe PRB-001 expired.'), findsOneWidget);
      await tester.tap(find.text('Override and continue'));
      await _settle(tester);
      expect(requests('POST', '/api/probes/select'), isEmpty);
      await _giveReason(tester, 'Replacement arrives tomorrow', confirm: 'Override');
      expect(jsonDecode(requests('POST', '/api/probes/override').single.body),
          {'sensor_id': 'PH-001', 'reason': 'Replacement arrives tomorrow'});
      expect(requests('POST', '/api/probes/select'), hasLength(1));
      _noError(tester);
    });

    for (final size in sizes) {
      testWidgets('devices page opens the probe registry at ${_label(size)}', (tester) async {
        _size(tester, size);
        await tester.pumpWidget(_app(const DevicesPage()));
        await _settle(tester);
        _noError(tester);
        await tester.tap(_button<OutlinedButton>('Probes'));
        await _settle(tester);
        expect(find.text(ProbesScreen.explanation), findsOneWidget);
        await tester.tap(find.byTooltip('Back to devices'));
        await _settle(tester);
        expect(_button<OutlinedButton>('Probes'), findsOneWidget);
        _noError(tester);
      });
    }

    // ---- file manager -----------------------------------------------------

    for (final size in sizes) {
      testWidgets('file manager: list, filters, paging and detail at ${_label(size)}',
          (tester) async {
        _size(tester, size);
        await tester.pumpWidget(_app(const FileManagerScreen()));
        await _settle(tester);
        _noError(tester);

        expect(find.text('Verify all files'), findsOneWidget);
        expect(requests('GET', '/api/files').single.url.queryParameters,
            {'limit': '50', 'offset': '0'});
        expect(find.text('1-50 of 91'), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('Active'), findsWidgets);

        // Typing is debounced into one request.
        _type(tester, find.byType(EditableText).first, 'CAL');
        await tester.pump(const Duration(milliseconds: 100));
        _type(tester, find.byType(EditableText).first, 'CAL-2026');
        await _settle(tester);
        final searches = requests('GET', '/api/files')
            .where((r) => r.url.queryParameters.containsKey('search'))
            .toList();
        expect(searches, hasLength(1));
        expect(searches.single.url.queryParameters['search'], 'CAL-2026');

        await _tapVisible(tester, find.text('Show deleted'));
        expect(requests('GET', '/api/files').last.url.queryParameters['include_deleted'], 'true');

        await _tapVisible(tester, find.byTooltip('Next page'));
        expect(requests('GET', '/api/files').last.url.queryParameters['offset'], '50');
        expect(find.text('51-91 of 91'), findsOneWidget);

        // Detail: metadata, checksum, versions and signatures.
        await _tapVisible(tester, find.byIcon(Icons.picture_as_pdf_outlined).first);
        _noError(tester);
        expect(find.text('File ID'), findsOneWidget);
        expect(find.text('FILE-CAL-20260131-002'), findsOneWidget);
        expect(find.text('Checksum (SHA-256)', skipOffstage: false), findsOneWidget);
        expect(find.text('Version history', skipOffstage: false), findsOneWidget);
        final signatures = sent.where((r) => r.url.path == '/api/signatures').toList();
        expect(signatures, isNotEmpty);
        expect(signatures.first.url.queryParameters['record_type'], 'file');
        expect(signatures.first.url.queryParameters['record_id'], 'FILE-CAL-20260131-002');

        // An ACTIVE file can be downloaded, archived or deleted, not restored.
        expect(_button<TextButton>('Download'), findsOneWidget);
        expect(_button<TextButton>('Archive'), findsOneWidget);
        expect(_button<TextButton>('Delete'), findsOneWidget);
        expect(_button<TextButton>('Restore'), findsNothing);
        _noError(tester);
      });
    }

    testWidgets('file manager: archiving needs a reason and the password', (tester) async {
      _size(tester, const Size(1024, 600));
      await tester.pumpWidget(_app(const FileManagerScreen()));
      await _settle(tester);
      await tester.tap(find.byIcon(Icons.picture_as_pdf_outlined).first);
      await _settle(tester);

      await tester.tap(_button<TextButton>('Archive'));
      await _settle(tester);
      expect(find.text('Archive File'), findsOneWidget);
      expect(sent.where((r) => r.method == 'POST'), isEmpty);
      await _giveReason(tester, 'Replaced by the reviewed report', confirm: 'Archive');
      await _confirmPassword(tester);

      final posts = requests('POST', '/api/files/FILE-CAL-20260131-002/archive').toList();
      expect(posts, hasLength(2), reason: 'once refused, once after the password');
      expect(jsonDecode(posts.last.body), {'reason': 'Replaced by the reviewed report'});
      expect(find.text('File is now ARCHIVED'), findsOneWidget);
      _noError(tester);
    });

    testWidgets('file manager: download sends the reason; verify all shows a red result',
        (tester) async {
      _size(tester, const Size(1024, 600));
      reauthenticated = true;
      await tester.pumpWidget(_app(const FileManagerScreen()));
      await _settle(tester);

      await tester.tap(find.text('Verify all files'));
      await _settle(tester);
      expect(find.text('Verification FAILED'), findsOneWidget);
      expect(find.text('1 of 12 stored files are changed or missing.'), findsOneWidget);
      expect(find.text('FILE-CAL-20260131-007'), findsOneWidget);
      await tester.tap(_button<TextButton>('Close'));
      await _settle(tester);

      await tester.tap(find.byIcon(Icons.picture_as_pdf_outlined).first);
      await _settle(tester);
      await tester.tap(_button<TextButton>('Download'));
      await _settle(tester);
      expect(find.text('Reason for Download'), findsOneWidget);
      await _giveReason(tester, 'Copy for the customer audit', confirm: 'Download');
      final download = requests('GET', '/api/files/FILE-CAL-20260131-002/download').single;
      expect(download.url.queryParameters, {'reason': 'Copy for the customer audit'});
      _noError(tester);
    });

    testWidgets('file manager: only the actions valid for the status are offered', (tester) async {
      _size(tester, const Size(1024, 600));
      Future<void> open(String status) async {
        override = (request) => request.method == 'GET' &&
                request.url.path.startsWith('/api/files/FILE')
            ? _json({'file': _file(2, status: status), 'versions': [_file(2, status: status)]})
            : null;
        await tester.pumpWidget(_app(FileDetailDialog(fileId: 'FILE-CAL-20260131-002')));
        await _settle(tester);
      }

      bool offered(String label) => _button<TextButton>(label).evaluate().isNotEmpty;

      await open('SUPERSEDED');
      expect([offered('Download'), offered('Archive'), offered('Restore'), offered('Delete')],
          [true, true, false, true]);
      await tester.pumpWidget(const SizedBox.shrink());
      await open('ARCHIVED');
      expect([offered('Download'), offered('Archive'), offered('Restore'), offered('Delete')],
          [true, false, true, true]);
      await tester.pumpWidget(const SizedBox.shrink());
      await open('DELETED');
      expect([offered('Download'), offered('Archive'), offered('Restore'), offered('Delete')],
          [false, false, true, false]);
      _noError(tester);
    });

    testWidgets('calibration record: the report is generated and stored in the file manager',
        (tester) async {
      _size(tester, const Size(800, 480));
      final calibration = CalibrationData.fromJson({
        'id': 1,
        'calibration_id': 'CAL-20260131-001',
        'sensor_id': 'PH-001',
        'mode': '3_point',
        'timestamp': '2026-01-31T09:00:00',
        'status': 'completed',
        'result': 'PASS',
      });
      await tester.pumpWidget(_app(CalibrationDetailDialog(calibration: calibration)));
      await _settle(tester);
      _noError(tester);

      await _tapVisible(tester, find.text('Generate report (PDF)'));
      // The report is requested once; saving the file itself needs the device.
      expect(requests('GET', '/api/calibration/history/CAL-20260131-001/report'), hasLength(1));
      _noError(tester);
    });

    // ---- backup & restore --------------------------------------------------

    for (final size in sizes) {
      testWidgets('backup: notice, schedule, list and restore warning at ${_label(size)}',
          (tester) async {
        _size(tester, size);
        await tester.pumpWidget(_app(BackupRestoreScreen(onBack: () {})));
        await _settle(tester);
        _noError(tester);

        expect(find.text('Backup & Restore'), findsOneWidget);
        expect(find.text(BackupRestoreScreen.notEncryptedNotice), findsOneWidget);
        expect(BackupRestoreScreen.notEncryptedNotice, contains('NOT encrypted'));
        expect(find.text('Daily at 02:00, keeping the newest 7', skipOffstage: false),
            findsOneWidget);

        await tester.drag(find.byType(ListView).first, const Offset(0, -900));
        await _settle(tester);
        _noError(tester);
        await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
        await _settle(tester);

        await tester.tap(find.text('Back up now'));
        await _settle(tester);
        expect(requests('POST', '/api/backup'), hasLength(1));
        expect(find.text('Backup created and verified'), findsOneWidget);

        await _tapVisible(tester, find.text('Restore', skipOffstage: false).first);
        expect(find.text('Restore this backup?'), findsOneWidget);
        for (final line in BackupRestoreScreen.restoreConsequences) {
          expect(find.text(line, skipOffstage: false), findsOneWidget);
        }
        _noError(tester);
        // Nothing can continue until the consequences are acknowledged.
        final proceed = tester
            .widget<ElevatedButton>(_button<ElevatedButton>('Continue to restore'));
        expect(proceed.onPressed, isNull);
        await tester.tap(_button<TextButton>('Cancel'));
        await _settle(tester);
        expect(sent.where((r) => r.url.path.endsWith('/restore')), isEmpty);

        await _tapVisible(tester, find.text('Edit schedule', skipOffstage: false));
        expect(find.text('Backup Schedule'), findsOneWidget);
        _noError(tester);
      });
    }

    test('the restore warning says what the task requires', () {
      final text = BackupRestoreScreen.restoreConsequences.join(' ');
      expect(text, contains('All current data will be replaced by this backup'));
      expect(text, contains('safety backup of the current data is made first'));
      expect(text, contains('Everyone will be signed out'));
    });

    testWidgets('backup: restore needs acknowledgement, reason and password, then signs out',
        (tester) async {
      _size(tester, const Size(1024, 700));
      await tester.pumpWidget(_app(BackupRestoreScreen(onBack: () {})));
      await _settle(tester);

      await _tapVisible(tester, find.text('Restore', skipOffstage: false).first);
      await tester.tap(find.byType(Checkbox));
      await _settle(tester);
      await tester.tap(_button<ElevatedButton>('Continue to restore'));
      await _settle(tester);
      expect(find.text('Reason for Restore'), findsOneWidget);
      await _giveReason(tester, 'Database damaged by a power loss', confirm: 'Restore');
      await _confirmPassword(tester);

      final restores = requests('POST', '/api/backup/BKP-20260131-101501/restore').toList();
      expect(restores, hasLength(2));
      expect(jsonDecode(restores.last.body), {'reason': 'Database damaged by a power loss'});

      expect(find.text('Restore completed'), findsOneWidget);
      expect(find.text('Restore completed. Everyone has been signed out; log in again.'),
          findsOneWidget);
      await tester.tap(_button<TextButton>('Go to login'));
      await _settle(tester);
      // The session is gone on the instrument and is ended here too.
      expect(ApiClient.authToken, isNull);
      _noError(tester);
    });

    testWidgets('backup: verify, delete and the schedule editor', (tester) async {
      _size(tester, const Size(1024, 700));
      reauthenticated = true;
      await tester.pumpWidget(_app(BackupRestoreScreen(onBack: () {})));
      await _settle(tester);

      await _tapVisible(tester, find.text('Verify', skipOffstage: false).first);
      expect(requests('GET', '/api/backup/BKP-20260131-101501/verify'), hasLength(1));
      expect(find.text('Backup verified'), findsOneWidget);
      await tester.tap(_button<TextButton>('Close'));
      await _settle(tester);

      await _tapVisible(tester, find.text('Delete', skipOffstage: false).first);
      expect(find.text('Delete Backup'), findsOneWidget);
      await _giveReason(tester, 'Superseded by a newer backup', confirm: 'Delete');
      expect(jsonDecode(requests('POST', '/api/backup/BKP-20260131-101501/delete').single.body),
          {'reason': 'Superseded by a newer backup'});

      await _tapVisible(tester, find.text('Edit schedule', skipOffstage: false));
      // The dialog's own fields: start time, keep count, folder, reason.
      final fields = find.descendant(
          of: find.byType(Dialog), matching: find.byType(EditableText));
      expect(fields, findsNWidgets(4));
      await tester.tap(_button<ElevatedButton>('Save'));
      await _settle(tester);
      expect(find.text('Nothing has changed.'), findsOneWidget);

      _type(tester, fields.at(0), '25:00');
      _type(tester, fields.at(1), '0');
      await tester.tap(_button<ElevatedButton>('Save'));
      await _settle(tester);
      expect(find.text('Enter a 24-hour time like 02:00.'), findsOneWidget);
      expect(find.text('Enter a whole number from 1 to 999.'), findsOneWidget);

      _type(tester, fields.at(0), '3:30');
      _type(tester, fields.at(1), '14');
      await tester.tap(_button<ElevatedButton>('Save'));
      await _settle(tester);
      expect(find.text('Enter a reason.'), findsOneWidget);
      expect(requests('PUT', '/api/backup/schedule'), isEmpty);

      _type(tester, fields.at(3), 'Two weeks of nightly backups');
      await tester.tap(_button<ElevatedButton>('Save'));
      await _settle(tester);
      expect(jsonDecode(requests('PUT', '/api/backup/schedule').single.body), {
        'reason': 'Two weeks of nightly backups',
        'settings': {'start_time': '03:30', 'keep_count': 14},
      });
      expect(find.text('Backup schedule updated'), findsOneWidget);
      _noError(tester);
    });

    // ---- system health ----------------------------------------------------

    for (final size in sizes) {
      testWidgets('system health: overall status, components and a new check at ${_label(size)}',
          (tester) async {
        _size(tester, size);
        await tester.pumpWidget(_app(SystemHealthScreen(onBack: () {})));
        await _settle(tester);
        _noError(tester);

        // Opening shows the last report without running the checks.
        expect(requests('GET', '/api/system/health').single.url.queryParameters,
            {'refresh': 'false'});
        expect(find.text('System Health'), findsOneWidget);
        expect(find.text('Warning'), findsWidgets);
        expect(find.text('2 parts need attention: Storage, Backup.'), findsOneWidget);
        expect(find.text('Last check: 31/01/2026 10:15:30'), findsOneWidget);

        await tester.drag(find.byType(ListView).first, const Offset(0, -1500));
        await _settle(tester);
        _noError(tester);
        await tester.drag(find.byType(ListView).first, const Offset(0, 2000));
        await _settle(tester);

        await tester.tap(find.text('Run check'));
        await _settle(tester);
        expect(requests('GET', '/api/system/health').last.url.hasQuery, isFalse);
        expect(find.text('Every part of the system is working normally.'), findsOneWidget);
        _noError(tester);
      });
    }

    testWidgets('system health: every component shows status, message and details',
        (tester) async {
      _size(tester, const Size(1024, 2400));
      await tester.pumpWidget(_app(SystemHealthScreen(onBack: () {})));
      await _settle(tester);
      for (final name in ['Application', 'Database', 'Storage', 'Backup', 'Sensors']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(find.text('Free space is running low.'), findsOneWidget);
      expect(find.text('The last backup failed: disk full'), findsOneWidget);
      expect(find.text('Critical'), findsOneWidget);
      expect(find.text('Free percent'), findsOneWidget);
      expect(find.text('8.25'), findsOneWidget);
      expect(find.text('Journal mode'), findsOneWidget);
      expect(find.text('wal'), findsOneWidget);
      _noError(tester);
    });

    // ---- settings entries --------------------------------------------------

    for (final size in sizes) {
      testWidgets('settings: backup and health are offered by permission at ${_label(size)}',
          (tester) async {
        _size(tester, size);
        await tester.pumpWidget(_app(const SettingsScreenWrapper()));
        await _settle(tester);
        _noError(tester);

        await _tapVisible(tester, find.text('System health', skipOffstage: false));
        expect(find.text('System Health'), findsOneWidget);
        await tester.tap(find.byTooltip('Back to settings'));
        await _settle(tester);

        await _tapVisible(tester, find.text('Backup & restore', skipOffstage: false));
        expect(find.text('Backup & Restore'), findsOneWidget);
        _noError(tester);
      });
    }

    testWidgets('settings: no backup or health entry without the permission', (tester) async {
      _size(tester, const Size(1024, 1400));
      override = (request) => request.url.path == '/api/auth/me'
          ? _json({'id': 2, 'username': 'viewer', 'permissions': ['view_device_status']})
          : null;
      await AuthService.getUser();
      await tester.pumpWidget(_app(const SettingsScreenWrapper()));
      await _settle(tester);
      expect(find.text('Backup & restore'), findsNothing);
      expect(find.text('System health'), findsNothing);

      // The screens guard themselves as well.
      await tester.pumpWidget(_app(BackupRestoreScreen(onBack: () {})));
      await _settle(tester);
      expect(find.textContaining('Your role does not allow'), findsOneWidget);
      await tester.pumpWidget(_app(const FileManagerScreen()));
      await _settle(tester);
      expect(find.textContaining('Your role does not allow'), findsOneWidget);
      expect(sent.where((r) => r.url.path.startsWith('/api/backup')), isEmpty);
    });
  });
}
