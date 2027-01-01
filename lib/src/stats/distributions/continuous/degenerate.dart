import 'dart:math';

import 'package:more/collection.dart';
import 'package:more/printer.dart';

import '../continuous.dart';
import '../errors.dart';
import '../utils.dart';

/// The Degenerate distribution, a continuous probability distribution that is
/// certain to take the value [value].
///
/// See https://en.wikipedia.org/wiki/Degenerate_distribution.
///
/// ```dart
/// final distribution = DegenerateDistribution(10);
/// print(distribution.probability(10));  // 1.0
/// print(distribution.probability(5));  // 0.0
/// ```
final class DegenerateDistribution extends ContinuousDistribution {
  /// A degenerate distribution concentrated at [value].
  new(this.value) {
    if (!value.isFinite) {
      throw ArgumentError.value(value, 'value', 'Value must be finite');
    }
  }

  /// A standard degenerate distribution concentrated at `0`.
  const new standard() : this._(0.0);

  const new _(this.value);

  /// Fits a degenerate distribution to constant finite [samples].
  factory fit(Iterable<num> samples) {
    final list = extractValidatedSamples(samples, normalizeZero: true);
    final point = list.first;
    for (var i = 1; i < list.length; i++) {
      if (list[i] != point) {
        throw ArgumentError.value(
          list[i],
          'samples',
          'Degenerate samples must all be identical ($point)',
        );
      }
    }
    return DegenerateDistribution(point);
  }

  /// The point mass location value.
  final double value;

  @override
  double get lowerBound => value;

  @override
  bool get isLowerBoundOpen => false;

  @override
  double get upperBound => value;

  @override
  bool get isUpperBoundOpen => false;

  @override
  double get mean => value;

  @override
  double get median => value;

  @override
  double get mode => value;

  @override
  double get standardDeviation => 0;

  @override
  double get variance => 0;

  @override
  double get skewness => double.nan;

  @override
  double get excessKurtosis => double.nan;

  @override
  double probability(double x) =>
      x.isNaN ? double.nan : (x == value ? 1.0 : 0.0);

  @override
  double logProbability(double x) =>
      x.isNaN ? double.nan : (x == value ? 0.0 : double.negativeInfinity);

  @override
  double cumulativeProbability(double x) =>
      x.isNaN ? double.nan : (x < value ? 0.0 : 1.0);

  @override
  double survival(double x) => x.isNaN ? double.nan : (x < value ? 1.0 : 0.0);

  @override
  double inverseCumulativeProbability(num probability) {
    InvalidProbabilityError.check(probability);
    return value;
  }

  @override
  double inverseSurvival(num probability) {
    InvalidProbabilityError.check(probability);
    return value;
  }

  @override
  double sample({Random? random}) => value;

  @override
  Iterable<double> samples({Random? random}) => repeat(value);

  @override
  bool operator ==(Object other) =>
      other is DegenerateDistribution && value == other.value;

  @override
  int get hashCode => Object.hash(DegenerateDistribution, value);

  @override
  ObjectPrinter get toStringPrinter =>
      super.toStringPrinter..addValue(value, name: 'value');
}
