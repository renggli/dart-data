import 'package:checks/checks.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('DurationDataType', () {
    test('metadata and defaultValue', () {
      const dur = DataType.duration;
      check(dur.name).equals('duration');
      check(dur.bits).equals(64);
      check(dur.isNative).isTrue;
      check(dur.isNumeric).isFalse;
      check(dur.defaultValue).equals(Duration.zero);
      check(dur.toString()).equals('DataType.duration');
    });

    test('cast converts Duration, microseconds int, and numeric strings', () {
      const dur = DataType.duration;
      check(dur.cast(const Duration(seconds: 3)))
          .equals(const Duration(seconds: 3));
      check(dur.cast(5000000)).equals(const Duration(seconds: 5));
      check(dur.cast('2500')).equals(const Duration(microseconds: 2500));
      check(() => dur.cast('invalid')).throws<ArgumentError>();
      check(() => dur.cast(Object())).throws<ArgumentError>();
    });

    test('comparator compares durations sequentially', () {
      const dur = DataType.duration;
      check(
        dur.comparator(const Duration(seconds: 1), const Duration(seconds: 2)),
      ).isLessThan(0);
      check(
        dur.comparator(const Duration(seconds: 2), const Duration(seconds: 2)),
      ).equals(0);
    });
  });
}
