import 'package:crest_ui/models/device_data.dart';
import 'package:crest_ui/models/log_entry.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/data_log.dart';
import 'package:crest_ui/screens/sensor_detail/tabs/settings_tab.dart';
import 'package:crest_ui/screens/sensor_detail/widgets/logging_controls_card.dart';
import 'package:crest_ui/services/api_client.dart';
import 'package:crest_ui/services/interval_logger.dart';
import 'package:crest_ui/state/device_store.dart';
import 'package:crest_ui/state/reading_history.dart';
import 'package:crest_ui/utils/buffer_validation.dart';
import 'package:crest_ui/utils/display_format.dart';
import 'package:crest_ui/utils/file_export.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

LogEntry _log({int id = 1, String batch = '', String mode = 'Manual', double ph = 7.0}) =>
    LogEntry.fromJson({
      'id': id,
      'date_time': '2026-01-31T10:15:00',
      'ph': ph,
      'temperature': 25.0,
      'field1': batch,
      'mode': mode,
      'user_name': 'operator',
      'sensor_id': 'PH-001',
    });

void main() {
  group('ReadingBuffer', () {
    test('drops the oldest samples when full', () {
      final buffer = ReadingBuffer(3);
      final t0 = DateTime(2026, 1, 1);
      for (var i = 0; i < 5; i++) {
        buffer.add(ReadingSample(t0.add(Duration(seconds: i)), i.toDouble()));
      }
      expect(buffer.length, 3);
      expect(buffer.samples.map((s) => s.ph), [2.0, 3.0, 4.0]);
      expect(buffer.last!.ph, 4.0);
    });

    test('within() returns only the requested window', () {
      final buffer = ReadingBuffer(100);
      final now = DateTime(2026, 1, 1, 12);
      for (var i = 0; i < 90; i++) {
        buffer.add(ReadingSample(now.subtract(Duration(seconds: 89 - i)), 7));
      }
      expect(buffer.within(const Duration(seconds: 60), now: now).length, 61);
      expect(buffer.within(const Duration(seconds: 0), now: now).length, 1);
      buffer.clear();
      expect(buffer.isEmpty, isTrue);
      expect(buffer.last, isNull);
    });
  });

  group('IntervalLogger', () {
    test('logs immediately, then once per interval', () {
      fakeAsync((async) {
        var calls = 0;
        final logger = IntervalLogger('PH-001',
            logFunction: (_) async {
              calls++;
              return _log(id: calls);
            },
            isSessionActive: () => true);
        logger.start(const Duration(seconds: 10));
        async.flushMicrotasks();
        expect(calls, 1);
        async.elapse(const Duration(seconds: 9));
        expect(calls, 1);
        async.elapse(const Duration(seconds: 1));
        expect(calls, 2);
        async.elapse(const Duration(seconds: 30));
        expect(calls, 5);
        expect(logger.successCount, 5);
        expect(logger.lastError, isNull);
        logger.stop();
        async.elapse(const Duration(minutes: 5));
        expect(calls, 5);
        expect(logger.isRunning, isFalse);
        logger.dispose();
      });
    });

    test('never overlaps a slow request', () {
      fakeAsync((async) {
        var running = 0;
        var maxRunning = 0;
        var calls = 0;
        final logger = IntervalLogger('PH-001',
            logFunction: (_) async {
              calls++;
              running++;
              if (running > maxRunning) maxRunning = running;
              await Future<void>.delayed(const Duration(seconds: 5));
              running--;
              return _log();
            },
            isSessionActive: () => true);
        logger.start(const Duration(seconds: 1));
        async.elapse(const Duration(seconds: 29));
        expect(maxRunning, 1);
        // Each cycle is 5 s of request plus 1 s of waiting: starts at 0, 6, 12, 18, 24.
        expect(calls, 5);
        logger.dispose();
        async.elapse(const Duration(seconds: 10));
      });
    });

    test('backs off after failures and keeps a single error', () {
      fakeAsync((async) {
        var calls = 0;
        var fail = true;
        final logger = IntervalLogger('PH-001',
            logFunction: (_) async {
              calls++;
              if (fail) throw const ApiException(409, 'No valid reading');
              return _log();
            },
            isSessionActive: () => true);
        logger.start(const Duration(seconds: 10));
        async.flushMicrotasks();
        expect(calls, 1);
        expect(logger.lastError, isNotNull);
        expect(logger.isRunning, isTrue);
        async.elapse(const Duration(seconds: 19));
        expect(calls, 1, reason: 'first retry waits 2 x interval');
        async.elapse(const Duration(seconds: 1));
        expect(calls, 2);
        expect(logger.consecutiveFailures, 2);
        fail = false;
        async.elapse(const Duration(seconds: 40));
        expect(calls, 3);
        expect(logger.lastError, isNull);
        expect(logger.consecutiveFailures, 0);
        logger.dispose();
      });
    });

    test('stops when the session ends or the server refuses', () {
      fakeAsync((async) {
        var active = true;
        var calls = 0;
        final logger = IntervalLogger('PH-001',
            logFunction: (_) async {
              calls++;
              return _log();
            },
            isSessionActive: () => active);
        logger.start(const Duration(seconds: 5));
        async.flushMicrotasks();
        active = false;
        async.elapse(const Duration(seconds: 20));
        expect(calls, 1);
        expect(logger.isRunning, isFalse);
        logger.dispose();

        final refused = IntervalLogger('PH-002',
            logFunction: (_) async => throw const ApiException(403, 'Permission denied'),
            isSessionActive: () => true);
        refused.start(const Duration(seconds: 5));
        async.flushMicrotasks();
        expect(refused.isRunning, isFalse);
        expect(refused.lastError, isNotNull);
        refused.dispose();
      });
    });

    test('logout (DeviceStore.clear) stops every logger', () {
      final logger = IntervalLoggers.of('PH-LOGOUT');
      // Not started through the network: only the running flag matters here.
      expect(logger.isRunning, isFalse);
      DeviceStore.I.clear();
      expect(IntervalLoggers.anyRunning, isFalse);
      ReadingHistory.I.ensureRunning();
      expect(ReadingHistory.I.isRunning, isTrue);
      DeviceStore.I.clear();
      expect(ReadingHistory.I.isRunning, isFalse);
    });

    test('interval limits and back-off delays', () {
      expect(IntervalLogger.clampInterval(Duration.zero), IntervalLogger.minInterval);
      expect(IntervalLogger.clampInterval(const Duration(days: 3)), IntervalLogger.maxInterval);
      const i = Duration(seconds: 10);
      expect(IntervalLogger.backoffDelay(i, 0), i);
      expect(IntervalLogger.backoffDelay(i, 1), const Duration(seconds: 20));
      expect(IntervalLogger.backoffDelay(i, 3), const Duration(seconds: 80));
      expect(IntervalLogger.backoffDelay(i, 20), IntervalLogger.maxBackoff);
      // A long interval is never shortened by the cap.
      expect(IntervalLogger.backoffDelay(const Duration(minutes: 30), 2),
          const Duration(minutes: 30));
    });
  });

  group('BufferValidation', () {
    test('accepts a valid ascending set', () {
      final r = BufferValidation.validateText('3_point', ['4.01', '7,00', ' 10.01 ']);
      expect(r.isValid, isTrue);
      expect(r.values, [4.01, 7.0, 10.01]);
    });

    test('rejects wrong count, range, order, duplicates and text', () {
      expect(BufferValidation.validate('3_point', [4, 7]).isValid, isFalse);
      expect(BufferValidation.validate('5_point', [1, 4, 7, 10]).isValid, isFalse);
      expect(BufferValidation.validate('3_point', [0, 7, 10]).isValid, isFalse);
      expect(BufferValidation.validate('3_point', [4, 7, 14]).isValid, isFalse);
      expect(BufferValidation.validate('3_point', [7, 4, 10]).isValid, isFalse);
      expect(BufferValidation.validate('3_point', [4, 7, 7]).isValid, isFalse);
      expect(BufferValidation.validate('3_point', [4, 7, 7.01]).isValid, isFalse);
      expect(BufferValidation.validate('3_point', [4, double.nan, 10]).isValid, isFalse);
      final text = BufferValidation.validateText('3_point', ['4', 'abc', '10']);
      expect(text.isValid, isFalse);
      expect(text.error, contains('Buffer 2'));
    });
  });

  group('DisplayFormat', () {
    test('never throws on missing or malformed dates', () {
      expect(DisplayFormat.date(null), '--');
      expect(DisplayFormat.date(''), '--');
      expect(DisplayFormat.dateTime('not a date'), '--');
      expect(DisplayFormat.time('2026'), isNotNull);
      expect(DisplayFormat.ago(null), '--');
    });

    test('formats valid values', () {
      final dt = DateTime(2026, 3, 5, 9, 7, 3);
      expect(DisplayFormat.date(dt), '05/03/2026');
      expect(DisplayFormat.time(dt), '09:07:03');
      expect(DisplayFormat.time(dt, seconds: false), '09:07');
      expect(DisplayFormat.dateTime(dt), '05/03/2026 09:07');
      expect(DisplayFormat.dateTime('2026-03-05T09:07:03'), '05/03/2026 09:07');
    });

    test('relative times', () {
      final now = DateTime(2026, 3, 5, 12);
      expect(DisplayFormat.ago(now.subtract(const Duration(seconds: 3)), now: now), 'just now');
      expect(DisplayFormat.ago(now.subtract(const Duration(minutes: 5)), now: now), '5 min ago');
      expect(DisplayFormat.ago(now.subtract(const Duration(hours: 3)), now: now), '3 h ago');
      expect(DisplayFormat.ago(now.subtract(const Duration(days: 1)), now: now), '1 day ago');
      expect(DisplayFormat.ago(now.subtract(const Duration(days: 9)), now: now), '9 days ago');
    });

    test('numbers and text', () {
      expect(DisplayFormat.number(null), '--');
      expect(DisplayFormat.number(double.nan), '--');
      expect(DisplayFormat.number(7.004), '7.00');
      expect(DisplayFormat.number(98.76, digits: 1), '98.8');
      expect(DisplayFormat.text('  '), '--');
      expect(DisplayFormat.text(' a '), 'a');
    });
  });

  group('FileExport CSV', () {
    test('quotes and neutralises formulas', () {
      expect(FileExport.csvCell('plain'), 'plain');
      expect(FileExport.csvCell('a,b'), '"a,b"');
      expect(FileExport.csvCell('say "hi"'), '"say ""hi"""');
      expect(FileExport.csvCell('=SUM(A1)'), "'=SUM(A1)");
      expect(FileExport.csvCell('-5.2'), '-5.2');
      expect(FileExport.csvCell(null), '');
    });

    test('builds rows and names', () {
      final csv = FileExport.csv(['A', 'B'], [
        [1, 'x,y'],
        ['@cmd', null],
      ]);
      expect(csv, 'A,B\n1,"x,y"\n\'@cmd,\n');
      expect(FileExport.stampedName('logs', now: DateTime(2026, 1, 31, 10, 15, 0)),
          'logs_20260131_101500');
    });
  });

  group('DataLogFilter', () {
    test('filters loaded rows by text', () {
      final logs = [_log(id: 1, batch: 'B-100'), _log(id: 2, batch: 'X-7', mode: 'Interval')];
      expect(DataLogFilter.apply(logs, ''), hasLength(2));
      expect(DataLogFilter.apply(logs, 'b-1'), hasLength(1));
      expect(DataLogFilter.apply(logs, 'interval').single.field1, 'X-7');
      expect(DataLogFilter.apply(logs, 'nothing'), isEmpty);
    });

    test('paging labels', () {
      expect(DataLogFilter.pageCount(0, 50), 1);
      expect(DataLogFilter.pageCount(50, 50), 1);
      expect(DataLogFilter.pageCount(51, 50), 2);
      expect(DataLogFilter.rangeLabel(offset: 50, shown: 50, total: 1234),
          'Showing 51-100 of 1234');
      expect(DataLogFilter.rangeLabel(offset: 0, shown: 0, total: 0), 'No logs');
    });
  });

  group('SensorSettingsValidation', () {
    test('capture delay', () {
      expect(SensorSettingsValidation.parseCaptureDelay('30'), 30);
      expect(SensorSettingsValidation.parseCaptureDelay(' 300 '), 300);
      expect(SensorSettingsValidation.parseCaptureDelay('0'), isNull);
      expect(SensorSettingsValidation.parseCaptureDelay('301'), isNull);
      expect(SensorSettingsValidation.parseCaptureDelay('1.5'), isNull);
      expect(SensorSettingsValidation.parseCaptureDelay(''), isNull);
    });

    test('device id', () {
      expect(SensorSettingsValidation.deviceIdError('PH-01'), isNull);
      expect(SensorSettingsValidation.deviceIdError('  '), isNotNull);
      expect(SensorSettingsValidation.deviceIdError('x' * 51), isNotNull);
    });
  });

  group('live data', () {
    test('new DeviceData fields are parsed and compared', () {
      final a = DeviceData.fromJson({
        'pH': '7.01',
        'temp': '25.0',
        'connection_status': 'connected',
        'is_stable': true,
        'stability_mv': 0.4,
        'ph_out_of_range': false,
        'temp_compensated': true,
        'slope_average': 98.2,
      });
      expect(a.isStable, isTrue);
      expect(a.stabilityMv, 0.4);
      expect(a.tempCompensated, isTrue);
      expect(a.slopeAverage, 98.2);
      final b = DeviceData.fromJson({
        'pH': '7.01',
        'temp': '25.0',
        'connection_status': 'connected',
        'is_stable': false,
      });
      expect(a == b, isFalse);
    });

    test('logging is blocked without a numeric pH', () {
      expect(LoggingGuard.blockedReason(null), isNotNull);
      final cal = DeviceData.fromJson({'pH': 'CAL', 'connection_status': 'connected'});
      expect(LoggingGuard.blockedReason(cal), contains('calibrated'));
      final ok = DeviceData.fromJson({'pH': '6.90', 'connection_status': 'connected'});
      expect(LoggingGuard.blockedReason(ok), isNull);
    });

    test('LogEntry keeps the fallback-temperature flag', () {
      final log = LogEntry.fromJson({'id': 1, 'ph': 7.0, 'temp_is_fallback': true});
      expect(log.tempIsFallback, isTrue);
      expect(_log().tempIsFallback, isFalse);
    });
  });
}
