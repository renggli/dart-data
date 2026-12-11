import '../../type/data_type.dart';
import '../matrix.dart';
import '../operator.dart';
import '../vector.dart';
import 'csc_matrix.dart';
import 'csr_matrix.dart';

/// Coordinate format (COO) sparse matrix.
///
/// Conceptually, a sparse matrix only stores non-zero entries by recording each
/// entry's row index, column index, and value. Mathematically, this stores the
/// multiset of non-zero entries `{(i_k, j_k, v_k)}` allowing `O(1)` dynamic
/// appending.
///
/// ```dart
/// final coo = CooMatrix<double>(
///   rowCount: 3,
///   columnCount: 3,
///   rowIndices: [0, 1, 2],
///   columnIndices: [0, 1, 2],
///   values: [1.0, 2.0, 3.0],
///   type: DataType.float64,
/// );
/// ```
final class CooMatrix<T> implements LinearOperator<T> {
  /// Creates a Coordinate format (COO) sparse matrix from explicit index and
  /// value buffers.
  new({
    required this.rowCount,
    required this.columnCount,
    required this.rowIndices,
    required this.columnIndices,
    required this.values,
    required this.type,
  }) {
    if (rowCount < 0 || columnCount < 0) {
      throw ArgumentError(
        'Dimensions must be non-negative: ($rowCount x $columnCount)',
      );
    }
    if (rowIndices.length != columnIndices.length ||
        rowIndices.length != values.length) {
      throw ArgumentError(
        'rowIndices (${rowIndices.length}), columnIndices (${columnIndices.length}), and values (${values.length}) must have the same length.',
      );
    }
    for (var i = 0; i < rowIndices.length; i++) {
      final r = rowIndices[i];
      final c = columnIndices[i];
      if (r < 0 || r >= rowCount) {
        throw RangeError.range(r, 0, rowCount - 1, 'rowIndices[$i]');
      }
      if (c < 0 || c >= columnCount) {
        throw RangeError.range(c, 0, columnCount - 1, 'columnIndices[$i]');
      }
    }
  }

  /// Constructs a COO matrix from coordinate triplets.
  factory fromEntries(
    int rowCount,
    int columnCount,
    Iterable<(int, int, T)> entries, {
    DataType<T>? type,
  }) {
    if (rowCount < 0 || columnCount < 0) {
      throw ArgumentError(
        'Dimensions must be non-negative: ($rowCount x $columnCount)',
      );
    }
    final list = entries.toList(growable: false);
    final effectiveType =
        type ??
        (list.isEmpty
            ? DataType.fromType<T>()
            : DataType.fromIterable([for (final (_, _, v) in list) v]));
    final rowIndices = <int>[];
    final columnIndices = <int>[];
    final values = <T>[];
    for (final (r, c, v) in list) {
      if (r < 0 || r >= rowCount || c < 0 || c >= columnCount) {
        throw RangeError(
          'Coordinates ($r, $c) out of bounds for matrix ($rowCount x $columnCount)',
        );
      }
      rowIndices.add(r);
      columnIndices.add(c);
      values.add(v);
    }
    return CooMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowIndices: rowIndices,
      columnIndices: columnIndices,
      values: values,
      type: effectiveType,
    );
  }

  /// Constructs a COO matrix from a dense [matrix].
  factory fromDense(Matrix<T> matrix) {
    final type = matrix.type;
    final zero = type.field.additiveIdentity;
    final rowIndices = <int>[];
    final columnIndices = <int>[];
    final values = <T>[];
    for (var row = 0; row < matrix.rowCount; row++) {
      for (var col = 0; col < matrix.columnCount; col++) {
        final val = matrix.getUnchecked(row, col);
        if (!type.equality.isEqual(val, zero)) {
          rowIndices.add(row);
          columnIndices.add(col);
          values.add(val);
        }
      }
    }
    return CooMatrix(
      rowCount: matrix.rowCount,
      columnCount: matrix.columnCount,
      rowIndices: rowIndices,
      columnIndices: columnIndices,
      values: values,
      type: type,
    );
  }

  @override
  final int rowCount;

  @override
  final int columnCount;

  @override
  final DataType<T> type;

  /// Row coordinate list.
  final List<int> rowIndices;

  /// Column coordinate list.
  final List<int> columnIndices;

  /// Non-zero entry values.
  final List<T> values;

  /// Number of stored non-zero entries.
  int get nonZeroCount => values.length;

  /// Gets the element at ([row], [col]), returning additive identity if zero.
  T get(int row, int col) {
    if (row < 0 || row >= rowCount || col < 0 || col >= columnCount) {
      throw RangeError(
        'Coordinates ($row, $col) out of bounds for matrix ($rowCount x $columnCount)',
      );
    }
    final field = type.field;
    var sum = field.additiveIdentity;
    for (var k = 0; k < nonZeroCount; k++) {
      if (rowIndices[k] == row && columnIndices[k] == col) {
        sum = field.add(sum, values[k]);
      }
    }
    return sum;
  }

  @override
  Vector<T> apply(Vector<T> x) {
    if (columnCount != x.length) {
      throw ArgumentError(
        'Vector length (${x.length}) must match columnCount ($columnCount)',
      );
    }
    final field = type.field;
    final res = Vector<T>.filled(rowCount, field.additiveIdentity, type: type);
    for (var k = 0; k < nonZeroCount; k++) {
      final row = rowIndices[k];
      final col = columnIndices[k];
      res.setUnchecked(
        row,
        field.add(
          res.getUnchecked(row),
          field.mul(values[k], x.getUnchecked(col)),
        ),
      );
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
    for (var k = 0; k < nonZeroCount; k++) {
      final row = rowIndices[k];
      final col = columnIndices[k];
      res.setUnchecked(
        col,
        field.add(
          res.getUnchecked(col),
          field.mul(values[k], x.getUnchecked(row)),
        ),
      );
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
    for (var k = 0; k < nonZeroCount; k++) {
      final row = rowIndices[k];
      final col = columnIndices[k];
      res.setUnchecked(
        col,
        field.add(
          res.getUnchecked(col),
          field.mul(field.conjugate(values[k]), x.getUnchecked(row)),
        ),
      );
    }
    return res;
  }

  /// Returns the transposed sparse matrix.
  CooMatrix<T> get transposed => CooMatrix(
    rowCount: columnCount,
    columnCount: rowCount,
    rowIndices: List<int>.of(columnIndices, growable: false),
    columnIndices: List<int>.of(rowIndices, growable: false),
    values: type.copyList(values),
    type: type,
  );

  /// Returns the conjugate transpose (Hermitian adjoint) sparse matrix.
  CooMatrix<T> get conjugateTranspose {
    final field = type.field;
    final conjValues = type.newList(values.length);
    for (var i = 0; i < values.length; i++) {
      conjValues[i] = field.conjugate(values[i]);
    }
    return CooMatrix(
      rowCount: columnCount,
      columnCount: rowCount,
      rowIndices: List<int>.of(columnIndices, growable: false),
      columnIndices: List<int>.of(rowIndices, growable: false),
      values: conjValues,
      type: type,
    );
  }

  /// Scales every element by [scalar].
  CooMatrix<T> scale(T scalar) {
    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final newRowIndices = <int>[];
    final newColIndices = <int>[];
    final newValuesList = <T>[];
    for (var i = 0; i < values.length; i++) {
      final scaled = field.mul(values[i], scalar);
      if (!equality.isEqual(scaled, zero)) {
        newRowIndices.add(rowIndices[i]);
        newColIndices.add(columnIndices[i]);
        newValuesList.add(scaled);
      }
    }
    final newValues = type.newList(newValuesList.length);
    for (var i = 0; i < newValuesList.length; i++) {
      newValues[i] = newValuesList[i];
    }
    return CooMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowIndices: List<int>.of(newRowIndices, growable: false),
      columnIndices: List<int>.of(newColIndices, growable: false),
      values: newValues,
      type: type,
    );
  }

  /// Adds [other] sparse matrix to this matrix.
  CooMatrix<T> operator +(CooMatrix<T> other) =>
      _combine(other, subtract: false);

  /// Subtracts [other] sparse matrix from this matrix.
  CooMatrix<T> operator -(CooMatrix<T> other) =>
      _combine(other, subtract: true);

  /// Multiplies this COO matrix with [other] COO matrix (`A * other`).
  ///
  /// Throws [ArgumentError] if `columnCount != other.rowCount`.
  CooMatrix<T> operator *(CooMatrix<T> other) {
    if (columnCount != other.rowCount) {
      throw ArgumentError(
        'Dimension mismatch: CooMatrix ($rowCount x $columnCount) * CooMatrix (${other.rowCount} x ${other.columnCount})',
      );
    }
    return (toCsr() * other.toCsr()).toCoo();
  }

  /// Unary matrix negation.
  CooMatrix<T> operator -() {
    final field = type.field;
    final negatedValues = type.newList(values.length);
    for (var i = 0; i < values.length; i++) {
      negatedValues[i] = field.neg(values[i]);
    }
    return CooMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowIndices: List<int>.of(rowIndices, growable: false),
      columnIndices: List<int>.of(columnIndices, growable: false),
      values: negatedValues,
      type: type,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CooMatrix ||
        rowCount != other.rowCount ||
        columnCount != other.columnCount) {
      return false;
    }
    return toCsr() == other.toCsr();
  }

  @override
  int get hashCode => toCsr().hashCode;

  @override
  String toString() =>
      'CooMatrix<$T>($rowCount x $columnCount, nonZeroCount: $nonZeroCount)';

  @override
  LinearOperator<T> matrixMultiply(LinearOperator<T> other) =>
      toCsr().matrixMultiply(other);

  /// Converts this COO matrix to Compressed Sparse Row (CSR) format.
  CsrMatrix<T> toCsr() {
    final order = List<int>.generate(nonZeroCount, (i) => i);
    order.sort((a, b) {
      final cmp = rowIndices[a].compareTo(rowIndices[b]);
      return cmp != 0 ? cmp : columnIndices[a].compareTo(columnIndices[b]);
    });

    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final rowPointers = List<int>.filled(rowCount + 1, 0);
    final coalescedCols = <int>[];
    final coalescedVals = <T>[];

    var k = 0;
    while (k < nonZeroCount) {
      final idx = order[k];
      final r = rowIndices[idx];
      final c = columnIndices[idx];
      var sum = values[idx];
      k++;
      while (k < nonZeroCount) {
        final nextIdx = order[k];
        if (rowIndices[nextIdx] != r || columnIndices[nextIdx] != c) break;
        sum = field.add(sum, values[nextIdx]);
        k++;
      }
      if (!equality.isEqual(sum, zero)) {
        rowPointers[r + 1]++;
        coalescedCols.add(c);
        coalescedVals.add(sum);
      }
    }
    for (var i = 0; i < rowCount; i++) {
      rowPointers[i + 1] += rowPointers[i];
    }

    final csrValues = type.newList(coalescedVals.length);
    for (var i = 0; i < coalescedVals.length; i++) {
      csrValues[i] = coalescedVals[i];
    }

    return CsrMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowPointers: rowPointers,
      columnIndices: List<int>.of(coalescedCols, growable: false),
      values: csrValues,
      type: type,
    );
  }

  /// Converts this COO matrix to Compressed Sparse Column (CSC) format.
  CscMatrix<T> toCsc() {
    final order = List<int>.generate(nonZeroCount, (i) => i);
    order.sort((a, b) {
      final cmp = columnIndices[a].compareTo(columnIndices[b]);
      return cmp != 0 ? cmp : rowIndices[a].compareTo(rowIndices[b]);
    });

    final field = type.field;
    final equality = type.equality;
    final zero = field.additiveIdentity;
    final columnPointers = List<int>.filled(columnCount + 1, 0);
    final coalescedRows = <int>[];
    final coalescedVals = <T>[];

    var k = 0;
    while (k < nonZeroCount) {
      final idx = order[k];
      final r = rowIndices[idx];
      final c = columnIndices[idx];
      var sum = values[idx];
      k++;
      while (k < nonZeroCount) {
        final nextIdx = order[k];
        if (columnIndices[nextIdx] != c || rowIndices[nextIdx] != r) break;
        sum = field.add(sum, values[nextIdx]);
        k++;
      }
      if (!equality.isEqual(sum, zero)) {
        columnPointers[c + 1]++;
        coalescedRows.add(r);
        coalescedVals.add(sum);
      }
    }
    for (var j = 0; j < columnCount; j++) {
      columnPointers[j + 1] += columnPointers[j];
    }

    final cscValues = type.newList(coalescedVals.length);
    for (var i = 0; i < coalescedVals.length; i++) {
      cscValues[i] = coalescedVals[i];
    }

    return CscMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      columnPointers: columnPointers,
      rowIndices: List<int>.of(coalescedRows, growable: false),
      values: cscValues,
      type: type,
    );
  }

  /// Converts this COO matrix to a dense [Matrix].
  Matrix<T> toDense() {
    final field = type.field;
    final res = Matrix<T>.filled(
      rowCount,
      columnCount,
      field.additiveIdentity,
      type: type,
    );
    for (var k = 0; k < nonZeroCount; k++) {
      final r = rowIndices[k];
      final c = columnIndices[k];
      res.setUnchecked(r, c, field.add(res.getUnchecked(r, c), values[k]));
    }
    return res;
  }

  CooMatrix<T> _combine(CooMatrix<T> other, {required bool subtract}) {
    if (rowCount != other.rowCount || columnCount != other.columnCount) {
      throw ArgumentError(
        'Matrix dimensions must agree: ($rowCount x $columnCount) vs (${other.rowCount} x ${other.columnCount})',
      );
    }
    final combinedVals = type.newList(nonZeroCount + other.nonZeroCount);
    for (var i = 0; i < nonZeroCount; i++) {
      combinedVals[i] = values[i];
    }
    if (subtract) {
      final field = type.field;
      for (var i = 0; i < other.nonZeroCount; i++) {
        combinedVals[nonZeroCount + i] = field.neg(other.values[i]);
      }
    } else {
      for (var i = 0; i < other.nonZeroCount; i++) {
        combinedVals[nonZeroCount + i] = other.values[i];
      }
    }
    return CooMatrix(
      rowCount: rowCount,
      columnCount: columnCount,
      rowIndices: [...rowIndices, ...other.rowIndices],
      columnIndices: [...columnIndices, ...other.columnIndices],
      values: combinedVals,
      type: type,
    );
  }
}
