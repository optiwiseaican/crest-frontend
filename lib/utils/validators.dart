/// Pure input validation shared by the admin screens. Every function returns
/// an error message, or null when the value is acceptable. The backend applies
/// the same rules; these only give the user an answer before the request.
class Validators {
  const Validators._();

  static const int minPasswordLength = 8;
  static const int minSessionTimeoutSeconds = 60;
  static const int maxSessionTimeoutSeconds = 86400;
  static const double minPh = 0.0;
  static const double maxPh = 14.0;

  static final RegExp _username = RegExp(r'^[A-Za-z0-9._-]+$');
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');
  static final RegExp _roleName = RegExp(r'^[a-z][a-z0-9_]*$');

  static String? username(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter a username.';
    if (v.length < 3) return 'Username must be at least 3 characters.';
    if (v.length > 50) return 'Username must be at most 50 characters.';
    if (!_username.hasMatch(v)) return 'Use letters, digits, dot, dash or underscore only.';
    return null;
  }

  static String? email(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter an email address.';
    if (!_email.hasMatch(v)) return 'Enter a valid email address.';
    return null;
  }

  static String? password(String value) {
    if (value.isEmpty) return 'Enter a password.';
    if (value.length < minPasswordLength) {
      return 'Password must be at least $minPasswordLength characters.';
    }
    return null;
  }

  static String? passwordConfirmation(String password, String confirmation) {
    if (confirmation.isEmpty) return 'Enter the password again.';
    if (password != confirmation) return 'The two passwords do not match.';
    return null;
  }

  /// [value] is the timeout in seconds as typed by the user.
  static String? sessionTimeoutSeconds(String value) {
    final parsed = int.tryParse(value.trim());
    if (parsed == null) return 'Enter the timeout as a whole number of seconds.';
    return sessionTimeout(parsed);
  }

  static String? sessionTimeout(int seconds) {
    if (seconds < minSessionTimeoutSeconds || seconds > maxSessionTimeoutSeconds) {
      return 'Timeout must be between $minSessionTimeoutSeconds and '
          '$maxSessionTimeoutSeconds seconds.';
    }
    return null;
  }

  static String? required(String value, String label) =>
      value.trim().isEmpty ? 'Enter $label.' : null;

  /// Turns a display name into the internal role name: lower case, words
  /// joined with underscores, other characters dropped.
  static String roleNameFrom(String displayName) {
    final cleaned = displayName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s-]+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_]'), '')
        .replaceAll(RegExp(r'_+'), '_');
    return cleaned.replaceAll(RegExp(r'^_+|_+$'), '');
  }

  static String? roleName(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Enter a role name.';
    if (v.length < 3) return 'Role name must be at least 3 characters.';
    if (v.length > 40) return 'Role name must be at most 40 characters.';
    if (!_roleName.hasMatch(v)) {
      return 'Start with a letter; use lower-case letters, digits and underscores only.';
    }
    return null;
  }
}

/// Result of checking an alert threshold form.
class ThresholdCheck {
  final double? min;
  final double? max;
  final String? minError;
  final String? maxError;

  const ThresholdCheck({this.min, this.max, this.minError, this.maxError});

  bool get isValid => minError == null && maxError == null;
}

/// Alert-threshold modes accepted by the backend.
class ThresholdMode {
  const ThresholdMode._();

  static const String both = 'Both';
  static const String minOnly = 'Min Only';
  static const String maxOnly = 'Max Only';

  static const List<String> all = [both, minOnly, maxOnly];

  static bool usesMin(String mode) => mode == both || mode == minOnly;
  static bool usesMax(String mode) => mode == both || mode == maxOnly;
}

/// Validates the minimum / maximum of an alert threshold.
///
/// Only the limits used by [mode] must be filled in. An empty field that is
/// in use is an error - it is never silently replaced by a default.
ThresholdCheck validateThresholds({
  required String mode,
  required String minText,
  required String maxText,
  double lowest = Validators.minPh,
  double highest = Validators.maxPh,
}) {
  final usesMin = ThresholdMode.usesMin(mode);
  final usesMax = ThresholdMode.usesMax(mode);

  double? parse(String text) {
    final value = double.tryParse(text.trim());
    return (value != null && value.isFinite) ? value : null;
  }

  String? check(String text, double? value, String label) {
    if (text.trim().isEmpty) return 'Enter the $label.';
    if (value == null) return 'The $label must be a number.';
    if (value < lowest || value > highest) {
      return 'The $label must be between ${_trim(lowest)} and ${_trim(highest)}.';
    }
    return null;
  }

  final min = parse(minText);
  final max = parse(maxText);
  var minError = usesMin ? check(minText, min, 'minimum') : null;
  var maxError = usesMax ? check(maxText, max, 'maximum') : null;

  if (usesMin && usesMax && minError == null && maxError == null && min! >= max!) {
    maxError = 'The maximum must be greater than the minimum.';
  }

  return ThresholdCheck(min: min, max: max, minError: minError, maxError: maxError);
}

String _trim(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();

/// Pagination arithmetic for server-side paged lists.
class Paging {
  const Paging._();

  /// Number of pages needed for [total] rows; at least 1.
  static int pageCount(int total, int pageSize) {
    if (pageSize <= 0 || total <= 0) return 1;
    return (total + pageSize - 1) ~/ pageSize;
  }

  /// [page] (1-based) limited to the valid range for [total] rows.
  static int clampPage(int page, int total, int pageSize) {
    final pages = pageCount(total, pageSize);
    if (page < 1) return 1;
    return page > pages ? pages : page;
  }

  /// Row offset of a 1-based [page].
  static int offset(int page, int pageSize) => (page < 1 ? 0 : page - 1) * pageSize;

  /// "21-40 of 95", or "0 of 0" when there is nothing.
  static String rangeLabel(int page, int pageSize, int total) {
    if (total <= 0) return '0 of 0';
    final first = offset(page, pageSize) + 1;
    final last = first + pageSize - 1;
    return '$first-${last > total ? total : last} of $total';
  }
}
