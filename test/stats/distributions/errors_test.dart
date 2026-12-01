import 'package:checks/checks.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('InvalidProbabilityError', () {
    test('constructs with probability and optional name', () {
      final error = InvalidProbabilityError(1.5, name: 'p');
      check(error.probability).equals(1.5);
      check(error.name).equals('p');
      check(error.message).equals('Invalid probability');
    });

    test('check accepts boundary and interior probabilities', () {
      InvalidProbabilityError.check(0);
      InvalidProbabilityError.check(0.0);
      InvalidProbabilityError.check(0.5);
      InvalidProbabilityError.check(1);
      InvalidProbabilityError.check(1.0);
    });

    test('check rejects out-of-range and NaN probabilities', () {
      check(() => InvalidProbabilityError.check(-0.01))
          .throws<InvalidProbabilityError>();
      check(() => InvalidProbabilityError.check(1.01))
          .throws<InvalidProbabilityError>();
      check(() => InvalidProbabilityError.check(double.nan))
          .throws<InvalidProbabilityError>();
      check(() => InvalidProbabilityError.check(double.infinity))
          .throws<InvalidProbabilityError>();
      check(() => InvalidProbabilityError.check(double.negativeInfinity))
          .throws<InvalidProbabilityError>();
    });
  });
}
