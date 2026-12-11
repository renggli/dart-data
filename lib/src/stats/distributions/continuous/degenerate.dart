import 'dart:math';

import 'package:more/collection.dart';
import 'package:more/printer.dart';

import '../continuous.dart';
import '../errors.dart';

/// The Degenerate distribution, a continuous probability distribution that is
/// certain to take the value [k].
///
/// See https://en.wikipedia.org/wiki/Degenerate_distribution.
///
/// ```dart
/// final distribution = DegenerateDistribution(10);
/// print(distribution.probability(10));  // 1.0
/// print(distribution.probability(5));  // 0.0
/// ```
final class DegenerateDistribution extends ContinuousDistribution {
  /// A degenerate distribution with parameter [k].
  new(this.k) {
    if (!k.isFinite) {
      throw ArgumentError.value(k, 'k', 'Parameter k must be finite');
    }
  }

  /// A standard degenerate distribution with `k = 0`.
  const new standard() : this._(0.0);

  const new _(this.k);

  /// Fits a degenerate distribution to constant finite [samples].
  factory fit(Iterable<num> samples) {
    double? value;
    for (final x in samples) {
      final xd = x.toDouble();
      if (!xd.isFinite) {
        throw ArgumentError.value(x, 'samples', 'Samples must be finite');
      }
      if (value == null) {
        value = xd == 0.0 ? 0.0 : xd;
      } else if (xd != value) {
        throw ArgumentError.value(
          x,
          'samples',
          'Degenerate samples must all be identical ($value)',
        );
      }
    }
    if (value == null) {
      throw ArgumentError.value(samples, 'samples', 'Cannot fit empty samples');
    }
    return DegenerateDistribution(value);
  }

  /// The point mass value k.
  final double k;

  @override
  double get lowerBound => k;

  @override
  bool get isLowerBoundOpen => false;

  @override
  double get upperBound => k;

  @override
  bool get isUpperBoundOpen => false;

  @override
  double get mean => k;

  @override
  double get median => k;

  @override
  double get mode => k;

  @override
  double get standardDeviation => 0;

  @override
  double get variance => 0;

  @override
  double get skewness => double.nan;

  @override
  double get excessKurtosis => double.nan;

  @override
  double probability(double x) => x.isNaN ? double.nan : (x == k ? 1.0 : 0.0);

  @override
  double logProbability(double x) =>
      x.isNaN ? double.nan : (x == k ? 0.0 : double.negativeInfinity);

  @override
  double cumulativeProbability(double x) =>
      x.isNaN ? double.nan : (x < k ? 0.0 : 1.0);

  @override
  double survival(double x) => x.isNaN ? double.nan : (x < k ? 1.0 : 0.0);

  @override
  double inverseCumulativeProbability(num probability) {
    InvalidProbabilityError.check(probability);
    return k;
  }

  @override
  double inverseSurvival(num probability) {
    InvalidProbabilityError.check(probability);
    return k;
  }

  @override
  double sample({Random? random}) => k;

  @override
  Iterable<double> samples({Random? random}) => repeat(k);

  @override
  bool operator ==(Object other) =>
      other is DegenerateDistribution && k == other.k;

  @override
  int get hashCode => Object.hash(DegenerateDistribution, k);

  @override
  ObjectPrinter get toStringPrinter =>
      super.toStringPrinter..addValue(k, name: 'k');
}
