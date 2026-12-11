import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('RollingSeries', () {
    test('validates window size and minPeriods range', () {
      final s = Series<double>.fromList('x', [1.0, 2.0, 3.0]);
      check(() => s.rolling(0)).throws<ArgumentError>();
      check(() => s.rolling(-2)).throws<ArgumentError>();
      check(() => s.rolling(3, minPeriods: 0)).throws<RangeError>();
      check(() => s.rolling(3, minPeriods: 4)).throws<RangeError>();
    });

    test('computes rolling sum and mean with minPeriods', () {
      final s = Series<int>.fromList('v', [1, 2, 3, 4, 5]);
      final sumDefault = s.rolling(3).sum();
      check(sumDefault.name).equals('v');
      check(sumDefault.toList()).deepEquals([1.0, 3.0, 6.0, 9.0, 12.0]);

      final meanMin3 = s.rolling(3, minPeriods: 3).mean();
      check(meanMin3.toList()).deepEquals([null, null, 2.0, 3.0, 4.0]);
    });

    test('rolling sum and mean handle nulls, NaN, and Infinity', () {
      final withNulls = Series<double>.fromList('x', [1.0, null, 3.0, 5.0]);
      check(withNulls.rolling(2, minPeriods: 1).sum().toList())
          .deepEquals([1.0, 1.0, 3.0, 8.0]);
      check(withNulls.rolling(2, minPeriods: 2).mean().toList())
          .deepEquals([null, null, null, 4.0]);

      final withNan = Series<double>.fromList('n', [
        1.0,
        double.nan,
        2.0,
        4.0,
        double.infinity,
        double.negativeInfinity,
      ]);
      final rolledMean = withNan.rolling(2).mean();
      check(rolledMean[0]).equals(1.0);
      check(rolledMean[1]!).isNaN;
      check(rolledMean[2]!).isNaN;
      check(rolledMean[3]).equals(3.0);
      check(rolledMean[4]).equals(double.infinity);
      check(rolledMean[5]!).isNaN;
    });

    test('rolling min and max handle sliding windows and nulls', () {
      final s = Series<double>.fromList('m', [5.0, 2.0, 8.0, 1.0, null, 4.0]);
      check(s.rolling(3).min().toList())
          .deepEquals([5.0, 2.0, 2.0, 1.0, 1.0, 1.0]);
      check(s.rolling(3).max().toList())
          .deepEquals([5.0, 5.0, 8.0, 8.0, 8.0, 4.0]);

      final withNan = Series<double>.fromList('n', [2.0, double.nan, 3.0, 4.0]);
      final rolledMin = withNan.rolling(2).min();
      check(rolledMin[0]).equals(2.0);
      check(rolledMin[1]!).isNaN;
      check(rolledMin[2]!).isNaN;
      check(rolledMin[3]).equals(3.0);
    });

    test('rolling variance and std match sample and population formulas', () {
      final s = Series<double>.fromList('v', [2.0, 4.0, 4.0, 4.0, 5.0, 5.0]);
      final sampleVar = s.rolling(3, minPeriods: 1).variance();
      check(sampleVar[0]).isNull;
      check(sampleVar[1]).isNotNull().isCloseTo(2.0, 1e-12);
      check(sampleVar[2]).isNotNull().isCloseTo(4.0 / 3.0, 1e-12);

      final popStd = s
          .rolling(3, minPeriods: 1)
          .standardDeviation(population: true);
      check(popStd[0]).equals(0.0);
      check(popStd[1]).equals(1.0);
      check(popStd[3]).equals(0.0);
    });

    test('rolling handles large-offset variance and overflow gracefully', () {
      final shifted = Series<double>.fromList('s', [1e9 + 1, 1e9 + 2, 1e9 + 3]);
      final v = shifted.rolling(3, minPeriods: 2).variance();
      check(v[1]).isNotNull().isCloseTo(0.5, 1e-9);
      check(v[2]).isNotNull().isCloseTo(1.0, 1e-9);

      final huge = Series<double>.fromList('h', [1e308, 1e308]);
      check(huge.rolling(2).mean()[1]).isNotNull().isCloseTo(1e308, 1e295);

      final hugeVar = Series<double>.fromList('hv', [
        1e154,
        -1e154,
        1e154,
        -1e154,
      ]);
      final hv = hugeVar.rolling(4).variance();
      check(hv[3]!).isCloseTo(4.0 / 3.0 * 1e308, 1e295);
      check(hugeVar.expanding().variance()[3]!)
          .isCloseTo(4.0 / 3.0 * 1e308, 1e295);

      final infSeries = Series<double>.fromList('inf', [
        double.infinity,
        double.negativeInfinity,
        1.0,
        2.0,
      ]);
      check(infSeries.rolling(2).sum().toList().sublist(1, 2).first!.isNaN)
          .isTrue;
      check(infSeries.rolling(1).min().toList())
          .deepEquals([double.infinity, double.negativeInfinity, 1.0, 2.0]);
      check(infSeries.rolling(2, minPeriods: 2).min()[0]).isNull;
      check(infSeries.expanding().sum()[1]!.isNaN).isTrue;
      check(
        Series<double>.fromList('ninf', [
          double.negativeInfinity,
        ]).expanding().sum()[0],
      ).equals(double.negativeInfinity);
      check(
        Series<double>.fromList('pinf', [double.infinity]).expanding().sum()[0],
      ).equals(double.infinity);
      check(
        Series<double>.fromList('pinf', [
          1.0,
        ]).expanding(minPeriods: 2).min()[0],
      ).isNull;

      final objNum = ObjectSeries<double>(
        name: 'o',
        data: const [1.0, 2.0, 3.0],
        type: DataType.float64,
      );
      check(objNum.rolling(2).mean().toList()).deepEquals([1.0, 1.5, 2.5]);
    });

    test('rolling on empty series returns empty Float64 series', () {
      final empty = Series<double>.fromList('e', const []);
      check(empty.rolling(3).mean().length).equals(0);
      check(empty.rolling(3).min().length).equals(0);
      check(empty.rolling(3).variance().length).equals(0);
    });
  });

  group('ExpandingSeries', () {
    test('validates minPeriods range', () {
      final s = Series<double>.fromList('x', [1.0, 2.0]);
      check(() => s.expanding(minPeriods: 0)).throws<ArgumentError>();
      check(() => s.expanding(minPeriods: -1)).throws<ArgumentError>();
    });

    test('computes expanding sum, mean, min, and max with nulls', () {
      final s = Series<double>.fromList('x', [2.0, null, 6.0, 1.0]);
      check(s.expanding().sum().toList()).deepEquals([2.0, 2.0, 8.0, 9.0]);
      check(s.expanding().mean().toList()).deepEquals([2.0, 2.0, 4.0, 3.0]);
      check(s.expanding().min().toList()).deepEquals([2.0, 2.0, 2.0, 1.0]);
      check(s.expanding().max().toList()).deepEquals([2.0, 2.0, 6.0, 6.0]);

      check(s.expanding(minPeriods: 2).mean().toList())
          .deepEquals([null, null, 4.0, 3.0]);
    });

    test('computes expanding sample and population variance and std', () {
      final s = Series<double>.fromList('v', [1.0, 3.0, 5.0]);
      final sampleVar = s.expanding().variance();
      check(sampleVar[0]).isNull;
      check(sampleVar[1]).isNotNull().isCloseTo(2.0, 1e-12);
      check(sampleVar[2]).isNotNull().isCloseTo(4.0, 1e-12);

      final popStd = s.expanding().standardDeviation(population: true);
      check(popStd[0]).equals(0.0);
      check(popStd[1]).equals(1.0);
      check(popStd[2]).isNotNull().isCloseTo(1.632993161855452, 1e-12);
    });

    test('expanding handles NaN, Infinity, and empty series', () {
      final empty = Series<double>.fromList('e', const []);
      check(empty.expanding().sum().length).equals(0);
      check(empty.expanding().min().length).equals(0);
      check(empty.expanding().variance().length).equals(0);

      final nonFinite = Series<double>.fromList('nf', [1.0, double.nan, 2.0]);
      check(nonFinite.expanding().min()[2]!).isNaN;
      check(nonFinite.expanding().sum()[2]!).isNaN;
      check(nonFinite.expanding().variance()[2]!).isNaN;
    });

    test(
      'handles overflow recomputation and non-Float64List series with nulls',
      () {
        final huge = Series<double>.fromList('h', [1e308, null, 1e308, 1e308]);
        final expSum = huge.expanding().sum();
        check(expSum[2]!).isInfinite;
        final expMean = huge.expanding().mean();
        check(expMean[2]!).isCloseTo(1e308, 1e295);
        final expVar = huge.expanding().variance();
        check(expVar[2]!).isCloseTo(0.0, 1e-10);

        final ints = Series<int>.fromList('i', [2, null, 6]);
        check(ints.expanding().sum().toList()).deepEquals([2.0, 2.0, 8.0]);

        final objNums = ObjectSeries<num>.fromList('o', [2, null, 6]);
        check(objNums.expanding().sum().toList()).deepEquals([2.0, 2.0, 8.0]);
      },
    );
  });
}
