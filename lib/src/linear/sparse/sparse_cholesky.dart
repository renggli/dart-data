import 'dart:typed_data';

import '../../tensor/layout.dart';
import '../../tensor/tensor.dart';
import '../../type/data_type.dart';
import '../matrix.dart';
import '../vector.dart';
import 'csc_matrix.dart';
import 'csr_matrix.dart';
import 'ordering.dart';

/// Extension providing sparse LDL^T Cholesky factorization on [CscMatrix].
extension SparseCholeskyCscExtension on CscMatrix<double> {
  /// Computes the simplicial sparse `P * A * P^T = L * D * L^T` factorization.
  SparseCholesky sparseCholesky({
    SparseOrdering ordering = SparseOrdering.amd,
  }) => SparseCholesky(this, ordering: ordering);
}

/// Extension providing sparse LDL^T Cholesky factorization on [CsrMatrix].
extension SparseCholeskyCsrExtension on CsrMatrix<double> {
  /// Computes the simplicial sparse `P * A * P^T = L * D * L^T` factorization.
  SparseCholesky sparseCholesky({
    SparseOrdering ordering = SparseOrdering.amd,
  }) => SparseCholesky(toCsc(), ordering: ordering);
}

/// Simplicial sparse `P * A * P^T = L * D * L^T` factorization of a symmetric
/// [CscMatrix] using Davis's up-looking LDL algorithm.
///
/// ```dart
/// final a = CscMatrix<double>.fromDense(Matrix<double>.fromRows([
///   [4.0, 1.0],
///   [1.0, 3.0],
/// ]));
/// final chol = a.sparseCholesky();
/// final x = chol.solveVector(Vector<double>.fromList([1.0, 2.0]));
/// ```
final class SparseCholesky {
  /// Factors symmetric [matrix] with optional fill-reducing [ordering].
  ///
  /// Throws [ArgumentError] if [matrix] is not square, or [StateError] if any
  /// pivot `D[k]` is zero or non-finite.
  factory(
    CscMatrix<double> matrix, {
    SparseOrdering ordering = SparseOrdering.amd,
  }) {
    if (matrix.rowCount != matrix.columnCount) {
      throw ArgumentError(
        'SparseCholesky requires a square matrix, got (${matrix.rowCount} x ${matrix.columnCount}).',
      );
    }
    final n = matrix.rowCount;
    final perm = switch (ordering) {
      SparseOrdering.none => List<int>.generate(n, (i) => i, growable: false),
      SparseOrdering.rcm => rcmOrder(matrix),
      SparseOrdering.amd => amdOrder(matrix),
    };
    if (n == 0) {
      return SparseCholesky._(
        CscMatrix<double>(
          rowCount: 0,
          columnCount: 0,
          columnPointers: const [0],
          rowIndices: const [],
          values: Float64List(0),
          type: DataType.float64,
        ),
        Vector<double>(
          Tensor.internal(
            type: DataType.float64,
            layout: Layout(shape: [0]),
            data: Float64List(0),
          ),
        ),
        perm,
      );
    }

    final aPerm = matrix.permute(rowPerm: perm, colPerm: perm);

    // Symbolic phase: compute elimination tree and strict lower column counts.
    final parent = Int32List(n)..fillRange(0, n, -1);
    final flag = Int32List(n)..fillRange(0, n, -1);
    final lNz = Int32List(n);

    for (var k = 0; k < n; k++) {
      flag[k] = k;
      final start = aPerm.columnPointers[k];
      final end = aPerm.columnPointers[k + 1];
      for (var p = start; p < end; p++) {
        var i = aPerm.rowIndices[p];
        if (i < k) {
          while (flag[i] != k) {
            lNz[i]++;
            flag[i] = k;
            if (parent[i] == -1) {
              parent[i] = k;
            }
            i = parent[i];
          }
        }
      }
    }

    // Reserve 1 slot per column for the unit diagonal + lNz[j] strictly below.
    final lPointers = List<int>.filled(n + 1, 0);
    final next = Int32List(n);
    for (var j = 0; j < n; j++) {
      lPointers[j + 1] = lPointers[j] + 1 + lNz[j];
      next[j] = lPointers[j] + 1;
    }
    final totalNnz = lPointers[n];
    final lRowIndices = List<int>.filled(totalNnz, 0);
    final lValues = Float64List(totalNnz);
    for (var j = 0; j < n; j++) {
      final diagPos = lPointers[j];
      lRowIndices[diagPos] = j;
      lValues[diagPos] = 1.0;
    }

    // Numeric phase: up-looking row-by-row factorization.
    final dVals = Float64List(n);
    final y = Float64List(n);
    final pattern = Int32List(n);
    final branch = <int>[];
    flag.fillRange(0, n, -1);

    for (var k = 0; k < n; k++) {
      flag[k] = k;
      var top = n;
      final start = aPerm.columnPointers[k];
      final end = aPerm.columnPointers[k + 1];

      for (var p = start; p < end; p++) {
        var i = aPerm.rowIndices[p];
        if (i < k) {
          y[i] += aPerm.values[p];
          branch.clear();
          while (flag[i] != k) {
            branch.add(i);
            flag[i] = k;
            i = parent[i];
          }
          for (var b = branch.length - 1; b >= 0; b--) {
            pattern[--top] = branch[b];
          }
        } else if (i == k) {
          y[k] += aPerm.values[p];
        }
      }

      var dk = y[k];
      y[k] = 0.0;

      for (var t = top; t < n; t++) {
        final i = pattern[t];
        final yi = y[i];
        y[i] = 0.0;

        final pStart = lPointers[i] + 1;
        final pEnd = next[i];
        for (var p = pStart; p < pEnd; p++) {
          y[lRowIndices[p]] -= lValues[p] * yi;
        }

        final lki = yi / dVals[i];
        dk -= lki * yi;
        final writePos = next[i];
        lRowIndices[writePos] = k;
        lValues[writePos] = lki;
        next[i] = writePos + 1;
      }

      if (dk == 0.0 || !dk.isFinite) {
        throw StateError(
          'SparseCholesky encountered zero or non-finite pivot at step $k ($dk).',
        );
      }
      dVals[k] = dk;
    }

    final lMatrix = CscMatrix<double>(
      rowCount: n,
      columnCount: n,
      columnPointers: lPointers,
      rowIndices: lRowIndices,
      values: lValues,
      type: DataType.float64,
    );
    final dVector = Vector<double>(
      Tensor.internal(
        type: DataType.float64,
        layout: Layout(shape: [n]),
        data: dVals,
      ),
    );
    return SparseCholesky._(lMatrix, dVector, perm);
  }

  const new _(this.l, this.d, this.permutation);

  /// Unit lower-triangular Cholesky factor `L` in `P * A * P^T = L * D * L^T`.
  final CscMatrix<double> l;

  /// Diagonal entries `D` of the `L * D * L^T` factorization.
  final Vector<double> d;

  /// Symmetric permutation vector (`P * A * P^T`).
  final List<int> permutation;

  /// Whether all diagonal pivots `D[i]` are strictly positive.
  bool get isPositiveDefinite {
    final dVals = d.tensor.data as Float64List;
    for (var i = 0; i < dVals.length; i++) {
      if (!(dVals[i] > 0.0)) return false;
    }
    return true;
  }

  /// Determinant of the factored symmetric matrix `A`.
  double get determinant {
    final dVals = d.tensor.data as Float64List;
    var product = 1.0;
    for (var i = 0; i < dVals.length; i++) {
      product *= dVals[i];
    }
    return product;
  }

  /// Solves `A * x = b` for vector [b].
  Vector<double> solveVector(Vector<double> b) {
    final n = l.rowCount;
    if (b.length != n) {
      throw ArgumentError(
        'Vector length (${b.length}) must match matrix dimension ($n).',
      );
    }
    if (n == 0) {
      return Vector<double>.filled(0, 0.0, type: DataType.float64);
    }

    final bPerm = Vector<double>.generate(
      n,
      (i) => b.getUnchecked(permutation[i]),
      type: DataType.float64,
    );
    final y = l.solveLowerTriangular(bPerm, unitDiagonal: true);
    final xPerm = y.tensor.data as Float64List;
    final dVals = d.tensor.data as Float64List;
    for (var i = 0; i < n; i++) {
      xPerm[i] /= dVals[i];
    }

    // Solve L^T * xPerm = z column-by-column in reverse (row j of L^T = col j of L).
    for (var j = n - 1; j >= 0; j--) {
      var sum = xPerm[j];
      final start = l.columnPointers[j] + 1; // skip unit diagonal
      final end = l.columnPointers[j + 1];
      for (var p = start; p < end; p++) {
        sum -= l.values[p] * xPerm[l.rowIndices[p]];
      }
      xPerm[j] = sum;
    }

    final result = Vector<double>.filled(n, 0.0, type: DataType.float64);
    final out = result.tensor.data as Float64List;
    for (var i = 0; i < n; i++) {
      out[permutation[i]] = xPerm[i];
    }
    return result;
  }

  /// Solves `A * X = B` for multiple right-hand side columns in [b].
  Matrix<double> solve(Matrix<double> b) {
    final n = l.rowCount;
    if (b.rowCount != n) {
      throw ArgumentError(
        'Matrix rowCount (${b.rowCount}) must match matrix dimension ($n).',
      );
    }
    final result = Matrix<double>.filled(
      n,
      b.columnCount,
      0.0,
      type: DataType.float64,
    );
    for (var c = 0; c < b.columnCount; c++) {
      final sol = solveVector(b.column(c));
      for (var r = 0; r < n; r++) {
        result.setUnchecked(r, c, sol.getUnchecked(r));
      }
    }
    return result;
  }
}
