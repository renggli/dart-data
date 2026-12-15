import 'dart:math' as math;
import 'dart:typed_data';

import '../../acceleration/blas/blas.dart';
import '../../acceleration/lapack/lapack.dart';
import '../../tensor/layout.dart';
import '../../tensor/tensor.dart';
import '../../type/data_type.dart';
import '../matrix.dart';
import '../vector.dart';

/// Extension methods providing Singular Value Decomposition (SVD) on numeric
/// matrices.
extension SvdMatrixExtension<T extends num> on Matrix<T> {
  /// Computes the Singular Value Decomposition (SVD) of this matrix.
  ///
  /// When [fullMatrices] is `true` (the default), computes full `m x m` left
  /// singular vectors `U` and `n x n` right singular vectors `V^T`. Set
  /// [fullMatrices] to `false` for economy (thin) SVD, or [computeVectors] to
  /// `false` when only singular values are required.
  SingularValueDecomposition svd({
    bool computeVectors = true,
    bool fullMatrices = true,
  }) => SingularValueDecomposition(
    toDoubleMatrix(),
    computeVectors: computeVectors,
    fullMatrices: fullMatrices,
  );

  /// Computes the Moore-Penrose pseudoinverse `A^+` of this matrix using SVD.
  Matrix<double> pseudoinverse({double tolerance = 1e-15}) =>
      svd(fullMatrices: false).pseudoinverse(tolerance: tolerance);
}

/// Singular Value Decomposition (SVD) of an `m x n` matrix `A`.
///
/// Conceptually, SVD breaks any matrix down into three intuitive geometric
/// steps: an initial rotation (`V^T`), scaling along coordinate axes (`Sigma`),
/// and a second rotation (`U`). More formally, it computes `A = U * Sigma * V^T`
/// where `U` (`m x m` in full mode, or `m x min(m, n)` in economy mode) and `V`
/// (`n x n` in full mode, or `n x min(m, n)` in economy mode) have orthonormal
/// columns, and `Sigma` contains singular values `s_1 >= s_2 >= ... >= 0` in
/// non-increasing order.
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [3.0, 0.0],
///   [0.0, 4.0],
/// ]);
/// final svd = a.svd();
/// print(svd.s); // [4.0, 3.0]
/// ```
final class SingularValueDecomposition {
  /// Computes the SVD of [matrix].
  ///
  /// When [fullMatrices] is `true` (the default), computes full `m x m` left
  /// singular vectors `U` and `n x n` right singular vectors `V^T`. When
  /// [fullMatrices] is `false`, computes economy (thin) `m x min(m, n)` left
  /// singular vectors and `min(m, n) x n` right singular vectors, avoiding
  /// `O(m^2)` allocation and work for rectangular matrices.
  factory(
    Matrix<num> matrix, {
    bool computeVectors = true,
    bool fullMatrices = true,
  }) {
    final rowsA = matrix.rowCount;
    final colsA = matrix.columnCount;
    final nm = math.min(rowsA, colsA);
    final uCols = fullMatrices ? rowsA : nm;
    final vtRows = fullMatrices ? colsA : nm;

    if (rowsA == 0 || colsA == 0) {
      return SingularValueDecomposition._(
        Vector<double>(
          Tensor.internal(
            type: DataType.float64,
            layout: Layout(shape: [0]),
            data: Float64List(0),
          ),
        ),
        computeVectors
            ? (fullMatrices
                  ? Matrix<double>.identity(rowsA, type: DataType.float64)
                  : Matrix<double>(
                      Tensor.internal(
                        type: DataType.float64,
                        layout: Layout(shape: [rowsA, 0]),
                        data: Float64List(0),
                      ),
                    ))
            : null,
        computeVectors
            ? (fullMatrices
                  ? Matrix<double>.identity(colsA, type: DataType.float64)
                  : Matrix<double>(
                      Tensor.internal(
                        type: DataType.float64,
                        layout: Layout(shape: [0, colsA]),
                        data: Float64List(0),
                      ),
                    ))
            : null,
        computeVectors,
        fullMatrices,
        rowsA,
        colsA,
      );
    }

    var allFinite = true;
    final aVals = Float64List(rowsA * colsA);
    var idx = 0;
    for (var r = 0; r < rowsA; r++) {
      for (var c = 0; c < colsA; c++) {
        final val = matrix.getUnchecked(r, c).toDouble();
        if (!val.isFinite) allFinite = false;
        aVals[idx++] = val;
      }
    }

    final sVals = Float64List(nm);
    final uVals = computeVectors ? Float64List(rowsA * uCols) : null;
    final vtVals = computeVectors ? Float64List(vtRows * colsA) : null;

    if (!allFinite) {
      sVals.fillRange(0, nm, double.nan);
      uVals?.fillRange(0, rowsA * uCols, double.nan);
      vtVals?.fillRange(0, vtRows * colsA, double.nan);
    } else {
      final job = computeVectors
          ? (fullMatrices ? SvdVectors.all : SvdVectors.economy)
          : SvdVectors.none;
      final ok = Lapack.dgesvd(
        jobu: job,
        jobvt: job,
        m: rowsA,
        n: colsA,
        a: aVals,
        lda: colsA,
        s: sVals,
        u: uVals,
        ldu: uCols,
        vt: vtVals,
        ldvt: colsA,
      );
      if (!ok) {
        sVals.fillRange(0, nm, double.nan);
        uVals?.fillRange(0, rowsA * uCols, double.nan);
        vtVals?.fillRange(0, vtRows * colsA, double.nan);
      }
    }

    final sVector = Vector<double>(
      Tensor.internal(
        type: DataType.float64,
        layout: Layout(shape: [nm]),
        data: sVals,
      ),
    );
    final uMatrix = computeVectors
        ? Matrix<double>(
            Tensor.internal(
              type: DataType.float64,
              layout: Layout(shape: [rowsA, uCols]),
              data: uVals!,
            ),
          )
        : null;
    final vtMatrix = computeVectors
        ? Matrix<double>(
            Tensor.internal(
              type: DataType.float64,
              layout: Layout(shape: [vtRows, colsA]),
              data: vtVals!,
            ),
          )
        : null;

    return SingularValueDecomposition._(
      sVector,
      uMatrix,
      vtMatrix,
      computeVectors,
      fullMatrices,
      rowsA,
      colsA,
    );
  }

  const new _(
    this.s,
    this._u,
    this._vt,
    this.hasVectors,
    this.hasFullMatrices,
    this._rowCount,
    this._colCount,
  );

  /// The singular values in descending order.
  final Vector<double> s;

  final Matrix<double>? _u;
  final Matrix<double>? _vt;

  /// Whether singular vectors were computed.
  final bool hasVectors;

  /// Whether full (`m x m` and `n x n`) rather than economy (`m x min(m, n)`
  /// and `min(m, n) x n`) singular vector matrices were requested.
  final bool hasFullMatrices;

  final int _rowCount;
  final int _colCount;

  /// The left singular vectors (`m x m` when [hasFullMatrices] is `true`, or
  /// `m x min(m, n)` when `false`).
  Matrix<double> get u =>
      _u?.copy() ?? (throw StateError('Singular vectors were not computed.'));

  /// The transpose of right singular vectors (`n x n` when [hasFullMatrices] is
  /// `true`, or `min(m, n) x n` when `false`).
  Matrix<double> get vt =>
      _vt?.copy() ?? (throw StateError('Singular vectors were not computed.'));

  /// The right singular vectors (`n x n` when [hasFullMatrices] is `true`, or
  /// `n x min(m, n)` when `false`).
  Matrix<double> get v =>
      _vt?.transposed.copy() ??
      (throw StateError('Singular vectors were not computed.'));

  /// Returns the diagonal matrix of singular values (`m x n` when
  /// [hasFullMatrices] is `true`, or `min(m, n) x min(m, n)` when `false`).
  Matrix<double> get sigma => Matrix<double>.generate(
    hasFullMatrices ? _rowCount : s.length,
    hasFullMatrices ? _colCount : s.length,
    (row, col) => row == col && row < s.length ? s[row] : 0.0,
    type: DataType.float64,
  );

  /// The effective numerical rank of the matrix.
  int get rank {
    if (s.length == 0) return 0;
    final maxDim = math.max(_rowCount, _colCount);
    final maxS = s[0].abs();
    final tol = maxDim * maxS * 2.220446049250313e-16;
    var count = 0;
    for (var i = 0; i < s.length; i++) {
      if (s[i].abs() > tol) count++;
    }
    return count;
  }

  /// The 2-norm (largest singular value).
  double get norm2 => s.length > 0 ? s[0].abs() : 0.0;

  /// Condition number `sigma_max / sigma_min`.
  double get conditionNumber {
    if (s.length == 0) return 0.0;
    final maxDim = math.max(_rowCount, _colCount);
    final tol = maxDim * s[0].abs() * 2.220446049250313e-16;
    final minS = s[s.length - 1].abs();
    return minS <= tol ? double.infinity : s[0].abs() / minS;
  }

  /// Solves the linear system `A * x ~= b` using minimum norm least squares.
  Vector<double> solveVector(Vector<num> b, {double? tolerance}) {
    final uMat = _u;
    final vtMat = _vt;
    if (!hasVectors || uMat == null || vtMat == null) {
      throw StateError('Singular vectors were not computed.');
    }
    if (uMat.rowCount != b.length) {
      throw ArgumentError(
        'Vector length (${b.length}) must match rowCount (${uMat.rowCount}).',
      );
    }
    if (tolerance != null && (tolerance.isNaN || tolerance < 0.0)) {
      throw ArgumentError.value(
        tolerance,
        'tolerance',
        'Tolerance must be non-negative and non-NaN.',
      );
    }
    final cols = vtMat.columnCount;
    if (s.length > 0 && !s[0].isFinite) {
      return Vector<double>.filled(cols, double.nan, type: DataType.float64);
    }
    final mn = math.min(uMat.rowCount, cols);
    final tmp = Float64List(mn);
    final maxDim = math.max(uMat.rowCount, cols);
    final maxS = s.length > 0 ? s[0].abs() : 0.0;
    final tol = tolerance ?? maxDim * maxS * 2.220446049250313e-16;

    for (var j = 0; j < mn; j++) {
      var val = 0.0;
      for (var i = 0; i < uMat.rowCount; i++) {
        val += uMat.getUnchecked(i, j) * b.getUnchecked(i).toDouble();
      }
      tmp[j] = s[j].abs() > tol ? val / s[j] : 0.0;
    }

    final result = Float64List(cols);
    for (var j = 0; j < cols; j++) {
      var val = 0.0;
      for (var i = 0; i < mn; i++) {
        val += vtMat.getUnchecked(i, j) * tmp[i];
      }
      result[j] = val;
    }

    return Vector<double>(
      Tensor.internal(
        type: DataType.float64,
        layout: Layout(shape: [cols]),
        data: result,
      ),
    );
  }

  /// Solves the linear system `A * X ~= B` using minimum norm least squares.
  Matrix<double> solve(Matrix<num> b, {double? tolerance}) {
    final uMat = _u;
    final vtMat = _vt;
    if (!hasVectors || uMat == null || vtMat == null) {
      throw StateError('Singular vectors were not computed.');
    }
    if (uMat.rowCount != b.rowCount) {
      throw ArgumentError(
        'Matrix row count (${b.rowCount}) must match rowCount (${uMat.rowCount}).',
      );
    }
    if (tolerance != null && (tolerance.isNaN || tolerance < 0.0)) {
      throw ArgumentError.value(
        tolerance,
        'tolerance',
        'Tolerance must be non-negative and non-NaN.',
      );
    }
    final cols = vtMat.columnCount;
    final nrhs = b.columnCount;
    if (s.length > 0 && !s[0].isFinite) {
      return Matrix<double>.filled(
        cols,
        nrhs,
        double.nan,
        type: DataType.float64,
      );
    }
    final mn = math.min(uMat.rowCount, cols);
    final maxDim = math.max(uMat.rowCount, cols);
    final maxS = s.length > 0 ? s[0].abs() : 0.0;
    final tol = tolerance ?? maxDim * maxS * 2.220446049250313e-16;

    final result = Matrix<double>.filled(
      cols,
      nrhs,
      0.0,
      type: DataType.float64,
    );
    final tmp = Float64List(mn);

    for (var col = 0; col < nrhs; col++) {
      for (var j = 0; j < mn; j++) {
        var val = 0.0;
        for (var i = 0; i < uMat.rowCount; i++) {
          val += uMat.getUnchecked(i, j) * b.getUnchecked(i, col).toDouble();
        }
        tmp[j] = s[j].abs() > tol ? val / s[j] : 0.0;
      }

      for (var j = 0; j < cols; j++) {
        var val = 0.0;
        for (var i = 0; i < mn; i++) {
          val += vtMat.getUnchecked(i, j) * tmp[i];
        }
        result.setUnchecked(j, col, val);
      }
    }

    return result;
  }

  /// Computes the Moore-Penrose pseudoinverse `A^+` of size `n x m`.
  Matrix<double> pseudoinverse({double tolerance = 1e-15}) {
    final uMat = _u;
    final vtMat = _vt;
    if (!hasVectors || uMat == null || vtMat == null) {
      throw StateError('Singular vectors were not computed.');
    }
    if (tolerance.isNaN || tolerance < 0.0) {
      throw ArgumentError.value(
        tolerance,
        'tolerance',
        'tolerance must be non-negative and non-NaN.',
      );
    }
    final m = _rowCount;
    final n = _colCount;
    final k = s.length;
    if (k > 0 && !s[0].isFinite) {
      return Matrix<double>.filled(n, m, double.nan, type: DataType.float64);
    }
    final result = Matrix<double>.filled(n, m, 0.0, type: DataType.float64);
    if (k == 0) return result;
    final maxS = s[0].abs();
    if (maxS == 0.0) return result;
    final tol = tolerance * maxS;

    var activeRank = 0;
    while (activeRank < k && s[activeRank].abs() > tol) {
      activeRank++;
    }
    if (activeRank == 0) return result;

    final scaledVt = Float64List(activeRank * n);
    for (var i = 0; i < activeRank; i++) {
      final invS = 1.0 / s[i];
      final rowOff = i * n;
      for (var c = 0; c < n; c++) {
        scaledVt[rowOff + c] = vtMat.getUnchecked(i, c) * invS;
      }
    }
    Blas.dgemm(
      transA: BlasTranspose.transpose,
      transB: BlasTranspose.transpose,
      m: n,
      n: m,
      k: activeRank,
      alpha: 1.0,
      a: scaledVt,
      lda: n,
      b: uMat.tensor.data as Float64List,
      bOffset: uMat.tensor.offset,
      ldb: uMat.columnCount,
      beta: 0.0,
      c: result.tensor.data as Float64List,
      cOffset: result.tensor.offset,
      ldc: m,
    );
    return result;
  }

  /// Computes an orthonormal basis for the null space (kernel) of `A`.
  ///
  /// Returns an `n x k` matrix whose columns span `{x in R^n : A * x = 0}`,
  /// where `k = n - rank(A)` is the nullity determined using singular values
  /// with magnitude `<= tolerance` (defaulting to
  /// `max(m, n) * max(s) * eps`). Throws [StateError] if singular vectors were
  /// not computed or if economy mode (`hasFullMatrices == false`) produced
  /// fewer than `n` rows in `V^T` (when `m < n`), or [ArgumentError] if
  /// [tolerance] is negative or `NaN`.
  Matrix<double> nullSpace({double? tolerance}) {
    final vtMat = _vt;
    if (!hasVectors || vtMat == null) {
      throw StateError('Singular vectors were not computed.');
    }
    if (vtMat.rowCount < _colCount) {
      throw StateError(
        'Null space requires full right singular vectors (fullMatrices: true).',
      );
    }
    if (tolerance != null && (tolerance.isNaN || tolerance < 0.0)) {
      throw ArgumentError.value(
        tolerance,
        'tolerance',
        'Tolerance must be non-negative and non-NaN.',
      );
    }
    if (s.length > 0 && !s[0].isFinite) {
      return Matrix<double>.filled(
        _colCount,
        _colCount,
        double.nan,
        type: DataType.float64,
      );
    }
    final maxDim = math.max(_rowCount, _colCount);
    final maxS = s.length > 0 ? s[0].abs() : 0.0;
    final tol = tolerance ?? maxDim * maxS * 2.220446049250313e-16;

    var rankCount = 0;
    for (var i = 0; i < s.length; i++) {
      if (s[i].abs() > tol) rankCount++;
    }
    final nullity = _colCount - rankCount;
    return Matrix<double>.generate(
      _colCount,
      nullity,
      (row, col) => vtMat.getUnchecked(rankCount + col, row),
      type: DataType.float64,
    );
  }
}
