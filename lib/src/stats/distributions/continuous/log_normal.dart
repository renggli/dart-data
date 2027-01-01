import 'dart:math';

import 'package:more/printer.dart';

import '../../../special/erf.dart';
import '../continuous.dart';
import '../errors.dart';
import '../utils.dart';
import 'normal.dart';

/// Log-normal distribution of a random variable whose logarithm is normally
/// distributed with mean [logMean] and standard deviation
/// [logStandardDeviation].
///
/// See https://en.wikipedia.org/wiki/Log-normal_distribution.
///
/// ```dart
/// final distribution = LogNormalDistribution(0, 1);
/// print(distribution.mean);  // 1.6487212707001282
/// ```
final class LogNormalDistribution extends ContinuousDistribution {
  /// A log-normal distribution with [logMean] μ and [logStandardDeviation] σ.
  new(this.logMean, this.logStandardDeviation) {
    if (!logMean.isFinite) {
      throw ArgumentError.value(logMean, 'logMean', 'logMean must be finite');
    }
    if (!logStandardDeviation.isFinite || logStandardDeviation <= 0) {
      throw ArgumentError.value(
        logStandardDeviation,
        'logStandardDeviation',
        'logStandardDeviation must be strictly positive',
      );
    }
  }

  /// A standard log-normal distribution with μ = 0 and σ = 1.
  const new standard() : this._(0.0, 1.0);

  const new _(this.logMean, this.logStandardDeviation);

  /// Fits a log-normal distribution to positive [samples] using maximum
  /// likelihood estimation.
  factory fit(Iterable<num> samples) {
    final stats = welfordSampleStats(
      samples,
      isValid: (v) => v > 0.0,
      transform: log,
      invalidMessage: 'LogNormal samples must be strictly positive and finite',
    );
    var sigma = sqrt(stats.variance);
    if (sigma <= 0.0 || !sigma.isFinite) sigma = 1.0;
    return LogNormalDistribution(stats.mean, sigma);
  }

  /// The parameter μ (mean of the natural logarithm).
  final double logMean;

  /// The parameter σ (standard deviation of the natural logarithm).
  final double logStandardDeviation;

  @override
  double get lowerBound => 0.0;

  @override
  double get mean =>
      exp(logMean + 0.5 * logStandardDeviation * logStandardDeviation);

  @override
  double get median => exp(logMean);

  @override
  double get mode => exp(logMean - logStandardDeviation * logStandardDeviation);

  @override
  double get variance {
    final s2 = logStandardDeviation * logStandardDeviation;
    return expm1(s2) * exp(2.0 * logMean + s2);
  }

  @override
  double get skewness {
    final s2 = logStandardDeviation * logStandardDeviation;
    return (exp(s2) + 2.0) * sqrt(expm1(s2));
  }

  @override
  double get excessKurtosis {
    final s2 = logStandardDeviation * logStandardDeviation;
    return exp(4.0 * s2) + 2.0 * exp(3.0 * s2) + 3.0 * exp(2.0 * s2) - 6.0;
  }

  @override
  double probability(double x) {
    if (x.isNaN) return double.nan;
    if (x <= 0.0 || x == double.infinity) return 0.0;
    return exp(logProbability(x));
  }

  @override
  double logProbability(double x) {
    if (x.isNaN) return double.nan;
    if (x <= 0.0 || x == double.infinity) return double.negativeInfinity;
    final z = (log(x) - logMean) / logStandardDeviation;
    return -log(x) - 0.5 * _ln2pi - log(logStandardDeviation) - 0.5 * z * z;
  }

  @override
  double cumulativeProbability(double x) {
    if (x.isNaN) return double.nan;
    if (x <= 0.0) return 0.0;
    if (x == double.infinity) return 1.0;
    final z = (log(x) - logMean) / (sqrt2 * logStandardDeviation);
    return z < 0.0 ? 0.5 * erfc(-z) : 0.5 * (1.0 + erf(z));
  }

  @override
  double survival(double x) {
    if (x.isNaN) return double.nan;
    if (x <= 0.0) return 1.0;
    if (x == double.infinity) return 0.0;
    final z = (log(x) - logMean) / (sqrt2 * logStandardDeviation);
    return z < 0.0 ? 0.5 * (1.0 + erf(-z)) : 0.5 * erfc(z);
  }

  @override
  double inverseCumulativeProbability(num probability) {
    InvalidProbabilityError.check(probability);
    if (probability == 0.0) return 0.0;
    if (probability == 1.0) return double.infinity;
    final pd = probability.toDouble();
    final z = pd < 0.5
        ? -sqrt2 * inverseErfc(2.0 * pd)
        : sqrt2 * inverseErfc(2.0 * (1.0 - pd));
    return exp(logMean + logStandardDeviation * z);
  }

  @override
  double inverseSurvival(num probability) {
    InvalidProbabilityError.check(probability);
    if (probability == 0.0) return double.infinity;
    if (probability == 1.0) return 0.0;
    final pd = probability.toDouble();
    final z = pd < 0.5
        ? sqrt2 * inverseErfc(2.0 * pd)
        : -sqrt2 * inverseErfc(2.0 * (1.0 - pd));
    return exp(logMean + logStandardDeviation * z);
  }

  @override
  double sample({Random? random}) => exp(
    const NormalDistribution.standard().sample(random: random) *
            logStandardDeviation +
        logMean,
  );

  @override
  Iterable<double> samples({Random? random}) =>
      const NormalDistribution.standard()
          .samples(random: random)
          .map((value) => exp(value * logStandardDeviation + logMean));

  @override
  bool operator ==(Object other) =>
      other is LogNormalDistribution &&
      logMean == other.logMean &&
      logStandardDeviation == other.logStandardDeviation;

  @override
  int get hashCode =>
      Object.hash(LogNormalDistribution, logMean, logStandardDeviation);

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(logMean, name: 'logMean')
    ..addValue(logStandardDeviation, name: 'logStandardDeviation');
}

final double _ln2pi = log(2.0 * pi);
