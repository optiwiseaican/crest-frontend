import 'json_parse.dart';

/// Display formatting that never throws. Missing or invalid values become `--`.
class DisplayFormat {
  const DisplayFormat._();

  static const String missing = '--';

  static String _two(int v) => v.toString().padLeft(2, '0');

  static DateTime? _toDate(Object? value) => value is DateTime ? value : parseDateTime(value);

  /// `dd/MM/yyyy`.
  static String date(Object? value) {
    final dt = _toDate(value);
    if (dt == null) return missing;
    return '${_two(dt.day)}/${_two(dt.month)}/${dt.year}';
  }

  /// `HH:mm:ss` (or `HH:mm` without [seconds]).
  static String time(Object? value, {bool seconds = true}) {
    final dt = _toDate(value);
    if (dt == null) return missing;
    final base = '${_two(dt.hour)}:${_two(dt.minute)}';
    return seconds ? '$base:${_two(dt.second)}' : base;
  }

  /// `dd/MM/yyyy HH:mm`.
  static String dateTime(Object? value, {bool seconds = false}) {
    final dt = _toDate(value);
    if (dt == null) return missing;
    return '${date(dt)} ${time(dt, seconds: seconds)}';
  }

  /// "just now", "5 min ago", "3 h ago", "2 days ago"; `--` when unknown.
  static String ago(Object? value, {DateTime? now}) {
    final dt = _toDate(value);
    if (dt == null) return missing;
    final diff = (now ?? DateTime.now()).difference(dt);
    if (diff.isNegative || diff.inSeconds < 10) return 'just now';
    if (diff.inMinutes < 1) return '${diff.inSeconds} s ago';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inDays < 1) return '${diff.inHours} h ago';
    return diff.inDays == 1 ? '1 day ago' : '${diff.inDays} days ago';
  }

  /// A number with [digits] decimals, or `--` for null / NaN / infinity.
  static String number(num? value, {int digits = 2}) {
    if (value == null || !value.isFinite) return missing;
    return value.toStringAsFixed(digits);
  }

  /// Text, or `--` when null or blank.
  static String text(String? value) {
    if (value == null || value.trim().isEmpty) return missing;
    return value.trim();
  }
}
