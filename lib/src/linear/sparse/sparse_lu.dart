import 'dart:typed_data';

import '../../type/data_type.dart';
import '../matrix.dart';
import '../vector.dart';
import 'csc_matrix.dart';
import 'csr_matrix.dart';
import 'ordering.dart';

/// Extension providing Gilbert-Peierls sparse LU factorization on [CscMatrix].
extension SparseLuCscExtension on CscMatrix<double> {
  /// Computes the sparse `P * A * Q = L * U` factorization using partial
  /// pivoting and fill-reducing column ordering.
  SparseLu sparseLu({
    SparseOrdering ordering = SparseOrdering.amd,
    double pivotTolerance = 1.0,
  }) => SparseLu(this, ordering: ordering, pivotTolerance: pivotTolerance);
}

/// Extension providing Gilbert-Peierls sparse LU factorization on [CsrMatrix].
extension SparseLuCsrExtension on CsrMatrix<double> {
  /// Computes the sparse `P * A * Q = L * U` factorization using partial
  /// pivoting and fill-reducing column ordering.
  SparseLu sparseLu({
    SparseOrdering ordering = SparseOrdering.amd,
    double pivotTolerance = 1.0,
  }) => SparseLu(toCsc(), ordering: ordering, pivotTolerance: pivotTolerance);
}

/// Gilbert-Peierls left-looking sparse LU factorization `P * A * Q = L * U` of
/// a general square [CscMatrix].
///
/// Combines a fill-reducing column [SparseOrdering] (`Q`) with dynamic partial
/// pivoting (`P`) via depth-first topological reachability in the active lower
/// factor columns.
///
/// ```dart
/// final a = CscMatrix<double>.fromDense(Matrix<double>.fromRows([
///   [2.0, 1.0],
///   [4.0, 3.0],
/// ]));
/// final lu = a.sparseLu();
/// final x = lu.solveVector(Vector<double>.fromList([3.0, 7.0]));
/// ```
final class SparseLu {
  /// Factors square [matrix] with column [ordering] and partial pivoting
  /// threshold [pivotTolerance] (`0.0 <= pivotTolerance <= 1.0`).
  ///
  /// Throws [ArgumentError] on non-square matrices or out-of-range
  /// [pivotTolerance], and [StateError] if a column is structurally or
  /// numerically singular.
  factory(
    CscMatrix<double> matrix, {
    SparseOrdering ordering = SparseOrdering.amd,
    double pivotTolerance = 1.0,
  }) {
    if (matrix.rowCount != matrix.columnCount) {
      throw ArgumentError(
        'SparseLu requires a square matrix, got (${matrix.rowCount} x ${matrix.columnCount}).',
      );
    }
    if (pivotTolerance.isNaN || pivotTolerance < 0.0 || pivotTolerance > 1.0) {
      throw ArgumentError.value(
        pivotTolerance,
        'pivotTolerance',
        'pivotTolerance must be between 0.0 and 1.0.',
      );
    }

    final n = matrix.rowCount;
    final colPerm = switch (ordering) {
      SparseOrdering.none => List<int>.generate(n, (i) => i, growable: false),
      SparseOrdering.rcm => rcmOrder(matrix),
      SparseOrdering.amd => amdOrder(matrix),
    };

    if (n == 0) {
      final empty = CscMatrix<double>(
        rowCount: 0,
        columnCount: 0,
        columnPointers: const [0],
        rowIndices: const [],
        values: Float64List(0),
        type: DataType.float64,
      );
      return SparseLu._(empty, empty, const [], colPerm);
    }

    final aq = matrix.permute(colPerm: colPerm);

    final pivRow = Int32List(n); // pivRow[k] = original row chosen at step k
    final pInv = Int32List(n)..fillRange(0, n, -1); // pInv[origRow] = step k

    final x = Float64List(n);
    final dfsMarked = Int32List(n)..fillRange(0, n, -1);
    final rowMarked = Int32List(n)..fillRange(0, n, -1);

    // Strict off-diagonal entries of L stored in original row indices until
    // factoring finishes.
    final lRawRows = List<List<int>>.generate(n, (_) => <int>[]);
    final lRawVals = List<List<double>>.generate(n, (_) => <double>[]);

    final uColPointers = List<int>.filled(n + 1, 0);
    final uRowIndices = <int>[];
    final uValues = <double>[];

    final dfsStack = <({int col, int ptr})>[];
    final topOrder = <int>[];
    final touchedRows = <int>[];

    void touchRow(int r, int k) {
      if (rowMarked[r] != k) {
        rowMarked[r] = k;
        touchedRows.add(r);
      }
    }

    void dfsFrom(int startCol, int k) {
      if (dfsMarked[startCol] == k) return;
      dfsMarked[startCol] = k;
      dfsStack.add((col: startCol, ptr: 0));
      while (dfsStack.isNotEmpty) {
        final top = dfsStack.last;
        final j = top.col;
        final rows = lRawRows[j];
        if (top.ptr < rows.length) {
          dfsStack[dfsStack.length - 1] = (col: j, ptr: top.ptr + 1);
          final r2 = rows[top.ptr];
          touchRow(r2, k);
          final j2 = pInv[r2];
          if (j2 >= 0 && j2 < k && dfsMarked[j2] != k) {
            dfsMarked[j2] = k;
            dfsStack.add((col: j2, ptr: 0));
          }
        } else {
          dfsStack.removeLast();
          topOrder.add(j);
        }
      }
    }

    for (var k = 0; k < n; k++) {
      topOrder.clear();
      touchedRows.clear();

      final columnStart = aq.columnPointers[k];
      final columnEnd = aq.columnPointers[k + 1];
      for (var p = columnStart; p < columnEnd; p++) {
        final r = aq.rowIndices[p];
        x[r] += aq.values[p];
        touchRow(r, k);
        final j = pInv[r];
        if (j >= 0 && j < k) {
          dfsFrom(j, k);
        }
      }

      // Topological forward solve using columns L[:, j] in reverse post-order.
      for (var t = topOrder.length - 1; t >= 0; t--) {
        final j = topOrder[t];
        final factor = x[pivRow[j]];
        final rows = lRawRows[j];
        final vals = lRawVals[j];
        for (var idx = 0; idx < rows.length; idx++) {
          final r = rows[idx];
          x[r] -= vals[idx] * factor;
        }
      }

      // Separate already-pivoted U entries from unpivoted pivot candidates.
      final uColWork = <({int row, double val})>[];
      var bestOrigRow = -1;
      var bestAbs = 0.0;
      final preferredOrigRow = colPerm[k];
      var preferredAbs = 0.0;
      var preferredAvailable = false;

      for (final r in touchedRows) {
        final xr = x[r];
        final step = pInv[r];
        if (step >= 0) {
          if (xr != 0.0) {
            uColWork.add((row: step, val: xr));
          }
        } else {
          final absVal = xr.abs();
          if (r == preferredOrigRow && absVal > 0.0 && xr.isFinite) {
            preferredAvailable = true;
            preferredAbs = absVal;
          }
          if (absVal > bestAbs) {
            bestAbs = absVal;
            bestOrigRow = r;
          }
        }
      }

      if (bestOrigRow == -1 || bestAbs == 0.0 || !bestAbs.isFinite) {
        for (final r in touchedRows) {
          x[r] = 0.0;
        }
        throw StateError(
          'SparseLu encountered structurally or numerically singular column at step $k.',
        );
      }

      final pivotOrigRow =
          preferredAvailable && preferredAbs >= pivotTolerance * bestAbs
          ? preferredOrigRow
          : bestOrigRow;
      final pivotVal = x[pivotOrigRow];
      if (!pivotVal.isFinite || pivotVal == 0.0) {
        for (final r in touchedRows) {
          x[r] = 0.0;
        }
        throw StateError('SparseLu encountered non-finite pivot at step $k.');
      }

      pivRow[k] = pivotOrigRow;
      pInv[pivotOrigRow] = k;

      // Record U[:, k] sorted by pivoted row index.
      uColWork.add((row: k, val: pivotVal));
      uColWork.sort((a, b) => a.row.compareTo(b.row));
      uColPointers[k] = uRowIndices.length;
      for (final item in uColWork) {
        uRowIndices.add(item.row);
        uValues.add(item.val);
      }

      // Record strictly sub-diagonal entries for L[:, k] and clear workspace x.
      final lRows = lRawRows[k];
      final lVals = lRawVals[k];
      for (final r in touchedRows) {
        final xr = x[r];
        x[r] = 0.0;
        if (pInv[r] == -1 && xr != 0.0) {
          lRows.add(r);
          lVals.add(xr / pivotVal);
        }
      }
    }
    uColPointers[n] = uRowIndices.length;

    // Remap L into final pivoted row order and prepend unit diagonal entries.
    final lColPointers = List<int>.filled(n + 1, 0);
    final lRowIndices = <int>[];
    final lValuesList = <double>[];
    final lColWork = <({int row, double val})>[];

    for (var k = 0; k < n; k++) {
      lColPointers[k] = lRowIndices.length;
      lColWork.clear();
      lColWork.add((row: k, val: 1.0));
      final rawRows = lRawRows[k];
      final rawVals = lRawVals[k];
      for (var i = 0; i < rawRows.length; i++) {
        lColWork.add((row: pInv[rawRows[i]], val: rawVals[i]));
      }
      lColWork.sort((a, b) => a.row.compareTo(b.row));
      for (final item in lColWork) {
        lRowIndices.add(item.row);
        lValuesList.add(item.val);
      }
    }
    lColPointers[n] = lRowIndices.length;

    final lMatrix = CscMatrix<double>(
      rowCount: n,
      columnCount: n,
      columnPointers: lColPointers,
      rowIndices: lRowIndices,
      values: Float64List.fromList(lValuesList),
      type: DataType.float64,
    );
    final uMatrix = CscMatrix<double>(
      rowCount: n,
      columnCount: n,
      columnPointers: uColPointers,
      rowIndices: uRowIndices,
      values: Float64List.fromList(uValues),
      type: DataType.float64,
    );

    return SparseLu._(
      lMatrix,
      uMatrix,
      pivRow.toList(growable: false),
      colPerm,
    );
  }

  const new _(this.l, this.u, this.rowPermutation, this.columnPermutation);

  /// Unit lower-triangular factor `L` in `P * A * Q = L * U`.
  final CscMatrix<double> l;

  /// Upper-triangular factor `U` in `P * A * Q = L * U`.
  final CscMatrix<double> u;

  /// Row permutation `P` (`rowPermutation[newRow] = originalRow`).
  final List<int> rowPermutation;

  /// Column permutation `Q` (`columnPermutation[newCol] = originalCol`).
  final List<int> columnPermutation;

  /// Determinant of the factored matrix `A`.
  double get determinant {
    final n = u.columnCount;
    var product = (_permSign(rowPermutation) * _permSign(columnPermutation))
        .toDouble();
    for (var j = 0; j < n; j++) {
      final start = u.columnPointers[j];
      final end = u.columnPointers[j + 1];
      var diag = 0.0;
      for (var p = start; p < end; p++) {
        if (u.rowIndices[p] == j) {
          diag = u.values[p];
          break;
        }
      }
      product *= diag;
    }
    return product;
  }

  /// Solves `A * x = b` for vector [b].
  Vector<double> solveVector(Vector<double> b) {
    final n = u.rowCount;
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
      (i) => b.getUnchecked(rowPermutation[i]),
      type: DataType.float64,
    );
    final y = l.solveLowerTriangular(bPerm, unitDiagonal: true);
    final z = u.solveUpperTriangular(y);
    final zData = z.tensor.data as Float64List;

    final result = Vector<double>.filled(n, 0.0, type: DataType.float64);
    final out = result.tensor.data as Float64List;
    for (var j = 0; j < n; j++) {
      out[columnPermutation[j]] = zData[j];
    }
    return result;
  }

  /// Solves `A * X = B` for multiple right-hand side columns in [b].
  Matrix<double> solve(Matrix<double> b) {
    final n = u.rowCount;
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

  static int _permSign(List<int> perm) {
    final n = perm.length;
    final seen = List<bool>.filled(n, false);
    var sign = 1;
    for (var i = 0; i < n; i++) {
      if (seen[i]) continue;
      var cycleLen = 0;
      var cur = i;
      while (!seen[cur]) {
        seen[cur] = true;
        cur = perm[cur];
        cycleLen++;
      }
      if (cycleLen.isEven) {
        sign = -sign;
      }
    }
    return sign;
  }
}
