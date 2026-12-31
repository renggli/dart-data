import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/src/stats/distributions/utils.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('defaultRandom', () {
    test('returns finite unit doubles', () {
      for (var i = 0; i < 10; i++) {
        final value = defaultRandom.nextDouble();
        check(value).isGreaterOrEqual(0.0);
        check(value).isLessThan(1.0);
      }
    });
  });

  group('expm1', () {
    test('handles special values and small arguments accurately', () {
      check(expm1(double.nan).isNaN).isTrue;
      check(expm1(0.0)).equals(0.0);
      check(expm1(-0.0)).equals(0.0);
      check(expm1(double.infinity)).equals(double.infinity);
      check(expm1(double.negativeInfinity)).equals(-1.0);
      check(expm1(1e-12)).isCloseTo(1e-12, 1e-24);
      check(expm1(-1e-12)).isCloseTo(-1e-12, 1e-24);
      check(expm1(1.0)).isCloseTo(math.e - 1.0, 1e-15);
      check(expm1(-1.0)).isCloseTo(1.0 / math.e - 1.0, 1e-15);
    });
  });

  group('nextOpenUnit', () {
    test('skips exact zeros and returns values in (0, 1)', () {
      final value = nextOpenUnit(_ZeroThenValueRandom(const [0.0, 0.0, 0.25]));
      check(value).equals(0.25);

      final rng = math.Random(42);
      for (var i = 0; i < 50; i++) {
        final u = nextOpenUnit(rng);
        check(u).isGreaterThan(0.0);
        check(u).isLessThan(1.0);
      }
    });
  });

  group('welfordSampleStats', () {
    test('computes count, mean, and unbiased variance in one pass', () {
      final single = welfordSampleStats(const [42]);
      check(single.count).equals(1);
      check(single.mean).equals(42.0);
      check(single.variance).equals(0.0);

      final stats = welfordSampleStats(const [
        2.0,
        4.0,
        4.0,
        4.0,
        5.0,
        5.0,
        7.0,
        9.0,
      ]);
      check(stats.count).equals(8);
      check(stats.mean).equals(5.0);
      check(stats.variance).isCloseTo(32.0 / 7.0, 1e-12);
    });

    test('validates finiteness, custom predicate, and minimum count', () {
      check(() => welfordSampleStats(const [])).throws<ArgumentError>();
      check(() => welfordSampleStats(const [1.0], minCount: 2))
          .throws<ArgumentError>();
      check(() => welfordSampleStats(const [1.0, double.nan]))
          .throws<ArgumentError>();
      check(() => welfordSampleStats(const [1.0, double.infinity]))
          .throws<ArgumentError>();
      check(
        () => welfordSampleStats(
          const [1.0, -1.0],
          isValid: (v) => v > 0.0,
          invalidMessage: 'Samples must be positive',
        ),
      ).throws<ArgumentError>();
    });

    test('applies optional value transform before accumulation', () {
      final stats = welfordSampleStats(
        const [1.0, math.e, math.e * math.e],
        isValid: (v) => v > 0.0,
        transform: math.log,
      );
      check(stats.count).equals(3);
      check(stats.mean).isCloseTo(1.0, 1e-12);
      check(stats.variance).isCloseTo(1.0, 1e-12);
    });
  });

  group('standard normal sampling', () {
    test('nextStandardNormalPair, nextStandardNormal, and fillStandardNormal produce finite variates', () {
      final rng = math.Random(123);
      final pair = nextStandardNormalPair(rng);
      check(pair.z0.isFinite).isTrue;
      check(pair.z1.isFinite).isTrue;
      check(nextStandardNormal(rng).isFinite).isTrue;

      final oddTarget = List<double>.filled(5, double.nan);
      fillStandardNormal(oddTarget, rng);
      check(oddTarget.every((v) => v.isFinite)).isTrue;
    });
  });

  group('validateLocationScale and probabilityFromLog', () {
    test('validates finite location and strictly positive finite scale', () {
      validateLocationScale(-5.0, 0.25);
      check(() => validateLocationScale(double.nan, 1.0))
          .throws<ArgumentError>();
      check(() => validateLocationScale(double.infinity, 1.0))
          .throws<ArgumentError>();
      check(() => validateLocationScale(0.0, 0.0)).throws<ArgumentError>();
      check(() => validateLocationScale(0.0, -1.0)).throws<ArgumentError>();
      check(() => validateLocationScale(0.0, double.infinity))
          .throws<ArgumentError>();
    });

    test('converts log probabilities handling NaN and -infinity', () {
      check(probabilityFromLog(0.0)).equals(1.0);
      check(probabilityFromLog(math.log(0.25))).isCloseTo(0.25, 1e-12);
      check(probabilityFromLog(double.negativeInfinity)).equals(0.0);
      check(probabilityFromLog(double.nan).isNaN).isTrue;
    });
  });

  group('extractValidatedSamples and sortedMedian', () {
    test('copies finite samples, normalizes -0.0, and enforces predicates', () {
      final list = extractValidatedSamples(const [
        -0.0,
        2,
        3.5,
      ], normalizeZero: true);
      check(list).deepEquals([0.0, 2.0, 3.5]);
      check(list.first.isNegative).isFalse;

      check(() => extractValidatedSamples(const [])).throws<ArgumentError>();
      check(() => extractValidatedSamples(const [1.0], minCount: 2))
          .throws<ArgumentError>();
      check(() => extractValidatedSamples(const [1.0, double.nan]))
          .throws<ArgumentError>();
      check(
        () => extractValidatedSamples(const [1.0, -2.0], isValid: (v) => v > 0),
      ).throws<ArgumentError>();
    });

    test('computes exact median for odd and even sorted lists', () {
      check(sortedMedian(const [1.0, 5.0, 9.0])).equals(5.0);
      check(sortedMedian(const [1.0, 3.0, 7.0, 9.0])).equals(5.0);
    });
  });

  group('summarizeIntSamples', () {
    test('summarizes valid integer samples in a single pass', () {
      final stats = summarizeIntSamples(
        const [2, 5.0, 3, 2],
        minAllowed: 0,
        maxAllowed: 5,
      );
      check(stats.count).equals(4);
      check(stats.sum).equals(12.0);
      check(stats.min).equals(2);
      check(stats.max).equals(5);
    });

    test('rejects non-integers, out-of-range values, empty input, and huge doubles with ArgumentError', () {
      check(() => summarizeIntSamples(const [])).throws<ArgumentError>();
      check(() => summarizeIntSamples(const [1.5])).throws<ArgumentError>();
      check(() => summarizeIntSamples(const [double.nan]))
          .throws<ArgumentError>();
      check(() => summarizeIntSamples(const [-1], minAllowed: 0))
          .throws<ArgumentError>();
      check(() => summarizeIntSamples(const [6], maxAllowed: 5))
          .throws<ArgumentError>();
      check(() => summarizeIntSamples(const [1e30])).throws<ArgumentError>();
      check(() => BernoulliDistribution.fit(const [1e30]))
          .throws<ArgumentError>();
    });
  });

  group('mahalanobisSquared', () {
    test(
      'computes quadratic form and handles non-finite and mismatched inputs',
      () {
        final center = Vector<double>.fromList([1.0, 2.0]);
        final cholL = Matrix<double>.fromRows([
          [2.0, 0.0],
          [1.0, 3.0],
        ]);
        // x - center = [2, 7] => L^-1 diff = [1, (7 - 1*1)/3 = 2] => norm^2 = 5
        check(
          mahalanobisSquared(
            Vector<double>.fromList([3.0, 9.0]),
            center,
            cholL,
          ),
        ).isCloseTo(5.0, 1e-12);
        check(
          mahalanobisSquared(
            Vector<double>.fromList([double.nan, 0.0]),
            center,
            cholL,
          ).isNaN,
        ).isTrue;
        check(
          mahalanobisSquared(
            Vector<double>.fromList([double.infinity, 0.0]),
            center,
            cholL,
          ),
        ).equals(double.infinity);
        check(
          () =>
              mahalanobisSquared(Vector<double>.fromList([1.0]), center, cholL),
        ).throws<ArgumentError>();
      },
    );
  });
}

class _ZeroThenValueRandom implements math.Random {
  new(this._values);

  final List<double> _values;
  var _index = 0;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => _values[_index++];

  @override
  int nextInt(int max) => 0;
}
