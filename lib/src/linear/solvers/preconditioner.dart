import 'dart:math' as math;
import 'dart:typed_data';

import '../../type/data_type.dart';
import '../matrix.dart';
import '../operator.dart';
import '../sparse/coo_matrix.dart';
import '../sparse/csc_matrix.dart';
import '../sparse/csr_matrix.dart';
import '../vector.dart';

/// Preconditioner operator `M^-1` approximating `A^-1` for iterative Krylov
/// solvers.
///
/// Transforms an ill-conditioned linear system `A * x = b` into an equivalent
/// system (such as `A * M^-1 * y = b`, `x = M^-1 * y`) with clustered
/// eigenvalues and faster Krylov convergence.
abstract interface class Preconditioner<T> {
  /// Applies the preconditioning operator `M^-1 * x`.
  Vector<T> apply(Vector<T> x);
}

/// Diagonal Jacobi preconditioner `M = diag(A)`.
///
/// Stores the element-wise reciprocal of the main diagonal for `O(n)` setup and
/// application across dense and sparse linear operators.
final class JacobiPreconditioner<T> implements Preconditioner<T> {
  /// Constructs a Jacobi preconditioner from an explicit diagonal [Vector].
  ///
  /// Throws [StateError] if any diagonal entry is zero or non-finite.
  factory fromDiagonal(Vector<T> diagonal) {
    final type = diagonal.type;
    final field = type.field;
    final eq = type.equality;
    final zero = field.additiveIdentity;
    final inv = Vector<T>.generate(diagonal.length, (i) {
      final v = diagonal.getUnchecked(i);
      if (eq.isEqual(v, zero) || (v is num && !v.isFinite)) {
        throw StateError(
          'JacobiPreconditioner encountered zero or non-finite diagonal at index $i.',
        );
      }
      return field.inv(v);
    }, type: type);
    return JacobiPreconditioner._(inv);
  }

  /// Extracts the main diagonal from square [operator] and constructs a
  /// [JacobiPreconditioner].
  ///
  /// Throws [ArgumentError] if [operator] is not square, or [StateError] if
  /// any diagonal entry is zero.
  factory(LinearOperator<T> operator) {
    if (operator.rowCount != operator.columnCount) {
      throw ArgumentError(
        'JacobiPreconditioner requires a square operator, got (${operator.rowCount} x ${operator.columnCount}).',
      );
    }
    final n = operator.rowCount;
    final type = operator.type;
    final zero = type.field.additiveIdentity;

    if (operator is Matrix<T>) {
      return JacobiPreconditioner<T>.fromDiagonal(
        Vector<T>.generate(n, (i) => operator.getUnchecked(i, i), type: type),
      );
    } else if (operator is CsrMatrix<T>) {
      return JacobiPreconditioner<T>.fromDiagonal(
        Vector<T>.generate(n, (i) => operator.get(i, i), type: type),
      );
    } else if (operator is CscMatrix<T>) {
      return JacobiPreconditioner<T>.fromDiagonal(
        Vector<T>.generate(n, (i) => operator.get(i, i), type: type),
      );
    } else if (operator is CooMatrix<T>) {
      return JacobiPreconditioner<T>.fromDiagonal(
        Vector<T>.generate(n, (i) => operator.get(i, i), type: type),
      );
    }

    // Fallback for custom LinearOperator: probe e_i^T * (A * e_i).
    final diag = Vector<T>.filled(n, zero, type: type);
    final e = Vector<T>.filled(n, zero, type: type);
    final one = type.field.multiplicativeIdentity;
    for (var i = 0; i < n; i++) {
      if (i > 0) e.setUnchecked(i - 1, zero);
      e.setUnchecked(i, one);
      final col = operator.apply(e);
      diag.setUnchecked(i, col.getUnchecked(i));
    }
    return JacobiPreconditioner<T>.fromDiagonal(diag);
  }

  const new _(this._invDiag);

  final Vector<T> _invDiag;

  @override
  Vector<T> apply(Vector<T> x) {
    if (x.length != _invDiag.length) {
      throw ArgumentError(
        'Vector length (${x.length}) must match preconditioner size (${_invDiag.length}).',
      );
    }
    return Vector<T>.generate(
      x.length,
      (i) =>
          _invDiag.type.field.mul(_invDiag.getUnchecked(i), x.getUnchecked(i)),
      type: _invDiag.type,
    );
  }
}

/// Symmetric Successive Over-Relaxation (SSOR) preconditioner for sparse real
/// matrices.
///
/// Applies `M^-1 = (D/omega + U)^-1 * (D/omega) * (D/omega + L)^-1` via a
/// forward sweep followed by a backward sweep, preserving symmetry when the
/// underlying matrix is symmetric (`0 < omega < 2`).
final class SsorPreconditioner implements Preconditioner<double> {
  /// Constructs an SSOR preconditioner for square [matrix] with relaxation
  /// parameter [omega] (`0.0 < omega < 2.0`).
  factory(CsrMatrix<double> matrix, {double omega = 1.0}) {
    if (matrix.rowCount != matrix.columnCount) {
      throw ArgumentError(
        'SsorPreconditioner requires a square matrix, got (${matrix.rowCount} x ${matrix.columnCount}).',
      );
    }
    if (omega.isNaN || omega <= 0.0 || omega >= 2.0) {
      throw ArgumentError.value(
        omega,
        'omega',
        'Relaxation parameter omega must satisfy 0.0 < omega < 2.0.',
      );
    }
    final n = matrix.rowCount;
    final diag = Float64List(n);
    for (var i = 0; i < n; i++) {
      final d = matrix.get(i, i);
      if (d == 0.0 || !d.isFinite) {
        throw StateError(
          'SsorPreconditioner encountered zero or non-finite diagonal at row $i.',
        );
      }
      diag[i] = d;
    }
    return SsorPreconditioner._(matrix, diag, omega);
  }

  /// Constructs an [SsorPreconditioner] from a general [LinearOperator].
  factory fromOperator(LinearOperator<double> operator, {double omega = 1.0}) =>
      SsorPreconditioner(_toCsr(operator), omega: omega);

  const new _(this._matrix, this._diag, this.omega);

  final CsrMatrix<double> _matrix;
  final Float64List _diag;

  /// Over-relaxation factor `0 < omega < 2`.
  final double omega;

  @override
  Vector<double> apply(Vector<double> x) {
    final n = _matrix.rowCount;
    if (x.length != n) {
      throw ArgumentError(
        'Vector length (${x.length}) must match preconditioner size ($n).',
      );
    }
    final res = Vector<double>.filled(n, 0.0, type: DataType.float64);
    final z = res.tensor.data as Float64List;
    final rowPtrs = _matrix.rowPointers;
    final colIdx = _matrix.columnIndices;
    final vals = _matrix.values;

    // Forward sweep: (D/omega + L) * z = x.
    for (var i = 0; i < n; i++) {
      var sum = x.getUnchecked(i);
      final start = rowPtrs[i];
      final end = rowPtrs[i + 1];
      for (var p = start; p < end; p++) {
        final col = colIdx[p];
        if (col >= i) break;
        sum -= vals[p] * z[col];
      }
      z[i] = sum * omega / _diag[i];
    }

    // Backward sweep: (D/omega + U) * result = (D/omega) * z.
    for (var i = n - 1; i >= 0; i--) {
      var upperSum = 0.0;
      final start = rowPtrs[i];
      final end = rowPtrs[i + 1];
      for (var p = end - 1; p >= start; p--) {
        final col = colIdx[p];
        if (col <= i) break;
        upperSum += vals[p] * z[col];
      }
      z[i] -= upperSum * omega / _diag[i];
    }

    return res;
  }
}

/// Zero-fill Incomplete LU preconditioner (`ILU(0)`) for general sparse systems.
///
/// Computes lower and upper triangular factors `L` (unit diagonal) and `U`
/// preserving the exact sparsity pattern of [CsrMatrix], and applies
/// `M^-1 * x = U^-1 * (L^-1 * x)` via [CsrMatrix.solveLowerTriangular] and
/// [CsrMatrix.solveUpperTriangular].
final class IncompleteLuPreconditioner implements Preconditioner<double> {
  /// Computes an ILU(0) factorization of square [matrix].
  ///
  /// Throws [ArgumentError] if [matrix] is not square, or [StateError] if a
  /// zero or missing diagonal pivot is encountered.
  factory(CsrMatrix<double> matrix) {
    if (matrix.rowCount != matrix.columnCount) {
      throw ArgumentError(
        'IncompleteLuPreconditioner requires a square matrix, got (${matrix.rowCount} x ${matrix.columnCount}).',
      );
    }
    final n = matrix.rowCount;
    final rowPtrs = List<int>.of(matrix.rowPointers, growable: false);
    final colIdx = List<int>.of(matrix.columnIndices, growable: false);
    final vals = Float64List.fromList(matrix.values);

    final diagPtr = Int32List(n);
    for (var i = 0; i < n; i++) {
      final start = rowPtrs[i];
      final end = rowPtrs[i + 1];
      var foundDiag = -1;
      for (var p = start; p < end; p++) {
        if (colIdx[p] == i) {
          foundDiag = p;
          break;
        }
      }
      if (foundDiag == -1 || vals[foundDiag] == 0.0) {
        throw StateError(
          'IncompleteLuPreconditioner encountered zero or missing diagonal at row $i.',
        );
      }
      diagPtr[i] = foundDiag;
    }

    // IKJ zero-fill ILU(0) elimination preserving matrix sparsity pattern.
    for (var i = 0; i < n; i++) {
      final rowStart = rowPtrs[i];
      final rowEnd = rowPtrs[i + 1];
      final iDiag = diagPtr[i];

      for (var pIk = rowStart; pIk < iDiag; pIk++) {
        final k = colIdx[pIk];
        final kDiag = diagPtr[k];
        final diagK = vals[kDiag];
        if (diagK == 0.0 || !diagK.isFinite) {
          throw StateError(
            'IncompleteLuPreconditioner encountered zero pivot at row $k.',
          );
        }
        final factor = vals[pIk] / diagK;
        vals[pIk] = factor;

        var pI = pIk + 1;
        var pK = kDiag + 1;
        final kEnd = rowPtrs[k + 1];
        while (pI < rowEnd && pK < kEnd) {
          final cI = colIdx[pI];
          final cK = colIdx[pK];
          if (cI == cK) {
            vals[pI] -= factor * vals[pK];
            pI++;
            pK++;
          } else if (cI < cK) {
            pI++;
          } else {
            pK++;
          }
        }
      }

      final diagI = vals[iDiag];
      if (diagI == 0.0 || !diagI.isFinite) {
        throw StateError(
          'IncompleteLuPreconditioner encountered zero or non-finite pivot at row $i.',
        );
      }
    }

    final factors = CsrMatrix<double>(
      rowCount: n,
      columnCount: n,
      rowPointers: rowPtrs,
      columnIndices: colIdx,
      values: vals,
      type: DataType.float64,
    );
    return IncompleteLuPreconditioner._(factors);
  }

  /// Constructs an [IncompleteLuPreconditioner] from a general [LinearOperator].
  factory fromOperator(LinearOperator<double> operator) =>
      IncompleteLuPreconditioner(_toCsr(operator));

  const new _(this._factors);

  final CsrMatrix<double> _factors;

  @override
  Vector<double> apply(Vector<double> x) {
    final y = _factors.solveLowerTriangular(x, unitDiagonal: true);
    return _factors.solveUpperTriangular(y);
  }
}

/// Zero-fill Incomplete Cholesky preconditioner (`IC(0)`) for symmetric
/// positive-definite sparse matrices.
///
/// Computes a lower-triangular factor `L` with the same lower-triangle sparsity
/// pattern as the input matrix and applies `M^-1 * x = L^-T * (L^-1 * x)`.
final class IncompleteCholeskyPreconditioner implements Preconditioner<double> {
  /// Computes an IC(0) factorization of symmetric positive-definite [matrix].
  ///
  /// Throws [ArgumentError] if [matrix] is not square, or [StateError] if any
  /// pivot becomes non-positive (`<= 0`).
  factory(CsrMatrix<double> matrix) {
    if (matrix.rowCount != matrix.columnCount) {
      throw ArgumentError(
        'IncompleteCholeskyPreconditioner requires a square matrix, got (${matrix.rowCount} x ${matrix.columnCount}).',
      );
    }
    final n = matrix.rowCount;
    final lRowPtr = List<int>.filled(n + 1, 0);
    final lColIdx = <int>[];
    final lValsList = <double>[];

    // Extract lower triangle (col <= row).
    for (var i = 0; i < n; i++) {
      lRowPtr[i] = lColIdx.length;
      final start = matrix.rowPointers[i];
      final end = matrix.rowPointers[i + 1];
      var hasDiag = false;
      for (var p = start; p < end; p++) {
        final col = matrix.columnIndices[p];
        if (col > i) break;
        lColIdx.add(col);
        lValsList.add(matrix.values[p]);
        if (col == i) hasDiag = true;
      }
      if (!hasDiag) {
        throw StateError(
          'IncompleteCholeskyPreconditioner missing diagonal entry at row $i.',
        );
      }
    }
    lRowPtr[n] = lColIdx.length;
    final lVals = Float64List.fromList(lValsList);

    // Row-by-row IC(0) factorization on lower triangle.
    for (var i = 0; i < n; i++) {
      final iStart = lRowPtr[i];
      final iEnd = lRowPtr[i + 1];
      final iDiagPos = iEnd - 1;
      var diagSum = 0.0;

      for (var pIj = iStart; pIj < iDiagPos; pIj++) {
        final j = lColIdx[pIj];
        final jStart = lRowPtr[j];
        final jEnd = lRowPtr[j + 1];
        final jDiagPos = jEnd - 1;

        var pI = iStart;
        var pJ = jStart;
        var dot = 0.0;
        while (pI < pIj && pJ < jDiagPos) {
          final cI = lColIdx[pI];
          final cJ = lColIdx[pJ];
          if (cI == cJ) {
            dot += lVals[pI] * lVals[pJ];
            pI++;
            pJ++;
          } else if (cI < cJ) {
            pI++;
          } else {
            pJ++;
          }
        }
        final lij = (lVals[pIj] - dot) / lVals[jDiagPos];
        lVals[pIj] = lij;
        diagSum += lij * lij;
      }

      final diag = lVals[iDiagPos] - diagSum;
      if (!(diag > 0.0) || !diag.isFinite) {
        throw StateError(
          'IncompleteCholeskyPreconditioner encountered non-positive pivot ($diag) at row $i.',
        );
      }
      lVals[iDiagPos] = math.sqrt(diag);
    }

    final lower = CsrMatrix<double>(
      rowCount: n,
      columnCount: n,
      rowPointers: lRowPtr,
      columnIndices: lColIdx,
      values: lVals,
      type: DataType.float64,
    );
    return IncompleteCholeskyPreconditioner._(lower, lower.transposed);
  }

  /// Constructs an [IncompleteCholeskyPreconditioner] from a general
  /// [LinearOperator].
  factory fromOperator(LinearOperator<double> operator) =>
      IncompleteCholeskyPreconditioner(_toCsr(operator));

  const new _(this._lower, this._upper);

  final CsrMatrix<double> _lower;
  final CsrMatrix<double> _upper;

  @override
  Vector<double> apply(Vector<double> x) {
    final y = _lower.solveLowerTriangular(x);
    return _upper.solveUpperTriangular(y);
  }
}

CsrMatrix<double> _toCsr(LinearOperator<double> operator) {
  if (operator is CsrMatrix<double>) return operator;
  if (operator is CscMatrix<double>) return operator.toCsr();
  if (operator is CooMatrix<double>) return operator.toCsr();
  if (operator is Matrix<double>) return CsrMatrix<double>.fromDense(operator);
  throw UnsupportedError(
    'Preconditioner requires Matrix, CsrMatrix, CscMatrix, or CooMatrix; got ${operator.runtimeType}.',
  );
}
