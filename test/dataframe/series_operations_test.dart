import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('NumericSeriesExtension arithmetic', () {
    test('scalar arithmetic propagates nulls cleanly', () {
      final s = Series<double>.fromList('x', [10.0, null, 4.0]);
      check((s + 2).toList()).deepEquals([12.0, null, 6.0]);
      check((s - 1).toList()).deepEquals([9.0, null, 3.0]);
      check((s * 0.5).toList()).deepEquals([5.0, null, 2.0]);
      check((s / 2).toList()).deepEquals([5.0, null, 2.0]);
    });

    test(
      'element-wise Series arithmetic propagates nulls from either side',
      () {
        final a = Series<int>.fromList('a', [
          10,
          null,
          6,
          8,
        ], type: DataType.int32);
        final b = Series<double>.fromList('b', [2.0, 3.0, null, 4.0]);
        check((a + b).toList()).deepEquals([12.0, null, null, 12.0]);
        check((a - b).toList()).deepEquals([8.0, null, null, 4.0]);
        check((a * b).toList()).deepEquals([20.0, null, null, 32.0]);
        check((a / b).toList()).deepEquals([5.0, null, null, 2.0]);
      },
    );

    test('arithmetic validates lengths and operand types', () {
      final a = Series<double>.fromList('a', [1.0, 2.0]);
      final short = Series<double>.fromList('b', [1.0]);
      check(() => a + short).throws<ArgumentError>();
      check(() => a + 'bad').throws<ArgumentError>();
    });
  });

  group('NumericSeriesExtension comparisons', () {
    test('scalar comparisons propagate null entries into BoolSeries', () {
      final s = Series<int>.fromList('n', [1, null, 5, 10]);
      check((s < 5).toList()).deepEquals([true, null, false, false]);
      check((s <= 5).toList()).deepEquals([true, null, true, false]);
      check((s > 5).toList()).deepEquals([false, null, false, true]);
      check((s >= 5).toList()).deepEquals([false, null, true, true]);
      check(s.equalTo(5).toList()).deepEquals([false, null, true, false]);
      check(s.notEqualTo(5).toList()).deepEquals([true, null, false, true]);
    });

    test('Series-to-Series comparisons and null matching', () {
      final a = Series<double>.fromList('a', [1.0, null, 4.0]);
      final b = Series<double>.fromList('b', [2.0, 2.0, 4.0]);
      check((a < b).toList()).deepEquals([true, null, false]);
      check(a.equalTo(b).toList()).deepEquals([false, null, true]);
      check(a.notEqualTo(b).toList()).deepEquals([true, null, false]);
      check(a.equalTo(null).toList()).deepEquals([false, true, false]);
      check(a.notEqualTo(null).toList()).deepEquals([true, false, true]);
    });

    test(
      'comparisons throw ArgumentError on length mismatch or invalid type',
      () {
        final a = Series<double>.fromList('a', [1.0, 2.0]);
        final short = Series<double>.fromList('b', [1.0]);
        check(() => a < short).throws<ArgumentError>();
        check(() => a > 'bad').throws<ArgumentError>();
      },
    );
  });

  group('NumericSeriesExtension shift, diff, scans, and rank', () {
    test('shift supports positive, negative, zero, and fillValue', () {
      final s = Series<int>.fromList('x', [10, 20, null, 40]);
      check(s.shift(1).toList()).deepEquals([null, 10, 20, null]);
      check(s.shift(-1, fillValue: 0).toList()).deepEquals([20, null, 40, 0]);
      check(s.shift(0).toList()).deepEquals([10, 20, null, 40]);
      check(s.shift(10).toList()).deepEquals([null, null, null, null]);
    });

    test('diff computes lag differences with null propagation', () {
      final s = Series<double>.fromList('p', [10.0, 13.0, null, 20.0, 25.0]);
      check(s.diff().toList()).deepEquals([null, 3.0, null, null, 5.0]);
      check(s.diff(periods: 2).toList())
          .deepEquals([null, null, null, 7.0, null]);
      check(s.diff(periods: -1).toList())
          .deepEquals([-3.0, null, null, -5.0, null]);
    });

    test('cumulativeSum and cumulativeProduct preserve types and nulls', () {
      final ints = Series<int>.fromList('i', [
        2,
        null,
        3,
        4,
      ], type: DataType.int32);
      check(ints.cumulativeSum().toList()).deepEquals([2, null, 5, 9]);
      check(ints.cumulativeProduct().toList()).deepEquals([2, null, 6, 24]);

      final dbls = Series<double>.fromList('d', [1.5, null, 2.0, 3.0]);
      check(dbls.cumulativeSum().toList()).deepEquals([1.5, null, 3.5, 6.5]);
      check(dbls.cumulativeProduct().toList())
          .deepEquals([1.5, null, 3.0, 9.0]);
    });

    test('rank assigns average 1-based ranks and preserves nulls', () {
      final s = Series<double>.fromList('r', [30.0, 10.0, null, 10.0, 20.0]);
      check(s.rank().toList()).deepEquals([4.0, 1.5, null, 1.5, 3.0]);
      check(s.rank(ascending: false).toList())
          .deepEquals([1.0, 3.5, null, 3.5, 2.0]);
    });
  });

  group('BoolSeriesExtension Kleene logic', () {
    test('Kleene AND propagates short-circuit false over null', () {
      final a = BoolSeries.fromList('a', [
        true,
        false,
        null,
        true,
        false,
        null,
      ]);
      final b = BoolSeries.fromList('b', [true, null, false, null, true, null]);
      check((a & b).toList())
          .deepEquals([true, false, false, null, false, null]);
    });

    test('Kleene OR propagates short-circuit true over null', () {
      final a = BoolSeries.fromList('a', [
        true,
        false,
        null,
        false,
        true,
        false,
      ]);
      final b = BoolSeries.fromList('b', [
        false,
        null,
        true,
        false,
        true,
        true,
      ]);
      check((a | b).toList()).deepEquals([true, null, true, false, true, true]);
    });

    test('bitwise NOT and equality preserve nulls', () {
      final a = BoolSeries.fromList('a', [true, false, null]);
      check((~a).toList()).deepEquals([false, true, null]);
      check(a.equalTo(true).toList()).deepEquals([true, false, null]);
      check(a.notEqualTo(true).toList()).deepEquals([false, true, null]);
      check(a.equalTo(null).toList()).deepEquals([false, false, true]);
      check(a.notEqualTo(null).toList()).deepEquals([true, true, false]);

      final b = BoolSeries.fromList('b', [true, true, false]);
      check(a.equalTo(b).toList()).deepEquals([true, false, null]);
      check(a.notEqualTo(b).toList()).deepEquals([false, true, null]);
    });

    test('BoolSeries ops validate lengths and operand types', () {
      final a = BoolSeries.fromList('a', [true, false]);
      final short = BoolSeries.fromList('b', [true]);
      check(() => a & short).throws<ArgumentError>();
      check(() => a | short).throws<ArgumentError>();
      check(() => a.equalTo(short)).throws<ArgumentError>();
      check(() => a.equalTo(123)).throws<ArgumentError>();
    });
  });

  group('StringSeriesExtension operations', () {
    test('case transformations and trim preserve nulls', () {
      final s = StringSeries.fromList('txt', [' Hello ', null, 'Dart']);
      check(s.toLowerCase().toList()).deepEquals([' hello ', null, 'dart']);
      check(s.toUpperCase().toList()).deepEquals([' HELLO ', null, 'DART']);
      check(s.trim().toList()).deepEquals(['Hello', null, 'Dart']);
    });

    test('contains, startsWith, and endsWith propagate nulls', () {
      final s = StringSeries.fromList('txt', ['alpha', null, 'beta']);
      check(s.contains('ph').toList()).deepEquals([true, null, false]);
      check(s.contains(RegExp(r'^b')).toList()).deepEquals([false, null, true]);
      check(s.startsWith('al').toList()).deepEquals([true, null, false]);
      check(s.endsWith('ta').toList()).deepEquals([false, null, true]);
    });

    test('equalTo and notEqualTo handle scalar, Series, and null', () {
      final a = StringSeries.fromList('a', ['eng', null, 'sales']);
      final b = StringSeries.fromList('b', ['eng', 'eng', 'design']);
      final objB = ObjectSeries<String>.fromList('ob', [
        'eng',
        'eng',
        'design',
      ]);

      check(a.equalTo('eng').toList()).deepEquals([true, null, false]);
      check(a.notEqualTo('eng').toList()).deepEquals([false, null, true]);
      check(a.equalTo(b).toList()).deepEquals([true, null, false]);
      check(a.notEqualTo(b).toList()).deepEquals([false, null, true]);
      check(a.equalTo(objB).toList()).deepEquals([true, null, false]);
      check(a.equalTo(null).toList()).deepEquals([false, true, false]);
      check(a.notEqualTo(null).toList()).deepEquals([true, false, true]);
    });

    test(
      'string comparisons throw ArgumentError on mismatch or invalid type',
      () {
        final a = StringSeries.fromList('a', ['x', 'y']);
        final short = StringSeries.fromList('b', ['x']);
        final shortObj = ObjectSeries<String>.fromList('ob', ['x']);
        check(() => a.equalTo(short)).throws<ArgumentError>();
        check(() => a.equalTo(shortObj)).throws<ArgumentError>();
        check(() => a.equalTo(42)).throws<ArgumentError>();
      },
    );
  });
}
