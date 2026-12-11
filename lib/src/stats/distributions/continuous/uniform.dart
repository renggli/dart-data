import 'dart:math';

import 'package:more/printer.dart';

import '../continuous.dart';
import '../errors.dart';
import '../utils.dart';

/// Continuous uniform distribution between [min] and [max].
///
/// See https://en.wikipedia.org/wiki/Continuous_uniform_distribution.
final class UniformDistribution extends ContinuousDistribution {
  /// Creates a continuous uniform distribution with bounds [min] and [max].
  new(this.min, this.max) {
    if (!min.isFinite) {
      throw ArgumentError.value(min, 'min', 'Must be finite');
    }
    if (!max.isFinite) {
      throw ArgumentError.value(max, 'max', 'Must be finite');
    }
    if (min >= max) {
      throw ArgumentError.value(min, 'min', 'Must be strictly less than max');
    }
  }

  /// Creates a standard uniform distribution on the interval `[0.0, 1.0]`.
  const new standard() : this._(0.0, 1.0);

  const new _(this.min, this.max);

  /// Fits a uniform distribution to [samples] using minimum and maximum values.
  factory fit(Iterable<num> samples) {
    var count = 0;
    var minVal = double.infinity;
    var maxVal = double.negativeInfinity;
    for (final x in samples) {
      final val = x.toDouble();
      if (!val.isFinite) {
        throw ArgumentError.value(x, 'samples', 'Samples must be finite');
      }
      if (val < minVal) minVal = val;
      if (val > maxVal) maxVal = val;
      count++;
    }
    if (count == 0) {
      throw ArgumentError.value(samples, 'samples', 'Cannot fit empty samples');
    }
    if (minVal == maxVal) {
      maxVal = minVal + 1.0;
    }
    return UniformDistribution(minVal, maxVal);
  }

  /// Minimum value of the distribution.
  final double min;

  /// Maximum value of the distribution.
  final double max;

  @override
  double get lowerBound => min;

  @override
  bool get isLowerBoundOpen => false;

  @override
  double get upperBound => max;

  @override
  bool get isUpperBoundOpen => false;

  @override
  double get mean => 0.5 * min + 0.5 * max;

  @override
  double get median => mean;

  @override
  double get mode => double.nan;

  @override
  double get variance => (max - min) * (max - min) / 12.0;

  @override
  double get skewness => 0.0;

  @override
  double get excessKurtosis => -1.2;

  @override
  double probability(double x) =>
      x.isNaN ? double.nan : ((min <= x && x <= max) ? 1.0 / (max - min) : 0.0);

  @override
  double logProbability(double x) => x.isNaN
      ? double.nan
      : ((min <= x && x <= max) ? -log(max - min) : double.negativeInfinity);

  @override
  double cumulativeProbability(double x) {
    if (x.isNaN) return double.nan;
    if (x < min) return 0.0;
    if (x > max) return 1.0;
    return (x - min) / (max - min);
  }

  @override
  double survival(double x) {
    if (x.isNaN) return double.nan;
    if (x < min) return 1.0;
    if (x > max) return 0.0;
    return (max - x) / (max - min);
  }

  @override
  double inverseCumulativeProbability(num probability) {
    InvalidProbabilityError.check(probability);
    return min + probability * (max - min);
  }

  @override
  double inverseSurvival(num probability) {
    InvalidProbabilityError.check(probability);
    return max - probability * (max - min);
  }

  @override
  double sample({Random? random}) {
    final rng = (random ?? defaultRandom).nextDouble();
    return min + rng * (max - min);
  }

  @override
  bool operator ==(Object other) =>
      other is UniformDistribution && min == other.min && max == other.max;

  @override
  int get hashCode => Object.hash(UniformDistribution, min, max);

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(min, name: 'min')
    ..addValue(max, name: 'max');
}
