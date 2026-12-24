import 'package:crest_ui/models/device_data.dart';
import 'package:crest_ui/state/device_store.dart';
import 'package:flutter_test/flutter_test.dart';

DeviceData reading(String id, String pH) => DeviceData.fromJson({
      'sensor_id': id,
      'pH': pH,
      'temp': '25.0',
      'status': 'RUN',
      'connection_status': 'online',
    });

void main() {
  final store = DeviceStore.I;

  setUp(store.clear);

  test('sensorListenable returns the same notifier per id', () {
    expect(identical(store.sensorListenable('PH-001'), store.sensorListenable('PH-001')), isTrue);
    expect(identical(store.sensorListenable('PH-001'), store.sensorListenable('PH-002')), isFalse);
  });

  test('a per-sensor listener fires only when that sensor changes', () {
    var first = 0;
    var second = 0;
    void onFirst() => first++;
    void onSecond() => second++;
    store.sensorListenable('PH-001').addListener(onFirst);
    store.sensorListenable('PH-002').addListener(onSecond);
    addTearDown(() {
      store.sensorListenable('PH-001').removeListener(onFirst);
      store.sensorListenable('PH-002').removeListener(onSecond);
    });

    store.updateSensor('PH-001', reading('PH-001', '7.00'));
    expect([first, second], [1, 0]);

    // Identical frame: nobody is notified.
    store.updateSensor('PH-001', reading('PH-001', '7.00'));
    expect([first, second], [1, 0]);

    store.updateSensor('PH-002', reading('PH-002', '4.01'));
    expect([first, second], [1, 1]);

    store.updateSensor('PH-001', reading('PH-001', '7.05'));
    expect([first, second], [2, 1]);
    expect(store.sensorListenable('PH-001').value!.pH, '7.05');
  });

  test('updateSensors notifies once per batch and not at all when unchanged', () {
    var mapNotifications = 0;
    void onMap() => mapNotifications++;
    store.sensors.addListener(onMap);
    addTearDown(() => store.sensors.removeListener(onMap));

    final batch = {
      'PH-002': reading('PH-002', '4.01'),
      'PH-001': reading('PH-001', '7.00'),
    };
    store.updateSensors(batch);
    expect(mapNotifications, 1);
    expect(store.getSensorIds(), ['PH-001', 'PH-002']);
    expect(store.firstSensorId, 'PH-001');

    store.updateSensors({
      'PH-002': reading('PH-002', '4.01'),
      'PH-001': reading('PH-001', '7.00'),
    });
    expect(mapNotifications, 1);

    store.updateSensors({'PH-001': reading('PH-001', '7.10')}, replace: true);
    expect(mapNotifications, 2);
    expect(store.getSensorIds(), ['PH-001']);
  });

  test('selection helpers', () {
    store.updateSensors({
      'PH-001': reading('PH-001', '7.00'),
      'PH-002': reading('PH-002', '4.01'),
    });
    expect(store.selected, isNull);
    expect(store.selectedOrFirstSensorId, 'PH-001');

    store.selectSensor('PH-002');
    expect(store.selected!.pH, '4.01');
    expect(store.selectedOrFirstSensorId, 'PH-002');
  });

  test('clear forgets sensors, selection and stats', () {
    final listenable = store.sensorListenable('PH-001');
    store.updateSensor('PH-001', reading('PH-001', '7.00'));
    store.selectSensor('PH-001');
    store.updateStats(const GlobalStats(activeSensors: 3, device: 'EPT2001'));

    store.clear();

    expect(store.sensors.value, isEmpty);
    expect(store.selectedSensorId.value, isNull);
    expect(listenable.value, isNull);
    expect(store.stats.value, const GlobalStats());
    expect(store.stats.value.device, '--');
  });

  test('updateStats ignores an identical value', () {
    var notifications = 0;
    void onStats() => notifications++;
    store.stats.addListener(onStats);
    addTearDown(() => store.stats.removeListener(onStats));

    store.updateStats(const GlobalStats(logsToday: 2));
    store.updateStats(const GlobalStats(logsToday: 2));
    expect(notifications, 1);
  });
}
