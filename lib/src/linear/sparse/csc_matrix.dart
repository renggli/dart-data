import 'dart:typed_data';

import '../../type/data_type.dart';
import '../matrix.dart';
import '../operator.dart';
import '../vector.dart';
import 'coo_matrix.dart';
import 'csr_matrix.dart';

/// Compressed Sparse Column (CSC) matrix.
///
/// Conceptually, CSC organizes non-zero sparse matrix entries column by column.
/// Mathematically, this represents a sparse matrix with compressed column
/// intervals `[colPointers[j], colPointers[j + 1])` indexing row numbers and
/// values, providing `O(nnz)` column slicing and transposed SpMV performance.
///
/// ```dart
/// final csc = CscMatrix<double>(
///   rowCount: 2,
///   colCount: 2,
///   colPointers: [0, 1, 2],
///   rowIndices: [0, 1],
///   values: [1.0, 2.0],
///   type: DataType.float64,
/// );
/// ```
class CscMatrix<T> implements LinearOperator<T> {
  /// Creates a Compressed Sparse Column (CSC) matrix from column pointers, row
  /// indices, and values.
  new({
    required this.rowCount,
    required this.colCount,
    required this.colPointers,
    required this.rowIndices,
    required this.values,
    required this.type,
  }) {
    if (rowCount < 0 || colCount < 0) {
      throw ArgumentError(
        'Dimensions must be non-negative: ($rowCount x $colCount)',
      );
    }
    if (colPointers.length != colCount + 1) {
      throw ArgumentError(
        'colPointers length (${colPointers.length}) must be colCount + 1 (${colCount + 1}).',
      );
    }
    if (rowIndices.length != values.length) {
      throw ArgumentError(
        'rowIndices (${rowIndices.length}) and values (${values.length}) must have the same length.',
      );
    }
    if (colPointers.first != 0) {
      throw ArgumentError.value(
        colPointers.first,
        'colPointers[0]',
        'First col pointer must be 0.',
      );
    }
    if (colPointers.last != values.length) {
      throw ArgumentError.value(
        colPointers.last,
        'colPointers.last',
        'Last col pointer must equal values length (${values.length}).',
      );
    }
    for (var j = 0; j < colCount; j++) {
      final start = colPointers[j];
      final end = colPointers[j + 1];
      if (start > end) {
        throw ArgumentError(
          'colPointers must be non-decreasing: colPointers[$j] ($start) > colPointers[${j + 1}] ($end).',
        );
      }
      for (var p = start; p < end - 1; p++) {
        if (rowIndices[p] >= rowIndices[p + 1]) {
          throw ArgumentError(
            'rowIndices within column $j must be strictly increasing: '
            'rowIndices[$p] (${rowIndices[p]}) >= rowIndices[${p + 1}] (${rowIndices[p + 1]}).',
          );
        }
      }
    }
    for (var i = 0; i < rowIndices.length; i++) {
      final r = rowIndices[i];
      if (r < 0 || r >= rowCount) {
        throw RangeError.range(r, 0, rowCount - 1, 'rowIndices[$i]');
      }
    }
  }

  /// Constructs a CSC matrix from coordinate triplets.
  factory fromEntries(
    int rowCount,
    int colCount,
    Iterable<(int, int, T)> entries, {
    DataType<T>? type,
  }) => CooMatrix.fromEntries(rowCount, colCount, entries, type: type).toCsc();

  /// Constructs a CSC matrix from a dense [matrix].
  factory fromDense(Matrix<T> matrix) => CooMatrix.fromDense(matrix).toCsc();

  @override
  final int rowCount;

  @override
  final int colCount;

  @override
  final DataType<T> type;

  /// Index pointers into [rowIndices] and [values] for each column.
  final List<int> colPointers;

  /// Row index for each non-zero element.
  final List<int> rowIndices;

  /// Non-zero entry values.
  final List<T> values;

  /// Number of stored non-zero elements.
  int get nnz => values.length;

  /// Gets the element at ([row], [col]), returning additive identity if zero.
  T get(int row, int col) {
    if (row < 0 || row >= rowCount || col < 0 || col >= colCount) {
      throw RangeError(
        'Coordinates ($row, $col) out of bounds for matrix ($rowCount x $colCount)',
      );
    }
    var lo = colPointers[col];
    var hi = colPointers[col + 1] - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >>> 1;
      final midRow = rowIndices[mid];
      if (midRow < row) {
        lo = mid + 1;
      } else if (midRow > row) {
        hi = mid - 1;
      } else {
        return values[mid];
      }
    }
    return type.field.additiveIdentity;
  }

  @override
  Vector<T> apply(Vector<T> x) {
    if (colCount != x.length) {
      throw ArgumentError(
        'Vector length (${x.length}) must match colCount ($colCount)',
      );
    }
    final field = type.field;
    final res = Vector<T>.filled(rowCount, field.additiveIdentity, type: type);
    for (var j = 0; j < colCount; j++) {
      final xj = x.getUnchecked(j);
      final start = colPointers[j];
      final end = colPointers[j + 1];
      for (var ptr = start; ptr < end; ptr++) {
        final row = rowIndices[ptr];
        res.setUnchecked(
          row,
          field.add(res.getUnchecked(row), field.mul(values[ptr], xj)),
        );
      }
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
    final res = Vector<T>.filled(colCount, field.additiveIdentity, type: type);
    final xContig = x.tensor.isContiguous;
    final xData = x.tensor.data;
    final xOffset = x.tensor.offset;

    for (var j = 0; j < colCount; j++) {
      final start = colPointers[j];
      final end = colPointers[j + 1];
      var sum = field.additiveIdentity;
      if (xContig) {
        for (var ptr = start; ptr < end; ptr++) {
          sum = field.add(
            sum,
            field.mul(values[ptr], xData[xOffset + rowIndices[ptr]]),
          );
        }
      } else {
        for (var ptr = start; ptr < end; ptr++) {
          sum = field.add(
            sum,
            field.mul(values[ptr], x.getUnchecked(rowIndices[ptr])),
          );
        }
      }
      res.setUnchecked(j, sum);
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
    final res = Vector<T>.filled(colCount, field.additiveIdentity, type: type);
    final xContig = x.tensor.isContiguous;
    final xData = x.tensor.data;
    final xOffset = x.tensor.offset;

    for (var j = 0; j < colCount; j++) {
      final start = colPointers[j];
      final end = colPointers[j + 1];
      var sum = field.additiveIdentity;
      if (xContig) {
        for (var ptr = start; ptr < end; ptr++) {
          sum = field.add(
            sum,
            field.mul(
              field.conjugate(values[ptr]),
              xData[xOffset + rowIndices[ptr]],
            ),
          );
        }
      } else {
        for (var ptr = start; ptr < end; ptr++) {
          sum = field.add(
            sum,
            field.mul(
              field.conjugate(values[ptr]),
              x.getUnchecked(rowIndices[ptr]),
            ),
          );
        }
      }
      res.setUnchecked(j, sum);
    }
    return res;
  }

  @override
  LinearOperator<T> matmul(LinearOperator<T> other) {
    if (colCount != other.rowCount) {
      throw ArgumentError(
        'Dimension mismatch: CscMatrix ($rowCount x $colCount) * Operator (${other.rowCount} x ${other.colCount})',
      );
    }
    if (other is CscMatrix<T>) {
      return _matmulSparse(other);
    } else if (other is CooMatrix<T>) {
      return _matmulSparse(other.toCsc());
    }
    return toCsr().matmul(other);
  }

  /// Multiplies this CSC matrix with [other] CSC matrix (`A * other`).
  ///
  /// Uses column-by-column Gustavson's algorithm with zero-entry pruning.
  /// Throws [ArgumentError] if `colCount != other.rowCount`.
  CscMatrix<T> operator *(CscMatrix<T> other) {
    if (colCount != other.rowCount) {
      throw ArgumentError(
        'Dimension mismatch: CscMatrix ($rowCount x $colCount) * CscMatrix (${other.rowCount} x ${other.colCount})',
      );
    }
    return _matmulSparse(other);
  }

  /// Solves the lower-triangular linear system `L * x = b` via column-oriented
  /// forward substitution.
  ///
  /// Entries strictly above the main diagonal (`row < col`) are ignored. When
  /// [unitDiagonal] is `true`, diagonal entries are treated as `1`. Throws
  /// [ArgumentError] on dimension mismatch or [StateError] if a zero/missing
  /// diagonal is encountered when [unitDiagonal] is `false`.
  Vector<T> solveLowerTriangular(Vector<T> b, {bool unitDiagonal = false}) =>
      _solveTriangular(b, upper: false, unitDiagonal: unitDiagonal);

  /// Solves the upper-triangular linear system `U * x = b` via column-oriented
  /// backward substitution.
  ///
  /// Entries strictly below the main diagonal (`row > col`) are ignored. When
  /// [unitDiagonal] is `true`, diagonal entries are treated as `1`. Throws
  /// [ArgumentError] on dimension mismatch or [StateError] if a zero/missing
  /// diagonal is encountered when [unitDiagonal] is `false`.
  Vector<T> solveUpperTriangular(Vector<T> b, {bool unitDiagonal = false}) =>
      _solveTriangular(b, upper: true, unitDiagonal: unitDiagonal);

  /// Returns the permuted matrix `B = P * A * Q` where
  /// `B[i, j] = A[rowPerm[i], colPerm[j]]`.
  ///
  /// Defaults [colPerm] to [rowPerm], producing symmetric permutation
  /// `P * A * P^T`. Throws [ArgumentError] if either permutation is invalid or
  /// does not match matrix dimensions.
  CscMatrix<T> permute(List<int> rowPerm, [List<int>? colPerm]) {
    final effectiveColPerm = colPerm ?? rowPerm;
    if (rowPerm.length != rowCount) {
      throw ArgumentError(
        'rowPerm length (${rowPerm.length}) must match rowCount ($rowCount).',
      );
    }
    if (effectiveColPerm.length != colCount) {
      throw ArgumentError(
        'colPerm length (${effectiveColPerm.length}) must match colCount ($colCount).',
      );
    }
    final rowInv = _invertPermutation(rowPerm, 'rowPerm');
    _validatePermutation(effectiveColPerm, 'colPerm');

    final outColPointers = List<int>.filled(colCount + 1, 0);
    final outRowIndices = List<int>.filled(nnz, 0);
    final outValues = type.newList(nnz);
    final work = <({int row, T value})>[];
    var writePos = 0;

    for (var newCol = 0; newCol < colCount; newCol++) {
      final oldCol = effectiveColPerm[newCol];
      final start = colPointers[oldCol];
      final end = colPointers[oldCol + 1];
      outColPointers[newCol] = writePos;
      work.clear();
      for (var p = start; p < end; p++) {
        work.add((row: rowInv[rowIndices[p]], value: values[p]));
      }
      work.sort((a, b) => a.row.compareTo(b.row));
      for (final item in work) {
        outRowIndices[writePos] = item.row;
        outValues[writePos] = item.value;
        writePos++;
      }
    }
    outColPointers[colCount] = writePos;

    return CscMatrix(
      rowCount: rowCount,
      colCount: colCount,
      colPointers: outColPointers,
      rowIndices: outRowIndices,
      values: outValues,
      type: type,
    );
  }

  /// Returns the transposed sparse matrix.
  CscMatrix<T> get transposed {
    final transposed = _transposeArrays(conjugate: false);
    return CscMatrix(
      rowCount: colCount,
      colCount: rowCount,
      colPointers: transposed.rowPointers,
      rowIndices: transposed.colIndices,
      values: transposed.values,
      type: type,
    );
  }

  /// Returns the conjugate transpose (Hermitian adjoint) sparse matrix.
  CscMatrix<T> get conjugateTranspose {
    final transposed = _transposeArrays(conjugate: true);
    return CscMatrix(
      rowCount: colCount,
      colCount: rowCount,
      colPointers: transposed.rowPointers,
      rowIndices: transposed.colIndices,
      values: transposed.values,
      type: type,
    );
  }

  /// Scales every element by [scalar].
  CscMatrix<T> scale(T scalar) {
    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final newColPointers = List<int>.filled(colCount + 1, 0);
    final newRowIndices = <int>[];
    final newValuesList = <T>[];
    for (var c = 0; c < colCount; c++) {
      newColPointers[c] = newValuesList.length;
      final start = colPointers[c];
      final end = colPointers[c + 1];
      for (var i = start; i < end; i++) {
        final scaled = field.mul(values[i], scalar);
        if (!equality.isEqual(scaled, zero)) {
          newRowIndices.add(rowIndices[i]);
          newValuesList.add(scaled);
        }
      }
    }
    newColPointers[colCount] = newValuesList.length;
    final newValues = type.newList(newValuesList.length);
    for (var i = 0; i < newValuesList.length; i++) {
      newValues[i] = newValuesList[i];
    }
    return CscMatrix(
      rowCount: rowCount,
      colCount: colCount,
      colPointers: newColPointers,
      rowIndices: List<int>.of(newRowIndices, growable: false),
      values: newValues,
      type: type,
    );
  }

  /// Adds [other] sparse matrix to this matrix.
  CscMatrix<T> operator +(CscMatrix<T> other) =>
      _combine(other, subtract: false);

  /// Subtracts [other] sparse matrix from this matrix.
  CscMatrix<T> operator -(CscMatrix<T> other) =>
      _combine(other, subtract: true);

  /// Unary matrix negation.
  CscMatrix<T> operator -() {
    final field = type.field;
    final negatedValues = type.newList(values.length);
    for (var i = 0; i < values.length; i++) {
      negatedValues[i] = field.neg(values[i]);
    }
    return CscMatrix(
      rowCount: rowCount,
      colCount: colCount,
      colPointers: List<int>.of(colPointers, growable: false),
      rowIndices: List<int>.of(rowIndices, growable: false),
      values: negatedValues,
      type: type,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CscMatrix ||
        rowCount != other.rowCount ||
        colCount != other.colCount) {
      return false;
    }
    if (nnz == other.nnz) {
      var exactMatch = true;
      for (var j = 0; j <= colCount; j++) {
        if (colPointers[j] != other.colPointers[j]) {
          exactMatch = false;
          break;
        }
      }
      if (exactMatch) {
        for (var i = 0; i < nnz; i++) {
          final otherVal = other.values[i];
          if (rowIndices[i] != other.rowIndices[i] ||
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
    for (var c = 0; c < colCount; c++) {
      var pA = colPointers[c];
      final endA = colPointers[c + 1];
      var pB = other.colPointers[c];
      final endB = other.colPointers[c + 1];

      while (pA < endA || pB < endB) {
        while (pA < endA && type.equality.isEqual(values[pA], zero)) {
          pA++;
        }
        while (pB < endB && otherEq.isEqual(other.values[pB], otherZero)) {
          pB++;
        }
        if (pA >= endA && pB >= endB) break;
        if (pA >= endA || pB >= endB) return false;

        final rowA = rowIndices[pA];
        final rowB = other.rowIndices[pB];
        if (rowA != rowB) return false;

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
    var hash = Object.hash(rowCount, colCount);
    for (var c = 0; c < colCount; c++) {
      final start = colPointers[c];
      final end = colPointers[c + 1];
      for (var p = start; p < end; p++) {
        final val = values[p];
        if (!type.equality.isEqual(val, zero)) {
          hash = Object.hash(hash, rowIndices[p], c, type.equality.hash(val));
        }
      }
    }
    return hash;
  }

  @override
  String toString() => 'CscMatrix<$T>($rowCount x $colCount, nnz: $nnz)';

  /// Converts this CSC matrix to Coordinate (COO) format.
  CooMatrix<T> toCoo() {
    final rIdx = List<int>.filled(nnz, 0);
    final cIdx = List<int>.filled(nnz, 0);
    final vals = type.newList(nnz);

    var k = 0;
    for (var j = 0; j < colCount; j++) {
      final start = colPointers[j];
      final end = colPointers[j + 1];
      for (var ptr = start; ptr < end; ptr++) {
        rIdx[k] = rowIndices[ptr];
        cIdx[k] = j;
        vals[k] = values[ptr];
        k++;
      }
    }

    return CooMatrix(
      rowCount: rowCount,
      colCount: colCount,
      rowIndices: rIdx,
      colIndices: cIdx,
      values: vals,
      type: type,
    );
  }

  /// Converts this CSC matrix to Compressed Sparse Row (CSR) format in
  /// `O(nnz + m + n)` time.
  CsrMatrix<T> toCsr() {
    final csr = _transposeArrays(conjugate: false);
    return CsrMatrix(
      rowCount: rowCount,
      colCount: colCount,
      rowPointers: csr.rowPointers,
      colIndices: csr.colIndices,
      values: csr.values,
      type: type,
    );
  }

  /// Converts this CSC matrix to a dense [Matrix].
  Matrix<T> toDense() {
    final field = type.field;
    final res = Matrix<T>.filled(
      rowCount,
      colCount,
      field.additiveIdentity,
      type: type,
    );
    for (var j = 0; j < colCount; j++) {
      final start = colPointers[j];
      final end = colPointers[j + 1];
      for (var ptr = start; ptr < end; ptr++) {
        final r = rowIndices[ptr];
        res.setUnchecked(r, j, field.add(res.getUnchecked(r, j), values[ptr]));
      }
    }
    return res;
  }

  ({List<int> rowPointers, List<int> colIndices, List<T> values})
  _transposeArrays({required bool conjugate}) {
    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final rowPointers = List<int>.filled(rowCount + 1, 0);
    for (var c = 0; c < colCount; c++) {
      final start = colPointers[c];
      final end = colPointers[c + 1];
      for (var p = start; p < end; p++) {
        if (!equality.isEqual(values[p], zero)) {
          rowPointers[rowIndices[p] + 1]++;
        }
      }
    }
    for (var r = 0; r < rowCount; r++) {
      rowPointers[r + 1] += rowPointers[r];
    }
    final totalNnz = rowPointers[rowCount];
    final nextPos = List<int>.of(rowPointers);
    final outCols = List<int>.filled(totalNnz, 0);
    final outVals = type.newList(totalNnz);
    for (var c = 0; c < colCount; c++) {
      final start = colPointers[c];
      final end = colPointers[c + 1];
      for (var p = start; p < end; p++) {
        final val = values[p];
        if (!equality.isEqual(val, zero)) {
          final r = rowIndices[p];
          final dst = nextPos[r]++;
          outCols[dst] = c;
          outVals[dst] = conjugate ? field.conjugate(val) : val;
        }
      }
    }
    return (rowPointers: rowPointers, colIndices: outCols, values: outVals);
  }

  CscMatrix<T> _combine(CscMatrix<T> other, {required bool subtract}) {
    if (rowCount != other.rowCount || colCount != other.colCount) {
      throw ArgumentError(
        'Matrix dimensions must agree: ($rowCount x $colCount) vs (${other.rowCount} x ${other.colCount})',
      );
    }
    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final newColPointers = List<int>.filled(colCount + 1, 0);
    final newRows = <int>[];
    final newVals = <T>[];

    for (var c = 0; c < colCount; c++) {
      var p1 = colPointers[c];
      final end1 = colPointers[c + 1];
      var p2 = other.colPointers[c];
      final end2 = other.colPointers[c + 1];

      while (p1 < end1 && p2 < end2) {
        final r1 = rowIndices[p1];
        final r2 = other.rowIndices[p2];
        if (r1 < r2) {
          newRows.add(r1);
          newVals.add(values[p1]);
          p1++;
        } else if (r2 < r1) {
          newRows.add(r2);
          newVals.add(
            subtract ? field.neg(other.values[p2]) : other.values[p2],
          );
          p2++;
        } else {
          final combined = subtract
              ? field.sub(values[p1], other.values[p2])
              : field.add(values[p1], other.values[p2]);
          if (!equality.isEqual(combined, zero)) {
            newRows.add(r1);
            newVals.add(combined);
          }
          p1++;
          p2++;
        }
      }
      while (p1 < end1) {
        newRows.add(rowIndices[p1]);
        newVals.add(values[p1]);
        p1++;
      }
      while (p2 < end2) {
        newRows.add(other.rowIndices[p2]);
        newVals.add(subtract ? field.neg(other.values[p2]) : other.values[p2]);
        p2++;
      }
      newColPointers[c + 1] = newRows.length;
    }

    final valList = type.newList(newVals.length);
    for (var i = 0; i < newVals.length; i++) {
      valList[i] = newVals[i];
    }

    return CscMatrix(
      rowCount: rowCount,
      colCount: colCount,
      colPointers: newColPointers,
      rowIndices: List<int>.of(newRows, growable: false),
      values: valList,
      type: type,
    );
  }

  CscMatrix<T> _matmulSparse(CscMatrix<T> other) {
    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final m = rowCount;
    final n = other.colCount;

    final cColPointers = List<int>.filled(n + 1, 0);
    final cRowIndices = <int>[];
    final cValuesList = <T>[];

    final marker = List<int>.filled(m, -1);
    final x = type.newList(m, fillValue: zero);
    final colRows = <int>[];

    for (var j = 0; j < n; j++) {
      final bStart = other.colPointers[j];
      final bEnd = other.colPointers[j + 1];

      for (var bPtr = bStart; bPtr < bEnd; bPtr++) {
        final k = other.rowIndices[bPtr];
        final bVal = other.values[bPtr];

        final aStart = colPointers[k];
        final aEnd = colPointers[k + 1];
        for (var aPtr = aStart; aPtr < aEnd; aPtr++) {
          final row = rowIndices[aPtr];
          final prod = field.mul(values[aPtr], bVal);
          if (marker[row] != j) {
            marker[row] = j;
            x[row] = prod;
            colRows.add(row);
          } else {
            x[row] = field.add(x[row], prod);
          }
        }
      }

      if (colRows.isNotEmpty) {
        colRows.sort();
        for (var rIdx = 0; rIdx < colRows.length; rIdx++) {
          final r = colRows[rIdx];
          final val = x[r];
          if (!equality.isEqual(val, zero)) {
            cRowIndices.add(r);
            cValuesList.add(val);
          }
        }
        colRows.clear();
      }
      cColPointers[j + 1] = cRowIndices.length;
    }

    final cValues = type.newList(cValuesList.length);
    for (var i = 0; i < cValuesList.length; i++) {
      cValues[i] = cValuesList[i];
    }

    return CscMatrix(
      rowCount: m,
      colCount: n,
      colPointers: cColPointers,
      rowIndices: cRowIndices,
      values: cValues,
      type: type,
    );
  }

  Vector<T> _solveTriangular(
    Vector<T> b, {
    required bool upper,
    required bool unitDiagonal,
  }) {
    if (rowCount != colCount) {
      throw ArgumentError(
        'Triangular solve requires a square matrix, got ($rowCount x $colCount).',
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
      final dVals = values as List<double>;
      for (var i = 0; i < n; i++) {
        x[i] = (b.getUnchecked(i) as num).toDouble();
      }
      for (var step = 0; step < n; step++) {
        final j = upper ? n - 1 - step : step;
        final start = colPointers[j];
        final end = colPointers[j + 1];
        if (!unitDiagonal) {
          var diag = 0.0;
          var hasDiag = false;
          for (var p = start; p < end; p++) {
            if (rowIndices[p] == j) {
              diag = dVals[p];
              hasDiag = true;
              break;
            }
          }
          if (!hasDiag || diag == 0.0) {
            throw StateError(
              'Zero or missing diagonal entry at column $j in sparse triangular solve.',
            );
          }
          x[j] /= diag;
        }
        final xj = x[j];
        for (var p = start; p < end; p++) {
          final row = rowIndices[p];
          if (upper ? row < j : row > j) {
            x[row] -= dVals[p] * xj;
          }
        }
      }
      return res as Vector<T>;
    }

    final field = type.field;
    final zero = field.additiveIdentity;
    final eq = type.equality;
    final res = Vector<T>.generate(n, (i) => b.getUnchecked(i), type: type);
    for (var step = 0; step < n; step++) {
      final j = upper ? n - 1 - step : step;
      final start = colPointers[j];
      final end = colPointers[j + 1];
      if (!unitDiagonal) {
        T? diag;
        for (var p = start; p < end; p++) {
          if (rowIndices[p] == j) {
            diag = values[p];
            break;
          }
        }
        if (diag == null || eq.isEqual(diag, zero)) {
          throw StateError(
            'Zero or missing diagonal entry at column $j in sparse triangular solve.',
          );
        }
        res.setUnchecked(j, field.div(res.getUnchecked(j), diag));
      }
      final xj = res.getUnchecked(j);
      for (var p = start; p < end; p++) {
        final row = rowIndices[p];
        if (upper ? row < j : row > j) {
          res.setUnchecked(
            row,
            field.sub(res.getUnchecked(row), field.mul(values[p], xj)),
          );
        }
      }
    }
    return res;
  }

  static List<int> _invertPermutation(List<int> perm, String name) {
    final n = perm.length;
    final inv = List<int>.filled(n, -1);
    for (var i = 0; i < n; i++) {
      final p = perm[i];
      if (p < 0 || p >= n) {
        throw RangeError.range(p, 0, n - 1, '$name[$i]');
      }
      if (inv[p] != -1) {
        throw ArgumentError.value(
          p,
          '$name[$i]',
          'Duplicate permutation index.',
        );
      }
      inv[p] = i;
    }
    return inv;
  }

  static void _validatePermutation(List<int> perm, String name) {
    final n = perm.length;
    final seen = List<bool>.filled(n, false);
    for (var i = 0; i < n; i++) {
      final p = perm[i];
      if (p < 0 || p >= n) {
        throw RangeError.range(p, 0, n - 1, '$name[$i]');
      }
      if (seen[p]) {
        throw ArgumentError.value(
          p,
          '$name[$i]',
          'Duplicate permutation index.',
        );
      }
      seen[p] = true;
    }
  }
}
