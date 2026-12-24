import 'app_log.dart';

/// Tolerant JSON helpers. None of these throw.

/// Accepts `true`, `1`, `"1"`, `"true"`, `"yes"`, `"on"` (any case) as true.
bool parseBool(dynamic value, {bool fallback = false}) {
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    switch (value.trim().toLowerCase()) {
      case 'true':
      case '1':
      case 'yes':
      case 'on':
        return true;
      case 'false':
      case '0':
      case 'no':
      case 'off':
      case '':
        return false;
    }
  }
  return fallback;
}

int? parseIntOrNull(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.toInt() : null;
  if (value is String) {
    final t = value.trim();
    return int.tryParse(t) ?? double.tryParse(t)?.toInt();
  }
  return null;
}

int parseInt(dynamic value, {int fallback = 0}) => parseIntOrNull(value) ?? fallback;

double? parseDoubleOrNull(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.isFinite ? value.toDouble() : null;
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    return (parsed != null && parsed.isFinite) ? parsed : null;
  }
  return null;
}

double parseDouble(dynamic value, {double fallback = 0.0}) =>
    parseDoubleOrNull(value) ?? fallback;

String? parseStringOrNull(dynamic value) {
  if (value == null) return null;
  final s = value.toString();
  return s.isEmpty ? null : s;
}

String parseString(dynamic value, {String fallback = ''}) =>
    value == null ? fallback : value.toString();

List<double> parseDoubleList(dynamic value) {
  if (value is! List) return const [];
  return [for (final e in value) parseDouble(e)];
}

List<String> parseStringList(dynamic value) {
  if (value is! List) return const [];
  return [for (final e in value) if (e != null) e.toString()];
}

/// Any map (including the `_Map<dynamic, dynamic>` jsonDecode can return) as a
/// `Map<String, dynamic>`; anything else becomes an empty map.
Map<String, dynamic> asJsonMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, v) => MapEntry(key.toString(), v));
  }
  return <String, dynamic>{};
}

List<dynamic> asJsonList(dynamic value) => value is List ? value : const [];

/// Parses a list of objects, skipping (and logging) rows that fail to parse so
/// that one bad row never empties the whole list.
List<T> parseList<T>(
  dynamic value,
  T Function(Map<String, dynamic> json) fromJson, {
  String label = 'row',
}) {
  final result = <T>[];
  for (final item in asJsonList(value)) {
    if (item is! Map) {
      AppLog.w('Skipped malformed $label (not an object)');
      continue;
    }
    try {
      result.add(fromJson(asJsonMap(item)));
    } catch (e) {
      AppLog.w('Skipped malformed $label', e);
    }
  }
  return result;
}

/// Parses an ISO-8601 timestamp, or returns null. Timestamps with a zone are
/// converted to local time; naive ones are taken as local time.
DateTime? parseDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  final parsed = DateTime.tryParse(value.toString().trim());
  return parsed?.toLocal();
}
