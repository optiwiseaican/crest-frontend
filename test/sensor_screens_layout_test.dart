import 'dart:convert';

import 'package:crest_ui/models/device_data.dart';
import 'package:crest_ui/screens/graph_log/graph_nd_log_page.dart';
import 'package:crest_ui/screens/home/widgets/sensor_card.dart';
import 'package:crest_ui/screens/sensor_detail/new_sensor_details_page.dart';
import 'package:crest_ui/services/api_client.dart';
import 'package:crest_ui/services/auth_service.dart';
import 'package:crest_ui/state/device_store.dart';
import 'package:crest_ui/state/reading_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _allPermissions = [
  'view_historical_data', 'export_data', 'create_manual_logs', 'add_sample_metadata',
  'print_reports', 'perform_calibration', 'view_calibration_history', 'delete_logs',
  'configure_device', 'edit_sensor_settings', 'view_device_status',
];

/// When true the mocked instrument reports a calibration in progress.
bool _calibrating = false;

http.Response _json(Object body) =>
    http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});

Map<String, dynamic> _logRow(int i) => {
      'id': i,
      'date_time': '2026-01-31T10:15:${(i % 60).toString().padLeft(2, '0')}',
      'ph': 7.0 + i / 100,
      'temperature': 25.0,
      'temp_is_fallback': i.isEven,
      'field1': 'BATCH-2026-00$i',
      'field2': 'Product with a long name $i',
      'field3': 'Plant',
      'mode': i.isEven ? 'Manual' : 'Interval',
      'user_name': 'operator.with.long.name',
      'sensor_id': 'PH-001',
    };

Future<http.Response> _backend(http.Request request) async {
  final path = request.url.path;
  if (path == '/api/auth/me') {
    return _json({'id': 1, 'username': 'admin', 'permissions': _allPermissions});
  }
  if (path == '/api/calibration/status') {
    return _json({
      'calibration_active': _calibrating,
      'active_sensor_id': _calibrating ? 'PH-001' : null,
      'started_by': _calibrating ? 'admin' : null,
      'active_buffers': _calibrating ? [1.68, 4.01, 7.0, 10.01, 12.45] : [],
      'captured_voltages': _calibrating ? [2301.5, 2102.25, null, null, null] : [],
      'buffer_values_3pt': [4.01, 7.0, 10.01],
      'buffer_values_5pt': [1.68, 4.01, 7.0, 10.01, 12.45],
      'slope_bands': {
        'Excellent': {'min': 95, 'max': 105},
        'Good': {'min': 90, 'max': 110},
      },
    });
  }
  if (path == '/api/calibration/history') {
    return _json({
      'calibrations': [
        for (var i = 1; i <= 6; i++)
          {
            'id': i,
            'calibration_id': 'CAL-20260131-00$i',
            'sensor_id': 'PH-001',
            'device_id': 'DEV-01',
            'mode': '5_point',
            'timestamp': i == 3 ? '' : '2026-01-${10 + i}T09:00:00',
            'slope_average': 97.5,
            'slope_status': 'Excellent',
            'offset_mv': i.isEven ? 3.2 : null,
            'status': 'completed',
            'performed_by_username': 'operator.with.long.name',
            'points': [
              {'step': 1, 'buffer_ph': 4.01, 'buffer_name': 'pH 4.01', 'captured_voltage': 2100.0},
            ],
          },
      ],
    });
  }
  if (path == '/api/sensors/PH-001') {
    return _json({
      'sensor': {
        'sensor_id': 'PH-001',
        'friendly_name': 'Fermenter tank number one',
        'device_id': 'DEVICE-ID-0001',
        'capture_timer': 30,
        'hardware_port': 'ADS1115-A0',
      },
    });
  }
  if (path == '/api/logs/temporary') {
    return _json({'logs': [for (var i = 1; i <= 8; i++) _logRow(i)], 'count': 8, 'total': 30});
  }
  if (path == '/api/logs/all') {
    return _json({'logs': [for (var i = 1; i <= 50; i++) _logRow(i)], 'count': 50, 'total': 1234});
  }
  return http.Response('{"detail":"not found"}', 404);
}

DeviceData _live({String ph = '6.48', bool online = true}) => DeviceData.fromJson({
      'sensor_id': 'PH-001',
      'friendly_name': 'Fermenter tank number one',
      'pH': ph,
      'temp': '25.0',
      'temp_is_fallback': true,
      'voltage_mv': '1650.25',
      'status': online ? 'RUN' : 'OFFLINE',
      'connection_status': online ? 'connected' : 'offline',
      'is_calibrated': true,
      'is_stable': true,
      'ph_out_of_range': true,
    });

Widget _app(Widget child) => MaterialApp(
      builder: OnscreenKeyboard.builder(),
      home: Scaffold(body: child),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  ReadingHistory.I.stopAll();
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  // Screen sizes of the kiosk panels, and the area left inside the dashboard.
  const sizes = [Size(800, 480), Size(1024, 600), Size(700, 380)];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _calibrating = false;
    ApiClient.httpClient = MockClient(_backend);
    ApiClient.authToken = 'test-token';
    await AuthService.getUser();
    DeviceStore.I.updateSensors({'PH-001': _live()}, replace: true);
  });

  tearDown(() {
    ApiClient.authToken = null;
    DeviceStore.I.clear();
  });

  for (final size in sizes) {
    testWidgets('sensor page: every tab lays out at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(SensorDetailWithTabs(sensorId: 'PH-001', onBack: () {})));
      await _settle(tester);
      expect(find.text('6.48'), findsOneWidget);
      expect(find.text('Fermenter tank number one'), findsOneWidget);

      for (final tab in ['Graph', 'Data Log', 'Calibration', 'Settings', 'Measurement']) {
        await tester.tap(find.widgetWithText(Tab, tab));
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: 'tab $tab');
      }

      // Non-numeric and offline states are text, never 0.
      DeviceStore.I.updateSensors({'PH-001': _live(ph: 'NOT_CAL')});
      await _settle(tester);
      expect(find.text('Not calibrated'), findsWidgets);
      expect(find.text('0.00'), findsNothing);
      DeviceStore.I.updateSensors({'PH-001': _live(ph: '--', online: false)});
      await _settle(tester);
      expect(find.text('Offline'), findsWidgets);
      expect(tester.takeException(), isNull);

      await _finish(tester);
    });

    testWidgets('graph & log page lays out at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(const GraphAndLogPage()));
      await _settle(tester);
      expect(find.text('Graph & Log'), findsOneWidget);
      expect(find.text('Live pH - PH-001'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _finish(tester);
    });
  }

  testWidgets('a calibration in progress is restored from the instrument', (tester) async {
    _calibrating = true;
    tester.view.physicalSize = const Size(800, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(SensorDetailWithTabs(sensorId: 'PH-001', onBack: () {})));
    await _settle(tester);
    await tester.tap(find.widgetWithText(Tab, 'Calibration'));
    await _settle(tester);
    expect(find.textContaining('2 of 5 captured'), findsOneWidget);
    expect(find.text('2301.5 mV'), findsOneWidget);
    expect(find.textContaining('Capture buffer 3'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Back asks before leaving a running calibration.
    await tester.tap(find.byTooltip('Back'));
    await _settle(tester);
    expect(find.text('Leave during calibration?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await _settle(tester);
    await _finish(tester);
  });

  testWidgets('sensor card shows -- when offline and the friendly name', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(
          children: [
            SensorCard(width: 200, height: 230, sensorId: 'PH-001', sensorData: _live()),
            SensorCard(
              width: 200,
              height: 230,
              sensorId: 'PH-002',
              sensorData: _live(ph: '--', online: false),
            ),
            const SensorCard(width: 200, height: 230, sensorId: 'PH-003', sensorData: null),
          ],
        ),
      ),
    ));
    expect(find.text('6.48'), findsOneWidget);
    expect(find.text('--'), findsNWidgets(2));
    expect(find.text('Offline'), findsNWidgets(2));
    expect(find.text('0.00'), findsNothing);
    expect(find.textContaining('not measured'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
