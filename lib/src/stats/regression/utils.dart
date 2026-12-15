import 'dart:typed_data';

import '../../acceleration/blas/blas.dart';
import '../../acceleration/lapack/lapack.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';

/// Validates regression inputs [x] and [y], converting them into finite
/// `double` buffers, and returns `(rows, cols, yValues)`.
({int rows, int cols, Float64List yValues}) validateRegressionInputs(
  Matrix<num> x,
  Vector<num> y, {
  required bool requireUnderdeterminedCheck,
  required bool hasIntercept,
}) {
  final n = x.rowCount;
  final k = x.columnCount;
  if (n <= 0 || k <= 0) {
    throw ArgumentError('Design matrix x must be non-empty (got ${n}x$k).');
  }
  if (y.length != n) {
    throw ArgumentError(
      'Response vector y length (${y.length}) must match x rows ($n).',
    );
  }
  final p = hasIntercept ? k + 1 : k;
  if (requireUnderdeterminedCheck && n < p) {
    throw ArgumentError(
      'Observations ($n) must be at least parameter count ($p).',
    );
  }
  for (var i = 0; i < n; i++) {
    for (var j = 0; j < k; j++) {
      if (!x.getUnchecked(i, j).isFinite) {
        throw ArgumentError.value(
          x.getUnchecked(i, j),
          'x[$i, $j]',
          'Predictor values must be finite.',
        );
      }
    }
  }
  final yVals = Float64List(n);
  for (var i = 0; i < n; i++) {
    final yi = y.getUnchecked(i).toDouble();
    if (!yi.isFinite) {
      throw ArgumentError.value(yi, 'y[$i]', 'Response values must be finite.');
    }
    yVals[i] = yi;
  }
  return (rows: n, cols: k, yValues: yVals);
}

/// Builds a float64 design matrix from [x], prepending a column of `1.0`
/// values when [intercept] is true.
Matrix<double> buildDesignMatrix(Matrix<num> x, {required bool intercept}) {
  final n = x.rowCount;
  final k = x.columnCount;
  final p = intercept ? k + 1 : k;
  return Matrix<double>.generate(
    n,
    p,
    (r, c) => intercept
        ? (c == 0 ? 1.0 : x.getUnchecked(r, c - 1).toDouble())
        : x.getUnchecked(r, c).toDouble(),
    type: DataType.float64,
  );
}

/// Evaluates `X * coefficients` with optional intercept column on [x],
/// validating matching [featureCount] and finite entries.
Vector<double> predictLinearFromDesign(
  Matrix<num> x,
  Vector<double> coefficients, {
  required int featureCount,
  required bool hasIntercept,
}) {
  if (x.columnCount != featureCount) {
    throw ArgumentError(
      'Feature matrix column count (${x.columnCount}) must match fitted feature count ($featureCount).',
    );
  }
  final n = x.rowCount;
  final out = Float64List(n);
  final offset = hasIntercept ? 1 : 0;
  final b0 = hasIntercept ? coefficients.getUnchecked(0) : 0.0;
  for (var i = 0; i < n; i++) {
    var acc = b0;
    for (var j = 0; j < featureCount; j++) {
      final v = x.getUnchecked(i, j).toDouble();
      if (!v.isFinite) {
        throw ArgumentError.value(
          v,
          'x[$i, $j]',
          'Prediction inputs must be finite.',
        );
      }
      acc += v * coefficients.getUnchecked(j + offset);
    }
    out[i] = acc;
  }
  return Vector<double>.fromList(out, type: DataType.float64);
}

/// Factors an upper-triangular `n x n` row-major symmetric positive-definite
/// matrix [a] in-place as `U^T * U`, returning `true` iff factorization
/// succeeds and the diagonal ratio `min(U_ii) / max(U_ii)` exceeds
/// [minDiagRatio].
bool factorWellConditionedCholeskyUpper(
  Float64List a,
  int n, {
  double minDiagRatio = 1e-6,
}) {
  if (!Lapack.dpotrf(n: n, a: a, lda: n)) return false;
  var minDiag = double.infinity;
  var maxDiag = 0.0;
  for (var i = 0; i < n; i++) {
    final d = a[i * n + i];
    if (!d.isFinite || d <= 0.0) return false;
    if (d < minDiag) minDiag = d;
    if (d > maxDiag) maxDiag = d;
  }
  return maxDiag > 0.0 && minDiag > minDiagRatio * maxDiag;
}

/// Solves `(U^T * U) * x = b` given upper-triangular row-major Cholesky factor
/// [u] of size `n x n` and right-hand side [b].
Float64List solveCholeskyUpper(Float64List u, Float64List b, int n) {
  final x = Float64List.fromList(b.sublist(0, n));
  if (n == 0) return x;
  // Forward solve U^T * y = b, then backward solve U * x = y via BLAS dtrsv.
  Blas.dtrsv(
    uplo: MatrixTriangle.upper,
    trans: BlasTranspose.transpose,
    diag: MatrixDiagonal.nonUnit,
    n: n,
    a: u,
    lda: n,
    x: x,
  );
  Blas.dtrsv(
    uplo: MatrixTriangle.upper,
    trans: BlasTranspose.none,
    diag: MatrixDiagonal.nonUnit,
    n: n,
    a: u,
    lda: n,
    x: x,
  );
  return x;
}

/// Computes the diagonal entries of `(U^T * U)^{-1}` from an upper-triangular
/// row-major Cholesky factor [u] of size `n x n`.
Float64List choleskyUpperInverseDiagonal(Float64List u, int n) {
  final diag = Float64List(n);
  if (n == 0) return diag;
  // Compute W = U^{-1} via BLAS dtrsm (U * W = I), then
  // diag((U^T U)^{-1})_i = ||W[i, i:]||_2^2.
  final w = Float64List(n * n);
  for (var i = 0; i < n; i++) {
    w[i * n + i] = 1.0;
  }
  Blas.dtrsm(
    side: BlasSide.left,
    uplo: MatrixTriangle.upper,
    transA: BlasTranspose.none,
    diag: MatrixDiagonal.nonUnit,
    m: n,
    n: n,
    alpha: 1.0,
    a: u,
    lda: n,
    b: w,
    ldb: n,
  );
  for (var i = 0; i < n; i++) {
    var sumSq = 0.0;
    final rowOff = i * n;
    for (var j = i; j < n; j++) {
      final v = w[rowOff + j];
      sumSq += v * v;
    }
    diag[i] = sumSq;
  }
  return diag;
}
