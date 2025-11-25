import 'package:flutter/foundation.dart';
import '../models/device_data.dart';

class DeviceStore {
  DeviceStore._();
  static final DeviceStore I = DeviceStore._();

  final ValueNotifier<DeviceData> device = ValueNotifier(
    DeviceData(
      device: 'EPT2006',
      status: 'INIT',
      pH: '0.00',
      temp: '0.0',
      bat: '0.00',
      voltageDisplay: '0.00',
      calibrationActive: false,
      calMode: 5,
      currentBufferIndex: 0,
      bufferValue: [],
      phCalValue: [],
      phCalCoeff: [],
      bufSlope: [],
      slopeTotal: 0.0,
      adc: AdcData(ain0Samples: [], ain0Avg: 0, volt: 0.0),
      sensorsConnected: SensorsConnected(ph: false, ec: false, doSensor: false),
      dataSource: 'real_sensor',
      isCalibrated: false,
      activeSensors: 0,
      logsToday: 0,
      activeAlerts: 0,
      lastCalibration: 'Never',
    ),
  );

  void update(DeviceData Function(DeviceData cur) f) {
    device.value = f(device.value);
  }
}