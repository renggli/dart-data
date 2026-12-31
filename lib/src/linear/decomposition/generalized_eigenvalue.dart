import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../tensor/layout.dart';
import '../../tensor/tensor.dart';
import '../../type/data_type.dart';
import '../matrix.dart';
import '../vector.dart';
import 'cholesky.dart';
import 'eigenvalue.dart';

/// Extension methods providing generalized eigenvalue decomposition on numeric
/// matrices.
extension GeneralizedEigenvalueMatrixExtension<T extends num> on Matrix<T> {
  /// Solves the generalized eigenvalue problem `A * v = lambda * B * v` for
  /// this square matrix `A` and square matrix [b].
  GeneralizedEigenvalueDecomposition generalizedEigenvalue(Matrix<num> b) =>
      GeneralizedEigenvalueDecomposition(toDoubleMatrix(), b.toDoubleMatrix());
}

/// Generalized eigenvalue decomposition solving `A * v = lambda * B * v`
/// (equivalently `beta * A * v = alpha * B * v`) for real square matrices `A`
/// and `B`.
///
/// When `A` is symmetric and `B` is symmetric positive definite, uses a
/// Cholesky reduction (`B = L * L^T`) to the symmetric standard eigenproblem
/// `L^-1 * A * L^-T`, producing real eigenvalues and `B`-orthonormal
/// eigenvectors (`V^T * B * V = I`).
///
/// For general matrix pencils `(A, B)` (including non-symmetric `A`,
/// indefinite `B`, or singular `B`), uses the Moler-Stewart QZ algorithm
/// (generalized real Schur decomposition `A = Q * S * Z^T`, `B = Q * T * Z^T`)
/// followed by triangular back-substitution for right eigenvectors.
///
/// Finite eigenvalues are given by `lambda_i = alpha_i / beta_i`; singular
/// pencils with `beta_i == 0` and `alpha_i != 0` represent infinite
/// eigenvalues.
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [6.0, 2.0],
///   [2.0, 3.0],
/// ]);
/// final b = Matrix<double>.fromRows([
///   [2.0, 0.0],
///   [0.0, 1.0],
/// ]);
/// final geig = a.generalizedEigenvalue(b);
/// print(geig.eigenvalues); // [1.0, 5.0]
/// ```
final class GeneralizedEigenvalueDecomposition {
  /// Solves `A * v = lambda * B * v` for real square matrices [a] and [b].
  ///
  /// Throws [ArgumentError] if [a] or [b] is not square or their dimensions
  /// differ.
  new(Matrix<num> a, Matrix<num> b)
    : _n = a.columnCount,
      _alphas = List<Complex>.filled(a.columnCount, Complex.zero),
      _betas = Float64List(a.columnCount),
      _eigenvectors = Matrix<Complex>.filled(
        a.columnCount,
        a.columnCount,
        Complex.zero,
        type: DataType.complex,
      ) {
    if (a.rowCount != a.columnCount) {
      throw ArgumentError(
        'Matrix A must be square, got ${a.rowCount} x ${a.columnCount}.',
      );
    }
    if (b.rowCount != b.columnCount) {
      throw ArgumentError(
        'Matrix B must be square, got ${b.rowCount} x ${b.columnCount}.',
      );
    }
    if (a.rowCount != b.rowCount) {
      throw ArgumentError(
        'Matrices A (${a.rowCount} x ${a.columnCount}) and B '
        '(${b.rowCount} x ${b.columnCount}) must have the same dimensions.',
      );
    }
    if (_n == 0) {
      _isSymmetricDefinite = true;
      return;
    }

    final aDouble = a.toDoubleMatrix();
    final bDouble = b.toDoubleMatrix();
    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        if (!aDouble.getUnchecked(i, j).isFinite ||
            !bDouble.getUnchecked(i, j).isFinite) {
          _isSymmetricDefinite = false;
          _fillNaN();
          return;
        }
      }
    }

    // Fast path: symmetric A and symmetric positive-definite B.
    if (_isSymmetric(aDouble) && _isSymmetric(bDouble)) {
      final chol = CholeskyDecomposition<double>(bDouble);
      if (chol.isSymmetricPositiveDefinite) {
        _isSymmetricDefinite = true;
        _solveSymmetricDefinite(aDouble, chol.l);
        return;
      }
    }

    _isSymmetricDefinite = false;
    _solveGeneralQz(aDouble, bDouble);
  }

  final int _n;
  late final bool _isSymmetricDefinite;
  final List<Complex> _alphas;
  final Float64List _betas;
  final Matrix<Complex> _eigenvectors;

  /// Whether the symmetric positive-definite Cholesky reduction was used.
  bool get isSymmetricDefinite => _isSymmetricDefinite;

  /// Numerators `alpha_i` of the generalized eigenvalues `alpha_i / beta_i`.
  List<Complex> get alphas => List<Complex>.unmodifiable(_alphas);

  /// Denominators `beta_i >= 0` of the generalized eigenvalues
  /// `alpha_i / beta_i`.
  Vector<double> get betas => Vector<double>(
    Tensor<double>.internal(
      type: DataType.float64,
      layout: Layout(shape: [_n]),
      data: Float64List.fromList(_betas),
    ),
  );

  /// Generalized eigenvalues `lambda_i = alpha_i / beta_i`.
  ///
  /// When `beta_i == 0` and `alpha_i != 0`, returns `Complex(double.infinity, 0)`.
  List<Complex> get eigenvalues => [
    for (var i = 0; i < _n; i++)
      if (_betas[i] == 0.0 && _alphas[i].abs() == 0.0)
        const Complex(double.nan, double.nan)
      else if (_betas[i] == 0.0)
        const Complex(double.infinity, 0.0)
      else
        Complex(_alphas[i].a / _betas[i], _alphas[i].b / _betas[i]),
  ];

  /// Right eigenvector matrix whose column `j` satisfies
  /// `beta_j * A * v_j = alpha_j * B * v_j`.
  Matrix<Complex> get eigenvectors => _eigenvectors.copy();

  void _solveSymmetricDefinite(Matrix<double> a, Matrix<double> l) {
    // 1. Solve L * Y = A for Y = L^-1 * A.
    final y = Float64List(_n * _n);
    for (var col = 0; col < _n; col++) {
      for (var i = 0; i < _n; i++) {
        var sum = a.getUnchecked(i, col);
        for (var k = 0; k < i; k++) {
          sum -= l.getUnchecked(i, k) * y[k * _n + col];
        }
        y[i * _n + col] = sum / l.getUnchecked(i, i);
      }
    }

    // 2. Solve L * C^T = Y^T => C = Y * L^-T, then symmetrize.
    final c = Matrix<double>.filled(_n, _n, 0.0, type: DataType.float64);
    final cBuf = Float64List(_n * _n);
    for (var row = 0; row < _n; row++) {
      for (var j = 0; j < _n; j++) {
        var sum = y[row * _n + j];
        for (var k = 0; k < j; k++) {
          sum -= l.getUnchecked(j, k) * cBuf[row * _n + k];
        }
        cBuf[row * _n + j] = sum / l.getUnchecked(j, j);
      }
    }
    for (var i = 0; i < _n; i++) {
      for (var j = i; j < _n; j++) {
        final sym = 0.5 * (cBuf[i * _n + j] + cBuf[j * _n + i]);
        c.setUnchecked(i, j, sym);
        c.setUnchecked(j, i, sym);
      }
    }

    // 3. Solve symmetric standard eigenproblem C * U = U * Lambda.
    final eig = EigenvalueDecomposition(c);
    final vals = eig.realEigenvalues;
    final u = eig.v;

    // 4. Back-solve L^T * V = U so V^T * B * V = I.
    for (var col = 0; col < _n; col++) {
      _alphas[col] = Complex(vals.getUnchecked(col), 0.0);
      _betas[col] = 1.0;
      final vCol = Float64List(_n);
      for (var i = _n - 1; i >= 0; i--) {
        var sum = u.getUnchecked(i, col);
        for (var k = i + 1; k < _n; k++) {
          sum -= l.getUnchecked(k, i) * vCol[k];
        }
        vCol[i] = sum / l.getUnchecked(i, i);
      }
      for (var i = 0; i < _n; i++) {
        _eigenvectors.setUnchecked(i, col, Complex(vCol[i], 0.0));
      }
    }
  }

  void _solveGeneralQz(Matrix<double> a, Matrix<double> b) {
    final s = Float64List(_n * _n);
    final t = Float64List(_n * _n);
    final q = Float64List(_n * _n);
    final z = Float64List(_n * _n);
    for (var i = 0; i < _n; i++) {
      q[i * _n + i] = 1.0;
      z[i * _n + i] = 1.0;
      for (var j = 0; j < _n; j++) {
        s[i * _n + j] = a.getUnchecked(i, j);
        t[i * _n + j] = b.getUnchecked(i, j);
      }
    }

    if (_n == 1) {
      var alpha = s[0];
      var beta = t[0];
      if (beta < 0.0) {
        alpha = -alpha;
        beta = -beta;
      }
      _alphas[0] = Complex(alpha, 0.0);
      _betas[0] = beta;
      _eigenvectors.setUnchecked(0, 0, Complex.one);
      return;
    }

    // 1. Reduce (A, B) to Hessenberg-triangular form (S, T).
    _reduceHessenbergTriangular(_n, s, t, q, z);

    // 2. Moler-Stewart implicit QZ iteration to generalized real Schur form.
    if (!_qzIterate(_n, s, t, q, z)) {
      _fillNaN();
      return;
    }

    // 3. Extract (alpha, beta) from 1x1 and 2x2 diagonal blocks of (S, T).
    final blockSizes = <int>[];
    var idx = 0;
    while (idx < _n) {
      if (idx + 1 < _n && s[(idx + 1) * _n + idx] != 0.0) {
        // Attempt to split real 2x2 block or extract complex conjugate pair.
        final split = _resolve2x2Block(_n, idx, s, t, q, z);
        if (split) {
          _extract1x1(idx, s, t);
          _extract1x1(idx + 1, s, t);
          blockSizes
            ..add(1)
            ..add(1);
        } else {
          _extract2x2Complex(idx, s, t);
          blockSizes.add(2);
        }
        idx += 2;
      } else {
        _extract1x1(idx, s, t);
        blockSizes.add(1);
        idx++;
      }
    }

    // 4. Compute right eigenvectors via back-substitution in Schur coordinates.
    _computeRightEigenvectors(_n, s, t, z, _alphas, _betas, _eigenvectors);
  }

  void _extract1x1(int i, Float64List s, Float64List t) {
    var alpha = s[i * _n + i];
    var beta = t[i * _n + i];
    if (beta < 0.0) {
      alpha = -alpha;
      beta = -beta;
    }
    _alphas[i] = Complex(alpha, 0.0);
    _betas[i] = beta;
  }

  void _extract2x2Complex(int i, Float64List s, Float64List t) {
    final a11 = s[i * _n + i];
    final a12 = s[i * _n + i + 1];
    final a21 = s[(i + 1) * _n + i];
    final a22 = s[(i + 1) * _n + i + 1];
    final b11 = t[i * _n + i];
    final b12 = t[i * _n + i + 1];
    final b22 = t[(i + 1) * _n + i + 1];

    // Solve det(S2 - lambda * T2) = c2 * lambda^2 + c1 * lambda + c0 = 0.
    final c2 = b11 * b22;
    final c1 = -(a11 * b22 + a22 * b11 - a21 * b12);
    final c0 = a11 * a22 - a12 * a21;
    final disc = c1 * c1 - 4.0 * c2 * c0;
    if (c2 == 0.0) {
      _alphas[i] = Complex(a11, 0.0);
      _betas[i] = b11.abs();
      _alphas[i + 1] = Complex(a22, 0.0);
      _betas[i + 1] = b22.abs();
      return;
    }
    final sign = c2 < 0.0 ? -1.0 : 1.0;
    final beta = 2.0 * c2.abs();
    final re = -c1 * sign;
    final im = disc < 0.0 ? math.sqrt(-disc) : 0.0;
    // Scale (alpha, beta) to unit-ish beta for numerical readability.
    final scale = beta > 0.0 ? 1.0 / beta : 1.0;
    _alphas[i] = Complex(re * scale, im * scale);
    _betas[i] = 1.0;
    _alphas[i + 1] = Complex(re * scale, -im * scale);
    _betas[i + 1] = 1.0;
  }

  void _fillNaN() {
    for (var i = 0; i < _n; i++) {
      _alphas[i] = const Complex(double.nan, double.nan);
      _betas[i] = double.nan;
      for (var j = 0; j < _n; j++) {
        _eigenvectors.setUnchecked(i, j, const Complex(double.nan, double.nan));
      }
    }
  }
}

bool _isSymmetric(Matrix<double> m) {
  final n = m.rowCount;
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      if (m.getUnchecked(i, j) != m.getUnchecked(j, i)) return false;
    }
  }
  return true;
}

/// Computes a Givens rotation `(cs, sn)` such that
/// `[[cs, sn], [-sn, cs]] * [a, b]^T = [r, 0]^T`.
({double cs, double sn}) _givens(double a, double b) {
  if (b == 0.0) return (cs: 1.0, sn: 0.0);
  if (a == 0.0) return (cs: 0.0, sn: b >= 0.0 ? 1.0 : -1.0);
  final r = _hypot(a, b);
  return (cs: a / r, sn: b / r);
}

/// Applies left Givens rotation `G^T` to rows `(i1, i2)` of `m` for columns
/// `colStart..n-1`.
void _applyLeftGivens(
  int n,
  Float64List m,
  int i1,
  int i2,
  int colStart,
  double cs,
  double sn,
) {
  final r1 = i1 * n;
  final r2 = i2 * n;
  for (var j = colStart; j < n; j++) {
    final t1 = m[r1 + j];
    final t2 = m[r2 + j];
    m[r1 + j] = cs * t1 + sn * t2;
    m[r2 + j] = -sn * t1 + cs * t2;
  }
}

/// Applies right Givens rotation `G` to columns `(j1, j2)` of `m` for rows
/// `0..rowEnd`.
void _applyRightGivens(
  int n,
  Float64List m,
  int j1,
  int j2,
  int rowEnd,
  double cs,
  double sn,
) {
  for (var i = 0; i <= rowEnd; i++) {
    final off = i * n;
    final t1 = m[off + j1];
    final t2 = m[off + j2];
    m[off + j1] = cs * t1 + sn * t2;
    m[off + j2] = -sn * t1 + cs * t2;
  }
}

/// Reduces `(s, t)` in-place to upper Hessenberg-triangular form accumulating
/// orthogonal matrices `q` and `z` (`A = Q * S * Z^T`, `B = Q * T * Z^T`).
void _reduceHessenbergTriangular(
  int n,
  Float64List s,
  Float64List t,
  Float64List q,
  Float64List z,
) {
  // 1. QR factorization of T via Givens rotations applied to both T, S, and Q.
  for (var j = 0; j < n - 1; j++) {
    for (var i = n - 1; i > j; i--) {
      final bVal = t[i * n + j];
      if (bVal == 0.0) continue;
      final g = _givens(t[(i - 1) * n + j], bVal);
      _applyLeftGivens(n, t, i - 1, i, j, g.cs, g.sn);
      t[i * n + j] = 0.0;
      _applyLeftGivens(n, s, i - 1, i, 0, g.cs, g.sn);
      _applyRightGivens(n, q, i - 1, i, n - 1, g.cs, g.sn);
    }
  }

  // 2. Reduce S to upper Hessenberg while preserving upper-triangular T.
  for (var j = 0; j < n - 2; j++) {
    for (var i = n - 1; i >= j + 2; i--) {
      if (s[i * n + j] != 0.0) {
        final gL = _givens(s[(i - 1) * n + j], s[i * n + j]);
        _applyLeftGivens(n, s, i - 1, i, j, gL.cs, gL.sn);
        s[i * n + j] = 0.0;
        _applyLeftGivens(n, t, i - 1, i, i - 1, gL.cs, gL.sn);
        _applyRightGivens(n, q, i - 1, i, n - 1, gL.cs, gL.sn);
      }
      if (t[i * n + i - 1] != 0.0) {
        // Right Givens on cols (i-1, i) to zero T[i, i-1] using T[i, i].
        final gR = _givens(t[i * n + i], -t[i * n + i - 1]);
        _applyRightGivens(n, t, i - 1, i, i, gR.cs, gR.sn);
        t[i * n + i - 1] = 0.0;
        _applyRightGivens(n, s, i - 1, i, n - 1, gR.cs, gR.sn);
        _applyRightGivens(n, z, i - 1, i, n - 1, gR.cs, gR.sn);
      }
    }
  }
}

/// Moler-Stewart implicit QZ iteration reducing Hessenberg-triangular `(s, t)`
/// to generalized real Schur form.
bool _qzIterate(
  int n,
  Float64List s,
  Float64List t,
  Float64List q,
  Float64List z,
) {
  const eps = 2.220446049250313e-16;
  var normS = 0.0;
  var normT = 0.0;
  for (var i = 0; i < n; i++) {
    for (var j = math.max(0, i - 1); j < n; j++) {
      normS += s[i * n + j].abs();
    }
    for (var j = i; j < n; j++) {
      normT += t[i * n + j].abs();
    }
  }
  final tolS = eps * math.max(1.0, normS);
  final tolT = eps * math.max(1.0, normT);

  var hi = n - 1;
  var iter = 0;
  var totalIter = 0;
  final maxTotalIter = math.max(400, 60 * n);

  while (hi >= 1) {
    // 1. Find unreduced active block [lo..hi].
    var lo = hi;
    while (lo > 0) {
      final scale = s[(lo - 1) * n + lo - 1].abs() + s[lo * n + lo].abs();
      final threshold = scale > 0.0 ? eps * scale : tolS;
      if (s[lo * n + lo - 1].abs() <= threshold) {
        s[lo * n + lo - 1] = 0.0;
        break;
      }
      lo--;
    }

    if (lo == hi) {
      hi--;
      iter = 0;
      continue;
    }
    if (lo == hi - 1) {
      hi -= 2;
      iter = 0;
      continue;
    }

    // 2. Check for negligible diagonal entries in T within [lo..hi].
    var zeroIdx = -1;
    for (var k = hi; k >= lo; k--) {
      if (t[k * n + k].abs() <= tolT) {
        t[k * n + k] = 0.0;
        zeroIdx = k;
        break;
      }
    }
    if (zeroIdx >= 0) {
      // Chase zero diagonal of T down to hi, then zero S[hi, hi-1].
      for (var j = zeroIdx; j < hi; j++) {
        final gL = _givens(t[j * n + j + 1], t[(j + 1) * n + j + 1]);
        _applyLeftGivens(n, t, j, j + 1, j + 1, gL.cs, gL.sn);
        t[(j + 1) * n + j + 1] = 0.0;
        _applyLeftGivens(n, s, j, j + 1, math.max(0, j - 1), gL.cs, gL.sn);
        _applyRightGivens(n, q, j, j + 1, n - 1, gL.cs, gL.sn);

        if (j > lo && s[(j + 1) * n + j - 1] != 0.0) {
          final gR = _givens(s[(j + 1) * n + j], -s[(j + 1) * n + j - 1]);
          _applyRightGivens(n, s, j - 1, j, hi, gR.cs, gR.sn);
          s[(j + 1) * n + j - 1] = 0.0;
          _applyRightGivens(n, t, j - 1, j, j - 1, gR.cs, gR.sn);
          _applyRightGivens(n, z, j - 1, j, n - 1, gR.cs, gR.sn);
        }
      }
      if (s[hi * n + hi - 1] != 0.0) {
        final gR = _givens(s[hi * n + hi], -s[hi * n + hi - 1]);
        _applyRightGivens(n, s, hi - 1, hi, hi, gR.cs, gR.sn);
        s[hi * n + hi - 1] = 0.0;
        _applyRightGivens(n, t, hi - 1, hi, hi - 1, gR.cs, gR.sn);
        _applyRightGivens(n, z, hi - 1, hi, n - 1, gR.cs, gR.sn);
      }
      hi--;
      iter = 0;
      continue;
    }

    iter++;
    totalIter++;
    if (totalIter > maxTotalIter) return false;

    // 3. Compute double shift from trailing 2x2 of S * T^-1 (or exceptional).
    final m = hi - 1;
    double traceShift;
    double detShift;
    if (iter % 10 == 0) {
      final w =
          (s[hi * n + m] / t[m * n + m]).abs() +
          (s[m * n + hi - 2] / t[(hi - 2) * n + hi - 2]).abs();
      traceShift = 1.5 * w;
      detShift = w * w;
    } else {
      final t11 = t[m * n + m];
      final t12 = t[m * n + hi];
      final t22 = t[hi * n + hi];
      final m11 = s[m * n + m] / t11;
      final m21 = s[hi * n + m] / t11;
      final m12 = (s[m * n + hi] - m11 * t12) / t22;
      final m22 = (s[hi * n + hi] - m21 * t12) / t22;
      traceShift = m11 + m22;
      detShift = m11 * m22 - m12 * m21;
    }

    // 4. First column of (S * T^-1)^2 - traceShift * (S * T^-1) + detShift * I.
    final b00 = t[lo * n + lo];
    final b01 = t[lo * n + lo + 1];
    final b11 = t[(lo + 1) * n + lo + 1];
    final c00 = s[lo * n + lo] / b00;
    final c10 = s[(lo + 1) * n + lo] / b00;
    final c01 = (s[lo * n + lo + 1] - c00 * b01) / b11;
    final c11 = (s[(lo + 1) * n + lo + 1] - c10 * b01) / b11;
    final c21 = s[(lo + 2) * n + lo + 1] / b11;

    var x = (c00 * c00 + c01 * c10) - traceShift * c00 + detShift;
    var y = c10 * (c00 + c11 - traceShift);
    var zVal = c10 * c21;

    // 5. Implicit double-shift QZ bulge chase from lo to hi - 2.
    for (var k = lo; k <= hi - 2; k++) {
      if (k > lo) {
        x = s[k * n + k - 1];
        y = s[(k + 1) * n + k - 1];
        zVal = s[(k + 2) * n + k - 1];
      }

      // Left 3-Householder reflector on rows k..k+2.
      final hl = _householder3First(x, y, zVal);
      if (hl.beta != 0.0) {
        final colStartS = k > lo ? k - 1 : lo;
        _applyLeftHouseholder3(
          n,
          s,
          k,
          colStartS,
          hl.v0,
          hl.v1,
          hl.v2,
          hl.beta,
        );
        if (k > lo) {
          s[(k + 1) * n + k - 1] = 0.0;
          s[(k + 2) * n + k - 1] = 0.0;
        }
        _applyLeftHouseholder3(n, t, k, k, hl.v0, hl.v1, hl.v2, hl.beta);
        _applyRightHouseholder3(n, q, k, n - 1, hl.v0, hl.v1, hl.v2, hl.beta);
      }

      // Right 3-Householder on cols k..k+2 to zero T[k+2, k] and T[k+2, k+1].
      final hr = _householder3Last(
        t[(k + 2) * n + k],
        t[(k + 2) * n + k + 1],
        t[(k + 2) * n + k + 2],
      );
      if (hr.beta != 0.0) {
        final rowEndS = math.min(k + 3, hi);
        _applyRightHouseholder3(n, s, k, rowEndS, hr.v0, hr.v1, hr.v2, hr.beta);
        _applyRightHouseholder3(n, t, k, k + 2, hr.v0, hr.v1, hr.v2, hr.beta);
        t[(k + 2) * n + k] = 0.0;
        t[(k + 2) * n + k + 1] = 0.0;
        _applyRightHouseholder3(n, z, k, n - 1, hr.v0, hr.v1, hr.v2, hr.beta);
      }

      // Right Givens on cols (k, k+1) to zero T[k+1, k].
      if (t[(k + 1) * n + k] != 0.0) {
        final gR = _givens(t[(k + 1) * n + k + 1], -t[(k + 1) * n + k]);
        final rowEndS = math.min(k + 3, hi);
        _applyRightGivens(n, s, k, k + 1, rowEndS, gR.cs, gR.sn);
        _applyRightGivens(n, t, k, k + 1, k + 1, gR.cs, gR.sn);
        t[(k + 1) * n + k] = 0.0;
        _applyRightGivens(n, z, k, k + 1, n - 1, gR.cs, gR.sn);
      }
    }

    // 6. Final 2x2 cleanup at (hi - 1, hi).
    final gL = _givens(s[(hi - 1) * n + hi - 2], s[hi * n + hi - 2]);
    _applyLeftGivens(n, s, hi - 1, hi, hi - 2, gL.cs, gL.sn);
    s[hi * n + hi - 2] = 0.0;
    _applyLeftGivens(n, t, hi - 1, hi, hi - 1, gL.cs, gL.sn);
    _applyRightGivens(n, q, hi - 1, hi, n - 1, gL.cs, gL.sn);

    if (t[hi * n + hi - 1] != 0.0) {
      final gR = _givens(t[hi * n + hi], -t[hi * n + hi - 1]);
      _applyRightGivens(n, s, hi - 1, hi, hi, gR.cs, gR.sn);
      _applyRightGivens(n, t, hi - 1, hi, hi, gR.cs, gR.sn);
      t[hi * n + hi - 1] = 0.0;
      _applyRightGivens(n, z, hi - 1, hi, n - 1, gR.cs, gR.sn);
    }
  }
  return true;
}

/// If the `2 x 2` diagonal block at [i] has real generalized eigenvalues,
/// triangularizes it in-place and returns `true`; otherwise returns `false`.
bool _resolve2x2Block(
  int n,
  int i,
  Float64List s,
  Float64List t,
  Float64List q,
  Float64List z,
) {
  final a11 = s[i * n + i];
  final a12 = s[i * n + i + 1];
  final a21 = s[(i + 1) * n + i];
  final a22 = s[(i + 1) * n + i + 1];
  final b11 = t[i * n + i];
  final b12 = t[i * n + i + 1];
  final b22 = t[(i + 1) * n + i + 1];

  final c2 = b11 * b22;
  final c1 = -(a11 * b22 + a22 * b11 - a21 * b12);
  final c0 = a11 * a22 - a12 * a21;
  final disc = c1 * c1 - 4.0 * c2 * c0;
  if (disc < 0.0 || c2 == 0.0) return false;

  // Real eigenvalues: pick one real eigenvalue lambda and find right nullvector
  // of (S2 - lambda * T2).
  final root = math.sqrt(disc);
  final lambda = (-c1 + (c1 >= 0.0 ? -root : root)) / (2.0 * c2);
  final m11 = a11 - lambda * b11;
  final m12 = a12 - lambda * b12;
  final m21 = a21;
  final m22 = a22 - lambda * b22;

  // Right eigenvector of M2: orthogonal to larger row of M2.
  final row1Norm = m11.abs() + m12.abs();
  final row2Norm = m21.abs() + m22.abs();
  final double vx;
  final double vy;
  if (row1Norm >= row2Norm) {
    vx = m12;
    vy = -m11;
  } else {
    vx = m22;
    vy = -m21;
  }
  final gR = _givens(vx, vy);
  _applyRightGivens(n, s, i, i + 1, i + 1, gR.cs, gR.sn);
  _applyRightGivens(n, t, i, i + 1, i + 1, gR.cs, gR.sn);
  _applyRightGivens(n, z, i, i + 1, n - 1, gR.cs, gR.sn);

  // Left Givens to zero the first column subdiagonal of both S2 and T2.
  final gL = _givens(t[i * n + i], t[(i + 1) * n + i]);
  _applyLeftGivens(n, s, i, i + 1, i, gL.cs, gL.sn);
  _applyLeftGivens(n, t, i, i + 1, i, gL.cs, gL.sn);
  _applyRightGivens(n, q, i, i + 1, n - 1, gL.cs, gL.sn);
  s[(i + 1) * n + i] = 0.0;
  t[(i + 1) * n + i] = 0.0;
  return true;
}

/// Computes normalized right eigenvectors `v_j = Z * y_j` where
/// `(beta_j * S - alpha_j * T) * y_j = 0`.
void _computeRightEigenvectors(
  int n,
  Float64List s,
  Float64List t,
  Float64List z,
  List<Complex> alphas,
  Float64List betas,
  Matrix<Complex> out,
) {
  const eps = 2.220446049250313e-16;
  var col = 0;
  while (col < n) {
    final isComplexPair = col + 1 < n && s[(col + 1) * n + col] != 0.0;
    final alpha = alphas[col];
    final beta = betas[col];
    final y = List<Complex>.filled(n, Complex.zero);

    if (isComplexPair) {
      // Nullvector of the 2x2 diagonal block M = beta * S2 - alpha * T2.
      final m11 = Complex(
        beta * s[col * n + col] - alpha.a * t[col * n + col],
        -alpha.b * t[col * n + col],
      );
      final m12 = Complex(
        beta * s[col * n + col + 1] - alpha.a * t[col * n + col + 1],
        -alpha.b * t[col * n + col + 1],
      );
      final m21 = Complex(beta * s[(col + 1) * n + col], 0.0);
      final m22 = Complex(
        beta * s[(col + 1) * n + col + 1] -
            alpha.a * t[(col + 1) * n + col + 1],
        -alpha.b * t[(col + 1) * n + col + 1],
      );
      if (m11.abs() + m12.abs() >= m21.abs() + m22.abs()) {
        y[col] = m12;
        y[col + 1] = -m11;
      } else {
        y[col] = m22;
        y[col + 1] = -m21;
      }
      if (y[col].abs() + y[col + 1].abs() == 0.0) {
        y[col] = Complex.one;
      }
      _backSubstituteComplex(n, col - 1, s, t, alpha, beta, y, eps);
      _writeBackTransformed(n, z, y, col, out);
      // Conjugate eigenvector for col + 1.
      for (var i = 0; i < n; i++) {
        final v = out.getUnchecked(i, col);
        out.setUnchecked(i, col + 1, Complex(v.a, -v.b));
      }
      col += 2;
    } else {
      y[col] = Complex.one;
      _backSubstituteComplex(n, col - 1, s, t, alpha, beta, y, eps);
      _writeBackTransformed(n, z, y, col, out);
      col++;
    }
  }
}

void _backSubstituteComplex(
  int n,
  int startRow,
  Float64List s,
  Float64List t,
  Complex alpha,
  double beta,
  List<Complex> y,
  double eps,
) {
  var i = startRow;
  while (i >= 0) {
    if (i > 0 && s[i * n + i - 1] != 0.0) {
      // 2x2 block at rows (i - 1, i).
      final r0 = i - 1;
      final r1 = i;
      var rhs0 = Complex.zero;
      var rhs1 = Complex.zero;
      for (var k = r1 + 1; k < n; k++) {
        final yk = y[k];
        if (yk == Complex.zero) continue;
        final c0 = Complex(
          beta * s[r0 * n + k] - alpha.a * t[r0 * n + k],
          -alpha.b * t[r0 * n + k],
        );
        final c1 = Complex(
          beta * s[r1 * n + k] - alpha.a * t[r1 * n + k],
          -alpha.b * t[r1 * n + k],
        );
        rhs0 -= c0 * yk;
        rhs1 -= c1 * yk;
      }
      final a00 = Complex(
        beta * s[r0 * n + r0] - alpha.a * t[r0 * n + r0],
        -alpha.b * t[r0 * n + r0],
      );
      final a01 = Complex(
        beta * s[r0 * n + r1] - alpha.a * t[r0 * n + r1],
        -alpha.b * t[r0 * n + r1],
      );
      final a10 = Complex(beta * s[r1 * n + r0], 0.0);
      final a11 = Complex(
        beta * s[r1 * n + r1] - alpha.a * t[r1 * n + r1],
        -alpha.b * t[r1 * n + r1],
      );
      final det = a00 * a11 - a01 * a10;
      if (det.abs() > eps) {
        y[r0] = (a11 * rhs0 - a01 * rhs1) / det;
        y[r1] = (-a10 * rhs0 + a00 * rhs1) / det;
      }
      i -= 2;
    } else {
      var rhs = Complex.zero;
      for (var k = i + 1; k < n; k++) {
        final yk = y[k];
        if (yk == Complex.zero) continue;
        final c = Complex(
          beta * s[i * n + k] - alpha.a * t[i * n + k],
          -alpha.b * t[i * n + k],
        );
        rhs -= c * yk;
      }
      final diag = Complex(
        beta * s[i * n + i] - alpha.a * t[i * n + i],
        -alpha.b * t[i * n + i],
      );
      if (diag.abs() > eps) {
        y[i] = rhs / diag;
      }
      i--;
    }
  }
}

void _writeBackTransformed(
  int n,
  Float64List z,
  List<Complex> y,
  int col,
  Matrix<Complex> out,
) {
  final v = List<Complex>.filled(n, Complex.zero);
  var normSq = 0.0;
  for (var i = 0; i < n; i++) {
    var re = 0.0;
    var im = 0.0;
    final rowOff = i * n;
    for (var k = 0; k < n; k++) {
      final zik = z[rowOff + k];
      re += zik * y[k].a;
      im += zik * y[k].b;
    }
    v[i] = Complex(re, im);
    normSq += re * re + im * im;
  }
  final norm = math.sqrt(normSq);
  final inv = norm > 0.0 && norm.isFinite ? 1.0 / norm : 1.0;
  for (var i = 0; i < n; i++) {
    out.setUnchecked(i, col, Complex(v[i].a * inv, v[i].b * inv));
  }
}

({double v0, double v1, double v2, double beta}) _householder3First(
  double x,
  double y,
  double z,
) {
  final scale = x.abs() + y.abs() + z.abs();
  if (scale == 0.0) return (v0: 0.0, v1: 0.0, v2: 0.0, beta: 0.0);
  final sx = x / scale;
  final sy = y / scale;
  final sz = z / scale;
  final norm = math.sqrt(sx * sx + sy * sy + sz * sz);
  if (norm == 0.0) return (v0: 0.0, v1: 0.0, v2: 0.0, beta: 0.0);
  final alpha = sx >= 0.0 ? -norm : norm;
  final v0 = sx - alpha;
  final denom = v0 * v0 + sy * sy + sz * sz;
  if (denom == 0.0) return (v0: 0.0, v1: 0.0, v2: 0.0, beta: 0.0);
  return (v0: v0, v1: sy, v2: sz, beta: 2.0 / denom);
}

({double v0, double v1, double v2, double beta}) _householder3Last(
  double x,
  double y,
  double z,
) {
  final scale = x.abs() + y.abs() + z.abs();
  if (scale == 0.0) return (v0: 0.0, v1: 0.0, v2: 0.0, beta: 0.0);
  final sx = x / scale;
  final sy = y / scale;
  final sz = z / scale;
  final norm = math.sqrt(sx * sx + sy * sy + sz * sz);
  if (norm == 0.0) return (v0: 0.0, v1: 0.0, v2: 0.0, beta: 0.0);
  final alpha = sz >= 0.0 ? -norm : norm;
  final v2 = sz - alpha;
  final denom = sx * sx + sy * sy + v2 * v2;
  if (denom == 0.0) return (v0: 0.0, v1: 0.0, v2: 0.0, beta: 0.0);
  return (v0: sx, v1: sy, v2: v2, beta: 2.0 / denom);
}

void _applyLeftHouseholder3(
  int n,
  Float64List m,
  int rowStart,
  int colStart,
  double v0,
  double v1,
  double v2,
  double beta,
) {
  final r0 = rowStart * n;
  final r1 = (rowStart + 1) * n;
  final r2 = (rowStart + 2) * n;
  for (var j = colStart; j < n; j++) {
    final dot = v0 * m[r0 + j] + v1 * m[r1 + j] + v2 * m[r2 + j];
    final f = beta * dot;
    m[r0 + j] -= f * v0;
    m[r1 + j] -= f * v1;
    m[r2 + j] -= f * v2;
  }
}

void _applyRightHouseholder3(
  int n,
  Float64List m,
  int colStart,
  int rowEnd,
  double v0,
  double v1,
  double v2,
  double beta,
) {
  for (var i = 0; i <= rowEnd; i++) {
    final off = i * n + colStart;
    final dot = v0 * m[off] + v1 * m[off + 1] + v2 * m[off + 2];
    final f = beta * dot;
    m[off] -= f * v0;
    m[off + 1] -= f * v1;
    m[off + 2] -= f * v2;
  }
}

double _hypot(double a, double b) {
  final aa = a.abs();
  final bb = b.abs();
  if (aa > bb) {
    final r = bb / aa;
    return aa * math.sqrt(1.0 + r * r);
  }
  if (bb == 0.0) return 0.0;
  final r = aa / bb;
  return bb * math.sqrt(1.0 + r * r);
}
