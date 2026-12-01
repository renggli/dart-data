import 'dart:math' as math;

import '../../type/data_type.dart';
import '../matrix.dart';
import 'eigenvalue.dart';
import 'lu.dart';
import 'norm.dart';

/// Transcendental matrix functions (`expm`, `sqrtm`, `logm`) on square real
/// matrices.
extension MatrixFunctionsExtension<T extends num> on Matrix<T> {
  /// Computes the matrix exponential `exp(A) = sum_{k=0}^infinity A^k / k!`.
  ///
  /// Uses Higham's scaling-and-squaring algorithm with Padé approximants of
  /// degrees `3, 5, 7, 9, 13` chosen dynamically from the 1-norm of `A`, routing
  /// matrix products and solves through accelerated BLAS/LAPACK kernels.
  ///
  /// Throws [ArgumentError] if this matrix is not square.
  ///
  /// ```dart
  /// final a = Matrix<double>.diagonal([0.0, 1.0]);
  /// final e = a.expm(); // diag(1.0, e)
  /// ```
  Matrix<double> expm() {
    _requireSquare('expm');
    final n = rowCount;
    if (n == 0) {
      return Matrix<double>.filled(0, 0, 0.0, type: DataType.float64);
    }
    final a = toDoubleMatrix();
    if (!_allFinite(a)) {
      return Matrix<double>.filled(n, n, double.nan, type: DataType.float64);
    }

    final normA = a.norm1;
    if (normA == 0.0) {
      return Matrix<double>.identity(n, type: DataType.float64);
    }

    const theta = [
      1.495585217958292e-2, // degree 3
      2.539398330063230e-1, // degree 5
      9.504178996162932e-1, // degree 7
      2.097847961257068e0, // degree 9
      5.371920351148152e0, // degree 13
    ];
    const padeCoeffs = [
      [120.0, 60.0, 12.0, 1.0],
      [30240.0, 15120.0, 3360.0, 420.0, 30.0, 1.0],
      [17297280.0, 8648640.0, 1995840.0, 277200.0, 25200.0, 1512.0, 56.0, 1.0],
      [
        17643225600.0,
        8821612800.0,
        2075673600.0,
        302702400.0,
        30270240.0,
        2162160.0,
        110880.0,
        3960.0,
        90.0,
        1.0,
      ],
      [
        64764752532480000.0,
        32382376266240000.0,
        7771770303897600.0,
        1187353796428800.0,
        129060195264000.0,
        10559470521600.0,
        670442572800.0,
        33522128640.0,
        1323241920.0,
        40840800.0,
        960960.0,
        16380.0,
        182.0,
        1.0,
      ],
    ];

    final eye = Matrix<double>.identity(n, type: DataType.float64);
    late Matrix<double> u;
    late Matrix<double> v;
    var squarings = 0;

    var chosen = -1;
    for (var idx = 0; idx < 4; idx++) {
      if (normA <= theta[idx]) {
        chosen = idx;
        break;
      }
    }

    if (chosen >= 0) {
      final coeffs = padeCoeffs[chosen];
      final a2 = a * a;
      final degree = coeffs.length - 1;
      var uPoly = eye.scale(coeffs[1]);
      var vPoly = eye.scale(coeffs[0]);
      var power = a2;
      for (var k = 2; k <= degree; k += 2) {
        if (k > 2) power = power * a2;
        vPoly = vPoly + power.scale(coeffs[k]);
        if (k + 1 <= degree) {
          uPoly = uPoly + power.scale(coeffs[k + 1]);
        }
      }
      u = a * uPoly;
      v = vPoly;
    } else {
      final ratio = normA / theta[4];
      if (ratio > 1.0) {
        squarings = math.max(0, (math.log(ratio) / math.ln2).ceil());
      }
      final b = squarings > 0
          ? a.scale(math.pow(2.0, -squarings).toDouble())
          : a;
      final b2 = b * b;
      final b4 = b2 * b2;
      final b6 = b2 * b4;
      final c = padeCoeffs[4];

      final uInner = b6.scale(c[13]) + b4.scale(c[11]) + b2.scale(c[9]);
      final uPoly =
          b6 * uInner +
          b6.scale(c[7]) +
          b4.scale(c[5]) +
          b2.scale(c[3]) +
          eye.scale(c[1]);
      u = b * uPoly;

      final vInner = b6.scale(c[12]) + b4.scale(c[10]) + b2.scale(c[8]);
      v =
          b6 * vInner +
          b6.scale(c[6]) +
          b4.scale(c[4]) +
          b2.scale(c[2]) +
          eye.scale(c[0]);
    }

    var r = (v - u).solve(v + u);
    for (var i = 0; i < squarings; i++) {
      r = r * r;
    }
    return r;
  }

  /// Computes the principal real matrix square root `X` such that `X * X = A`.
  ///
  /// For symmetric matrices with non-negative eigenvalues, computes `X` via
  /// spectral eigendecomposition (`V * diag(sqrt(lambda)) * V^T`). For general
  /// square matrices, executes product-scaled Denman-Beavers iteration.
  ///
  /// Throws [ArgumentError] if this matrix is not square, or [StateError] if no
  /// real principal square root exists or iteration fails to converge.
  Matrix<double> sqrtm({int maxIterations = 100, double tolerance = 1e-12}) {
    _requireSquare('sqrtm');
    if (maxIterations <= 0) {
      throw ArgumentError.value(
        maxIterations,
        'maxIterations',
        'maxIterations must be positive.',
      );
    }
    if (tolerance.isNaN || tolerance <= 0.0) {
      throw ArgumentError.value(
        tolerance,
        'tolerance',
        'Tolerance must be positive and finite.',
      );
    }

    final n = rowCount;
    if (n == 0) {
      return Matrix<double>.filled(0, 0, 0.0, type: DataType.float64);
    }
    final a = toDoubleMatrix();
    if (!_allFinite(a)) {
      return Matrix<double>.filled(n, n, double.nan, type: DataType.float64);
    }

    if (_isSymmetric(a)) {
      final eig = EigenvalueDecomposition(a);
      final lam = eig.realEigenvalues;
      var maxAbs = 1.0;
      for (var i = 0; i < n; i++) {
        maxAbs = math.max(maxAbs, lam[i].abs());
      }
      final negTol = -1e-10 * maxAbs;
      final diagSqrt = Matrix<double>.filled(n, n, 0.0, type: DataType.float64);
      for (var i = 0; i < n; i++) {
        if (lam[i] < negTol) {
          throw StateError(
            'Matrix has negative real eigenvalue (${lam[i]}); real principal square root does not exist.',
          );
        }
        diagSqrt.setUnchecked(i, i, lam[i] > 0.0 ? math.sqrt(lam[i]) : 0.0);
      }
      final v = eig.v;
      return v * diagSqrt * v.transposed;
    }

    var y = a;
    var z = Matrix<double>.identity(n, type: DataType.float64);

    for (var iter = 0; iter < maxIterations; iter++) {
      final luY = LuDecomposition<double>(y);
      final luZ = LuDecomposition<double>(z);
      if (!luY.isNonsingular || !luZ.isNonsingular) {
        throw StateError(
          'Matrix is singular or near-singular during sqrtm Denman-Beavers iteration.',
        );
      }
      final gamma = _denmanBeaversScale(luY, luZ, n);
      final yInv = luY.inverse;
      final zInv = luZ.inverse;

      final yNext = (y.scale(gamma) + zInv.scale(1.0 / gamma)).scale(0.5);
      final zNext = (z.scale(gamma) + yInv.scale(1.0 / gamma)).scale(0.5);

      final diff = (yNext - y).normFrobenius;
      final yNorm = yNext.normFrobenius;
      y = yNext;
      z = zNext;
      if (diff <= tolerance * math.max(1.0, yNorm)) {
        return y;
      }
    }

    throw StateError(
      'Matrix sqrtm failed to converge within $maxIterations iterations.',
    );
  }

  /// Computes the principal real matrix logarithm `X` such that `exp(X) = A`.
  ///
  /// For symmetric positive-definite matrices, computes `X` via spectral
  /// eigendecomposition (`V * diag(log(lambda)) * V^T`). For general real
  /// invertible matrices with no non-positive real eigenvalues, uses inverse
  /// scaling-and-squaring (`B <- sqrtm(B)` until `||B - I||_1 < 0.25`) paired
  /// with 8-point Gauss-Legendre quadrature on `[0, 1]`.
  ///
  /// Throws [ArgumentError] if this matrix is not square, or [StateError] if
  /// no real principal logarithm exists or scaling fails to contract.
  Matrix<double> logm({int maxSquarings = 64, double tolerance = 1e-12}) {
    _requireSquare('logm');
    if (maxSquarings <= 0) {
      throw ArgumentError.value(
        maxSquarings,
        'maxSquarings',
        'maxSquarings must be positive.',
      );
    }
    if (tolerance.isNaN || tolerance <= 0.0) {
      throw ArgumentError.value(
        tolerance,
        'tolerance',
        'Tolerance must be positive and finite.',
      );
    }

    final n = rowCount;
    if (n == 0) {
      return Matrix<double>.filled(0, 0, 0.0, type: DataType.float64);
    }
    final a = toDoubleMatrix();
    if (!_allFinite(a)) {
      return Matrix<double>.filled(n, n, double.nan, type: DataType.float64);
    }

    if (_isSymmetric(a)) {
      final eig = EigenvalueDecomposition(a);
      final lam = eig.realEigenvalues;
      final diagLog = Matrix<double>.filled(n, n, 0.0, type: DataType.float64);
      for (var i = 0; i < n; i++) {
        if (lam[i] <= 0.0) {
          throw StateError(
            'Matrix is not positive definite (eigenvalue ${lam[i]}); real principal logarithm does not exist.',
          );
        }
        diagLog.setUnchecked(i, i, math.log(lam[i]));
      }
      final v = eig.v;
      return v * diagLog * v.transposed;
    }

    final eye = Matrix<double>.identity(n, type: DataType.float64);
    var b = a;
    var squarings = 0;
    while ((b - eye).norm1 >= 0.25) {
      if (squarings >= maxSquarings) {
        throw StateError(
          'Matrix logm failed to contract ||B - I||_1 < 0.25 within $maxSquarings square roots.',
        );
      }
      b = b.sqrtm(tolerance: tolerance);
      squarings++;
    }

    // 8-point Gauss-Legendre nodes and weights mapped to [0, 1].
    const glNodes = [
      0.019855071751231884,
      0.10166676129318663,
      0.2372337950418355,
      0.40828267875217506,
      0.5917173212478249,
      0.7627662049581645,
      0.8983332387068134,
      0.9801449282487681,
    ];
    const glWeights = [
      0.05061426814518813,
      0.11119051722668724,
      0.15685332293894364,
      0.18134189168918098,
      0.18134189168918098,
      0.15685332293894364,
      0.11119051722668724,
      0.05061426814518813,
    ];

    final x = b - eye;
    var acc = Matrix<double>.filled(n, n, 0.0, type: DataType.float64);
    for (var i = 0; i < glNodes.length; i++) {
      final mat = eye + x.scale(glNodes[i]);
      final term = mat.solve(x);
      acc = acc + term.scale(glWeights[i]);
    }
    return squarings > 0 ? acc.scale(math.pow(2.0, squarings).toDouble()) : acc;
  }

  void _requireSquare(String name) {
    if (rowCount != columnCount) {
      throw ArgumentError(
        'Matrix.$name requires a square matrix, got ($rowCount x $columnCount).',
      );
    }
  }
}

bool _allFinite(Matrix<double> a) {
  for (var r = 0; r < a.rowCount; r++) {
    for (var c = 0; c < a.columnCount; c++) {
      if (!a.getUnchecked(r, c).isFinite) return false;
    }
  }
  return true;
}

bool _isSymmetric(Matrix<double> a) {
  final n = a.rowCount;
  for (var r = 0; r < n; r++) {
    for (var c = r + 1; c < n; c++) {
      final aij = a.getUnchecked(r, c);
      final aji = a.getUnchecked(c, r);
      final scale = math.max(1.0, math.max(aij.abs(), aji.abs()));
      if ((aij - aji).abs() > 1e-12 * scale) return false;
    }
  }
  return true;
}

double _denmanBeaversScale(
  LuDecomposition<double> luY,
  LuDecomposition<double> luZ,
  int n,
) {
  final uY = luY.upper;
  final uZ = luZ.upper;
  var logAbsDet = 0.0;
  for (var i = 0; i < n; i++) {
    final dy = uY.getUnchecked(i, i).abs();
    final dz = uZ.getUnchecked(i, i).abs();
    if (dy <= 0.0 || dz <= 0.0 || !dy.isFinite || !dz.isFinite) {
      return 1.0;
    }
    logAbsDet += math.log(dy) + math.log(dz);
  }
  final gamma = math.exp(-logAbsDet / (2.0 * n));
  return gamma.isFinite && gamma > 0.0 ? gamma : 1.0;
}
