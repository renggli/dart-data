import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../acceleration/blas/cblas_constants.dart';
import '../../acceleration/lapack/lapack.dart';
import '../../type/data_type.dart';
import '../matrix.dart';

/// Extension methods providing Eigenvalue decomposition on numeric matrices.
extension EigenvalueMatrixExtension<T extends num> on Matrix<T> {
  /// Computes the Eigenvalue decomposition of this square matrix.
  EigenvalueDecomposition get eigenvalue =>
      EigenvalueDecomposition(toDoubleMatrix());
}

/// Eigenvalues and eigenvectors of a real square matrix.
///
/// Conceptually, when a matrix transforms space, an eigenvector is a special
/// direction that does not rotate—it only gets stretched or shrunk by a
/// scaling factor called the eigenvalue (`A * v = lambda * v`).
/// More formally, this computes the spectral decomposition `A * V = V * Lambda`.
/// For real symmetric matrices, uses LAPACK `dsyev` (or pure-Dart Householder
/// tridiagonalization + QL) to yield orthogonal eigenvectors (`A = V * D * V^T`).
/// For general matrices, delegates to LAPACK `dgeev` (or pure-Dart Hessenberg
/// reduction and Francis double-shift QR iteration).
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [2.0, 0.0],
///   [0.0, 3.0],
/// ]);
/// final eig = a.eigenvalue;
/// print(eig.realEigenvalues); // [2.0, 3.0]
/// ```
class EigenvalueDecomposition {
  /// Computes the eigenvalue decomposition of a square [matrix].
  new(Matrix<num> matrix)
    : _n = matrix.colCount,
      _isSymmetric = _checkSymmetry(matrix),
      _d = List<double>.filled(matrix.colCount, 0.0),
      _e = List<double>.filled(matrix.colCount, 0.0),
      _v = Matrix<double>.filled(
        matrix.colCount,
        matrix.colCount,
        0.0,
        type: DataType.float64,
      ) {
    if (matrix.rowCount != matrix.colCount) {
      throw ArgumentError(
        'Matrix must be square, got ${matrix.rowCount} x ${matrix.colCount}.',
      );
    }
    if (_n == 0) return;
    final aList = Float64List(_n * _n);
    var allFinite = true;
    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        final val = matrix.getUnchecked(i, j).toDouble();
        if (!val.isFinite) allFinite = false;
        aList[i * _n + j] = val;
      }
    }
    if (!allFinite) {
      _fillNaN();
      return;
    }

    if (_isSymmetric) {
      final wList = Float64List(_n);
      final ok = Lapack.dsyev(
        jobz: 'V',
        uplo: cblasUpper,
        n: _n,
        a: aList,
        lda: _n,
        w: wList,
      );
      if (ok) {
        for (var i = 0; i < _n; i++) {
          _d[i] = wList[i];
          _e[i] = 0.0;
          for (var j = 0; j < _n; j++) {
            _v.setUnchecked(j, i, aList[j * _n + i]);
          }
        }
        return;
      }
    } else {
      final wrList = Float64List(_n);
      final wiList = Float64List(_n);
      final vrList = Float64List(_n * _n);
      final ok = Lapack.dgeev(
        jobvl: 'N',
        jobvr: 'V',
        n: _n,
        a: aList,
        lda: _n,
        wr: wrList,
        wi: wiList,
        vr: vrList,
        ldvr: _n,
      );
      if (ok) {
        for (var i = 0; i < _n; i++) {
          _d[i] = wrList[i];
          _e[i] = wiList[i];
          for (var j = 0; j < _n; j++) {
            _v.setUnchecked(i, j, vrList[i * _n + j]);
          }
        }
        return;
      }
    }
    _fillNaN();
  }

  final int _n;
  final bool _isSymmetric;
  final List<double> _d;
  final List<double> _e;
  final Matrix<double> _v;

  /// Whether the input matrix was detected as symmetric.
  bool get isSymmetric => _isSymmetric;

  /// The eigenvector matrix `V`.
  Matrix<double> get v => _v.copy();

  /// The block diagonal eigenvalue matrix `D`.
  Matrix<double> get d {
    final result = Matrix<double>.filled(_n, _n, 0.0, type: DataType.float64);
    for (var i = 0; i < _n; i++) {
      result.setUnchecked(i, i, _d[i]);
      if (_e[i] > 0) {
        result.setUnchecked(i, i + 1, _e[i]);
      } else if (_e[i] < 0) {
        result.setUnchecked(i, i - 1, _e[i]);
      }
    }
    return result;
  }

  /// The real parts of the eigenvalues.
  List<double> get realEigenvalues => List<double>.unmodifiable(_d);

  /// The imaginary parts of the eigenvalues.
  List<double> get imagEigenvalues => List<double>.unmodifiable(_e);

  /// The complex eigenvalues.
  List<Complex> get eigenvalues => [
    for (var i = 0; i < _n; i++) Complex(_d[i], _e[i]),
  ];

  void _fillNaN() {
    _d.fillRange(0, _n, double.nan);
    _e.fillRange(0, _n, double.nan);
    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        _v.setUnchecked(j, i, double.nan);
      }
    }
  }

  static bool _checkSymmetry(Matrix<num> a) {
    if (a.rowCount != a.colCount) return false;
    final count = a.rowCount;
    if (count <= 1) return true;
    var maxVal = 0.0;
    for (var i = 0; i < count; i++) {
      for (var j = 0; j < count; j++) {
        final val = a.getUnchecked(i, j).toDouble().abs();
        if (!val.isFinite) return false;
        if (val > maxVal) maxVal = val;
      }
    }
    if (maxVal == 0.0) return true;
    final tol = 1e-12 * maxVal;
    for (var i = 0; i < count; i++) {
      for (var j = i + 1; j < count; j++) {
        final aij = a.getUnchecked(i, j).toDouble();
        final aji = a.getUnchecked(j, i).toDouble();
        if ((aij - aji).abs() > tol) {
          return false;
        }
      }
    }
    return true;
  }
}
