import '../utils/json_parse.dart';

/// One editable value of the password and lockout policy.
class PolicyField {
  /// Key in the backend's `settings` object.
  final String key;
  final String label;

  /// Unit shown after a number ("days", "minutes"); null for a switch.
  final String? unit;
  final bool isSwitch;

  const PolicyField(this.key, this.label, {this.unit}) : isSwitch = false;

  const PolicyField.toggle(this.key, this.label)
      : unit = null,
        isSwitch = true;
}

/// A titled group of [PolicyField]s on the policy screen.
class PolicySection {
  final String title;
  final List<PolicyField> fields;

  const PolicySection(this.title, this.fields);
}

/// Every value the policy screen edits, in display order.
const List<PolicySection> kPasswordPolicySections = [
  PolicySection('Password rules', [
    PolicyField('password_min_length', 'Minimum length', unit: 'characters'),
    PolicyField.toggle('password_require_uppercase', 'Require an uppercase letter'),
    PolicyField.toggle('password_require_lowercase', 'Require a lowercase letter'),
    PolicyField.toggle('password_require_digit', 'Require a digit'),
    PolicyField.toggle('password_require_special', 'Require a special character'),
    PolicyField('password_history_count', 'Previous passwords that cannot be reused',
        unit: 'passwords'),
  ]),
  PolicySection('Password expiry', [
    PolicyField('password_expiry_days', 'Password expires after', unit: 'days'),
    PolicyField('password_expiry_warning_days', 'Warn before expiry', unit: 'days'),
    PolicyField('password_minimum_age_days', 'Minimum age before another change', unit: 'days'),
    PolicyField('temporary_password_expiry_hours', 'Temporary password expires after',
        unit: 'hours'),
  ]),
  PolicySection('Account lockout', [
    PolicyField('lock_attempt_threshold', 'Failed attempts before lock', unit: 'attempts'),
    PolicyField('failed_attempt_monitoring_minutes', 'Count failed attempts within',
        unit: 'minutes'),
    PolicyField('lockout_duration_minutes', 'Lock duration', unit: 'minutes'),
    PolicyField.toggle('automatic_unlock_enabled', 'Unlock automatically after the lock duration'),
  ]),
];

/// Default and allowed range of one policy value. [min] and [max] are null
/// for switches.
class PolicyLimit {
  final dynamic defaultValue;
  final int? min;
  final int? max;

  const PolicyLimit({this.defaultValue, this.min, this.max});

  factory PolicyLimit.fromJson(Map<String, dynamic> json) => PolicyLimit(
        defaultValue: json['default'],
        min: parseIntOrNull(json['min']),
        max: parseIntOrNull(json['max']),
      );
}

/// `GET /api/auth/password-policy`: the rules in force, their limits and a
/// sentence describing them.
class PasswordPolicy {
  final Map<String, dynamic> settings;
  final Map<String, PolicyLimit> limits;
  final String description;

  const PasswordPolicy({
    this.settings = const {},
    this.limits = const {},
    this.description = '',
  });

  factory PasswordPolicy.fromJson(Map<String, dynamic> json) {
    final limits = <String, PolicyLimit>{};
    asJsonMap(json['limits']).forEach((key, value) {
      if (value is Map) limits[key] = PolicyLimit.fromJson(asJsonMap(value));
    });
    return PasswordPolicy(
      settings: Map<String, dynamic>.from(asJsonMap(json['settings'])),
      limits: limits,
      description: parseString(json['description']).trim(),
    );
  }

  bool boolValue(String key) => parseBool(settings[key]);

  int? intValue(String key) => parseIntOrNull(settings[key]);

  bool defaultBool(String key) => parseBool(limits[key]?.defaultValue);

  int? defaultInt(String key) => parseIntOrNull(limits[key]?.defaultValue);

  /// Checks a number typed for [key] against its limits. Returns an error
  /// message, or null when it is a whole number inside the allowed range.
  String? validateNumber(String key, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 'Enter a value.';
    final value = int.tryParse(trimmed);
    if (value == null) return 'Enter a whole number.';
    final limit = limits[key];
    final min = limit?.min;
    final max = limit?.max;
    if (min != null && max != null && (value < min || value > max)) {
      return 'Must be between $min and $max.';
    }
    if (min != null && value < min) return 'Must be at least $min.';
    if (max != null && value > max) return 'Must be at most $max.';
    return null;
  }

  /// "8–64" for the helper text of a number, or null when unknown.
  String? rangeLabel(String key) {
    final limit = limits[key];
    if (limit?.min == null || limit?.max == null) return null;
    return '${limit!.min}–${limit.max}';
  }

  /// The entries of [edited] that differ from the settings in force - what a
  /// save has to send.
  Map<String, dynamic> changedFrom(Map<String, dynamic> edited) {
    final changed = <String, dynamic>{};
    edited.forEach((key, value) {
      final current = settings[key];
      final same = value is bool
          ? parseBool(current) == value
          : parseIntOrNull(current) == parseIntOrNull(value);
      if (!same) changed[key] = value;
    });
    return changed;
  }
}
