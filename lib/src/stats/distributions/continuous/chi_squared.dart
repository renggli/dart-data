import 'dart:math';

import 'package:more/printer.dart';

import '../../../special/gamma.dart';
import '../continuous.dart';
import '../errors.dart';
import '../utils.dart';
import 'gamma.dart';

/// The Chi-squared (χ²) distribution with [degreesOfFreedom] degrees of freedom.
///
/// See https://en.wikipedia.org/wiki/Chi-squared_distribution.
final class ChiSquaredDistribution extends ContinuousDistribution {
  /// A Chi-squared distribution with degrees of freedom [degreesOfFreedom] k.
  new(this.degreesOfFreedom) {
    if (!degreesOfFreedom.isFinite || degreesOfFreedom <= 0) {
      throw ArgumentError.value(
        degreesOfFreedom,
        'dof',
        'Degrees of freedom must be strictly positive',
      );
    }
  }

  /// Fits a Chi-squared distribution to [samples] using maximum likelihood
  /// estimation.
  factory fit(Iterable<num> samples) {
    final stats = welfordSampleStats(
      samples,
      isValid: (value) => value >= 0.0,
      invalidMessage: 'Chi-squared samples must be non-negative',
    );
    return ChiSquaredDistribution(stats.mean > 0.0 ? stats.mean : 1.0);
  }

  /// The degrees of freedom k.
  final double degreesOfFreedom;

  @override
  double get lowerBound => 0.0;

  @override
  double get mean => degreesOfFreedom;

  @override
  double get mode => degreesOfFreedom >= 2.0 ? degreesOfFreedom - 2.0 : 0.0;

  @override
  double get variance => 2.0 * degreesOfFreedom;

  @override
  double get skewness => sqrt(8.0 / degreesOfFreedom);

  @override
  double get excessKurtosis => 12.0 / degreesOfFreedom;

  @override
  double probability(double x) {
    if (x.isNaN) return double.nan;
    if (x < 0.0 || x == double.infinity) return 0.0;
    if (x == 0.0) {
      if (degreesOfFreedom < 2.0) return double.infinity;
      if (degreesOfFreedom == 2.0) return 0.5;
      return 0.0;
    }
    return exp(logProbability(x));
  }

  @override
  double logProbability(double x) {
    if (x.isNaN) return double.nan;
    if (x < 0.0 || x == double.infinity) return double.negativeInfinity;
    if (x == 0.0) {
      if (degreesOfFreedom < 2.0) return double.infinity;
      if (degreesOfFreedom == 2.0) return -ln2;
      return double.negativeInfinity;
    }
    final kHalf = 0.5 * degreesOfFreedom;
    return (kHalf - 1.0) * log(x) - 0.5 * x - kHalf * ln2 - logGamma(kHalf);
  }

  @override
  double cumulativeProbability(double x) {
    if (x.isNaN) return double.nan;
    return x <= 0.0 ? 0.0 : gammaP(0.5 * degreesOfFreedom, 0.5 * x);
  }

  @override
  double survival(double x) {
    if (x.isNaN) return double.nan;
    return x <= 0.0 ? 1.0 : gammaQ(0.5 * degreesOfFreedom, 0.5 * x);
  }

  @override
  double inverseCumulativeProbability(num probability) {
    InvalidProbabilityError.check(probability);
    return inverseGammaP(0.5 * degreesOfFreedom, probability) * 2.0;
  }

  @override
  double inverseSurvival(num probability) {
    InvalidProbabilityError.check(probability);
    return inverseGammaQ(0.5 * degreesOfFreedom, probability) * 2.0;
  }

  @override
  double sample({Random? random}) =>
      GammaDistribution(0.5 * degreesOfFreedom, 2.0).sample(random: random);

  @override
  bool operator ==(Object other) =>
      other is ChiSquaredDistribution &&
      degreesOfFreedom == other.degreesOfFreedom;

  @override
  int get hashCode => Object.hash(ChiSquaredDistribution, degreesOfFreedom);

  @override
  ObjectPrinter get toStringPrinter =>
      super.toStringPrinter..addValue(degreesOfFreedom, name: 'k');
}
