import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../acceleration/blas/blas.dart';
import '../../acceleration/lapack/lapack.dart';
import '../../type/data_type.dart';
import '../matrix.dart';
import '../vector.dart';

/// Extension methods providing Cholesky decomposition on matrices.
extension CholeskyMatrixExtension<T> on Matrix<T> {
  /// Computes the Cholesky decomposition of this symmetric positive-definite
  /// (or Hermitian positive-definite) matrix.
  CholeskyDecomposition<T> get cholesky => CholeskyDecomposition<T>(this);
}

/// Cholesky Decomposition of a symmetric (or Hermitian) positive-definite
/// matrix `A`.
///
/// Conceptually, Cholesky decomposition is like taking the square root of a
/// positive matrix: it factors a symmetric positive matrix into a
/// lower-triangular matrix times its transpose (`A = L * L^T`). Formally, it
/// computes the unique lower triangular factor `L` such that `A = L * L^*` with
/// strictly positive real diagonal entries, executing in roughly half the
/// floating-point operations of standard LU factorization.
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [4.0, 2.0],
///   [2.0, 5.0],
/// ]);
/// final chol = a.cholesky;
/// print(chol.l);
/// ```
final class CholeskyDecomposition<T> {
  /// Computes the Cholesky decomposition of [matrix].
  new(Matrix<T> matrix)
    : _n = matrix.rowCount,
      _type = matrix.type,
      _l = Matrix<T>.filled(
        matrix.rowCount,
        matrix.rowCount,
        matrix.type.field.additiveIdentity,
        type: matrix.type,
      ),
      _isSymmetricPositiveDefinite = matrix.rowCount == matrix.columnCount {
    if (matrix.rowCount != matrix.columnCount) {
      return;
    }
    if (matrix.tensor.data is Float32List && _l.tensor.data is Float32List) {
      _decomposeFloat32(matrix as Matrix<double>, _l as Matrix<double>);
    } else if (matrix is Matrix<double> && _l is Matrix<double>) {
      _decomposeFloat64(matrix as Matrix<double>, _l as Matrix<double>);
    } else {
      _decomposeGeneric(matrix);
    }
  }

  final int _n;
  final DataType<T> _type;
  final Matrix<T> _l;
  bool _isSymmetricPositiveDefinite;

  /// Whether the matrix is symmetric (or Hermitian) and positive definite.
  bool get isSymmetricPositiveDefinite => _isSymmetricPositiveDefinite;

  /// Returns the lower triangular factor `L`.
  Matrix<T> get l => _l.copy();

  /// Returns the determinant of `A = (prod L_ii) * conj(prod L_ii)`.
  T get determinant {
    if (!_isSymmetricPositiveDefinite) {
      throw StateError('Matrix is not symmetric positive definite.');
    }
    final field = _type.field;
    var detVal = field.multiplicativeIdentity;
    for (var i = 0; i < _n; i++) {
      detVal = field.mul(detVal, _l.getUnchecked(i, i));
    }
    return field.mul(detVal, field.conjugate(detVal));
  }

  /// Computes the matrix inverse `A^-1` using the Cholesky factor.
  ///
  /// Throws a [StateError] if the matrix is not symmetric positive definite.
  Matrix<T> get inverse => solve(Matrix<T>.identity(_n, type: _type));

  /// Solves `A * X = B` for `X` using forward and back substitution.
  Matrix<T> solve(Matrix<T> b) {
    if (b.rowCount != _n) {
      throw ArgumentError(
        'Matrix row dimensions must agree: expected $_n, got ${b.rowCount}.',
      );
    }
    if (!_isSymmetricPositiveDefinite) {
      throw StateError('Matrix is not symmetric positive definite.');
    }
    if (b is Matrix<double> && _l.tensor.data is Float64List) {
      return _solveFloat64(b as Matrix<double>) as Matrix<T>;
    } else if (b is Matrix<double> && _l.tensor.data is Float32List) {
      return _solveFloat32(b as Matrix<double>) as Matrix<T>;
    } else {
      return _solveGeneric(b);
    }
  }

  /// Solves `A * x = b` for vector `x`.
  Vector<T> solveVector(Vector<T> b) {
    final mat = solve(b.toMatrix());
    return mat.column(0);
  }

  void _decomposeFloat32(Matrix<double> matrix, Matrix<double> l) {
    if (_n == 0) return;
    if (!_isSymmetricAndFinite(matrix)) {
      _isSymmetricPositiveDefinite = false;
      return;
    }
    final aList = Float32List(_n * _n);
    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        aList[i * _n + j] = matrix.getUnchecked(i, j);
      }
    }
    final success = Lapack.spotrf(
      uplo: MatrixTriangle.lower,
      n: _n,
      a: aList,
      lda: math.max(1, _n),
    );
    _copyLowerFactor(success, aList, l);
  }

  void _decomposeFloat64(Matrix<double> matrix, Matrix<double> l) {
    if (_n == 0) return;
    if (!_isSymmetricAndFinite(matrix)) {
      _isSymmetricPositiveDefinite = false;
      return;
    }

    final aList = Float64List(_n * _n);
    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        aList[i * _n + j] = matrix.getUnchecked(i, j);
      }
    }

    final success = Lapack.dpotrf(
      uplo: MatrixTriangle.lower,
      n: _n,
      a: aList,
      lda: math.max(1, _n),
    );
    _copyLowerFactor(success, aList, l);
  }

  bool _isSymmetricAndFinite(Matrix<double> matrix) {
    var maxVal = 0.0;
    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        final val = matrix.getUnchecked(i, j).abs();
        if (!val.isFinite) {
          return false;
        }
        if (val > maxVal) maxVal = val;
      }
    }
    if (maxVal == 0.0) {
      return false;
    }
    final tol = 1e-12 * maxVal;
    for (var i = 0; i < _n; i++) {
      for (var j = i + 1; j < _n; j++) {
        final aij = matrix.getUnchecked(i, j);
        final aji = matrix.getUnchecked(j, i);
        if ((aij - aji).abs() > tol) {
          return false;
        }
      }
    }
    return true;
  }

  void _copyLowerFactor(bool success, List<double> aList, Matrix<double> l) {
    if (success) {
      _isSymmetricPositiveDefinite = true;
      for (var i = 0; i < _n; i++) {
        for (var j = 0; j <= i; j++) {
          l.setUnchecked(i, j, aList[i * _n + j]);
        }
        for (var j = i + 1; j < _n; j++) {
          l.setUnchecked(i, j, 0.0);
        }
      }
    } else {
      _isSymmetricPositiveDefinite = false;
    }
  }

  void _decomposeGeneric(Matrix<T> matrix) {
    if (_n == 0) return;
    final field = _type.field;
    final equality = _type.equality;
    final zero = field.additiveIdentity;

    var maxNorm = 0.0;
    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        final norm = field.norm(matrix.getUnchecked(i, j));
        if (!norm.isFinite) {
          _isSymmetricPositiveDefinite = false;
          return;
        }
        if (norm > maxNorm) maxNorm = norm;
      }
    }
    if (maxNorm == 0.0) {
      _isSymmetricPositiveDefinite = false;
      return;
    }
    final tol = 1e-12 * maxNorm;

    for (var j = 0; j < _n; j++) {
      var diagSum = zero;
      for (var k = 0; k < j; k++) {
        var sum = zero;
        for (var i = 0; i < k; i++) {
          sum = field.add(
            sum,
            field.mul(
              _l.getUnchecked(j, i),
              field.conjugate(_l.getUnchecked(k, i)),
            ),
          );
        }
        final lkk = _l.getUnchecked(k, k);
        sum = lkk == zero
            ? zero
            : field.div(field.sub(matrix.getUnchecked(j, k), sum), lkk);
        _l.setUnchecked(j, k, sum);
        diagSum = field.add(diagSum, field.mul(sum, field.conjugate(sum)));

        // Check Hermitian symmetry A_kj == conjugate(A_jk)
        final akj = matrix.getUnchecked(k, j);
        final ajkConj = field.conjugate(matrix.getUnchecked(j, k));
        if (!equality.isClose(akj, ajkConj, tol)) {
          _isSymmetricPositiveDefinite = false;
          return;
        }
      }
      final diagVal = field.sub(matrix.getUnchecked(j, j), diagSum);
      final isPos = switch (diagVal) {
        final num val => val > 0.0 && val.isFinite,
        final Complex c =>
          c.real > 0.0 && c.real.isFinite && c.imaginary.abs() < tol,
        _ => _type.comparator(diagVal, zero) > 0,
      };
      if (!isPos) {
        _isSymmetricPositiveDefinite = false;
        return;
      }

      final T sqrtVal;
      if (diagVal is Complex) {
        sqrtVal = Complex(math.sqrt(math.max(diagVal.real, 0.0)), 0.0) as T;
      } else {
        sqrtVal = field.sqrt(diagVal);
      }
      _l.setUnchecked(j, j, sqrtVal);
      for (var k = j + 1; k < _n; k++) {
        _l.setUnchecked(j, k, zero);
      }
    }
  }

  Matrix<double> _solveFloat64(Matrix<double> b) {
    final lData = _l.tensor.data as Float64List;
    final nx = b.columnCount;
    final result = Matrix<double>.generate(
      _n,
      nx,
      (row, col) => b.getUnchecked(row, col),
      type: DataType.float64,
    );
    if (_n == 0 || nx == 0) return result;
    final resData = result.tensor.data as Float64List;

    // Solve L * Y = B
    Blas.dtrsm(
      side: BlasSide.left,
      uplo: MatrixTriangle.lower,
      transA: BlasTranspose.none,
      diag: MatrixDiagonal.nonUnit,
      m: _n,
      n: nx,
      a: lData,
      lda: _n,
      b: resData,
      ldb: nx,
    );

    // Solve L^T * X = Y
    Blas.dtrsm(
      side: BlasSide.left,
      uplo: MatrixTriangle.lower,
      transA: BlasTranspose.transpose,
      diag: MatrixDiagonal.nonUnit,
      m: _n,
      n: nx,
      a: lData,
      lda: _n,
      b: resData,
      ldb: nx,
    );
    return result;
  }

  Matrix<double> _solveFloat32(Matrix<double> b) {
    final lData = _l.tensor.data as Float32List;
    final nx = b.columnCount;
    final result = Matrix<double>.generate(
      _n,
      nx,
      (row, col) => b.getUnchecked(row, col),
      type: DataType.float32,
    );
    if (_n == 0 || nx == 0) return result;
    final resData = result.tensor.data as Float32List;

    // Solve L * Y = B
    Blas.strsm(
      side: BlasSide.left,
      uplo: MatrixTriangle.lower,
      transA: BlasTranspose.none,
      diag: MatrixDiagonal.nonUnit,
      m: _n,
      n: nx,
      a: lData,
      lda: _n,
      b: resData,
      ldb: nx,
    );

    // Solve L^T * X = Y
    Blas.strsm(
      side: BlasSide.left,
      uplo: MatrixTriangle.lower,
      transA: BlasTranspose.transpose,
      diag: MatrixDiagonal.nonUnit,
      m: _n,
      n: nx,
      a: lData,
      lda: _n,
      b: resData,
      ldb: nx,
    );
    return result;
  }

  Matrix<T> _solveGeneric(Matrix<T> b) {
    final field = _type.field;
    final nx = b.columnCount;
    final result = b.copy();

    // Solve L * Y = B
    for (var k = 0; k < _n; k++) {
      for (var j = 0; j < nx; j++) {
        var sum = result.getUnchecked(k, j);
        for (var i = 0; i < k; i++) {
          sum = field.sub(
            sum,
            field.mul(_l.getUnchecked(k, i), result.getUnchecked(i, j)),
          );
        }
        result.setUnchecked(k, j, field.div(sum, _l.getUnchecked(k, k)));
      }
    }

    // Solve L^* * X = Y
    for (var k = _n - 1; k >= 0; k--) {
      for (var j = 0; j < nx; j++) {
        var sum = result.getUnchecked(k, j);
        for (var i = k + 1; i < _n; i++) {
          sum = field.sub(
            sum,
            field.mul(
              field.conjugate(_l.getUnchecked(i, k)),
              result.getUnchecked(i, j),
            ),
          );
        }
        result.setUnchecked(
          k,
          j,
          field.div(sum, field.conjugate(_l.getUnchecked(k, k))),
        );
      }
    }
    return result;
  }
}
