import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../acceleration/blas/blas.dart';
import '../../acceleration/lapack/lapack.dart';
import '../../type/data_type.dart';
import '../../type/models/field.dart';
import '../matrix.dart';
import '../vector.dart';

/// Extension methods providing LU decomposition on matrices.
extension LuMatrixExtension<T> on Matrix<T> {
  /// Computes the LU decomposition of this matrix.
  LuDecomposition<T> get lu => LuDecomposition<T>(this);

  /// Returns the determinant of this matrix.
  T get determinant => lu.determinant;

  /// Returns the multiplicative inverse of this square, non-singular matrix.
  ///
  /// Throws an [ArgumentError] if the matrix is not square, or a [StateError]
  /// if singular (`det == 0`).
  Matrix<T> get inverse {
    if (rowCount != columnCount) {
      throw ArgumentError(
        'Matrix must be square to be inverted, got $rowCount x $columnCount.',
      );
    }
    return solve(Matrix<T>.identity(rowCount, type: type));
  }
}

/// LU Decomposition of an `m x n` matrix `A`.
///
/// Conceptually, LU decomposition is Gaussian elimination stored in a
/// structured, reusable format: it factors a matrix into a lower-triangular
/// matrix (`L`) and an upper-triangular matrix (`U`), making repeated solving
/// of `A * x = b` rapid and straightforward. More formally, it computes the
/// `P * A = L * U` factorization using Gaussian elimination with row partial
/// pivoting, where `P` is a permutation matrix represented by [pivot], `L` is
/// unit lower triangular, and `U` is upper triangular.
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [2.0, 1.0],
///   [1.0, 3.0],
/// ]);
/// final lu = a.lu;
/// final b = Vector<double>.fromList([4.0, 7.0]);
/// final x = lu.solve(b.toMatrix());
/// ```
final class LuDecomposition<T> {
  /// Computes the LU decomposition of [matrix].
  new(Matrix<T> matrix)
    : _m = matrix.rowCount,
      _n = matrix.columnCount,
      _type = matrix.type,
      _lu = matrix.copy(),
      _piv = List<int>.generate(matrix.rowCount, (i) => i) {
    if (_lu.tensor.data is Float64List) {
      _decomposeFloat64();
    } else if (_lu.tensor.data is Float32List) {
      _decomposeFloat32();
    } else {
      _decomposeGeneric();
    }
  }

  final int _m;
  final int _n;
  final DataType<T> _type;
  final Matrix<T> _lu;
  final List<int> _piv;
  Int32List? _ipiv;
  bool _dgetrfNonsingular = true;
  int _pivSign = 1;

  /// Number of rows.
  int get rowCount => _m;

  /// Number of columns.
  int get columnCount => _n;

  /// Whether the matrix is square and non-singular (`det != 0`).
  bool get isNonsingular {
    if (_m != _n || !_dgetrfNonsingular) return false;
    final field = _type.field;
    final zero = field.additiveIdentity;
    for (var j = 0; j < _n; j++) {
      final val = _lu.getUnchecked(j, j);
      if (field.add(val, zero) == zero ||
          (val is num && !val.isFinite) ||
          (val is Complex && (!val.real.isFinite || !val.imaginary.isFinite)) ||
          val != val) {
        return false;
      }
    }
    return true;
  }

  /// Returns the unit lower triangular factor `L`.
  Matrix<T> get l {
    final field = _type.field;
    final zero = field.additiveIdentity;
    final one = field.multiplicativeIdentity;
    final k = math.min(_m, _n);
    final result = Matrix<T>.filled(_m, k, zero, type: _type);
    for (var i = 0; i < _m; i++) {
      for (var j = 0; j < k; j++) {
        if (i > j) {
          result.setUnchecked(i, j, _lu.getUnchecked(i, j));
        } else if (i == j) {
          result.setUnchecked(i, j, one);
        }
      }
    }
    return result;
  }

  /// Returns the upper triangular factor `U`.
  Matrix<T> get u {
    final field = _type.field;
    final zero = field.additiveIdentity;
    final k = math.min(_m, _n);
    final result = Matrix<T>.filled(k, _n, zero, type: _type);
    for (var i = 0; i < k; i++) {
      for (var j = 0; j < _n; j++) {
        if (i <= j) {
          result.setUnchecked(i, j, _lu.getUnchecked(i, j));
        }
      }
    }
    return result;
  }

  /// Returns a copy of the pivot permutation vector.
  List<int> get pivot => List<int>.from(_piv);

  /// Returns the determinant of this matrix.
  T get determinant {
    if (_m != _n) {
      throw ArgumentError('Matrix must be square to compute determinant.');
    }
    final field = _type.field;
    var detVal = field.multiplicativeIdentity;
    for (var j = 0; j < _n; j++) {
      detVal = field.mul(detVal, _lu.getUnchecked(j, j));
    }
    return _pivSign == 1 ? detVal : field.neg(detVal);
  }

  /// Computes the matrix inverse `A^-1` using this LU factorization.
  ///
  /// Throws an [ArgumentError] if the matrix is not square, or a [StateError]
  /// if singular.
  Matrix<T> get inverse {
    if (_m != _n) {
      throw ArgumentError(
        'Matrix must be square to be inverted, got $_m x $_n.',
      );
    }
    if (_lu.tensor.data is Float64List && _ipiv != null) {
      if (!isNonsingular) {
        throw StateError('Matrix is singular.');
      }
      final inv = _lu.copy();
      final ok = Lapack.dgetri(
        n: _n,
        a: inv.tensor.data as Float64List,
        lda: _n,
        ipiv: _ipiv!,
      );
      if (!ok) {
        throw StateError('Matrix is singular.');
      }
      return inv;
    }
    return solve(Matrix<T>.identity(_n, type: _type));
  }

  /// Solves `A * X = B` for `X`.
  Matrix<T> solve(Matrix<T> b) {
    if (b.rowCount != _m) {
      throw ArgumentError(
        'Matrix row dimensions must agree: expected $_m, got ${b.rowCount}.',
      );
    }
    if (!isNonsingular) {
      throw StateError('Matrix is singular.');
    }
    if (b is Matrix<double> && _lu.tensor.data is Float64List) {
      return _solveFloat64(b as Matrix<double>) as Matrix<T>;
    } else if (b is Matrix<double> && _lu.tensor.data is Float32List) {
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

  void _decomposeFloat64() {
    final luData = _lu.tensor.data as Float64List;
    final minMN = math.min(_m, _n);
    final ipiv = Int32List(minMN);
    _ipiv = ipiv;
    _dgetrfNonsingular = Lapack.dgetrf(
      m: _m,
      n: _n,
      a: luData,
      lda: _n,
      ipiv: ipiv,
    );
    _applyIpiv(ipiv, minMN);
  }

  void _decomposeFloat32() {
    final luData = _lu.tensor.data as Float32List;
    final minMN = math.min(_m, _n);
    final ipiv = Int32List(minMN);
    _ipiv = ipiv;
    _dgetrfNonsingular = Lapack.sgetrf(
      m: _m,
      n: _n,
      a: luData,
      lda: _n,
      ipiv: ipiv,
    );
    _applyIpiv(ipiv, minMN);
  }

  void _applyIpiv(Int32List ipiv, int minMN) {
    _pivSign = 1;
    for (var k = 0; k < minMN; k++) {
      final p = ipiv[k];
      if (p != k) {
        final tmp = _piv[k];
        _piv[k] = _piv[p];
        _piv[p] = tmp;
        _pivSign = -_pivSign;
      }
    }
  }

  void _decomposeGeneric() {
    final field = _type.field;
    final zero = field.additiveIdentity;
    _pivSign = 1;

    for (var j = 0; j < _n; j++) {
      for (var i = 0; i < _m; i++) {
        final kmax = math.min(i, j);
        var sum = zero;
        for (var k = 0; k < kmax; k++) {
          sum = field.add(
            sum,
            field.mul(_lu.getUnchecked(i, k), _lu.getUnchecked(k, j)),
          );
        }
        _lu.setUnchecked(i, j, field.sub(_lu.getUnchecked(i, j), sum));
      }

      if (j < _m) {
        var pivot = j;
        var maxNorm = _pivotNorm(field, _lu.getUnchecked(pivot, j), zero);
        for (var i = j + 1; i < _m; i++) {
          final norm = _pivotNorm(field, _lu.getUnchecked(i, j), zero);
          if (norm > maxNorm) {
            pivot = i;
            maxNorm = norm;
          }
        }
        if (pivot != j) {
          for (var k = 0; k < _n; k++) {
            final temp = _lu.getUnchecked(pivot, k);
            _lu.setUnchecked(pivot, k, _lu.getUnchecked(j, k));
            _lu.setUnchecked(j, k, temp);
          }
          final k = _piv[pivot];
          _piv[pivot] = _piv[j];
          _piv[j] = k;
          _pivSign = -_pivSign;
        }

        if (field.add(_lu.getUnchecked(j, j), zero) != zero) {
          final ujj = _lu.getUnchecked(j, j);
          for (var i = j + 1; i < _m; i++) {
            _lu.setUnchecked(i, j, field.div(_lu.getUnchecked(i, j), ujj));
          }
        }
      }
    }
  }

  static double _pivotNorm<T>(Field<T> field, T value, T zero) {
    if (field.add(value, zero) == zero) return 0.0;
    try {
      return field.norm(value);
    } on UnsupportedError {
      return 1.0;
    }
  }

  Matrix<double> _solveFloat64(Matrix<double> b) {
    final luData = _lu.tensor.data as Float64List;
    final nx = b.columnCount;
    final x = Matrix<double>.generate(
      _m,
      nx,
      (row, col) => b.getUnchecked(_piv[row], col),
      type: DataType.float64,
    );
    if (_n == 0 || nx == 0) return x;
    final xData = x.tensor.data as Float64List;

    // Solve L * Y = B(piv,:)
    Blas.dtrsm(
      side: BlasSide.left,
      uplo: MatrixTriangle.lower,
      transA: BlasTranspose.none,
      diag: MatrixDiagonal.unit,
      m: _n,
      n: nx,
      a: luData,
      lda: _n,
      b: xData,
      ldb: nx,
    );

    // Solve U * X = Y
    Blas.dtrsm(
      side: BlasSide.left,
      uplo: MatrixTriangle.upper,
      transA: BlasTranspose.none,
      diag: MatrixDiagonal.nonUnit,
      m: _n,
      n: nx,
      a: luData,
      lda: _n,
      b: xData,
      ldb: nx,
    );
    return x;
  }

  Matrix<double> _solveFloat32(Matrix<double> b) {
    final luData = _lu.tensor.data as Float32List;
    final nx = b.columnCount;
    final x = Matrix<double>.generate(
      _m,
      nx,
      (row, col) => b.getUnchecked(_piv[row], col),
      type: DataType.float32,
    );
    if (_n == 0 || nx == 0) return x;
    final xData = x.tensor.data as Float32List;

    // Solve L * Y = B(piv,:)
    Blas.strsm(
      side: BlasSide.left,
      uplo: MatrixTriangle.lower,
      transA: BlasTranspose.none,
      diag: MatrixDiagonal.unit,
      m: _n,
      n: nx,
      a: luData,
      lda: _n,
      b: xData,
      ldb: nx,
    );

    // Solve U * X = Y
    Blas.strsm(
      side: BlasSide.left,
      uplo: MatrixTriangle.upper,
      transA: BlasTranspose.none,
      diag: MatrixDiagonal.nonUnit,
      m: _n,
      n: nx,
      a: luData,
      lda: _n,
      b: xData,
      ldb: nx,
    );
    return x;
  }

  Matrix<T> _solveGeneric(Matrix<T> b) {
    final field = _type.field;
    final nx = b.columnCount;
    final x = Matrix<T>.generate(
      _m,
      nx,
      (row, col) => b.getUnchecked(_piv[row], col),
      type: _type,
    );

    // Solve L * Y = B(piv,:)
    for (var k = 0; k < _n; k++) {
      for (var i = k + 1; i < _n; i++) {
        final lik = _lu.getUnchecked(i, k);
        for (var j = 0; j < nx; j++) {
          x.setUnchecked(
            i,
            j,
            field.sub(
              x.getUnchecked(i, j),
              field.mul(lik, x.getUnchecked(k, j)),
            ),
          );
        }
      }
    }

    // Solve U * X = Y
    for (var k = _n - 1; k >= 0; k--) {
      final ukk = _lu.getUnchecked(k, k);
      for (var j = 0; j < nx; j++) {
        x.setUnchecked(k, j, field.div(x.getUnchecked(k, j), ukk));
      }
      for (var i = 0; i < k; i++) {
        final uik = _lu.getUnchecked(i, k);
        for (var j = 0; j < nx; j++) {
          x.setUnchecked(
            i,
            j,
            field.sub(
              x.getUnchecked(i, j),
              field.mul(uik, x.getUnchecked(k, j)),
            ),
          );
        }
      }
    }
    return x;
  }
}
