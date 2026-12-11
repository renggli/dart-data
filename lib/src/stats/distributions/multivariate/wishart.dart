import 'dart:math';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:more/printer.dart';

import '../../../linear/decomposition/cholesky.dart';
import '../../../linear/matrix.dart';
import '../../../special/gamma.dart';
import '../../../type/data_type.dart';
import '../continuous/gamma.dart';
import '../utils.dart';

/// Wishart probability distribution `W_p(V, ν)` over symmetric positive
/// definite `p × p` matrices, parameterized by scale matrix [scale] `V` and
/// degrees of freedom [degreesOfFreedom] `ν > p - 1`.
///
/// See https://en.wikipedia.org/wiki/Wishart_distribution.
@immutable
final class WishartDistribution with ToStringPrinter {
  /// Constructs a Wishart distribution with symmetric positive definite [scale]
  /// matrix `V` (`p × p`) and degrees of freedom [degreesOfFreedom] `ν > p - 1`.
  new(Matrix<double> scale, this.degreesOfFreedom)
    : _scale = scale.copy(),
      dimensions = scale.rowCount {
    if (dimensions <= 0 || _scale.rowCount != _scale.columnCount) {
      throw ArgumentError(
        'Scale matrix must be non-empty square (got ${_scale.rowCount}x${_scale.columnCount}).',
      );
    }
    if (!degreesOfFreedom.isFinite || degreesOfFreedom <= dimensions - 1) {
      throw ArgumentError.value(
        degreesOfFreedom,
        'dof',
        'Degrees of freedom must satisfy ν > p - 1 (${dimensions - 1}).',
      );
    }
    for (var i = 0; i < dimensions; i++) {
      for (var j = 0; j < dimensions; j++) {
        final v = _scale.getUnchecked(i, j);
        if (!v.isFinite) {
          throw ArgumentError.value(
            v,
            'scale[$i][$j]',
            'Scale matrix entries must be finite.',
          );
        }
      }
    }
    final chol = _scale.cholesky;
    if (!chol.isSymmetricPositiveDefinite) {
      throw ArgumentError('Scale matrix must be symmetric positive definite.');
    }
    _l = chol.l;
    var logDetHalf = 0.0;
    for (var i = 0; i < dimensions; i++) {
      logDetHalf += log(_l.getUnchecked(i, i));
    }
    final logDetV = 2.0 * logDetHalf;
    var logGammaP = 0.25 * dimensions * (dimensions - 1) * log(pi);
    for (var j = 1; j <= dimensions; j++) {
      logGammaP += logGamma(0.5 * (degreesOfFreedom + 1.0 - j));
    }
    _logNorm =
        -0.5 * degreesOfFreedom * dimensions * ln2 -
        0.5 * degreesOfFreedom * logDetV -
        logGammaP;
  }

  /// Dimension `p` of the `p × p` matrix draws.
  final int dimensions;

  /// Degrees of freedom `ν > p - 1`.
  final double degreesOfFreedom;

  final Matrix<double> _scale;
  late final Matrix<double> _l;
  late final double _logNorm;

  /// The positive-definite scale matrix `V`.
  Matrix<double> get scale => _scale.copy();

  /// The expected matrix `E[X] = ν V`.
  Matrix<double> get mean => _scale.scale(degreesOfFreedom);

  /// The mode `(ν - p - 1) V` when `ν >= p + 1`, or `NaN` matrix otherwise.
  Matrix<double> get mode => degreesOfFreedom >= dimensions + 1
      ? _scale.scale(degreesOfFreedom - dimensions - 1.0)
      : Matrix<double>.filled(
          dimensions,
          dimensions,
          double.nan,
          type: DataType.float64,
        );

  /// Entrywise variance matrix where `Var(X_ij) = ν (V_ij² + V_ii V_jj)`.
  Matrix<double> get variance =>
      Matrix<double>.generate(dimensions, dimensions, (r, c) {
        final vrc = _scale.getUnchecked(r, c);
        final vrr = _scale.getUnchecked(r, r);
        final vcc = _scale.getUnchecked(c, c);
        return degreesOfFreedom * (vrc * vrc + vrr * vcc);
      }, type: DataType.float64);

  /// Evaluates the natural logarithm of the Wishart probability density at [x].
  ///
  /// Throws an [ArgumentError] if [x] does not have shape
  /// `dimensions × dimensions`. Returns `double.nan` if [x] contains `NaN`, or
  /// `double.negativeInfinity` if [x] is non-finite or not symmetric positive
  /// definite.
  double logProbability(Matrix<double> x) {
    if (x.rowCount != dimensions || x.columnCount != dimensions) {
      throw ArgumentError(
        'Matrix shape (${x.rowCount}x${x.columnCount}) must match ${dimensions}x$dimensions.',
      );
    }
    var hasNonFinite = false;
    for (var i = 0; i < dimensions; i++) {
      for (var j = 0; j < dimensions; j++) {
        final v = x.getUnchecked(i, j);
        if (v.isNaN) return double.nan;
        if (!v.isFinite) hasNonFinite = true;
      }
    }
    if (hasNonFinite) return double.negativeInfinity;

    final xChol = x.cholesky;
    if (!xChol.isSymmetricPositiveDefinite) {
      return double.negativeInfinity;
    }
    final lx = xChol.l;
    var logDetXHalf = 0.0;
    for (var i = 0; i < dimensions; i++) {
      logDetXHalf += log(lx.getUnchecked(i, i));
    }
    final logDetX = 2.0 * logDetXHalf;

    // tr(V^{-1} X) = || L_V^{-1} L_X ||_F^2 via lower-triangular forward solve.
    var traceInvVX = 0.0;
    final colBuf = Float64List(dimensions);
    for (var col = 0; col < dimensions; col++) {
      for (var i = col; i < dimensions; i++) {
        var sum = lx.getUnchecked(i, col);
        for (var k = col; k < i; k++) {
          sum -= _l.getUnchecked(i, k) * colBuf[k];
        }
        final val = sum / _l.getUnchecked(i, i);
        colBuf[i] = val;
        traceInvVX += val * val;
      }
    }

    return _logNorm +
        0.5 * (degreesOfFreedom - dimensions - 1.0) * logDetX -
        0.5 * traceInvVX;
  }

  /// Evaluates the Wishart probability density at [x].
  double probability(Matrix<double> x) {
    final logP = logProbability(x);
    if (logP.isNaN) return double.nan;
    return logP == double.negativeInfinity ? 0.0 : exp(logP);
  }

  /// Draws a symmetric positive definite random matrix via Bartlett's
  /// decomposition.
  Matrix<double> sample({Random? random}) {
    final rng = random ?? defaultRandom;
    final p = dimensions;
    final a = Matrix<double>.filled(p, p, 0.0, type: DataType.float64);

    for (var i = 0; i < p; i++) {
      final chi2 = GammaDistribution(
        0.5 * (degreesOfFreedom - i),
        2.0,
      ).sample(random: rng);
      a.setUnchecked(i, i, sqrt(chi2));
      for (var j = 0; j < i; j++) {
        // Standard normal draw via Box-Muller.
        double u1, u2, rSq;
        do {
          u1 = 2.0 * rng.nextDouble() - 1.0;
          u2 = 2.0 * rng.nextDouble() - 1.0;
          rSq = u1 * u1 + u2 * u2;
        } while (rSq >= 1.0 || rSq == 0.0);
        a.setUnchecked(i, j, u1 * sqrt(-2.0 * log(rSq) / rSq));
      }
    }

    // B = L_V * A (lower triangular)
    final b = Matrix<double>.filled(p, p, 0.0, type: DataType.float64);
    for (var i = 0; i < p; i++) {
      for (var j = 0; j <= i; j++) {
        var acc = 0.0;
        for (var k = j; k <= i; k++) {
          acc += _l.getUnchecked(i, k) * a.getUnchecked(k, j);
        }
        b.setUnchecked(i, j, acc);
      }
    }

    // X = B * B^T (explicitly symmetric)
    final result = Matrix<double>.filled(p, p, 0.0, type: DataType.float64);
    for (var i = 0; i < p; i++) {
      for (var j = i; j < p; j++) {
        var acc = 0.0;
        for (var k = 0; k <= i; k++) {
          acc += b.getUnchecked(i, k) * b.getUnchecked(j, k);
        }
        result.setUnchecked(i, j, acc);
        if (i != j) {
          result.setUnchecked(j, i, acc);
        }
      }
    }
    return result;
  }

  /// Generates an infinite sequence of Wishart random matrices.
  Iterable<Matrix<double>> samples({Random? random}) sync* {
    for (;;) {
      yield sample(random: random);
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WishartDistribution &&
          degreesOfFreedom == other.degreesOfFreedom &&
          dimensions == other.dimensions &&
          _scale == other._scale;

  @override
  int get hashCode =>
      Object.hash(WishartDistribution, _scale, degreesOfFreedom);

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(dimensions, name: 'dimensions')
    ..addValue(_scale, name: 'scale')
    ..addValue(degreesOfFreedom, name: 'dof');
}
