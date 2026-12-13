import 'dart:typed_data';

import '../../type/data_type.dart';
import '../matrix.dart';
import '../operator.dart';
import '../vector.dart';
import 'coo_matrix.dart';
import 'csc_matrix.dart';

/// Compressed Sparse Row (CSR) matrix.
///
/// Conceptually, CSR organizes non-zero sparse matrix entries row by row so
/// that matrix-vector multiplication is fast and memory-efficient.
/// Mathematically, this represents a sparse matrix with compressed row
/// intervals `[rowPointers[i], rowPointers[i + 1])` indexing column numbers and
/// values, providing `O(nonZeroCount)` row slicing and SpMV performance.
///
/// ```dart
/// final csr = CsrMatrix<double>(
///   rowCount: 2,
///   columnCount: 2,
///   rowPointers: [0, 1, 2],
///   columnIndices: [0, 1],
///   values: [1.0, 2.0],
///   type: DataType.float64,
/// );
/// ```
final class CsrMatrix<T> implements LinearOperator<T> {
  /// Creates a Compressed Sparse Row (CSR) matrix from row pointers, column
  /// indices, and values.
  new({
    required this.rowCount,
    required this.columnCount,
    required this.rowPointers,
    required this.columnIndices,
    required this.values,
    required this.type,
  }) {
    if (rowCount < 0 || columnCount < 0) {
      throw ArgumentError(
        'Dimensions must be non-negative: ($rowCount x $columnCount)',
      );
    }
    if (rowPointers.length != rowCount + 1) {
      throw ArgumentError(
        'rowPointers length (${rowPointers.length}) must be rowCount + 1 (${rowCount + 1}).',
      );
    }
    if (columnIndices.length != values.length) {
      throw ArgumentError(
        'columnIndices (${columnIndices.length}) and values (${values.length}) must have the same length.',
      );
    }
    if (rowPointers.first != 0) {
      throw ArgumentError.value(
        rowPointers.first,
        'rowPointers[0]',
        'First row pointer must be 0.',
      );
    }
    if (rowPointers.last != values.length) {
      throw ArgumentError.value(
        rowPointers.last,
        'rowPointers.last',
        'Last row pointer must equal values length (${values.length}).',
      );
    }
    for (var i = 0; i < rowCount; i++) {
      final start = rowPointers[i];
      final end = rowPointers[i + 1];
      if (start > end) {
        throw ArgumentError(
          'rowPointers must be non-decreasing: rowPointers[$i] ($start) > rowPointers[${i + 1}] ($end).',
        );
      }
      for (var p = start; p < end - 1; p++) {
        if (columnIndices[p] >= columnIndices[p + 1]) {
          throw ArgumentError(
            'columnIndices within row $i must be strictly increasing: '
            'columnIndices[$p] (${columnIndices[p]}) >= columnIndices[${p + 1}] (${columnIndices[p + 1]}).',
          );
        }
      }
    }
    for (var i = 0; i < columnIndices.length; i++) {
      final c = columnIndices[i];
      if (c < 0 || c >= columnCount) {
        throw RangeError.range(c, 0, columnCount - 1, 'columnIndices[$i]');
      }
    }
  }

  /// Constructs a CSR matrix from coordinate triplets.
  factory fromEntries(
    int rowCount,
    int columnCount,
    Iterable<(int, int, T)> entries, {
    DataType<T>? type,
  }) =>
      CooMatrix.fromEntries(rowCount, columnCount, entries, type: type).toCsr();

  /// Constructs a CSR matrix from a dense [matrix].
  factory fromDense(Matrix<T> matrix) => CooMatrix.fromDense(matrix).toCsr();

  @override
  final int rowCount;

  @override
  final int columnCount;

  @override
  final DataType<T> type;

  /// Index pointers into [columnIndices] and [values] for each row.
  final List<int> rowPointers;

  /// Column index for each non-zero element.
  final List<int> columnIndices;

  /// Non-zero entry values.
  final List<T> values;

  /// Number of stored non-zero elements.
  int get nonZeroCount => values.length;

  /// Gets the element at ([row], [col]), returning additive identity if zero.
  T get(int row, int col) {
    if (row < 0 || row >= rowCount || col < 0 || col >= columnCount) {
      throw RangeError(
        'Coordinates ($row, $col) out of bounds for matrix ($rowCount x $columnCount)',
      );
    }
    var lo = rowPointers[row];
    var hi = rowPointers[row + 1] - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >>> 1;
      final midCol = columnIndices[mid];
      if (midCol < col) {
        lo = mid + 1;
      } else if (midCol > col) {
        hi = mid - 1;
      } else {
        return values[mid];
      }
    }
    return type.field.additiveIdentity;
  }

  @override
  Vector<T> apply(Vector<T> x) {
    if (columnCount != x.length) {
      throw ArgumentError(
        'Vector length (${x.length}) must match columnCount ($columnCount)',
      );
    }
    final xContig = x.tensor.isContiguous;
    final xData = x.tensor.data;
    final xOffset = x.tensor.offset;

    if (identical(type, DataType.float64) &&
        values is Float64List &&
        xContig &&
        xData is Float64List) {
      final res = Vector<double>.filled(rowCount, 0.0, type: DataType.float64);
      final outData = res.tensor.data as Float64List;
      final dVals = values as Float64List;
      final xF64 = xData as Float64List;
      final rPtrs = rowPointers;
      final cIdx = columnIndices;
      if (xOffset == 0) {
        for (var i = 0; i < rowCount; i++) {
          final start = rPtrs[i];
          final end = rPtrs[i + 1];
          var sum = 0.0;
          for (var ptr = start; ptr < end; ptr++) {
            sum += dVals[ptr] * xF64[cIdx[ptr]];
          }
          outData[i] = sum;
        }
      } else {
        for (var i = 0; i < rowCount; i++) {
          final start = rPtrs[i];
          final end = rPtrs[i + 1];
          var sum = 0.0;
          for (var ptr = start; ptr < end; ptr++) {
            sum += dVals[ptr] * xF64[xOffset + cIdx[ptr]];
          }
          outData[i] = sum;
        }
      }
      return res as Vector<T>;
    }

    final field = type.field;
    final res = Vector<T>.filled(rowCount, field.additiveIdentity, type: type);

    for (var i = 0; i < rowCount; i++) {
      final start = rowPointers[i];
      final end = rowPointers[i + 1];
      var sum = field.additiveIdentity;
      if (xContig) {
        for (var ptr = start; ptr < end; ptr++) {
          sum = field.add(
            sum,
            field.mul(values[ptr], xData[xOffset + columnIndices[ptr]]),
          );
        }
      } else {
        for (var ptr = start; ptr < end; ptr++) {
          sum = field.add(
            sum,
            field.mul(values[ptr], x.getUnchecked(columnIndices[ptr])),
          );
        }
      }
      res.setUnchecked(i, sum);
    }
    return res;
  }

  @override
  Vector<T> applyTranspose(Vector<T> x) {
    if (rowCount != x.length) {
      throw ArgumentError(
        'Vector length (${x.length}) must match rowCount ($rowCount)',
      );
    }
    final field = type.field;
    final res = Vector<T>.filled(
      columnCount,
      field.additiveIdentity,
      type: type,
    );
    for (var i = 0; i < rowCount; i++) {
      final xi = x.getUnchecked(i);
      final start = rowPointers[i];
      final end = rowPointers[i + 1];
      for (var ptr = start; ptr < end; ptr++) {
        final col = columnIndices[ptr];
        res.setUnchecked(
          col,
          field.add(res.getUnchecked(col), field.mul(values[ptr], xi)),
        );
      }
    }
    return res;
  }

  @override
  Vector<T> applyConjugateTranspose(Vector<T> x) {
    if (rowCount != x.length) {
      throw ArgumentError(
        'Vector length (${x.length}) must match rowCount ($rowCount)',
      );
    }
    final field = type.field;
    final res = Vector<T>.filled(
      columnCount,
      field.additiveIdentity,
      type: type,
    );
    for (var i = 0; i < rowCount; i++) {
      final xi = x.getUnchecked(i);
      final start = rowPointers[i];
      final end = rowPointers[i + 1];
      for (var ptr = start; ptr < end; ptr++) {
        final col = columnIndices[ptr];
        res.setUnchecked(
          col,
          field.add(
            res.getUnchecked(col),
            field.mul(field.conjugate(values[ptr]), xi),
          ),
        );
      }
    }
    return res;
  }

  @override
  LinearOperator<T> matrixMultiply(LinearOperator<T> other) {
    if (columnCount != other.rowCount) {
      throw ArgumentError(
        'Dimension mismatch: CsrMatrix ($rowCount x $columnCount) * Operator (${other.rowCount} x ${other.columnCount})',
      );
    }
    if (other is CsrMatrix<T>) {
      return _matmulSparse(other);
    } else if (other is CooMatrix<T>) {
      return _matmulSparse(other.toCsr());
    } else if (other is CscMatrix<T>) {
      return _matmulSparse(other.toCsr());
    } else if (other is Matrix<T>) {
      return _matmulDense(other);
    } else {
      return _matmulOperator(other);
    }
  }

  /// Returns the transposed sparse matrix.
  CsrMatrix<T> get transposed {
    final transposed = _transposeArrays(conjugate: false);
    return CsrMatrix(
      rowCount: columnCount,
      columnCount: rowCount,
      rowPointers: transposed.columnPointers,
      columnIndices: transposed.rowIndices,
      values: transposed.values,
      type: type,
    );
  }

  /// Returns the conjugate transpose (Hermitian adjoint) sparse matrix.
  CsrMatrix<T> get conjugateTranspose {
    final transposed = _transposeArrays(conjugate: true);
    return CsrMatrix(
      rowCount: columnCount,
      columnCount: rowCount,
      rowPointers: transposed.columnPointers,
      columnIndices: transposed.rowIndices,
      values: transposed.values,
      type: type,
    );
  }

  /// Scales every element by [scalar].
  CsrMatrix<T> scale(T scalar) {
    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final newRowPointers = List<int>.filled(rowCount + 1, 0);
    final newColIndices = <int>[];
    final newValuesList = <T>[];
    for (var r = 0; r < rowCount; r++) {
      newRowPointers[r] = newValuesList.length;
      final start = rowPointers[r];
      final end = rowPointers[r + 1];
      for (var i = start; i < end; i++) {
        final scaled = field.mul(values[i], scalar);
        if (!equality.isEqual(scaled, zero)) {
          newColIndices.add(columnIndices[i]);
          newValuesList.add(scaled);
        }
      }
    }
    newRowPointers[rowCount] = newValuesList.length;
    final newValues = type.newList(newValuesList.length);
    for (var i = 0; i < newValuesList.length; i++) {
      newValues[i] = newValuesList[i];
    }
    return CsrMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowPointers: newRowPointers,
      columnIndices: List<int>.of(newColIndices, growable: false),
      values: newValues,
      type: type,
    );
  }

  /// Adds [other] sparse matrix to this matrix.
  CsrMatrix<T> operator +(CsrMatrix<T> other) =>
      _combine(other, subtract: false);

  /// Subtracts [other] sparse matrix from this matrix.
  CsrMatrix<T> operator -(CsrMatrix<T> other) =>
      _combine(other, subtract: true);

  /// Multiplies this CSR matrix with [other] CSR matrix (`A * other`).
  ///
  /// Uses Gustavson's row-by-row algorithm with zero-entry pruning. Throws
  /// [ArgumentError] if `columnCount != other.rowCount`.
  CsrMatrix<T> operator *(CsrMatrix<T> other) {
    if (columnCount != other.rowCount) {
      throw ArgumentError(
        'Dimension mismatch: CsrMatrix ($rowCount x $columnCount) * CsrMatrix (${other.rowCount} x ${other.columnCount})',
      );
    }
    return _matmulSparse(other);
  }

  /// Solves the lower-triangular linear system `L * x = b` via forward
  /// substitution.
  ///
  /// Entries strictly above the main diagonal (`col > row`) are ignored, so
  /// combined `L + U` factors can be passed directly. When [unitDiagonal] is
  /// `true`, diagonal entries are treated as `1`. Throws [ArgumentError] on
  /// non-square or length-mismatched inputs, and [StateError] if a zero or
  /// missing diagonal entry is encountered when [unitDiagonal] is `false`.
  Vector<T> solveLowerTriangular(Vector<T> b, {bool unitDiagonal = false}) =>
      _solveTriangular(b, upper: false, unitDiagonal: unitDiagonal);

  /// Solves the upper-triangular linear system `U * x = b` via backward
  /// substitution.
  ///
  /// Entries strictly below the main diagonal (`col < row`) are ignored, so
  /// combined `L + U` factors can be passed directly. When [unitDiagonal] is
  /// `true`, diagonal entries are treated as `1`. Throws [ArgumentError] on
  /// non-square or length-mismatched inputs, and [StateError] if a zero or
  /// missing diagonal entry is encountered when [unitDiagonal] is `false`.
  Vector<T> solveUpperTriangular(Vector<T> b, {bool unitDiagonal = false}) =>
      _solveTriangular(b, upper: true, unitDiagonal: unitDiagonal);

  /// Unary matrix negation.
  CsrMatrix<T> operator -() {
    final field = type.field;
    final negatedValues = type.newList(values.length);
    for (var i = 0; i < values.length; i++) {
      negatedValues[i] = field.neg(values[i]);
    }
    return CsrMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowPointers: List<int>.of(rowPointers, growable: false),
      columnIndices: List<int>.of(columnIndices, growable: false),
      values: negatedValues,
      type: type,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CsrMatrix ||
        rowCount != other.rowCount ||
        columnCount != other.columnCount) {
      return false;
    }
    if (nonZeroCount == other.nonZeroCount) {
      var exactMatch = true;
      for (var i = 0; i <= rowCount; i++) {
        if (rowPointers[i] != other.rowPointers[i]) {
          exactMatch = false;
          break;
        }
      }
      if (exactMatch) {
        for (var i = 0; i < nonZeroCount; i++) {
          final otherVal = other.values[i];
          if (columnIndices[i] != other.columnIndices[i] ||
              otherVal is! T ||
              !type.equality.isEqual(values[i], otherVal)) {
            exactMatch = false;
            break;
          }
        }
        if (exactMatch) return true;
      }
    }

    final zero = type.field.additiveIdentity;
    final otherEq = other.type.equality;
    final otherZero = other.type.field.additiveIdentity;
    for (var r = 0; r < rowCount; r++) {
      var pA = rowPointers[r];
      final endA = rowPointers[r + 1];
      var pB = other.rowPointers[r];
      final endB = other.rowPointers[r + 1];

      while (pA < endA || pB < endB) {
        while (pA < endA && type.equality.isEqual(values[pA], zero)) {
          pA++;
        }
        while (pB < endB && otherEq.isEqual(other.values[pB], otherZero)) {
          pB++;
        }
        if (pA >= endA && pB >= endB) break;
        if (pA >= endA || pB >= endB) return false;

        final colA = columnIndices[pA];
        final colB = other.columnIndices[pB];
        if (colA != colB) return false;

        final valB = other.values[pB];
        if (valB is! T || !type.equality.isEqual(values[pA], valB)) {
          return false;
        }
        pA++;
        pB++;
      }
    }
    return true;
  }

  @override
  int get hashCode {
    final zero = type.field.additiveIdentity;
    var hash = Object.hash(rowCount, columnCount);
    for (var r = 0; r < rowCount; r++) {
      final start = rowPointers[r];
      final end = rowPointers[r + 1];
      for (var p = start; p < end; p++) {
        final val = values[p];
        if (!type.equality.isEqual(val, zero)) {
          hash = Object.hash(
            hash,
            r,
            columnIndices[p],
            type.equality.hash(val),
          );
        }
      }
    }
    return hash;
  }

  @override
  String toString() =>
      'CsrMatrix<$T>($rowCount x $columnCount, nonZeroCount: $nonZeroCount)';

  /// Converts this CSR matrix to Coordinate (COO) format.
  CooMatrix<T> toCoo() {
    final rIdx = List<int>.filled(nonZeroCount, 0);
    final cIdx = List<int>.filled(nonZeroCount, 0);
    final vals = type.newList(nonZeroCount);

    var k = 0;
    for (var i = 0; i < rowCount; i++) {
      final start = rowPointers[i];
      final end = rowPointers[i + 1];
      for (var ptr = start; ptr < end; ptr++) {
        rIdx[k] = i;
        cIdx[k] = columnIndices[ptr];
        vals[k] = values[ptr];
        k++;
      }
    }

    return CooMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowIndices: rIdx,
      columnIndices: cIdx,
      values: vals,
      type: type,
    );
  }

  /// Converts this CSR matrix to Compressed Sparse Column (CSC) format in
  /// `O(nonZeroCount + m + n)` time.
  CscMatrix<T> toCsc() {
    final csc = _transposeArrays(conjugate: false);
    return CscMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      columnPointers: csc.columnPointers,
      rowIndices: csc.rowIndices,
      values: csc.values,
      type: type,
    );
  }

  /// Converts this CSR matrix to a dense [Matrix].
  Matrix<T> toDense() {
    final field = type.field;
    final res = Matrix<T>.filled(
      rowCount,
      columnCount,
      field.additiveIdentity,
      type: type,
    );
    for (var i = 0; i < rowCount; i++) {
      final start = rowPointers[i];
      final end = rowPointers[i + 1];
      for (var ptr = start; ptr < end; ptr++) {
        final c = columnIndices[ptr];
        res.setUnchecked(i, c, field.add(res.getUnchecked(i, c), values[ptr]));
      }
    }
    return res;
  }

  ({List<int> columnPointers, List<int> rowIndices, List<T> values})
  _transposeArrays({required bool conjugate}) {
    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final columnPointers = List<int>.filled(columnCount + 1, 0);
    for (var r = 0; r < rowCount; r++) {
      final start = rowPointers[r];
      final end = rowPointers[r + 1];
      for (var p = start; p < end; p++) {
        if (!equality.isEqual(values[p], zero)) {
          columnPointers[columnIndices[p] + 1]++;
        }
      }
    }
    for (var c = 0; c < columnCount; c++) {
      columnPointers[c + 1] += columnPointers[c];
    }
    final totalNnz = columnPointers[columnCount];
    final nextPos = List<int>.of(columnPointers);
    final outRows = List<int>.filled(totalNnz, 0);
    final outVals = type.newList(totalNnz);
    for (var r = 0; r < rowCount; r++) {
      final start = rowPointers[r];
      final end = rowPointers[r + 1];
      for (var p = start; p < end; p++) {
        final val = values[p];
        if (!equality.isEqual(val, zero)) {
          final c = columnIndices[p];
          final dst = nextPos[c]++;
          outRows[dst] = r;
          outVals[dst] = conjugate ? field.conjugate(val) : val;
        }
      }
    }
    return (
      columnPointers: columnPointers,
      rowIndices: outRows,
      values: outVals,
    );
  }

  CsrMatrix<T> _combine(CsrMatrix<T> other, {required bool subtract}) {
    if (rowCount != other.rowCount || columnCount != other.columnCount) {
      throw ArgumentError(
        'Matrix dimensions must agree: ($rowCount x $columnCount) vs (${other.rowCount} x ${other.columnCount})',
      );
    }
    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final newRowPointers = List<int>.filled(rowCount + 1, 0);
    final newCols = <int>[];
    final newVals = <T>[];

    for (var r = 0; r < rowCount; r++) {
      var p1 = rowPointers[r];
      final end1 = rowPointers[r + 1];
      var p2 = other.rowPointers[r];
      final end2 = other.rowPointers[r + 1];

      while (p1 < end1 && p2 < end2) {
        final c1 = columnIndices[p1];
        final c2 = other.columnIndices[p2];
        if (c1 < c2) {
          newCols.add(c1);
          newVals.add(values[p1]);
          p1++;
        } else if (c2 < c1) {
          newCols.add(c2);
          newVals.add(
            subtract ? field.neg(other.values[p2]) : other.values[p2],
          );
          p2++;
        } else {
          final combined = subtract
              ? field.sub(values[p1], other.values[p2])
              : field.add(values[p1], other.values[p2]);
          if (!equality.isEqual(combined, zero)) {
            newCols.add(c1);
            newVals.add(combined);
          }
          p1++;
          p2++;
        }
      }
      while (p1 < end1) {
        newCols.add(columnIndices[p1]);
        newVals.add(values[p1]);
        p1++;
      }
      while (p2 < end2) {
        newCols.add(other.columnIndices[p2]);
        newVals.add(subtract ? field.neg(other.values[p2]) : other.values[p2]);
        p2++;
      }
      newRowPointers[r + 1] = newCols.length;
    }

    final valList = type.newList(newVals.length);
    for (var i = 0; i < newVals.length; i++) {
      valList[i] = newVals[i];
    }

    return CsrMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowPointers: newRowPointers,
      columnIndices: List<int>.of(newCols, growable: false),
      values: valList,
      type: type,
    );
  }

  CsrMatrix<T> _matmulSparse(CsrMatrix<T> other) {
    final field = type.field;
    final m = rowCount;
    final n = other.columnCount;

    final cRowPointers = List<int>.filled(m + 1, 0);
    final cColIndices = <int>[];
    final cValuesList = <T>[];

    final marker = List<int>.filled(n, -1);
    final x = type.newList(n, fillValue: field.additiveIdentity);
    final rowCols = <int>[];

    for (var i = 0; i < m; i++) {
      final aStart = rowPointers[i];
      final aEnd = rowPointers[i + 1];

      for (var aPtr = aStart; aPtr < aEnd; aPtr++) {
        final aVal = values[aPtr];
        final k = columnIndices[aPtr];

        final bStart = other.rowPointers[k];
        final bEnd = other.rowPointers[k + 1];

        for (var bPtr = bStart; bPtr < bEnd; bPtr++) {
          final col = other.columnIndices[bPtr];
          final bVal = other.values[bPtr];
          final prod = field.mul(aVal, bVal);

          if (marker[col] != i) {
            marker[col] = i;
            x[col] = prod;
            rowCols.add(col);
          } else {
            x[col] = field.add(x[col], prod);
          }
        }
      }

      if (rowCols.isNotEmpty) {
        rowCols.sort();
        for (var cIdx = 0; cIdx < rowCols.length; cIdx++) {
          final c = rowCols[cIdx];
          final val = x[c];
          if (!type.equality.isEqual(val, field.additiveIdentity)) {
            cColIndices.add(c);
            cValuesList.add(val);
          }
        }
        rowCols.clear();
      }
      cRowPointers[i + 1] = cColIndices.length;
    }

    final cValues = type.newList(cValuesList.length);
    for (var i = 0; i < cValuesList.length; i++) {
      cValues[i] = cValuesList[i];
    }

    return CsrMatrix<T>(
      rowCount: m,
      columnCount: n,
      rowPointers: cRowPointers,
      columnIndices: cColIndices,
      values: cValues,
      type: type,
    );
  }

  Matrix<T> _matmulDense(Matrix<T> other) {
    final field = type.field;
    final m = rowCount;
    final n = other.columnCount;

    final res = Matrix<T>.filled(m, n, field.additiveIdentity, type: type);

    for (var i = 0; i < m; i++) {
      final start = rowPointers[i];
      final end = rowPointers[i + 1];
      for (var ptr = start; ptr < end; ptr++) {
        final aVal = values[ptr];
        final k = columnIndices[ptr];

        for (var j = 0; j < n; j++) {
          final prod = field.mul(aVal, other.getUnchecked(k, j));
          res.setUnchecked(i, j, field.add(res.getUnchecked(i, j), prod));
        }
      }
    }
    return res;
  }

  Matrix<T> _matmulOperator(LinearOperator<T> other) {
    final field = type.field;
    final m = rowCount;
    final n = other.columnCount;

    final res = Matrix<T>.filled(m, n, field.additiveIdentity, type: type);
    final eJ = Vector<T>.filled(n, field.additiveIdentity, type: type);
    for (var j = 0; j < n; j++) {
      if (j > 0) eJ[j - 1] = field.additiveIdentity;
      eJ[j] = field.multiplicativeIdentity;
      final otherCol = other.apply(eJ);
      final thisCol = apply(otherCol);
      for (var i = 0; i < m; i++) {
        res.setUnchecked(i, j, thisCol.getUnchecked(i));
      }
    }
    return res;
  }

  Vector<T> _solveTriangular(
    Vector<T> b, {
    required bool upper,
    required bool unitDiagonal,
  }) {
    if (rowCount != columnCount) {
      throw ArgumentError(
        'Triangular solve requires a square matrix, got ($rowCount x $columnCount).',
      );
    }
    if (b.length != rowCount) {
      throw ArgumentError(
        'Vector length (${b.length}) must match matrix dimension ($rowCount).',
      );
    }
    final n = rowCount;
    if (identical(type, DataType.float64) && values is List<double>) {
      final res = Vector<double>.filled(n, 0.0, type: DataType.float64);
      final x = res.tensor.data as Float64List;
      final bRaw = b.tensor.data;
      if (b.tensor.isContiguous && bRaw is Float64List) {
        x.setRange(0, n, bRaw as Float64List, b.tensor.offset);
      } else {
        for (var i = 0; i < n; i++) {
          x[i] = (b.getUnchecked(i) as num).toDouble();
        }
      }
      final rPtrs = rowPointers;
      final cIdx = columnIndices;
      if (values is Float64List) {
        final dVals = values as Float64List;
        if (upper) {
          for (var i = n - 1; i >= 0; i--) {
            final start = rPtrs[i];
            final end = rPtrs[i + 1];
            var sum = x[i];
            var diag = unitDiagonal ? 1.0 : 0.0;
            var hasDiag = unitDiagonal;
            for (var p = start; p < end; p++) {
              final col = cIdx[p];
              if (col > i) {
                sum -= dVals[p] * x[col];
              } else if (!unitDiagonal && col == i) {
                diag = dVals[p];
                hasDiag = true;
              }
            }
            if (!hasDiag || diag == 0.0) {
              throw StateError(
                'Zero or missing diagonal entry at row $i in sparse triangular solve.',
              );
            }
            x[i] = unitDiagonal ? sum : sum / diag;
          }
        } else {
          for (var i = 0; i < n; i++) {
            final start = rPtrs[i];
            final end = rPtrs[i + 1];
            var sum = x[i];
            var diag = unitDiagonal ? 1.0 : 0.0;
            var hasDiag = unitDiagonal;
            for (var p = start; p < end; p++) {
              final col = cIdx[p];
              if (col < i) {
                sum -= dVals[p] * x[col];
              } else if (!unitDiagonal && col == i) {
                diag = dVals[p];
                hasDiag = true;
              }
            }
            if (!hasDiag || diag == 0.0) {
              throw StateError(
                'Zero or missing diagonal entry at row $i in sparse triangular solve.',
              );
            }
            x[i] = unitDiagonal ? sum : sum / diag;
          }
        }
      } else {
        final dVals = values as List<double>;
        for (var step = 0; step < n; step++) {
          final i = upper ? n - 1 - step : step;
          final start = rPtrs[i];
          final end = rPtrs[i + 1];
          var sum = x[i];
          var diag = unitDiagonal ? 1.0 : 0.0;
          var hasDiag = unitDiagonal;
          for (var p = start; p < end; p++) {
            final col = cIdx[p];
            if (upper ? col > i : col < i) {
              sum -= dVals[p] * x[col];
            } else if (!unitDiagonal && col == i) {
              diag = dVals[p];
              hasDiag = true;
            }
          }
          if (!hasDiag || diag == 0.0) {
            throw StateError(
              'Zero or missing diagonal entry at row $i in sparse triangular solve.',
            );
          }
          x[i] = unitDiagonal ? sum : sum / diag;
        }
      }
      return res as Vector<T>;
    }

    final field = type.field;
    final zero = field.additiveIdentity;
    final eq = type.equality;
    final res = Vector<T>.generate(n, (i) => b.getUnchecked(i), type: type);
    for (var step = 0; step < n; step++) {
      final i = upper ? n - 1 - step : step;
      final start = rowPointers[i];
      final end = rowPointers[i + 1];
      var sum = res.getUnchecked(i);
      T? diag;
      for (var p = start; p < end; p++) {
        final col = columnIndices[p];
        if (upper ? col > i : col < i) {
          sum = field.sub(sum, field.mul(values[p], res.getUnchecked(col)));
        } else if (!unitDiagonal && col == i) {
          diag = values[p];
        }
      }
      if (unitDiagonal) {
        res.setUnchecked(i, sum);
      } else {
        if (diag == null || eq.isEqual(diag, zero)) {
          throw StateError(
            'Zero or missing diagonal entry at row $i in sparse triangular solve.',
          );
        }
        res.setUnchecked(i, field.div(sum, diag));
      }
    }
    return res;
  }
}
