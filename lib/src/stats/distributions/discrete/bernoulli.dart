import 'dart:math';

import 'package:more/printer.dart';

import '../discrete.dart';
import '../errors.dart';
import '../utils.dart';

/// The Bernoulli distribution over `{0, 1}` with success probability
/// [successProbability].
///
/// See https://en.wikipedia.org/wiki/Bernoulli_distribution.
final class BernoulliDistribution extends DiscreteDistribution {
  /// A Bernoulli distribution with [successProbability] in `[0, 1]`.
  new(this.successProbability) {
    if (successProbability.isNaN ||
        successProbability < 0.0 ||
        successProbability > 1.0) {
      throw ArgumentError.value(
        successProbability,
        'successProbability',
        'Must be between 0.0 and 1.0',
      );
    }
  }

  /// Fits a Bernoulli distribution to [samples] consisting of 0s and 1s.
  factory fit(Iterable<num> samples) {
    final stats = summarizeIntSamples(
      samples,
      minAllowed: 0,
      maxAllowed: 1,
      invalidMessage: 'Bernoulli samples must be 0 or 1',
    );
    return BernoulliDistribution(stats.sum / stats.count);
  }

  /// Probability of success `p` in `[0, 1]`.
  final double successProbability;

  /// Probability of failure `q = 1 - p`.
  double get failureProbability => 1.0 - successProbability;

  @override
  int get lowerBound => 0;

  @override
  bool get isLowerBoundOpen => false;

  @override
  int get upperBound => 1;

  @override
  bool get isUpperBoundOpen => false;

  @override
  double get mean => successProbability;

  @override
  double get median =>
      successProbability > 0.5 ? 1.0 : (successProbability < 0.5 ? 0.0 : 0.5);

  @override
  double get mode => successProbability > 0.5
      ? 1.0
      : (successProbability < 0.5 ? 0.0 : double.nan);

  @override
  double get variance => successProbability * failureProbability;

  @override
  double get skewness {
    final p = successProbability;
    final q = failureProbability;
    return p * q == 0.0 ? double.nan : (q - p) / sqrt(p * q);
  }

  @override
  double get excessKurtosis {
    final p = successProbability;
    final q = failureProbability;
    return p * q == 0.0 ? double.nan : (1.0 - 6.0 * p * q) / (p * q);
  }

  @override
  double probability(int k) =>
      k == 1 ? successProbability : (k == 0 ? failureProbability : 0.0);

  @override
  double logProbability(int x) {
    if (x == 1) return log(successProbability);
    if (x == 0) return log(failureProbability);
    return double.negativeInfinity;
  }

  @override
  double cumulativeProbability(int k) {
    if (k < 0) return 0.0;
    if (k == 0) return failureProbability;
    return 1.0;
  }

  @override
  double survival(int x) {
    if (x < 0) return 1.0;
    if (x == 0) return successProbability;
    return 0.0;
  }

  @override
  int inverseCumulativeProbability(num probability) {
    InvalidProbabilityError.check(probability);
    if (probability == 0) return 0;
    if (probability == 1) return 1;
    return probability <= failureProbability ? 0 : 1;
  }

  @override
  int inverseSurvival(num probability) {
    InvalidProbabilityError.check(probability);
    if (probability == 0) return 1;
    if (probability == 1) return 0;
    return probability >= successProbability ? 0 : 1;
  }

  @override
  int sample({Random? random}) =>
      (random ?? defaultRandom).nextDouble() < successProbability ? 1 : 0;

  @override
  bool operator ==(Object other) =>
      other is BernoulliDistribution &&
      successProbability == other.successProbability;

  @override
  int get hashCode => Object.hash(BernoulliDistribution, successProbability);

  @override
  ObjectPrinter get toStringPrinter =>
      super.toStringPrinter
        ..addValue(successProbability, name: 'successProbability');
}
