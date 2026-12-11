import 'dart:math';

import 'package:more/printer.dart';

import '../../../linear/decomposition/cholesky.dart';
import '../../../linear/matrix.dart';
import '../../../linear/vector.dart';
import '../../../special/gamma.dart';
import '../../../special/utils.dart';
import '../../../type/data_type.dart';
import '../continuous/gamma.dart';
import '../multivariate.dart';
import '../utils.dart';

/// Multivariate Student's t-distribution parameterized by [location] vector μ,
/// positive-definite [shape] matrix Σ, and degrees of freedom [degreesOfFreedom] ν > 0.
///
/// See https://en.wikipedia.org/wiki/Multivariate_t-distribution.
final class MultivariateStudentDistribution
    extends MultivariateDistribution<double> {
  /// Constructs a multivariate Student's t-distribution with [location] μ,
  /// symmetric positive definite [shape] Σ, and [degreesOfFreedom] ν > 0.
  new(Vector<double> location, Matrix<double> shape, this.degreesOfFreedom)
    : _location = location.copy(),
      _shape = shape.copy(),
      dimensions = location.length {
    if (dimensions <= 0) {
      throw ArgumentError.value(
        dimensions,
        'location.length',
        'Dimensions must be positive.',
      );
    }
    if (!degreesOfFreedom.isFinite || degreesOfFreedom <= 0.0) {
      throw ArgumentError.value(
        degreesOfFreedom,
        'dof',
        'Degrees of freedom must be finite and strictly positive.',
      );
    }
    if (dimensions != _shape.rowCount ||
        _shape.rowCount != _shape.columnCount) {
      throw ArgumentError(
        'Location length ($dimensions) must match square shape dimension (${_shape.rowCount}x${_shape.columnCount}).',
      );
    }
    for (var i = 0; i < dimensions; i++) {
      final m = _location.getUnchecked(i);
      if (!m.isFinite) {
        throw ArgumentError.value(
          m,
          'location[$i]',
          'Location must be finite.',
        );
      }
      for (var j = 0; j < dimensions; j++) {
        final c = _shape.getUnchecked(i, j);
        if (!c.isFinite) {
          throw ArgumentError.value(
            c,
            'shape[$i][$j]',
            'Shape entries must be finite.',
          );
        }
      }
    }
    final chol = _shape.cholesky;
    if (!chol.isSymmetricPositiveDefinite) {
      throw ArgumentError('Shape matrix must be symmetric positive definite.');
    }
    _l = chol.l;
    var logDetHalf = 0.0;
    for (var j = 0; j < dimensions; j++) {
      logDetHalf += log(_l.getUnchecked(j, j));
    }
    _logConst =
        logGamma(0.5 * (degreesOfFreedom + dimensions)) -
        logGamma(0.5 * degreesOfFreedom) -
        0.5 * dimensions * log(degreesOfFreedom * pi) -
        logDetHalf;
  }

  /// Constructs a standard multivariate Student's t-distribution centered at
  /// zero with identity shape matrix and [degreesOfFreedom] degrees of freedom.
  factory standard(int dimensions, double degreesOfFreedom) {
    if (dimensions <= 0) {
      throw ArgumentError.value(
        dimensions,
        'dimensions',
        'Dimensions must be positive.',
      );
    }
    return MultivariateStudentDistribution(
      Vector<double>.filled(dimensions, 0.0, type: DataType.float64),
      Matrix<double>.identity(dimensions, type: DataType.float64),
      degreesOfFreedom,
    );
  }

  /// Degrees of freedom ν > 0.
  final double degreesOfFreedom;

  @override
  final int dimensions;

  final Vector<double> _location;
  final Matrix<double> _shape;
  late final Matrix<double> _l;
  late final double _logConst;

  /// The location vector μ.
  Vector<double> get location => _location.copy();

  /// The scatter / shape matrix Σ.
  Matrix<double> get shape => _shape.copy();

  @override
  Vector<double> get mean => degreesOfFreedom > 1.0
      ? _location.copy()
      : Vector<double>.filled(dimensions, double.nan, type: DataType.float64);

  @override
  Matrix<double> get covariance => degreesOfFreedom > 2.0
      ? _shape.scale(degreesOfFreedom / (degreesOfFreedom - 2.0))
      : Matrix<double>.filled(
          dimensions,
          dimensions,
          double.nan,
          type: DataType.float64,
        );

  @override
  double logProbability(Vector<double> x) {
    if (x.length != dimensions) {
      throw ArgumentError(
        'Vector length (${x.length}) must match distribution dimensions ($dimensions).',
      );
    }
    final n = dimensions;
    var hasNonFinite = false;
    for (var i = 0; i < n; i++) {
      final xi = x.getUnchecked(i);
      if (xi.isNaN) return double.nan;
      if (!xi.isFinite) hasNonFinite = true;
    }
    if (hasNonFinite) return double.negativeInfinity;

    var quadForm = 0.0;
    final y = List<double>.filled(n, 0.0);
    for (var i = 0; i < n; i++) {
      var diff = x.getUnchecked(i) - _location.getUnchecked(i);
      for (var j = 0; j < i; j++) {
        diff -= _l.getUnchecked(i, j) * y[j];
      }
      final yVal = diff / _l.getUnchecked(i, i);
      y[i] = yVal;
      quadForm += yVal * yVal;
    }
    return _logConst -
        0.5 * (degreesOfFreedom + n) * log1p(quadForm / degreesOfFreedom);
  }

  @override
  double probability(Vector<double> x) {
    final logP = logProbability(x);
    if (logP.isNaN) return double.nan;
    return logP == double.negativeInfinity ? 0.0 : exp(logP);
  }

  @override
  Vector<double> sample({Random? random}) {
    final rng = random ?? defaultRandom;
    final n = dimensions;
    final z = List<double>.filled(n, 0.0);
    for (var i = 0; i < n; i += 2) {
      double xVal, yVal, rSq;
      do {
        xVal = 2.0 * rng.nextDouble() - 1.0;
        yVal = 2.0 * rng.nextDouble() - 1.0;
        rSq = xVal * xVal + yVal * yVal;
      } while (rSq >= 1.0 || rSq == 0.0);
      final factor = sqrt(-2.0 * log(rSq) / rSq);
      z[i] = xVal * factor;
      if (i + 1 < n) {
        z[i + 1] = yVal * factor;
      }
    }

    final chi2 = GammaDistribution(
      0.5 * degreesOfFreedom,
      2.0,
    ).sample(random: rng);
    final tScale = sqrt(degreesOfFreedom / chi2);
    return Vector<double>.generate(n, (i) {
      var acc = 0.0;
      for (var j = 0; j <= i; j++) {
        acc += _l.getUnchecked(i, j) * z[j];
      }
      return _location.getUnchecked(i) + acc * tScale;
    }, type: DataType.float64);
  }

  @override
  bool operator ==(Object other) =>
      other is MultivariateStudentDistribution &&
      degreesOfFreedom == other.degreesOfFreedom &&
      dimensions == other.dimensions &&
      _location == other._location &&
      _shape == other._shape;

  @override
  int get hashCode => Object.hash(
    MultivariateStudentDistribution,
    _location,
    _shape,
    degreesOfFreedom,
  );

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(dimensions, name: 'dimensions')
    ..addValue(_location, name: 'μ')
    ..addValue(_shape, name: 'Σ')
    ..addValue(degreesOfFreedom, name: 'ν');
}
