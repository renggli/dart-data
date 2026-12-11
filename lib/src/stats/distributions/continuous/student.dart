import 'dart:math';

import 'package:more/printer.dart';

import '../../../special/beta.dart';
import '../../../special/gamma.dart';
import '../../../special/utils.dart';
import '../continuous.dart';
import '../errors.dart';
import 'gamma.dart';
import 'normal.dart';

/// The Student's t-distribution with [degreesOfFreedom] ν > 0 degrees of freedom.
///
/// See https://en.wikipedia.org/wiki/Student%27s_t-distribution.
final class StudentDistribution extends ContinuousDistribution {
  /// A Student's t-distribution with degrees of freedom [degreesOfFreedom] ν.
  new(this.degreesOfFreedom) {
    if (!degreesOfFreedom.isFinite || degreesOfFreedom <= 0) {
      throw ArgumentError.value(
        degreesOfFreedom,
        'dof',
        'Degrees of freedom must be strictly positive',
      );
    }
  }

  /// Fits a Student's t-distribution to [samples] using maximum likelihood
  /// estimation.
  factory fit(Iterable<num> samples) {
    final list = <double>[];
    for (final val in samples) {
      if (!val.isFinite) {
        throw ArgumentError.value(val, 'samples', 'Samples must be finite');
      }
      list.add(val.toDouble());
    }
    if (list.length < 3) {
      throw ArgumentError.value(
        samples,
        'samples',
        'At least 3 samples required to fit Student-t distribution',
      );
    }
    final sampleCount = list.length;
    double logLikelihood(double nu) {
      final term1 =
          sampleCount *
          (logGamma(0.5 * (nu + 1.0)) -
              logGamma(0.5 * nu) -
              0.5 * log(nu * pi));
      var term2 = 0.0;
      for (final x in list) {
        term2 += log1p((x * x) / nu);
      }
      return term1 - 0.5 * (nu + 1.0) * term2;
    }

    var a = 0.1;
    var b = 100.0;
    const phi = 0.618033988749895;
    var x1 = b - phi * (b - a);
    var x2 = a + phi * (b - a);
    var f1 = logLikelihood(x1);
    var f2 = logLikelihood(x2);

    for (var iter = 0; iter < 60; iter++) {
      if ((b - a).abs() < 1e-5) break;
      if (f1 > f2) {
        b = x2;
        x2 = x1;
        f2 = f1;
        x1 = b - phi * (b - a);
        f1 = logLikelihood(x1);
      } else {
        a = x1;
        x1 = x2;
        f1 = f2;
        x2 = a + phi * (b - a);
        f2 = logLikelihood(x2);
      }
    }
    final bestNu = 0.5 * (a + b);
    return StudentDistribution(bestNu);
  }

  /// The degrees of freedom ν.
  final double degreesOfFreedom;

  @override
  double get mean => degreesOfFreedom > 1.0 ? 0.0 : double.nan;

  @override
  double get median => 0.0;

  @override
  double get mode => 0.0;

  @override
  double get variance => degreesOfFreedom > 2.0
      ? degreesOfFreedom / (degreesOfFreedom - 2.0)
      : degreesOfFreedom > 1.0
      ? double.infinity
      : double.nan;

  @override
  double get skewness => degreesOfFreedom > 3.0 ? 0.0 : double.nan;

  @override
  double get excessKurtosis => degreesOfFreedom > 4.0
      ? 6.0 / (degreesOfFreedom - 4.0)
      : degreesOfFreedom > 2.0
      ? double.infinity
      : double.nan;

  @override
  double probability(double x) {
    if (x.isNaN) return double.nan;
    if (x.isInfinite) return 0.0;
    return exp(logProbability(x));
  }

  @override
  double logProbability(double x) {
    if (x.isNaN) return double.nan;
    if (x.isInfinite) return double.negativeInfinity;
    final t = x.abs() / sqrt(degreesOfFreedom);
    final logOnePlus = t > 1e8
        ? 2.0 * log(t) + log1p(1.0 / (t * t))
        : log1p(t * t);
    return logGamma(0.5 * (degreesOfFreedom + 1.0)) -
        logGamma(0.5 * degreesOfFreedom) -
        0.5 * log(degreesOfFreedom * pi) -
        0.5 * (degreesOfFreedom + 1.0) * logOnePlus;
  }

  @override
  double cumulativeProbability(double x) {
    if (x.isNaN) return double.nan;
    if (x == double.infinity) return 1.0;
    if (x == double.negativeInfinity) return 0.0;
    if (x == 0.0) return 0.5;
    final t = x.abs() / sqrt(degreesOfFreedom);
    final z = t > 1e8 ? (1.0 / t) * (1.0 / t) : 1.0 / (1.0 + t * t);
    final halfIbeta = 0.5 * incompleteBeta(z, 0.5 * degreesOfFreedom, 0.5);
    return x > 0.0 ? 1.0 - halfIbeta : halfIbeta;
  }

  @override
  double survival(double x) {
    if (x.isNaN) return double.nan;
    if (x == double.infinity) return 0.0;
    if (x == double.negativeInfinity) return 1.0;
    if (x == 0.0) return 0.5;
    final t = x.abs() / sqrt(degreesOfFreedom);
    final z = t > 1e8 ? (1.0 / t) * (1.0 / t) : 1.0 / (1.0 + t * t);
    final halfIbeta = 0.5 * incompleteBeta(z, 0.5 * degreesOfFreedom, 0.5);
    return x > 0.0 ? halfIbeta : 1.0 - halfIbeta;
  }

  @override
  double inverseCumulativeProbability(num probability) {
    InvalidProbabilityError.check(probability);
    if (probability == 0.0) return double.negativeInfinity;
    if (probability == 1.0) return double.infinity;
    if (probability == 0.5) return 0.0;
    var x = inverseIncompleteBeta(
      2.0 * min(probability, 1.0 - probability),
      0.5 * degreesOfFreedom,
      0.5,
    );
    x = sqrt(degreesOfFreedom * (1.0 - x) / x);
    return probability > 0.5 ? x : -x;
  }

  @override
  double inverseSurvival(num probability) {
    InvalidProbabilityError.check(probability);
    if (probability == 0.0) return double.infinity;
    if (probability == 1.0) return double.negativeInfinity;
    if (probability == 0.5) return 0.0;
    var x = inverseIncompleteBeta(
      2.0 * min(probability, 1.0 - probability),
      0.5 * degreesOfFreedom,
      0.5,
    );
    x = sqrt(degreesOfFreedom * (1.0 - x) / x);
    return probability < 0.5 ? x : -x;
  }

  @override
  double sample({Random? random}) {
    const normal = NormalDistribution.standard();
    final gamma = GammaDistribution.shape(0.5 * degreesOfFreedom);
    return normal.sample(random: random) *
        sqrt(degreesOfFreedom / (2.0 * gamma.sample(random: random)));
  }

  @override
  bool operator ==(Object other) =>
      other is StudentDistribution &&
      degreesOfFreedom == other.degreesOfFreedom;

  @override
  int get hashCode => Object.hash(StudentDistribution, degreesOfFreedom);

  @override
  ObjectPrinter get toStringPrinter =>
      super.toStringPrinter..addValue(degreesOfFreedom, name: 'ν');
}
