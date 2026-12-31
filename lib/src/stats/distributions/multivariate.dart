import 'dart:math';

import 'package:meta/meta.dart';
import 'package:more/printer.dart' show ToStringPrinter;

import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import 'utils.dart';

/// Abstract base class representing a multivariate probability distribution
/// over vectors of [T].
@immutable
abstract base class MultivariateDistribution<T extends num>
    with ToStringPrinter {
  /// Abstract constant constructor for subclassing [MultivariateDistribution].
  const new();

  /// The number of dimensions / variables in this distribution.
  int get dimensions;

  /// The expected value vector of the distribution.
  Vector<double> get mean;

  /// The covariance matrix of the distribution.
  Matrix<double> get covariance;

  /// Returns the probability density (or probability mass) at [x].
  double probability(Vector<T> x) => probabilityFromLog(logProbability(x));

  /// Returns the natural logarithm of the probability density (or mass) at [x].
  double logProbability(Vector<T> x);

  /// Draws a single pseudo-random sample vector from the distribution.
  Vector<T> sample({Random? random});

  /// Generates an infinite sequence of pseudo-random sample vectors from the
  /// distribution.
  Iterable<Vector<T>> samples({Random? random}) sync* {
    for (;;) {
      yield sample(random: random);
    }
  }
}

/// Computes the squared Mahalanobis distance `(x - center)^T (L L^T)^{-1} (x - center)`
/// using forward substitution on the lower-triangular Cholesky factor [choleskyL].
///
/// Throws [ArgumentError] if `x.length != center.length`. Returns `double.nan`
/// if [x] contains `NaN`, or `double.infinity` if [x] contains an infinite entry.
double mahalanobisSquared(
  Vector<double> x,
  Vector<double> center,
  Matrix<double> choleskyL,
) {
  final n = center.length;
  if (x.length != n) {
    throw ArgumentError(
      'Vector length (${x.length}) must match distribution dimensions ($n).',
    );
  }
  var hasNonFinite = false;
  for (var i = 0; i < n; i++) {
    final xi = x.getUnchecked(i);
    if (xi.isNaN) return double.nan;
    if (!xi.isFinite) hasNonFinite = true;
  }
  if (hasNonFinite) return double.infinity;

  var quadForm = 0.0;
  final y = List<double>.filled(n, 0.0);
  for (var i = 0; i < n; i++) {
    var diff = x.getUnchecked(i) - center.getUnchecked(i);
    for (var j = 0; j < i; j++) {
      diff -= choleskyL.getUnchecked(i, j) * y[j];
    }
    final yVal = diff / choleskyL.getUnchecked(i, i);
    y[i] = yVal;
    quadForm += yVal * yVal;
  }
  return quadForm;
}
