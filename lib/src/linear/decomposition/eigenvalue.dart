import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../acceleration/blas/blas.dart';
import '../../acceleration/lapack/lapack.dart';
import '../../tensor/layout.dart';
import '../../tensor/tensor.dart';
import '../../type/data_type.dart';
import '../../type/types/complex.dart';
import '../matrix.dart';
import '../vector.dart';

/// Extension methods providing Eigenvalue decomposition on numeric matrices.
extension EigenvalueMatrixExtension<T extends num> on Matrix<T> {
  /// Computes the Eigenvalue decomposition of this square matrix.
  EigenvalueDecomposition get eigenvalue =>
      EigenvalueDecomposition(toDoubleMatrix());
}

/// Extension methods providing Eigenvalue decomposition on complex matrices.
extension ComplexEigenvalueMatrixExtension on Matrix<Complex> {
  /// Computes the Eigenvalue decomposition of this square complex matrix.
  ComplexEigenvalueDecomposition get eigenvalue =>
      ComplexEigenvalueDecomposition(this);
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
final class EigenvalueDecomposition {
  /// Computes the eigenvalue decomposition of a square [matrix].
  new(Matrix<num> matrix)
    : _n = matrix.columnCount,
      _isSymmetric = _checkSymmetry(matrix),
      _d = List<double>.filled(matrix.columnCount, 0.0),
      _e = List<double>.filled(matrix.columnCount, 0.0),
      _v = Matrix<double>.filled(
        matrix.columnCount,
        matrix.columnCount,
        0.0,
        type: DataType.float64,
      ) {
    if (matrix.rowCount != matrix.columnCount) {
      throw ArgumentError(
        'Matrix must be square, got ${matrix.rowCount} x ${matrix.columnCount}.',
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
        jobz: EigenVectors.compute,
        uplo: MatrixTriangle.upper,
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
        jobvl: EigenVectors.none,
        jobvr: EigenVectors.compute,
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
  Vector<double> get realEigenvalues => Vector<double>(
    Tensor<double>.internal(
      type: DataType.float64,
      layout: Layout(shape: [_n]),
      data: Float64List.fromList(_d),
    ),
  );

  /// The imaginary parts of the eigenvalues.
  Vector<double> get imaginaryEigenvalues => Vector<double>(
    Tensor<double>.internal(
      type: DataType.float64,
      layout: Layout(shape: [_n]),
      data: Float64List.fromList(_e),
    ),
  );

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
    if (a.rowCount != a.columnCount) return false;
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

/// Eigenvalues and right eigenvectors of a square [Complex] matrix.
///
/// Computes the spectral eigendecomposition `A * V = V * D` where [v] contains
/// the right eigenvectors as columns and [d] is the diagonal matrix of
/// eigenvalues ([eigenvalues]). Delegates to LAPACK `zgeev` via [Lapack.zgeev]
/// (or its pure-Dart Hessenberg QR fallback).
///
/// ```dart
/// final a = Matrix<Complex>.fromRows([
///   [Complex(2, 0), Complex(0, -1)],
///   [Complex(0, 1), Complex(2, 0)],
/// ]);
/// final eig = a.eigenvalue;
/// print(eig.realEigenvalues); // [3.0, 1.0]
/// ```
final class ComplexEigenvalueDecomposition {
  /// Computes the eigenvalue decomposition of a square complex [matrix].
  factory(Matrix<Complex> matrix) {
    if (matrix.rowCount != matrix.columnCount) {
      throw ArgumentError(
        'Matrix must be square, got ${matrix.rowCount} x ${matrix.columnCount}.',
      );
    }
    final n = matrix.columnCount;
    final w = Float64ComplexList(n);
    final vData = Float64ComplexList(n * n);
    final v = Matrix<Complex>(
      Tensor<Complex>.internal(
        type: DataType.complex,
        layout: Layout(shape: [n, n]),
        data: vData,
      ),
    );
    if (n == 0) {
      return ComplexEigenvalueDecomposition._(n, true, w, v);
    }

    final isHermitian = _checkHermitian(matrix);
    final aBuf = Float64ComplexList(n * n);
    var allFinite = true;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final c = matrix.getUnchecked(i, j);
        if (!c.real.isFinite || !c.imaginary.isFinite) {
          allFinite = false;
        }
        aBuf[i * n + j] = c;
      }
    }

    if (!allFinite) {
      _fillNaN(w, vData);
      return ComplexEigenvalueDecomposition._(n, isHermitian, w, v);
    }

    final ok = Lapack.zgeev(
      jobvl: EigenVectors.none,
      jobvr: EigenVectors.compute,
      n: n,
      a: aBuf,
      lda: n,
      w: w,
      vr: vData,
      ldvr: n,
    );
    if (!ok) {
      _fillNaN(w, vData);
    }
    return ComplexEigenvalueDecomposition._(n, isHermitian, w, v);
  }

  const new _(this._n, this._isHermitian, this._w, this._v);

  final int _n;
  final bool _isHermitian;
  final Float64ComplexList _w;
  final Matrix<Complex> _v;

  /// Whether the input matrix was detected as Hermitian (`A = A^*`).
  bool get isHermitian => _isHermitian;

  /// The right eigenvector matrix `V` with eigenvectors in columns.
  Matrix<Complex> get v => _v.copy();

  /// The diagonal eigenvalue matrix `D`.
  Matrix<Complex> get d {
    final result = Matrix<Complex>.filled(
      _n,
      _n,
      Complex.zero,
      type: DataType.complex,
    );
    for (var i = 0; i < _n; i++) {
      result.setUnchecked(i, i, _w[i]);
    }
    return result;
  }

  /// The complex eigenvalues.
  List<Complex> get eigenvalues => List<Complex>.generate(_n, (i) => _w[i]);

  /// The real parts of the eigenvalues.
  Vector<double> get realEigenvalues {
    final reals = Float64List(_n);
    for (var i = 0; i < _n; i++) {
      reals[i] = _w[i].real.toDouble();
    }
    return Vector<double>(
      Tensor<double>.internal(
        type: DataType.float64,
        layout: Layout(shape: [_n]),
        data: reals,
      ),
    );
  }

  /// The imaginary parts of the eigenvalues.
  Vector<double> get imaginaryEigenvalues {
    final imags = Float64List(_n);
    for (var i = 0; i < _n; i++) {
      imags[i] = _w[i].imaginary.toDouble();
    }
    return Vector<double>(
      Tensor<double>.internal(
        type: DataType.float64,
        layout: Layout(shape: [_n]),
        data: imags,
      ),
    );
  }

  static void _fillNaN(Float64ComplexList w, Float64ComplexList vData) {
    const nanComplex = Complex(double.nan, double.nan);
    w.fillRange(0, w.length, nanComplex);
    vData.fillRange(0, vData.length, nanComplex);
  }

  static bool _checkHermitian(Matrix<Complex> matrix) {
    if (matrix.rowCount != matrix.columnCount) return false;
    final n = matrix.rowCount;
    for (var i = 0; i < n; i++) {
      final diag = matrix.getUnchecked(i, i);
      if (!diag.real.isFinite ||
          !diag.imaginary.isFinite ||
          diag.imaginary != 0.0) {
        return false;
      }
      for (var j = i + 1; j < n; j++) {
        final aij = matrix.getUnchecked(i, j);
        final aji = matrix.getUnchecked(j, i);
        if (!aij.real.isFinite ||
            !aij.imaginary.isFinite ||
            !aji.real.isFinite ||
            !aji.imaginary.isFinite ||
            aij.real != aji.real ||
            aij.imaginary != -aji.imaginary) {
          return false;
        }
      }
    }
    return true;
  }
}
