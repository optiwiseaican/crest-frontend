import 'package:crest_ui/utils/json_parse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseBool', () {
    test('accepts the truthy forms the backend and SQLite produce', () {
      for (final value in [true, 1, 1.0, '1', 'true', 'TRUE', ' yes ', 'on']) {
        expect(parseBool(value), isTrue, reason: '$value');
      }
    });

    test('treats falsy forms and null as false', () {
      for (final value in [false, 0, '0', 'false', 'no', 'off', '', null]) {
        expect(parseBool(value), isFalse, reason: '$value');
      }
    });

    test('uses the fallback for null and unknown values', () {
      expect(parseBool(null, fallback: true), isTrue);
      expect(parseBool('maybe', fallback: true), isTrue);
      expect(parseBool(<int>[], fallback: false), isFalse);
    });
  });

  group('numbers', () {
    test('parseDoubleOrNull handles ints, strings and rubbish', () {
      expect(parseDoubleOrNull(7), 7.0);
      expect(parseDoubleOrNull('7.25'), 7.25);
      expect(parseDoubleOrNull('CAL'), isNull);
      expect(parseDoubleOrNull(null), isNull);
      expect(parseDoubleOrNull(double.nan), isNull);
    });

    test('parseInt handles doubles and numeric strings', () {
      expect(parseInt(3.9), 3);
      expect(parseInt('42'), 42);
      expect(parseInt('15.0'), 15);
      expect(parseInt('x', fallback: -1), -1);
    });

    test('parseDoubleList tolerates mixed content and non-lists', () {
      expect(parseDoubleList([1, '2.5', null, 'x']), [1.0, 2.5, 0.0, 0.0]);
      expect(parseDoubleList('nope'), isEmpty);
    });
  });

  group('parseList', () {
    test('skips rows that are not objects or fail to parse', () {
      final rows = [
        {'v': 1},
        'garbage',
        {'v': 'bad'},
        {'v': 3},
      ];
      final parsed = parseList<int>(rows, (json) {
        final v = json['v'];
        if (v is! int) throw const FormatException('bad');
        return v;
      });
      expect(parsed, [1, 3]);
    });

    test('returns an empty list for anything that is not a list', () {
      expect(parseList<int>(null, (_) => 1), isEmpty);
      expect(parseList<int>({'a': 1}, (_) => 1), isEmpty);
    });
  });

  test('asJsonMap converts dynamic-keyed maps and rejects non-maps', () {
    final dynamic raw = <dynamic, dynamic>{'a': 1, 2: 'b'};
    expect(asJsonMap(raw), {'a': 1, '2': 'b'});
    expect(asJsonMap('x'), isEmpty);
  });

  test('parseDateTime returns null instead of throwing', () {
    expect(parseDateTime('not a date'), isNull);
    expect(parseDateTime(null), isNull);
    expect(parseDateTime('2026-12-20T10:30:00')!.hour, 10);
    expect(parseDateTime('2026-12-20T10:30:00Z')!.isUtc, isFalse);
  });
}
