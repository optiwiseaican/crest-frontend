import '../utils/json_parse.dart';

/// How serious a calibration status is; decides the colour of its chip.
enum CalibrationLevel { ok, warning, bad, unknown }

/// Whether a sensor is calibrated, due soon, overdue or failed
/// (`GET /api/calibration/due-status`, and the same keys on live frames).
class CalibrationDueStatus {
  static const String notCalibrated = 'NOT_CALIBRATED';
  static const String valid = 'VALID';
  static const String dueSoon = 'DUE_SOON';
  static const String overdue = 'OVERDUE';
  static const String failed = 'FAILED';

  final String? sensorId;
  final String status;
  final String label;
  final String? message;

  /// Naive local time of the instrument.
  final String? dueAt;
  final int? daysUntilDue;
  final bool usable;

  /// Why a measurement may not be recorded right now; null when it may.
  final String? blockReason;

  const CalibrationDueStatus({
    this.sensorId,
    required this.status,
    required this.label,
    this.message,
    this.dueAt,
    this.daysUntilDue,
    this.usable = false,
    this.blockReason,
  });

  factory CalibrationDueStatus.fromJson(Map<String, dynamic> json) {
    final status = parseString(json['status']).trim().toUpperCase();
    return CalibrationDueStatus(
      sensorId: parseStringOrNull(json['sensor_id']),
      status: status,
      label: labelOf(status, parseStringOrNull(json['label'])),
      message: _text(json['message']),
      dueAt: _text(json['due_at']),
      daysUntilDue: parseIntOrNull(json['days_until_due']),
      usable: json['usable'] == null
          ? (status == valid || status == dueSoon)
          : parseBool(json['usable']),
      blockReason: _text(json['block_reason']),
    );
  }

  /// The `sensors` list of the backend answer; entries without a status are
  /// skipped.
  static List<CalibrationDueStatus> listFromJson(Map<String, dynamic> json) => [
        for (final item in parseList(json['sensors'], CalibrationDueStatus.fromJson,
            label: 'calibration status'))
          if (item.status.isNotEmpty) item,
      ];

  static String? _text(dynamic value) {
    final text = parseStringOrNull(value)?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  DateTime? get dueDate => parseDateTime(dueAt);

  CalibrationLevel get level => levelOf(status);

  /// Green for valid, amber for due soon, red for everything that stops use.
  static CalibrationLevel levelOf(String? status) {
    switch (status?.trim().toUpperCase()) {
      case valid:
        return CalibrationLevel.ok;
      case dueSoon:
        return CalibrationLevel.warning;
      case overdue:
      case failed:
      case notCalibrated:
        return CalibrationLevel.bad;
      default:
        return CalibrationLevel.unknown;
    }
  }

  static const Map<String, String> _labels = {
    notCalibrated: 'Not calibrated',
    valid: 'Calibrated',
    dueSoon: 'Calibration due soon',
    overdue: 'Calibration overdue',
    failed: 'Calibration failed',
  };

  static const Map<String, String> _shortLabels = {
    notCalibrated: 'Not calibrated',
    valid: 'Calibrated',
    dueSoon: 'Cal. due soon',
    overdue: 'Cal. overdue',
    failed: 'Cal. failed',
  };

  /// The backend's label, else the built-in one for [status].
  static String labelOf(String? status, [String? label]) {
    final given = label?.trim();
    if (given != null && given.isNotEmpty) return given;
    final key = (status ?? '').trim().toUpperCase();
    return _labels[key] ?? (key.isEmpty ? 'Unknown' : key);
  }

  /// A label short enough for a sensor card.
  static String shortLabelOf(String? status, [String? label]) {
    final key = (status ?? '').trim().toUpperCase();
    return _shortLabels[key] ?? labelOf(status, label);
  }
}

/// One editable value of the calibration acceptance profile.
class AcceptanceField {
  /// Key in the backend's `settings` object.
  final String key;
  final String label;
  final String? unit;
  final bool isSwitch;

  /// Whole numbers only (days).
  final bool isInteger;

  const AcceptanceField(this.key, this.label, {this.unit, this.isInteger = false})
      : isSwitch = false;

  const AcceptanceField.toggle(this.key, this.label)
      : unit = null,
        isInteger = false,
        isSwitch = true;
}

class AcceptanceSection {
  final String title;
  final List<AcceptanceField> fields;

  const AcceptanceSection(this.title, this.fields);
}

/// Every value the acceptance screen edits, in display order.
const List<AcceptanceSection> kCalibrationAcceptanceSections = [
  AcceptanceSection('Acceptance limits', [
    AcceptanceField('slope_min_pct', 'Minimum slope', unit: '%'),
    AcceptanceField('slope_max_pct', 'Maximum slope', unit: '%'),
    AcceptanceField('offset_limit_mv', 'Offset limit (±)', unit: 'mV'),
    AcceptanceField('max_deviation_ph', 'Largest buffer deviation', unit: 'pH'),
  ]),
  AcceptanceSection('Calibration frequency', [
    AcceptanceField('frequency_days', 'Recalibrate every', unit: 'days', isInteger: true),
    AcceptanceField('due_warning_days', 'Warn before it is due', unit: 'days', isInteger: true),
    AcceptanceField.toggle('block_measurement_when_invalid',
        'Block measurements when the calibration is not valid'),
  ]),
];

/// Default and allowed range of one acceptance value ([min] / [max] are null
/// for switches).
class AcceptanceLimit {
  final dynamic defaultValue;
  final double? min;
  final double? max;

  const AcceptanceLimit({this.defaultValue, this.min, this.max});

  factory AcceptanceLimit.fromJson(Map<String, dynamic> json) => AcceptanceLimit(
        defaultValue: json['default'],
        min: parseDoubleOrNull(json['min']),
        max: parseDoubleOrNull(json['max']),
      );
}

/// `GET /api/calibration/acceptance`: the limits a calibration must meet and
/// how often sensors are recalibrated.
class CalibrationAcceptance {
  final Map<String, dynamic> settings;
  final Map<String, AcceptanceLimit> limits;

  const CalibrationAcceptance({this.settings = const {}, this.limits = const {}});

  factory CalibrationAcceptance.fromJson(Map<String, dynamic> json) {
    final limits = <String, AcceptanceLimit>{};
    asJsonMap(json['limits']).forEach((key, value) {
      if (value is Map) limits[key] = AcceptanceLimit.fromJson(asJsonMap(value));
    });
    return CalibrationAcceptance(
      settings: Map<String, dynamic>.from(asJsonMap(json['settings'])),
      limits: limits,
    );
  }

  /// A number without a needless ".0": 90, 0.05, 105.5.
  static String formatNumber(num? value) {
    if (value == null || !value.isFinite) return '';
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toString();
  }

  bool boolValue(String key) => parseBool(settings[key]);

  /// The value in force as form text.
  String textValue(String key) => formatNumber(parseDoubleOrNull(settings[key]));

  bool defaultBool(String key) => parseBool(limits[key]?.defaultValue);

  String defaultText(String key) => formatNumber(parseDoubleOrNull(limits[key]?.defaultValue));

  /// "50–100" for the helper text of a number, or null when unknown.
  String? rangeLabel(String key) {
    final limit = limits[key];
    if (limit?.min == null || limit?.max == null) return null;
    return '${formatNumber(limit!.min)}–${formatNumber(limit.max)}';
  }

  /// The number typed for [field] (an int for whole-number fields), or null
  /// when it is not a number.
  static num? parseNumber(AcceptanceField field, String text) {
    final trimmed = text.trim();
    if (field.isInteger) return int.tryParse(trimmed);
    final value = double.tryParse(trimmed);
    return (value != null && value.isFinite) ? value : null;
  }

  /// Checks a number typed for [field] against its limits. Returns an error
  /// message, or null when it is acceptable.
  String? validateNumber(AcceptanceField field, String text) {
    if (text.trim().isEmpty) return 'Enter a value.';
    final value = parseNumber(field, text);
    if (value == null) return field.isInteger ? 'Enter a whole number.' : 'Enter a number.';
    final limit = limits[field.key];
    final min = limit?.min;
    final max = limit?.max;
    if (min != null && max != null && (value < min || value > max)) {
      return 'Must be between ${formatNumber(min)} and ${formatNumber(max)}.';
    }
    if (min != null && value < min) return 'Must be at least ${formatNumber(min)}.';
    if (max != null && value > max) return 'Must be at most ${formatNumber(max)}.';
    return null;
  }

  /// The rule that links two values: the warning must be shorter than the
  /// frequency. Returns the message for the warning field, or null.
  static String? validateWarning(num? frequencyDays, num? warningDays) {
    if (frequencyDays == null || warningDays == null) return null;
    return warningDays >= frequencyDays
        ? 'Must be shorter than the calibration frequency.'
        : null;
  }

  /// The entries of [edited] that differ from the settings in force - what a
  /// save has to send.
  Map<String, dynamic> changedFrom(Map<String, dynamic> edited) {
    final changed = <String, dynamic>{};
    edited.forEach((key, value) {
      final current = settings[key];
      final same = value is bool
          ? parseBool(current) == value
          : parseDoubleOrNull(current) == parseDoubleOrNull(value);
      if (!same) changed[key] = value;
    });
    return changed;
  }
}
