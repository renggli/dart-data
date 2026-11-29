import 'package:checks/checks.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('DateTimeDataType', () {
    test('metadata and defaultValue', () {
      const dt = DataType.dateTime;
      check(dt.name).equals('dateTime');
      check(dt.bits).equals(64);
      check(dt.isNative).isTrue;
      check(dt.isNumeric).isFalse;
      check(dt.defaultValue)
          .equals(DateTime.fromMicrosecondsSinceEpoch(0, isUtc: true));
      check(dt.toString()).equals('DataType.dateTime');
    });

    test('cast normalizes DateTime, int, and ISO-8601 String to UTC', () {
      const dt = DataType.dateTime;
      final local = DateTime(2026, 5, 1, 12, 30);
      check(dt.cast(local)).equals(local.toUtc());
      check(dt.cast(1000000))
          .equals(DateTime.fromMicrosecondsSinceEpoch(1000000, isUtc: true));
      check(dt.cast('2026-05-01T12:30:00Z'))
          .equals(DateTime.utc(2026, 5, 1, 12, 30));
      check(() => dt.cast('not-a-date')).throws<ArgumentError>();
      check(() => dt.cast(Object())).throws<ArgumentError>();
    });

    test('equality and comparator compare epoch microseconds', () {
      const dt = DataType.dateTime;
      final a = DateTime.utc(2026, 1, 1, 12);
      final b = a.toLocal();
      final c = DateTime.utc(2026, 1, 1, 12, 0, 1);

      check(dt.equality.isEqual(a, b)).isTrue;
      check(dt.equality.hash(a)).equals(dt.equality.hash(b));
      check(dt.equality.isClose(a, c, 1000000)).isTrue;
      check(dt.equality.isClose(a, c, 999999)).isFalse;
      check(dt.equality.isClose(a, c, double.nan)).isFalse;
      check(dt.comparator(a, c)).isLessThan(0);
    });
  });
}
