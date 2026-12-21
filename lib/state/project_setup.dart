import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_log.dart';
import '../utils/json_parse.dart';

/// Sample details recorded with every log of a sensor.
@immutable
class ProjectSetup {
  final String batchNumber;
  final String productName;
  final String plantCompany;

  const ProjectSetup({this.batchNumber = '', this.productName = '', this.plantCompany = ''});

  bool get isEmpty => batchNumber.isEmpty && productName.isEmpty && plantCompany.isEmpty;

  Map<String, dynamic> toJson() =>
      {'batch_number': batchNumber, 'product_name': productName, 'plant_company': plantCompany};

  factory ProjectSetup.fromJson(Map<String, dynamic> json) => ProjectSetup(
        batchNumber: parseString(json['batch_number']),
        productName: parseString(json['product_name']),
        plantCompany: parseString(json['plant_company']),
      );

  @override
  bool operator ==(Object other) =>
      other is ProjectSetup &&
      batchNumber == other.batchNumber &&
      productName == other.productName &&
      plantCompany == other.plantCompany;

  @override
  int get hashCode => Object.hash(batchNumber, productName, plantCompany);
}

/// THE source of truth for the batch number, product name and plant written
/// into log records (`field1`, `field2`, `field3`).
///
/// It is kept per sensor on this device (SharedPreferences) and edited through
/// the "Setup project" dialog only. Nothing else stores a batch number.
class ProjectSetupStore {
  const ProjectSetupStore._();

  static final Map<String, ValueNotifier<ProjectSetup>> _cache = {};

  static String _key(String sensorId) => 'project_setup.$sensorId';

  /// Current setup of a sensor; updated by [load] and [save].
  static ValueListenable<ProjectSetup> listenable(String sensorId) => _notifier(sensorId);

  static ValueNotifier<ProjectSetup> _notifier(String sensorId) =>
      _cache.putIfAbsent(sensorId, () => ValueNotifier<ProjectSetup>(const ProjectSetup()));

  static ProjectSetup current(String sensorId) => _notifier(sensorId).value;

  static Future<ProjectSetup> load(String sensorId) async {
    final prefs = await SharedPreferences.getInstance();
    var setup = const ProjectSetup();
    final stored = prefs.getString(_key(sensorId));
    if (stored != null) {
      try {
        setup = ProjectSetup.fromJson(asJsonMap(jsonDecode(stored)));
      } catch (e) {
        AppLog.w('Stored project setup of $sensorId was unreadable', e);
      }
    } else {
      // Values saved by versions that kept one setup for the whole instrument.
      setup = ProjectSetup(
        batchNumber: prefs.getString('batch_number') ?? '',
        productName: prefs.getString('product_name') ?? '',
        plantCompany: prefs.getString('plant_company') ?? '',
      );
    }
    _notifier(sensorId).value = setup;
    return setup;
  }

  static Future<void> save(String sensorId, ProjectSetup setup) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(sensorId), jsonEncode(setup.toJson()));
    _notifier(sensorId).value = setup;
  }
}
