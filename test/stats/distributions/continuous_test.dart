import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

import 'test_utils.dart';

void main() {
  final distribution = StubContinuousDistribution(
    pdf: (x) => 1.0 / (math.pi * (1.0 + x * x)),
    cdf: (x) => 0.5 + math.atan(x) / math.pi,
    invCdf: (probability) {
      InvalidProbabilityError.check(probability);
      return math.tan(math.pi * (probability - 0.5));
    },
    sampleFn: ({random}) =>
        math.tan(math.pi * ((random ?? math.Random()).nextDouble() - 0.5)),
  );

  group('ContinuousDistribution defaults', () {
    test('defaults bounds to open (-infinity, +infinity)', () {
      check(distribution.lowerBound).equals(double.negativeInfinity);
      check(distribution.isLowerBoundOpen).isTrue;
      check(distribution.upperBound).equals(double.infinity);
      check(distribution.isUpperBoundOpen).isTrue;
    });

    test('computes median via inverseCumulativeProbability(0.5)', () {
      check(distribution.median).isCloseTo(0.0, 1e-12);
    });
  });
}
