import 'package:flutter/foundation.dart';
import '../models/device_data.dart';

class DeviceStore {
  DeviceStore._();
  static final DeviceStore I = DeviceStore._();

  // All pages listen to this
  final ValueNotifier<DeviceData> device = ValueNotifier(DeviceData());

  // Convenience update
  void update(DeviceData Function(DeviceData cur) f) {
    device.value = f(device.value);
  }
}
