import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('ValidityMask.slice', () {
    test('slices valid and null bits across byte boundaries', () {
      final mask = ValidityMask(24);
      // Set nulls at indices 2, 7, 8, 15, 16, 23
      mask.setNull(2);
      mask.setNull(7);
      mask.setNull(8);
      mask.setNull(15);
      mask.setNull(16);
      mask.setNull(23);

      check(mask.nullCount).equals(6);

      // Slice crossing multiple byte boundaries: indices [5, 20) -> length 15
      // Expected nulls in slice:
      // index 7 (slice index 2)
      // index 8 (slice index 3)
      // index 15 (slice index 10)
      // index 16 (slice index 11)
      final slice = mask.slice(5, 20);
      check(slice.length).equals(15);
      check(slice.nullCount).equals(4);
      check(slice.isNull(0)).isFalse; // orig 5
      check(slice.isNull(1)).isFalse; // orig 6
      check(slice.isNull(2)).isTrue; // orig 7
      check(slice.isNull(3)).isTrue; // orig 8
      check(slice.isNull(4)).isFalse; // orig 9
      check(slice.isNull(10)).isTrue; // orig 15
      check(slice.isNull(11)).isTrue; // orig 16
      check(slice.isNull(14)).isFalse; // orig 19

      // Empty slice
      final emptySlice = mask.slice(10, 10);
      check(emptySlice.length).equals(0);
      check(emptySlice.nullCount).equals(0);

      // Error cases
      check(() => mask.slice(-1, 5)).throws<RangeError>();
      check(() => mask.slice(5, 4)).throws<RangeError>();
      check(() => mask.slice(0, 25)).throws<RangeError>();
    });
  });

  group('TypedSeries zero-allocation filter', () {
    test('preserves unboxed TypedData buffer type and filters correctly', () {
      final originalList = [1.5, 2.5, 3.5, 4.5, 5.5];
      final series = TypedSeries<double>.fromList('f64', originalList);

      check(series.data).isA<Float64List>();
      check(series.type).equals(DataType.float64);
      check(series.hasNulls).isFalse;
      check(series.nullCount).equals(0);

      final filterMask = BoolSeries.fromList('m', [
        true,
        false,
        true,
        false,
        true,
      ]);
      final filtered = series.filter(filterMask);

      check(filtered).isA<TypedSeries<double>>();
      final typedFiltered = filtered as TypedSeries<double>;
      check(typedFiltered.data).isA<Float64List>();
      check(typedFiltered.length).equals(3);
      check(typedFiltered.hasNulls).isFalse;
      check(typedFiltered.nullCount).equals(0);
      check(typedFiltered.toList()).deepEquals([1.5, 3.5, 5.5]);
    });

    test('preserves Int32List and handles null bitmask propagation', () {
      final originalList = <int?>[10, null, 30, null, 50, 60];
      final series = TypedSeries<int>.fromList('i32', originalList);

      check(series.data).isA<Int32List>();
      check(series.hasNulls).isTrue;
      check(series.nullCount).equals(2);

      // Filter keeping indices 0, 1, 2, 4 (three non-nulls, one null)
      final filterMask = BoolSeries.fromList('m', [
        true,
        true,
        true,
        false,
        true,
        false,
      ]);
      final filtered = series.filter(filterMask) as TypedSeries<int>;

      check(filtered.data).isA<Int32List>();
      check(filtered.length).equals(4);
      check(filtered.hasNulls).isTrue;
      check(filtered.nullCount).equals(1);
      check(filtered.toList()).deepEquals([10, null, 30, 50]);
      check(filtered.isNull(1)).isTrue;
      check(filtered.isNull(0)).isFalse;
    });

    test('filters when all rows match or no rows match', () {
      final series = TypedSeries<double>.fromList('values', [1.0, 2.0, 3.0]);

      final allTrue = series.filter(
        BoolSeries.fromList('m', [true, true, true]),
      ) as TypedSeries<double>;
      check(allTrue.length).equals(3);
      check(allTrue.toList()).deepEquals([1.0, 2.0, 3.0]);

      final allFalse = series.filter(
        BoolSeries.fromList('m', [false, false, false]),
      ) as TypedSeries<double>;
      check(allFalse.length).equals(0);
      check(allFalse.toList()).deepEquals([]);
    });

    test('throws ArgumentError on filter mask length mismatch', () {
      final series = TypedSeries<int>.fromList('col', [1, 2, 3]);
      check(() => series.filter(BoolSeries.fromList('m', [true, false])))
          .throws<ArgumentError>();
      check(
        () =>
            series.filter(BoolSeries.fromList('m', [true, false, true, false])),
      ).throws<ArgumentError>();
    });
  });

  group('TypedSeries zero-allocation slice', () {
    test('slices unboxed buffer directly and slices bitmask', () {
      final series = TypedSeries<double>.fromList('floats', [
        10.0,
        20.0,
        null,
        40.0,
        50.0,
        null,
        70.0,
      ]);

      check(series.data).isA<Float64List>();
      check(series.nullCount).equals(2);

      // Slice indices [1, 5) -> [20.0, null, 40.0, 50.0]
      final sliced = series.slice(1, 5) as TypedSeries<double>;
      check(sliced.data).isA<Float64List>();
      check(sliced.length).equals(4);
      check(sliced.nullCount).equals(1);
      check(sliced.isNull(1)).isTrue;
      check(sliced.toList()).deepEquals([20.0, null, 40.0, 50.0]);

      // Slice with no nulls in target range drops mask
      final cleanSlice = series.slice(0, 2) as TypedSeries<double>;
      check(cleanSlice.hasNulls).isFalse;
      check(cleanSlice.nullCount).equals(0);
      check(cleanSlice.toList()).deepEquals([10.0, 20.0]);

      // Clamping bounds
      final clampedSlice = series.slice(-5, 100) as TypedSeries<double>;
      check(clampedSlice.length).equals(series.length);
    });
  });

  group('TypedSeries scalar indexing', () {
    test('getNonNull and getUnchecked scalar access', () {
      final series = TypedSeries<double>.fromList('data', [100.0, null, 300.0]);

      check(series.getNonNull(0)).equals(100.0);
      check(series.getUnchecked(0)).equals(100.0);
      check(series.getUnchecked(2)).equals(300.0);

      // getNonNull throws on null
      check(() => series.getNonNull(1)).throws<StateError>();

      // Non-null series
      final nonNullSeries = TypedSeries<int>.fromList('ids', [10, 20, 30]);
      check(nonNullSeries.hasNulls).isFalse;
      check(nonNullSeries.getNonNull(0)).equals(10);
      check(nonNullSeries.getNonNull(1)).equals(20);
      check(nonNullSeries.getNonNull(2)).equals(30);
      check(nonNullSeries.getUnchecked(1)).equals(20);
    });

    test('Series.getNonNull on generic series', () {
      final strSeries = Series<String>.fromList('names', [
        'Alice',
        null,
        'Bob',
      ]);
      check(strSeries.hasNulls).isTrue;
      check(strSeries.getNonNull(0)).equals('Alice');
      check(strSeries.getNonNull(2)).equals('Bob');
      check(() => strSeries.getNonNull(1)).throws<StateError>();
    });
  });

  group('Series tabular transformations', () {
    test('dropNulls filters out null entries', () {
      final s = Series<int>.fromList('x', [1, null, 2, null, 3]);
      final clean = s.dropNulls();
      check(clean.toList()).deepEquals([1, 2, 3]);
      check(clean.hasNulls).isFalse;

      final noNulls = Series<int>.fromList('y', [1, 2, 3]);
      check(noNulls.dropNulls().toList()).deepEquals([1, 2, 3]);
    });

    test('fillNull replaces null entries', () {
      final s = Series<int>.fromList('x', [1, null, 2, null, 3]);
      final filled = s.fillNull(0);
      check(filled.toList()).deepEquals([1, 0, 2, 0, 3]);

      final noNulls = Series<int>.fromList('y', [1, 2, 3]);
      check(identical(noNulls.fillNull(99), noNulls)).isTrue;
    });

    test('map transforms non-null elements preserving null positions', () {
      final s = Series<int>.fromList('x', [1, null, 3]);
      final mapped = s.map((v) => 'num_$v', name: 'strings');
      check(mapped.name).equals('strings');
      check(mapped.toList()).deepEquals(['num_1', null, 'num_3']);
    });

    test('unique returns distinct elements preserving order of appearance', () {
      final s = Series<int>.fromList('x', [3, null, 1, 3, null, 2, 1]);
      final u = s.unique();
      check(u.toList()).deepEquals([3, null, 1, 2]);

      final allUnique = Series<String>.fromList('words', ['a', 'b', 'c']);
      check(allUnique.unique().toList()).deepEquals(['a', 'b', 'c']);

      final nanSeries = Series<double>.fromList('floats', [
        1.0,
        double.nan,
        2.0,
        double.nan,
        -0.0,
        0.0,
      ]);
      final uNan = nanSeries.unique();
      check(uNan.length).equals(4);
      check(uNan[0]).equals(1.0);
      check(uNan[1]!.isNaN).isTrue;
      check(uNan[2]).equals(2.0);
      check(uNan[3]).equals(0.0);
    });

    test('valueCounts aggregates and sorts descending', () {
      final s = Series<String>.fromList('cat', [
        'apple',
        'banana',
        'apple',
        'orange',
        'apple',
        'banana',
      ]);
      final counts = s.valueCounts();
      check(counts.columnNames).deepEquals(['cat', 'count']);
      check(counts.rowCount).equals(3);
      check(counts['cat'].toList()).deepEquals(['apple', 'banana', 'orange']);
      check(counts['count'].toList()).deepEquals([3, 2, 1]);

      final nanSeries = Series<double>.fromList('f', [
        double.nan,
        1.0,
        double.nan,
        -0.0,
        0.0,
        double.nan,
      ]);
      final nanCounts = nanSeries.valueCounts();
      check(nanCounts.rowCount).equals(3);
      check(nanCounts['count'].toList()).deepEquals([3, 2, 1]);
    });

    test('validates mask length, isNull bounds, and NaN in min/max', () {
      check(
        () => TypedSeries<double>(
          name: 'x',
          data: [1.0, 2.0],
          type: DataType.float64,
          mask: ValidityMask(3),
        ),
      ).throws<ArgumentError>();

      final s = Series<double>.fromList('f', [1.0, 2.0]);
      check(() => s.isNull(-1)).throws<RangeError>();
      check(() => s.isNull(2)).throws<RangeError>();

      final sNan = Series<double>.fromList('nan', [2.0, double.nan, 1.0]);
      check(sNan.min!.isNaN).isTrue;
      check(sNan.max!.isNaN).isTrue;
    });

    test(
      'TypedSeries.fromList auto-promotes 64-bit integers to DataType.int64',
      () {
        final s64 = TypedSeries<int>.fromList('big', [
          1,
          5000000000,
          -5000000000,
        ]);
        check(s64.type).equals(DataType.int64);
        check(s64.toList()).deepEquals([1, 5000000000, -5000000000]);

        final s32 = TypedSeries<int>.fromList('small', [1, 100, -100]);
        check(s32.type).equals(DataType.int32);
      },
    );

    test('Series equality, hashCode, mixed num, and mask/filter errors', () {
      final mixedNum = Series<num>.fromList('mixed', [1, 2.5, 3]);
      check(mixedNum.type).equals(DataType.float64);
      check(mixedNum.toList()).deepEquals([1.0, 2.5, 3.0]);

      final s1 = Series<int>.fromList('a', [1, null, 3]);
      final s2 = Series<int>.fromList('a', [1, null, 3]);
      final sDiffName = Series<int>.fromList('b', [1, null, 3]);
      final sDiffVal = Series<int>.fromList('a', [1, 2, 3]);
      final sDiffLen = Series<int>.fromList('a', [1, null]);

      check(s1 == s2).isTrue;
      check(s1.hashCode).equals(s2.hashCode);
      check(s1 == sDiffName).isFalse;
      check(s1 == sDiffVal).isFalse;
      check(s1 == sDiffLen).isFalse;

      final sNan1 = Series<double>.fromList('nan', [double.nan, 1.0]);
      final sNan2 = Series<double>.fromList('nan', [double.nan, 1.0]);
      check(sNan1 == sNan2).isTrue;
      check(sNan1.hashCode).equals(sNan2.hashCode);

      final sZero1 = Series<double>.fromList('zero', [0.0, 1.0]);
      final sZero2 = Series<double>.fromList('zero', [-0.0, 1.0]);
      check(sZero1 == sZero2).isTrue;
      check(sZero1.hashCode).equals(sZero2.hashCode);

      check(() => BoolSeries(name: 'b', data: [true], mask: ValidityMask(2)))
          .throws<ArgumentError>();
      check(
        () => ObjectSeries<String>(
          name: 'o',
          data: ['a'],
          type: DataType.string,
          mask: ValidityMask(2),
        ),
      ).throws<ArgumentError>();

      final bSeries = BoolSeries.fromList('b', [true, null, false]);
      check(() => bSeries.filter(BoolSeries.fromList('m', [true])))
          .throws<ArgumentError>();
      check(bSeries.slice(0, 2).toList()).deepEquals(<bool?>[true, null]);
      check(bSeries.rename('b2').name).equals('b2');
      check(bSeries.sort(nullsLast: false).toList())
          .deepEquals(<bool?>[null, false, true]);

      final oSeries = ObjectSeries<String>.fromList('o', ['b', null, 'a']);
      check(() => oSeries.filter(BoolSeries.fromList('m', [true])))
          .throws<ArgumentError>();

      // map without explicit name, TypedSeries.sort with two nulls, ObjectSeries.sort with non-Comparable objects
      final mapped = s1.map((v) => v * 10);
      check(mapped.name).equals('a');
      check(mapped.toList()).deepEquals([10, null, 30]);

      final twoNulls = Series<int>.fromList('n', [null, 2, null, 1]);
      check(twoNulls.sort().toList()).deepEquals([1, 2, null, null]);

      final nonCompSeries = ObjectSeries<Object?>.fromList('obj', [
        Object(),
        null,
        Object(),
      ]);
      check(nonCompSeries.mask).isNotNull();
      check(nonCompSeries.sort().length).equals(3);
    });
    test('sort orders double.nan after +Infinity and respects nullsLast', () {
      final s = Series<double?>.fromList('v', [
        double.nan,
        2.0,
        double.infinity,
        -double.infinity,
        1.0,
        null,
      ]);

      final asc = s.sort(ascending: true, nullsLast: true);
      check(asc[0]).equals(-double.infinity);
      check(asc[1]).equals(1.0);
      check(asc[2]).equals(2.0);
      check(asc[3]).equals(double.infinity);
      check(asc[4]!.isNaN).isTrue;
      check(asc[5]).isNull;

      final desc = s.sort(ascending: false, nullsLast: true);
      check(desc[0]!.isNaN).isTrue;
      check(desc[1]).equals(double.infinity);
      check(desc[2]).equals(2.0);
      check(desc[3]).equals(1.0);
      check(desc[4]).equals(-double.infinity);
      check(desc[5]).isNull;
    });

    test('Series equality handles NaN correctly', () {
      final s1 = Series<double?>.fromList('s', [1.0, double.nan, null, 2.0]);
      final s2 = Series<double?>.fromList('s', [1.0, double.nan, null, 2.0]);
      check(s1 == s2).isTrue;
      check(s1 == s1.slice(0, 4)).isTrue;
    });

    test(
      'TypedSeries.slice handles start >= length without throwing RangeError',
      () {
        final s = Series<int>.fromList('s', [1, 2, 3, 4, 5]);
        final sliced = s.slice(10, 12);
        check(sliced.length).equals(0);

        final sliced2 = s.slice(3, 1);
        check(sliced2.length).equals(0);
      },
    );

    test(
      'Series permute and concat across TypedSeries, BoolSeries, ObjectSeries',
      () {
        // TypedSeries permute
        final iSeries = TypedSeries<int>.fromList('i', [10, null, 30, 40]);
        final iPerm = iSeries.permute([2, 0, 1]) as TypedSeries<int>;
        check(iPerm.length).equals(3);
        check(iPerm.toList()).deepEquals([30, 10, null]);
        check(iPerm.data).isA<Int32List>();

        // TypedSeries concat
        final iConcat = iSeries.concat(
          TypedSeries<int>.fromList('i', [50, null]),
        );
        check(iConcat.length).equals(6);
        check(iConcat.toList()).deepEquals([10, null, 30, 40, 50, null]);
        check((iConcat as TypedSeries<int>).data).isA<Int32List>();

        // BoolSeries permute & concat
        final bSeries = BoolSeries.fromList('b', [true, false, null, true]);
        final bPerm = bSeries.permute([3, 1, 2]) as BoolSeries;
        check(bPerm.length).equals(3);
        check(bPerm.toList()).deepEquals(<bool?>[true, false, null]);

        final bConcat = bSeries.concat(BoolSeries.fromList('b', [false, true]));
        check(bConcat.length).equals(6);
        check(bConcat.toList())
            .deepEquals(<bool?>[true, false, null, true, false, true]);

        // ObjectSeries permute & concat
        final oSeries = ObjectSeries<String>.fromList('o', ['a', null, 'c']);
        final oPerm = oSeries.permute([2, 0, 1]) as ObjectSeries<String>;
        check(oPerm.length).equals(3);
        check(oPerm.toList()).deepEquals(['c', 'a', null]);

        final oConcat = oSeries.concat(
          ObjectSeries<String>.fromList('o', ['d', null]),
        );
        check(oConcat.length).equals(5);
        check(oConcat.toList()).deepEquals(['a', null, 'c', 'd', null]);

        // Mismatched type concat falls back gracefully to ObjectSeries
        final mixed = iSeries.concat(bSeries);
        check(mixed).isA<ObjectSeries<Object?>>();
        check(mixed.length).equals(8);
        check(mixed.toList())
            .deepEquals(<Object?>[10, null, 30, 40, true, false, null, true]);
      },
    );
  });

  group('Series.fromList explicit type and coercion', () {
    test('coerces ints to double when type is float64', () {
      final s = Series.fromList('x', [1, 2.5], type: DataType.float64);
      check(s).isA<TypedSeries<double>>();
      check(s.toList()).deepEquals([1.0, 2.5]);
    });

    test('supports NullableDataType without falling back to ObjectSeries', () {
      final s1 = Series.fromList('x', [
        1,
        null,
        2,
      ], type: DataType.int32.nullable);
      check(s1).isA<TypedSeries<int>>();
      check(s1.toList()).deepEquals([1, null, 2]);

      final s2 = Series<int?>.fromList('x', [
        1,
        2,
      ], type: DataType.int32.nullable);
      check(s2).isA<TypedSeries<int>>();
      check(s2.toList()).deepEquals([1, 2]);

      final s3 = Series<double?>.fromList('y', [
        1,
        null,
        2.5,
      ], type: DataType.float64.nullable);
      check(s3).isA<TypedSeries<double>>();
      check(s3.toList()).deepEquals([1.0, null, 2.5]);
    });

    test('coerces values for string and boolean series', () {
      final sStr = Series.fromList('s', [123, 'abc'], type: DataType.string);
      check(sStr).isA<StringSeries>();
      check(sStr.toList()).deepEquals(['123', 'abc']);

      final sBool = Series.fromList('b', [true, false], type: DataType.boolean);
      check(sBool).isA<BoolSeries>();
      check(sBool.toList()).deepEquals([true, false]);
    });
  });

  group('Series fillNull unboxed and zero-copy', () {
    test('TypedSeries.fillNull replaces nulls and preserves buffer type', () {
      final s = TypedSeries<double>.fromList('x', [1.0, null, 3.0]);
      check(s.hasNulls).isTrue;
      final filled = s.fillNull(0.0);
      check(filled).isA<TypedSeries<double>>();
      check(filled.hasNulls).isFalse;
      check(filled.data).isA<Float64List>();
      check(filled.toList()).deepEquals([1.0, 0.0, 3.0]);

      // Returns same instance if no nulls
      check(identical(filled.fillNull(42.0), filled)).isTrue;
    });

    test('BoolSeries.fillNull replaces nulls', () {
      final s = BoolSeries.fromList('b', [true, null, false]);
      check(s.hasNulls).isTrue;
      final filled = s.fillNull(false);
      check(filled.hasNulls).isFalse;
      check(filled.toList()).deepEquals([true, false, false]);
      check(identical(filled.fillNull(true), filled)).isTrue;
    });

    test('ObjectSeries.fillNull replaces nulls', () {
      final s = ObjectSeries<DateTime?>.fromList('d', [
        DateTime(2020),
        null,
        DateTime(2022),
      ]);
      check(s.hasNulls).isTrue;
      final fallback = DateTime(2000);
      final filled = s.fillNull(fallback);
      check(filled.hasNulls).isFalse;
      check(filled.toList())
          .deepEquals([DateTime(2020), fallback, DateTime(2022)]);
      check(identical(filled.fillNull(fallback), filled)).isTrue;
    });

    test('StringSeries.fillNull replaces nulls without decoding strings', () {
      final s = StringSeries.fromList('str', ['hello', null, 'world']);
      check(s.hasNulls).isTrue;
      final filled = s.fillNull('N/A');
      check(filled.hasNulls).isFalse;
      check(filled.toList()).deepEquals(['hello', 'N/A', 'world']);
      check(identical(filled.fillNull('xyz'), filled)).isTrue;
    });
  });

  group('Series.toString implementation', () {
    test('formats toString consistently across all Series types', () {
      final tSeries = TypedSeries<int>.fromList('nums', [1, null, 3]);
      check(tSeries.toString())
          .equals('Series<int>(nums, length: 3, nulls: 1)');

      final bSeries = BoolSeries.fromList('flags', [true, false]);
      check(bSeries.toString())
          .equals('Series<bool>(flags, length: 2, nulls: 0)');

      final oSeries = ObjectSeries<Object?>.fromList('pats', [RegExp('a')]);
      check(oSeries.toString())
          .equals('Series<Object?>(pats, length: 1, nulls: 0)');

      final sSeries = StringSeries.fromList('words', ['hi', null]);
      check(sSeries.toString())
          .equals('Series<String>(words, length: 2, nulls: 1)');
    });
  });

  group('Series.concat fallback delegation', () {
    test('BoolSeries concats with TypedSeries using promoted fallback', () {
      final bSeries = BoolSeries.fromList('a', [true, false]);
      final iSeries = TypedSeries<int>.fromList('b', [10, 20]);
      final concat = bSeries.concat(iSeries);
      check(concat.length).equals(4);
      check(concat.toList()).deepEquals(<Object?>[true, false, 10, 20]);
    });

    test('StringSeries concats with BoolSeries using promoted fallback', () {
      final sSeries = StringSeries.fromList('s', ['abc']);
      final bSeries = BoolSeries.fromList('b', [true]);
      final concat = sSeries.concat(bSeries);
      check(concat.length).equals(2);
      check(concat.toList()).deepEquals(<Object?>['abc', true]);
    });
  });

  group('Series statistical methods', () {
    test('TypedSeries stats with complete data', () {
      final s = TypedSeries<double>.fromList('x', [1.0, 2.0, 3.0, 4.0, 5.0]);
      check(s.count).equals(5);
      check(s.min).equals(1.0);
      check(s.max).equals(5.0);
      check(s.sum).equals(15.0);
      check(s.mean).equals(3.0);
      check(s.variance()!)
          .isCloseTo(2.5, 1e-12); // sample var: sum((x-3)^2)/4 = 10/4 = 2.5
      check(s.variance(population: true)!)
          .isCloseTo(2.0, 1e-12); // pop var: 10/5 = 2.0
      check(s.standardDeviation()!).isCloseTo(1.5811388300841898, 1e-12);
      check(s.median).equals(3.0);
      check(s.quantile(0.0)).equals(1.0);
      check(s.quantile(0.5)).equals(3.0);
      check(s.quantile(1.0)).equals(5.0);
      check(s.quantile(0.25)).equals(2.0);
    });

    test('TypedSeries stats with nulls, NaN, and single element', () {
      final withNulls = TypedSeries<double>.fromList('x', [
        10.0,
        null,
        20.0,
        30.0,
      ]);
      check(withNulls.count).equals(3);
      check(withNulls.min).equals(10.0);
      check(withNulls.max).equals(30.0);
      check(withNulls.mean).equals(20.0);
      check(withNulls.variance()!).isCloseTo(100.0, 1e-12);
      check(withNulls.standardDeviation()!).isCloseTo(10.0, 1e-12);
      check(withNulls.median).equals(20.0);

      final withNaN = TypedSeries<double>.fromList('x', [1.0, double.nan, 3.0]);
      check(withNaN.variance()!.isNaN).isTrue;
      check(withNaN.standardDeviation()!.isNaN).isTrue;
      check(withNaN.median!.isNaN).isTrue;
      check(withNaN.quantile(0.5)!.isNaN).isTrue;

      final single = TypedSeries<double>.fromList('x', [42.0]);
      check(single.count).equals(1);
      check(single.variance()).isNull; // sample variance requires n >= 2
      check(single.variance(population: true)).equals(0.0);
      check(single.standardDeviation()).isNull;
      check(single.standardDeviation(population: true)).equals(0.0);
      check(single.median).equals(42.0);

      final empty = TypedSeries<double>.fromList('x', []);
      check(empty.count).equals(0);
      check(empty.min).isNull;
      check(empty.max).isNull;
      check(empty.variance()).isNull;
      check(empty.standardDeviation()).isNull;
      check(empty.median).isNull;
      check(empty.quantile(0.5)).isNull;

      check(() => withNulls.quantile(-0.1)).throws<RangeError>();
      check(() => withNulls.quantile(1.1)).throws<RangeError>();
    });

    test('BoolSeries min, max, count, and statistical nulls', () {
      final sMixed = BoolSeries.fromList('b', [true, false]);
      check(sMixed.count).equals(2);
      check(sMixed.min).equals(false);
      check(sMixed.max).equals(true);
      check(sMixed.variance()).isNull;
      check(sMixed.standardDeviation()).isNull;
      check(sMixed.median).isNull;
      check(sMixed.quantile(0.5)).isNull;

      final sAllTrue = BoolSeries.fromList('b', [true, true]);
      check(sAllTrue.min).equals(true);
      check(sAllTrue.max).equals(true);

      final sAllFalse = BoolSeries.fromList('b', [false, false]);
      check(sAllFalse.min).equals(false);
      check(sAllFalse.max).equals(false);

      final sWithNull = BoolSeries.fromList('b', [true, null]);
      check(sWithNull.count).equals(1);
      check(sWithNull.min).equals(true);
      check(sWithNull.max).equals(true);

      final sAllNull = BoolSeries.fromList('b', [null, null]);
      check(sAllNull.count).equals(0);
      check(sAllNull.min).isNull;
      check(sAllNull.max).isNull;
    });

    test('ObjectSeries min, max, and stats', () {
      final sStr = Series<String>.fromList('s', ['banana', 'apple', 'cherry']);
      check(sStr.count).equals(3);
      check(sStr.min).equals('apple');
      check(sStr.max).equals('cherry');
      check(sStr.variance()).isNull;

      final sNum = Series<Object?>.fromList('n', [10, 20, 30]);
      check(sNum.count).equals(3);
      check(sNum.min).equals(10);
      check(sNum.max).equals(30);
      check(sNum.sum).equals(60);
      check(sNum.mean).equals(20.0);
      check(sNum.variance()!).isCloseTo(100.0, 1e-12);
      check(sNum.standardDeviation()!).isCloseTo(10.0, 1e-12);
      check(sNum.median).equals(20.0);
      check(sNum.quantile(0.5)).equals(20.0);

      final sArrow = StringSeries.fromList('a', ['x', 'y']);
      check(sArrow.variance()).isNull;
      check(sArrow.standardDeviation()).isNull;
      check(sArrow.median).isNull;
      check(sArrow.quantile(0.5)).isNull;
    });

    test('fillNull and ObjectSeries numeric/sort edge cases', () {
      final sNoNull = Series<int>.fromList('i', [1, 2, 3]);
      check(identical(sNoNull.fillNull(0), sNoNull)).isTrue;
      final sWithNull = Series<int?>.fromList('i', [1, null, 3]);
      check(sWithNull.fillNull(9).toList()).deepEquals([1, 9, 3]);

      final objNum = ObjectSeries<Object?>(
        name: 'n',
        data: [10, 20, null, 40, 50],
        type: DataType.object,
        mask: ValidityMask(5)..setNull(2),
      );
      check(objNum.sum).equals(120);
      check(objNum.mean).equals(30.0);
      check(objNum.variance()!).isCloseTo(333.3333333333333, 1e-9);
      check(objNum.variance(population: true)!).isCloseTo(250.0, 1e-9);
      check(objNum.standardDeviation()!).isCloseTo(math.sqrt(1000 / 3), 1e-9);
      check(objNum.median).equals(30.0);
      check(objNum.quantile(1.0)).equals(50.0);
      check(() => objNum.quantile(-0.1)).throws<RangeError>();
      check(() => objNum.quantile(double.nan)).throws<RangeError>();

      final objNan = ObjectSeries<Object?>(
        name: 'nan',
        data: [1.0, double.nan],
        type: DataType.object,
      );
      check(objNan.variance()!).isNaN;
      check(objNan.quantile(0.5)!).isNaN;

      final objEmpty = ObjectSeries<Object?>(
        name: 'empty',
        data: [null, null],
        type: DataType.object,
        mask: ValidityMask(2)
          ..setNull(0)
          ..setNull(1),
      );
      check(objEmpty.sum).isNull;
      check(objEmpty.mean).isNull;
      check(objEmpty.variance()).isNull;
      check(objEmpty.standardDeviation()).isNull;
      check(objEmpty.quantile(0.5)).isNull;

      final objNonNum = ObjectSeries<Object?>(
        name: 's',
        data: ['a', 'b'],
        type: DataType.object,
      );
      check(objNonNum.sum).isNull;
      check(objNonNum.variance()).isNull;
      check(objNonNum.quantile(0.5)).isNull;

      final objSort = ObjectSeries<Object?>(
        name: 'sort',
        data: [null, 2.0, double.nan, 1.0],
        type: DataType.object,
        mask: ValidityMask(4)..setNull(0),
      );
      final sortedFirst = objSort.sort(nullsLast: false);
      check(sortedFirst.isNull(0)).isTrue;
      check(sortedFirst[1]).equals(1.0);
      check(sortedFirst[2]).equals(2.0);
      check((sortedFirst[3] as double).isNaN).isTrue;
    });

    test('fromList preserves typed StringSeries and BoolSeries when empty or all-null', () {
      final emptyStr = Series<String>.fromList('s', []);
      check(emptyStr).isA<StringSeries>();
      check(emptyStr.length).equals(0);

      final allNullStr = Series<String?>.fromList('s', [null, null]);
      check(allNullStr).isA<StringSeries>();
      check(allNullStr.nullCount).equals(2);

      final emptyBool = Series<bool>.fromList('b', []);
      check(emptyBool).isA<BoolSeries>();
      check(emptyBool.length).equals(0);

      final allNullBool = Series<bool?>.fromList('b', [null]);
      check(allNullBool).isA<BoolSeries>();
      check(allNullBool.nullCount).equals(1);
    });

    test('hashCode and == agree on 0, 0.0, -0.0, and NaN in ObjectSeries', () {
      final sInt = ObjectSeries<Object?>(
        name: 'n',
        data: [0, 1],
        type: DataType.object,
      );
      final sDbl = ObjectSeries<Object?>(
        name: 'n',
        data: [-0.0, 1.0],
        type: DataType.object,
      );
      check(sInt == sDbl).isTrue;
      check(sInt.hashCode).equals(sDbl.hashCode);
    });

    test('valueCounts disambiguates when series name is "count"', () {
      final counts = Series<String>.fromList('count', [
        'a',
        'a',
        'b',
      ]).valueCounts();
      check(counts.columnNames).deepEquals(['count', 'count_1']);
      check(counts['count'].toList()).deepEquals(['a', 'b']);
      check(counts['count_1'].toList()).deepEquals([2, 1]);
    });

    test('TypedSeries handles huge finite mean/variance and O(N) quantile', () {
      final huge = TypedSeries<double>.fromList('x', [1e308, 1e308]);
      check(huge.mean!).isCloseTo(1e308, 1e294);
      check(huge.variance()).equals(0.0);

      final unsorted = TypedSeries<int>.fromList('q', [50, 10, 40, 20, 30]);
      check(unsorted.quantile(0.25)).equals(20.0);
      check(unsorted.median).equals(30.0);
      check(unsorted.quantile(0.75)).equals(40.0);
    });

    test('ObjectSeries min/max/sort handle NaN and mixed types safely', () {
      final objNaN = ObjectSeries<Object?>(
        name: 'm',
        data: [2.0, double.nan, 1.0],
        type: DataType.object,
      );
      check((objNaN.min as num).isNaN).isTrue;
      check((objNaN.max as num).isNaN).isTrue;

      final objMixed = ObjectSeries<Object?>(
        name: 'm',
        data: [1, 'a', true],
        type: DataType.object,
      );
      check(objMixed.min).isNull;
      check(objMixed.max).isNull;
      final sorted = objMixed.sort();
      check(sorted.length).equals(3);

      final numObj = ObjectSeries<num>.fromList('n', [3, 1.5, 2]);
      check(numObj.min).equals(1.5);
      check(numObj.max).equals(3);
      check(numObj.tryFillNull(0)).identicalTo(numObj);

      final nullableObj = ObjectSeries<Object?>(
        name: 'o',
        data: [1, null, 3],
        type: DataType.numeric,
        mask: ValidityMask(3)..setNull(1),
      );
      check(nullableObj.tryFillNull(2.0)!.toList()).deepEquals([1, 2.0, 3]);
      check(nullableObj.concat(StringSeries.fromList('s', ['x'])).toList())
          .deepEquals([1, null, 3, 'x']);

      final unmaskedNullObj = ObjectSeries<Object?>(
        name: 'u',
        data: [1, null, 3],
        type: DataType.object,
      );
      check(unmaskedNullObj.sort(nullsLast: false).toList())
          .deepEquals([null, 1, 3]);
      check(unmaskedNullObj.sort(nullsLast: true).toList())
          .deepEquals([1, 3, null]);

      // BoolSeries, TypedSeries<double>, and ObjectSeries fill/sort/permute edge cases
      final bNull = BoolSeries.fromList('b', [true, null, false]);
      check(bNull.tryFillNull('not_bool')).isNull;
      check(bNull.tryFillNull(false)!.toList())
          .deepEquals([true, false, false]);

      final dNull = TypedSeries<double>.fromList('d', [
        2.0,
        null,
        double.nan,
        1.0,
      ]);
      check(dNull.permute([1, 3]).toList()).deepEquals(<double?>[null, 1.0]);
      final dSortedFirst = dNull.sort(nullsLast: false);
      check(dSortedFirst[0]).isNull;
      final dObj = ObjectSeries<double>.fromList('od', [1.0, null, 2.0]);
      check(dObj.tryFillNull(5)!.toList()).deepEquals([1.0, 5.0, 2.0]);
      final oMask = ObjectSeries<Object?>(
        name: 'om',
        data: ['a', '', 'b'],
        type: DataType.object,
        mask: ValidityMask(3)..setNull(1),
      );
      check(oMask.permute([1, 2]).toList()).deepEquals(<Object?>[null, 'b']);

      check(Series<int>.fromList('ci', <Object?>['1', '2']).toList())
          .deepEquals([1, 2]);
      check(Series<double>.fromList('cf', <Object?>['1.5', '2.5']).toList())
          .deepEquals([1.5, 2.5]);

      final numIntSeries = TypedSeries<num>.fromList('ni', [1, 2, 3]);
      check(numIntSeries.type).equals(DataType.int32);
      check(numIntSeries.toList()).deepEquals([1, 2, 3]);

      final boolFiltered = BoolSeries.fromList('bf', [
        true,
        null,
        false,
      ]).filter(BoolSeries.fromList('m', [false, true, true]));
      check(boolFiltered.toList()).deepEquals([null, false]);

      final objFiltered = ObjectSeries<String>.fromList('of', [
        'a',
        null,
        'b',
      ]).filter(BoolSeries.fromList('m', [false, true, true]));
      check(objFiltered.toList()).deepEquals([null, 'b']);

      final unmaskedMultiNull = ObjectSeries<Object?>(
        name: 'um',
        data: [null, 2, null, 1],
        type: DataType.object,
      );
      check(unmaskedMultiNull.sort(nullsLast: false).toList())
          .deepEquals([null, null, 1, 2]);
      check(unmaskedMultiNull.sort(ascending: false, nullsLast: true).toList())
          .deepEquals([2, 1, null, null]);
    });

    test('ObjectSeries slice, rename, and mixed Comparable min/max', () {
      final obj = ObjectSeries<String>(
        name: 'words',
        data: ['a', '', 'c', 'b'],
        type: DataType.string,
        mask: ValidityMask(4)..setNull(1),
      );
      final sliced = obj.slice(1, 4);
      check(sliced.toList()).deepEquals([null, 'c', 'b']);
      check(sliced.rename('sliced').name).equals('sliced');

      final noNullSlice = obj.slice(2, 4);
      check(noNullSlice.hasNulls).isFalse;
      check(noNullSlice.toList()).deepEquals(['c', 'b']);

      final lateNan = ObjectSeries<Object?>(
        name: 'n',
        data: [1.0, double.nan],
        type: DataType.object,
      );
      check((lateNan.min as double).isNaN).isTrue;
      check((lateNan.max as double).isNaN).isTrue;

      final decreasing = ObjectSeries<String>(
        name: 'd',
        data: ['c', 'a', 'b'],
        type: DataType.string,
      );
      check(decreasing.min).equals('a');
      check(decreasing.max).equals('c');
    });

    test('Series.fromList supports explicit and inferred DateTime and Duration casting', () {
      final dt0 = DateTime.utc(2026, 1, 1);
      final dt1 = DateTime.utc(2026, 2, 1);
      final explicitDt = Series<DateTime>.fromList('dt', <Object?>[
        dt0.toIso8601String(),
        null,
        dt1,
      ], type: DataType.dateTime);
      check(explicitDt).isA<DateTimeSeries>();
      check(explicitDt.toList()).deepEquals([dt0, null, dt1]);

      final inferredDt = Series<DateTime>.fromList('dt2', <Object?>[
        dt0,
        dt1.toIso8601String(),
      ]);
      check(inferredDt).isA<DateTimeSeries>();
      check(inferredDt.toList()).deepEquals([dt0, dt1]);

      final dtByValue = Series<Object?>.fromList('dt3', <Object?>[dt0, dt1]);
      check(dtByValue).isA<DateTimeSeries>();

      const d0 = Duration(seconds: 5);
      const d1 = Duration(seconds: 10);
      final explicitDur = Series<Duration>.fromList('dur', <Object?>[
        d0,
        null,
        d1.inMicroseconds,
      ], type: DataType.duration);
      check(explicitDur).isA<DurationSeries>();
      check(explicitDur.toList()).deepEquals([d0, null, d1]);

      final inferredDur = Series<Duration>.fromList('dur2', <Object?>[
        d0,
        d1.inMicroseconds,
      ]);
      check(inferredDur).isA<DurationSeries>();
      check(inferredDur.toList()).deepEquals([d0, d1]);

      final durByValue = Series<Object?>.fromList('dur3', <Object?>[d0, d1]);
      check(durByValue).isA<DurationSeries>();
    });
  });
}
