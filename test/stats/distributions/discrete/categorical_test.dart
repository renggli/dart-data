import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

void main() {
  final dist = CategoricalDistribution(const [0.1, 0.2, 0.5, 0.2]);
  final uniform = CategoricalDistribution.uniform(4);

  group('CategoricalDistribution moments and bounds', () {
    test('parameters, bounds, and moments', () {
      check(dist.categoryCount).equals(4);
      check(dist.probabilities).deepEquals([0.1, 0.2, 0.5, 0.2]);
      check(dist.lowerBound).equals(0);
      check(dist.upperBound).equals(3);
      check(dist.isLowerBoundOpen).isFalse;
      check(dist.isUpperBoundOpen).isFalse;

      // E[X] = 0*0.1 + 1*0.2 + 2*0.5 + 3*0.2 = 1.8
      check(dist.mean).isCloseTo(1.8, 1e-12);
      check(dist.median).equals(2.0);
      check(dist.mode).equals(2.0);

      // E[X^2] = 0 + 0.2 + 2.0 + 1.8 = 4.0 -> Var = 4.0 - 3.24 = 0.76
      check(dist.variance).isCloseTo(0.76, 1e-12);
      check(dist.skewness.isFinite).isTrue;
      check(dist.excessKurtosis.isFinite).isTrue;

      check(uniform.probabilities).deepEquals([0.25, 0.25, 0.25, 0.25]);
      check(uniform.mean).isCloseTo(1.5, 1e-12);
      check(uniform.variance).isCloseTo(1.25, 1e-12);

      // Degenerate single-category moments
      final single = CategoricalDistribution(const [1.0]);
      check(single.variance).equals(0.0);
      check(single.skewness.isNaN).isTrue;
      check(single.excessKurtosis.isNaN).isTrue;
    });
  });

  group('CategoricalDistribution probabilities and quantiles', () {
    test(
      'probability, logProbability, cumulativeProbability, and survival',
      () {
        check(dist.probability(-1)).equals(0.0);
        check(dist.probability(0)).isCloseTo(0.1, 1e-12);
        check(dist.probability(2)).isCloseTo(0.5, 1e-12);
        check(dist.probability(4)).equals(0.0);

        check(dist.logProbability(-1)).equals(double.negativeInfinity);
        check(dist.logProbability(0)).isCloseTo(math.log(0.1), 1e-12);
        check(dist.logProbability(4)).equals(double.negativeInfinity);

        final zeroMass = CategoricalDistribution(const [1.0, 0.0]);
        check(zeroMass.logProbability(1)).equals(double.negativeInfinity);

        check(dist.cumulativeProbability(-1)).equals(0.0);
        check(dist.cumulativeProbability(0)).isCloseTo(0.1, 1e-12);
        check(dist.cumulativeProbability(1)).isCloseTo(0.3, 1e-12);
        check(dist.cumulativeProbability(2)).isCloseTo(0.8, 1e-12);
        check(dist.cumulativeProbability(3)).equals(1.0);
        check(dist.cumulativeProbability(10)).equals(1.0);

        check(dist.survival(-1)).equals(1.0);
        check(dist.survival(1)).isCloseTo(0.7, 1e-12);
        check(dist.survival(3)).equals(0.0);
      },
    );

    test('inverseCumulativeProbability and inverseSurvival', () {
      check(dist.inverseCumulativeProbability(0.0)).equals(0);
      check(dist.inverseCumulativeProbability(0.1)).equals(0);
      check(dist.inverseCumulativeProbability(0.11)).equals(1);
      check(dist.inverseCumulativeProbability(0.5)).equals(2);
      check(dist.inverseCumulativeProbability(0.85)).equals(3);
      check(dist.inverseCumulativeProbability(1.0)).equals(3);

      check(dist.inverseSurvival(1.0)).equals(0);
      check(dist.inverseSurvival(0.9)).equals(0);
      check(dist.inverseSurvival(0.75)).equals(1);
      check(dist.inverseSurvival(0.0)).equals(3);

      final tinyTail = CategoricalDistribution(const [0.5, 0.5, 1e-20]);
      check(tinyTail.inverseCumulativeProbability(1.0)).equals(2);
      check(tinyTail.inverseSurvival(0.0)).equals(2);

      final zeroTail = CategoricalDistribution(const [1.0, 0.0]);
      check(zeroTail.inverseCumulativeProbability(1.0)).equals(1);
      check(zeroTail.inverseSurvival(0.0)).equals(1);
    });
  });

  group('CategoricalDistribution sampling, fitting, and validation', () {
    test('samples match empirical category frequencies', () {
      final counts = List<int>.filled(4, 0);
      for (final s in dist.samples(random: math.Random(42)).take(4000)) {
        counts[s]++;
      }
      for (var i = 0; i < 4; i++) {
        check(counts[i] / 4000.0).isCloseTo(dist.probabilities[i], 0.03);
      }
    });

    test(
      'fit estimates frequencies with implicit and explicit category counts',
      () {
        final fitted = CategoricalDistribution.fit(const [
          0,
          2,
          2,
          1,
          2,
          3,
          2,
          1,
          0,
          2,
        ]);
        check(fitted.categoryCount).equals(4);
        check(fitted.probabilities).deepEquals([0.2, 0.2, 0.5, 0.1]);

        final withTrailingEmpty = CategoricalDistribution.fit(const [
          0,
          1,
        ], categories: 4);
        check(withTrailingEmpty.categoryCount).equals(4);
        check(withTrailingEmpty.probabilities).deepEquals([0.5, 0.5, 0.0, 0.0]);
      },
    );

    test('equality, hashCode, toString, and validation errors', () {
      final same = CategoricalDistribution(const [0.1, 0.2, 0.5, 0.2]);
      check(dist == same).isTrue;
      check(dist.hashCode).equals(same.hashCode);
      check(dist == uniform).isFalse;
      check(dist.toString()).contains('CategoricalDistribution');

      check(() => CategoricalDistribution(const [])).throws<ArgumentError>();
      check(() => CategoricalDistribution(const [-0.1, 1.1]))
          .throws<ArgumentError>();
      check(() => CategoricalDistribution(const [0.3, 0.3]))
          .throws<ArgumentError>();
      check(() => CategoricalDistribution(const [0.5, double.nan]))
          .throws<ArgumentError>();
      check(() => CategoricalDistribution.uniform(0)).throws<ArgumentError>();
      check(() => CategoricalDistribution.fit(const []))
          .throws<ArgumentError>();
      check(() => CategoricalDistribution.fit(const [-1]))
          .throws<ArgumentError>();
      check(() => CategoricalDistribution.fit(const [0, 1], categories: 0))
          .throws<ArgumentError>();
      check(() => CategoricalDistribution.fit(const [0, 3], categories: 3))
          .throws<ArgumentError>();
    });
  });
}
