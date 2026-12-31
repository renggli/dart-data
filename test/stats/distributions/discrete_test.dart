import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/stats.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import 'test_utils.dart';

DiscreteDistribution _genericDiscrete(int min, int max) {
  final count = (max - min + 1).toDouble();
  final mean = 0.5 * min + 0.5 * max;
  return StubDiscreteDistribution(
    lowerBound: min,
    isLowerBoundOpen: false,
    upperBound: max,
    isUpperBoundOpen: false,
    mean: mean,
    median: mean,
    variance: (count * count - 1.0) / 12.0,
    excessKurtosis: -1.2,
    pmf: (k) => k < min || k > max ? 0.0 : 1.0 / (max - min + 1),
    sampleValue: min,
  );
}

DiscreteDistribution _unboundedDiscrete() => StubDiscreteDistribution(
  median: 0.0,
  mode: 0.0,
  variance: double.infinity,
  skewness: double.nan,
  excessKurtosis: double.nan,
  cdf: (k) => k < 0 ? 0.0 : 1.0 - math.pow(0.5, k + 1),
);

DiscreteDistribution _largeRangeDiscrete() => StubDiscreteDistribution(
  lowerBound: 0,
  upperBound: 1000000,
  mean: 500000.0,
  median: 500000.0,
  mode: 500000.0,
  variance: double.infinity,
  cdf: (k) {
    if (k < 0) return 0.0;
    if (k >= 1000000) return 1.0;
    return (k + 1) / 1000001.0;
  },
);

DiscreteDistribution _negativeLargeRangeDiscrete() => StubDiscreteDistribution(
  lowerBound: -1000000,
  upperBound: -1,
  median: -500000.5,
  variance: double.infinity,
  cdf: (k) {
    if (k < -1000000) return 0.0;
    if (k >= -1) return 1.0;
    return (k + 1000001) / 1000000.0;
  },
  sampleValue: -1,
);

DiscreteDistribution _shiftedBoundsDiscrete(int min, int max) =>
    StubDiscreteDistribution(
      lowerBound: min,
      isLowerBoundOpen: false,
      upperBound: max,
      isUpperBoundOpen: false,
      cdf: (k) {
        if (k < min) return 0.0;
        if (k >= max) return 1.0;
        return (k - min + 1) / (max - min + 1);
      },
      sampleValue: min,
    );

DiscreteDistribution _underflowingTailDiscrete() => StubDiscreteDistribution(
  lowerBound: 0,
  isLowerBoundOpen: false,
  upperBound: 100,
  isUpperBoundOpen: false,
  mean: 20.0,
  median: 25.0,
  mode: 25.0,
  variance: 10.0,
  cdf: (k) {
    if (k < 0) return 0.0;
    if (k >= 50) return 1.0;
    return (k + 1) / 51.0;
  },
  survivalFn: (k) {
    if (k < 0) return 1.0;
    if (k >= 50) return 0.0;
    return 1.0 - (k + 1) / 51.0;
  },
);

void main() {
  group('DiscreteDistribution defaults and bounds', () {
    test('defaults bounds to safeMin and safeMax', () {
      final dist = _unboundedDiscrete();
      check(dist.lowerBound).equals(DataType.integer.safeMin);
      check(dist.isLowerBoundOpen).isTrue;
      check(dist.upperBound).equals(DataType.integer.safeMax);
      check(dist.isUpperBoundOpen).isTrue;
      check(dist.probability(-1)).equals(0.0);
      check(dist.probability(0)).equals(0.5);
      check(dist.probability(1)).equals(0.25);
    });

    test('computes default cumulativeProbability from probability sum', () {
      final dist = _genericDiscrete(1, 5);
      check(dist.cumulativeProbability(0)).equals(0.0);
      check(dist.cumulativeProbability(3)).isCloseTo(0.6, 1e-12);
      check(dist.cumulativeProbability(5)).equals(1.0);
      check(dist.cumulativeProbability(6)).equals(1.0);
    });
  });

  group('DiscreteDistribution inverseCumulativeProbability', () {
    test('brackets and resolves small and negative-crossing supports', () {
      final dist = _genericDiscrete(-2, 2);
      check(dist.inverseCumulativeProbability(0.0)).equals(-2);
      check(dist.inverseCumulativeProbability(0.2)).equals(-2);
      check(dist.inverseCumulativeProbability(0.5)).equals(0);
      check(dist.inverseCumulativeProbability(0.9)).equals(2);
      check(dist.inverseCumulativeProbability(1.0)).equals(2);
    });

    test('uses open upperBound and shifted-bound fallbacks', () {
      final unbounded = _unboundedDiscrete();
      check(unbounded.inverseCumulativeProbability(0.5)).equals(0);
      check(unbounded.inverseCumulativeProbability(0.875)).equals(2);
      check(unbounded.inverseCumulativeProbability(1.0))
          .equals(DataType.integer.safeMax);

      final positiveOnly = _shiftedBoundsDiscrete(5, 10);
      check(positiveOnly.inverseCumulativeProbability(0.5)).equals(7);
      check(positiveOnly.inverseCumulativeProbability(1.0)).equals(10);

      final negativeOnly = _shiftedBoundsDiscrete(-10, -5);
      check(negativeOnly.inverseCumulativeProbability(0.5)).equals(-8);
      check(negativeOnly.inverseCumulativeProbability(1.0)).equals(-5);
    });

    test(
      'exponentially steps across large ranges when variance is infinite',
      () {
        final large = _largeRangeDiscrete();
        check(large.inverseCumulativeProbability(0.75)).equals(750000);
        check(large.inverseCumulativeProbability(0.1)).equals(100000);

        final negLarge = _negativeLargeRangeDiscrete();
        check(negLarge.inverseCumulativeProbability(0.1)).equals(-900001);
        check(negLarge.inverseSurvival(0.25)).equals(-250001);
      },
    );

    test(
      'returns closed upperBound for probability 1 even when tail vanishes',
      () {
        final dist = _underflowingTailDiscrete();
        check(dist.inverseCumulativeProbability(1.0)).equals(100);
      },
    );
  });

  group('DiscreteDistribution inverseSurvival', () {
    test('handles closed and open upper bounds and tail searches', () {
      final closed = _genericDiscrete(-2, 2);
      check(closed.inverseSurvival(0.8)).equals(-2);
      check(closed.inverseSurvival(0.2)).equals(1);
      check(closed.inverseSurvival(0.0)).equals(2);
      check(() => closed.inverseSurvival(-0.1))
          .throws<InvalidProbabilityError>();

      final unbounded = _unboundedDiscrete();
      check(unbounded.inverseSurvival(0.0)).equals(DataType.integer.safeMax);
      check(unbounded.inverseSurvival(0.25)).equals(1);

      final positiveOnly = _shiftedBoundsDiscrete(5, 10);
      check(positiveOnly.inverseSurvival(0.25)).equals(9);

      final negativeOnly = _shiftedBoundsDiscrete(-10, -5);
      check(negativeOnly.inverseSurvival(0.25)).equals(-6);

      final large = _largeRangeDiscrete();
      check(large.inverseSurvival(0.1)).equals(900000);
    });

    test(
      'returns closed upperBound for probability 0 even when tail vanishes',
      () {
        final dist = _underflowingTailDiscrete();
        check(dist.inverseSurvival(0.0)).equals(100);
      },
    );
  });
}
