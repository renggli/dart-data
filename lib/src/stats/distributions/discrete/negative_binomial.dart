import 'dart:math';

import 'package:more/printer.dart';

import '../../../special/beta.dart';
import '../../../special/binomial.dart';
import '../../../special/utils.dart';
import '../continuous/gamma.dart';
import '../discrete.dart';
import '../utils.dart';
import 'poisson.dart';

/// The Negative Binomial distribution modeling the number of successes before
/// [failures] failures occur in independent Bernoulli trials with
/// [successProbability].
///
/// See https://en.wikipedia.org/wiki/Negative_binomial_distribution.
///
/// ```dart
/// final distribution = NegativeBinomialDistribution(1, 0.5);
/// print(distribution.probability(0));  // 0.5
/// ```
final class NegativeBinomialDistribution extends DiscreteDistribution {
  /// A negative binomial distribution with [failures] and [successProbability].
  new(this.failures, this.successProbability) {
    if (!failures.isFinite || failures <= 0) {
      throw ArgumentError.value(failures, 'failures', 'Must be positive');
    }
    if (successProbability.isNaN ||
        successProbability <= 0.0 ||
        successProbability >= 1.0) {
      throw ArgumentError.value(
        successProbability,
        'successProbability',
        'Must be strictly between 0.0 and 1.0',
      );
    }
  }

  /// Fits a negative binomial distribution to non-negative integer [samples]
  /// using method of moments, with optional pre-specified [failures].
  factory fit(Iterable<num> samples, {num? failures}) {
    final stats = welfordSampleStats(
      samples,
      isValid: (value) => value >= 0.0 && value.roundToDouble() == value,
      invalidMessage: 'Negative binomial samples must be non-negative integers',
    );
    final mean = stats.mean;
    if (failures != null) {
      final rd = failures.toDouble();
      if (rd <= 0.0 || !rd.isFinite) {
        throw ArgumentError.value(
          failures,
          'failures',
          'Must be positive and finite',
        );
      }
      final p = (mean / (mean + rd)).clamp(1e-6, 1.0 - 1e-6);
      return NegativeBinomialDistribution(rd, p);
    }
    if (stats.variance > mean) {
      final p = (1.0 - mean / stats.variance).clamp(1e-6, 1.0 - 1e-6);
      final rEst = (mean * (1.0 - p) / p).clamp(1e-6, 1e9);
      return NegativeBinomialDistribution(rEst, p);
    }
    final p = (mean / (mean + 1.0)).clamp(1e-6, 1.0 - 1e-6);
    return NegativeBinomialDistribution(1.0, p);
  }

  /// Number of failures until the experiment is stopped.
  final double failures;

  /// Success probability of each trial in `(0, 1)`.
  final double successProbability;

  /// Failure probability of each trial in `(0, 1)`.
  double get failureProbability => 1.0 - successProbability;

  @override
  int get lowerBound => 0;

  @override
  bool get isLowerBoundOpen => false;

  @override
  double get mean => successProbability * failures / failureProbability;

  @override
  double get median => inverseCumulativeProbability(0.5).toDouble();

  @override
  double get mode => failures > 1.0
      ? (successProbability * (failures - 1.0) / failureProbability)
            .floorToDouble()
      : 0.0;

  @override
  double get variance =>
      successProbability * failures / (failureProbability * failureProbability);

  @override
  double get skewness =>
      (1.0 + successProbability) / sqrt(successProbability * failures);

  @override
  double get excessKurtosis =>
      6.0 / failures +
      (failureProbability * failureProbability) /
          (successProbability * failures);

  @override
  double probability(int k) {
    if (k < 0) return 0.0;
    return exp(logProbability(k));
  }

  @override
  double logProbability(int x) {
    if (x < 0) return double.negativeInfinity;
    return logBinomial(x + failures - 1.0, x) +
        x * log(successProbability) +
        failures * log1p(-successProbability);
  }

  @override
  double cumulativeProbability(int k) =>
      k < 0 ? 0.0 : incompleteBeta(failureProbability, failures, k + 1);

  @override
  double survival(int x) =>
      x < 0 ? 1.0 : incompleteBeta(successProbability, x + 1, failures);

  @override
  int sample({Random? random}) {
    final rng = random ?? defaultRandom;
    final lambda = GammaDistribution(
      failures,
      successProbability / failureProbability,
    ).sample(random: rng);
    if (lambda <= 0.0) return 0;
    if (!lambda.isFinite) return upperBound;
    return PoissonDistribution(lambda).sample(random: rng);
  }

  @override
  bool operator ==(Object other) =>
      other is NegativeBinomialDistribution &&
      failures == other.failures &&
      successProbability == other.successProbability;

  @override
  int get hashCode =>
      Object.hash(NegativeBinomialDistribution, failures, successProbability);

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(failures, name: 'failures')
    ..addValue(successProbability, name: 'successProbability')
    ..addValue(failureProbability, name: 'failureProbability');
}
