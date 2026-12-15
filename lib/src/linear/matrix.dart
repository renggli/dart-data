import 'dart:typed_data';

import '../acceleration/blas/blas.dart';
import '../tensor/layout.dart';
import '../tensor/operations/matmul.dart';
import '../tensor/operations/operation.dart';
import '../tensor/tensor.dart';
import '../type/data_type.dart';
import '../type/types/complex.dart';
import '../type/utils/memory.dart';
import 'operator.dart';
import 'solvers/direct.dart';
import 'vector.dart';

/// 2-dimensional mathematical matrix backed by a rank-2 [Tensor].
///
/// Conceptually, a matrix is a rectangular grid or table of numbers organized
/// into rows and columns. Mathematically, a matrix represents a linear
/// transformation between finite-dimensional vector spaces `T^n -> T^m` with
/// components in `T`.
///
/// ```dart
/// final m = Matrix<double>.filled(2, 3, 0.0);
/// final rows = m.rowCount; // 2
/// final cols = m.columnCount; // 3
/// ```
final class Matrix<T> implements LinearOperator<T> {
  /// Creates a [Matrix] wrapping a 2-dimensional [tensor].
  ///
  /// ```dart
  /// final t = Tensor<int>.filled(0, shape: [2, 3]);
  /// final m = Matrix<int>(t);
  /// ```
  new(this.tensor)
    : assert(tensor.rank == 2, 'Tensor must have rank 2, got ${tensor.rank}');

  /// Constructs a [rowCount] by [columnCount] [Matrix] filled with [value].
  factory filled(int rowCount, int columnCount, T value, {DataType<T>? type}) {
    final effectiveType = type ?? DataType.fromInstance(value);
    final tensor = Tensor<T>.filled(
      value,
      shape: [rowCount, columnCount],
      type: effectiveType,
    );
    return Matrix(tensor);
  }

  /// Constructs a [rowCount] by [columnCount] [Matrix] using [generator].
  factory generate(
    int rowCount,
    int columnCount,
    T Function(int row, int col) generator, {
    DataType<T>? type,
  }) {
    final effectiveType = type ?? DataType.fromType<T>();
    final data = effectiveType.newList(rowCount * columnCount);
    var index = 0;
    for (var r = 0; r < rowCount; r++) {
      for (var c = 0; c < columnCount; c++) {
        data[index++] = generator(r, c);
      }
    }
    return Matrix(
      Tensor.internal(
        type: effectiveType,
        layout: Layout(shape: [rowCount, columnCount]),
        data: data,
      ),
    );
  }

  /// Constructs an identity [Matrix] of dimension [size] by [size].
  factory identity(int size, {DataType<T>? type}) {
    final effectiveType = type ?? DataType.fromType<T>();
    final field = effectiveType.field;
    final one = field.multiplicativeIdentity;
    final zero = field.additiveIdentity;
    final result = Matrix<T>.filled(size, size, zero, type: effectiveType);
    for (var i = 0; i < size; i++) {
      result.setUnchecked(i, i, one);
    }
    return result;
  }

  /// Constructs a [Matrix] from row vectors or row iterables.
  factory fromRows(Iterable<Iterable<T>> rows, {DataType<T>? type}) {
    final rowList = rows
        .map((row) => row.toList(growable: false))
        .toList(growable: false);
    if (rowList.isEmpty) {
      final dataType = type ?? DataType.fromType<T>();
      return Matrix(
        Tensor.filled(dataType.defaultValue, shape: [0, 0], type: dataType),
      );
    }
    final rCount = rowList.length;
    final cCount = rowList.first.length;
    for (final row in rowList) {
      if (row.length != cCount) {
        throw ArgumentError(
          'All rows must have identical length ($cCount), got ${row.length}',
        );
      }
    }
    final dataType =
        type ??
        (cCount == 0
            ? DataType.fromType<T>()
            : DataType.fromIterable(rowList.expand((row) => row)));
    final data = dataType.newList(rCount * cCount);
    var index = 0;
    for (final row in rowList) {
      for (var col = 0; col < cCount; col++) {
        data[index++] = row[col];
      }
    }
    return Matrix(
      Tensor.internal(
        type: dataType,
        layout: Layout(shape: [rCount, cCount]),
        data: data,
      ),
    );
  }

  /// Constructs a [Matrix] from column vectors or column iterables.
  factory fromColumns(Iterable<Iterable<T>> cols, {DataType<T>? type}) {
    final colList = cols
        .map((col) => col.toList(growable: false))
        .toList(growable: false);
    if (colList.isEmpty) {
      final dataType = type ?? DataType.fromType<T>();
      return Matrix(
        Tensor.filled(dataType.defaultValue, shape: [0, 0], type: dataType),
      );
    }
    final cCount = colList.length;
    final rCount = colList.first.length;
    for (final col in colList) {
      if (col.length != rCount) {
        throw ArgumentError('All columns must have identical length ($rCount)');
      }
    }
    final dataType =
        type ??
        (rCount == 0
            ? DataType.fromType<T>()
            : DataType.fromIterable(colList.expand((col) => col)));
    final data = dataType.newList(rCount * cCount);
    var index = 0;
    for (var row = 0; row < rCount; row++) {
      for (var col = 0; col < cCount; col++) {
        data[index++] = colList[col][row];
      }
    }
    return Matrix(
      Tensor.internal(
        type: dataType,
        layout: Layout(shape: [rCount, cCount]),
        data: data,
      ),
    );
  }

  /// Constructs a [Matrix] from an iterable of packed row-major [values].
  ///
  /// Throws an [ArgumentError] if `rowCount * columnCount != values.length` or if
  /// any dimension is negative.
  factory fromPackedRows(
    int rowCount,
    int columnCount,
    Iterable<T> values, {
    DataType<T>? type,
  }) => Matrix(
    Tensor<T>.fromIterable(values, shape: [rowCount, columnCount], type: type),
  );

  /// Constructs a [Matrix] from an iterable of packed column-major [values].
  ///
  /// Throws an [ArgumentError] if `rowCount * columnCount != values.length` or if
  /// any dimension is negative.
  factory fromPackedColumns(
    int rowCount,
    int columnCount,
    Iterable<T> values, {
    DataType<T>? type,
  }) {
    final list = values.toList(growable: false);
    final effectiveLayout = Layout(shape: [rowCount, columnCount]);
    if (list.length != effectiveLayout.length) {
      throw ArgumentError(
        'Iterable length (${list.length}) does not match shape length (${effectiveLayout.length})',
      );
    }
    final effectiveType = type ?? DataType.fromIterable(list);
    final data = effectiveType.newList(effectiveLayout.length);
    var srcIndex = 0;
    for (var col = 0; col < columnCount; col++) {
      for (var row = 0; row < rowCount; row++) {
        data[row * columnCount + col] = list[srcIndex++];
      }
    }
    return Matrix(
      Tensor.internal(type: effectiveType, layout: effectiveLayout, data: data),
    );
  }

  /// Constructs a [Matrix] from a [source] string.
  ///
  /// An optional [converter] maps each extracted token to [T]; by default, the
  /// standard converter of [type] (or `DataType.fromType<T>()`) is used.
  ///
  /// [rowSplitter] and [columnSplitter] split [source] into rows and columns
  /// respectively. By default, rows are separated by newlines (`\n` or `\r\n`)
  /// with a trailing empty row removed, and columns are trimmed and separated
  /// by runs of whitespace.
  ///
  /// ```dart
  /// final matrix = Matrix.fromString('1 2\n3 4', type: DataType.int32);
  /// print(matrix); // Matrix(2 x 2, [[1, 2], [3, 4]])
  /// ```
  factory fromString(
    String source, {
    T Function(String)? converter,
    Pattern? rowSplitter,
    Pattern? columnSplitter,
    DataType<T>? type,
  }) {
    final effectiveType = type ?? DataType.fromType<T>();
    final effectiveConverter = converter ?? effectiveType.cast;
    if (source.isEmpty ||
        (rowSplitter == null &&
            columnSplitter == null &&
            source.trim().isEmpty)) {
      return Matrix<T>.fromRows(const [], type: effectiveType);
    }
    final rows = source.split(rowSplitter ?? _newlinePattern);
    if (rows.isNotEmpty &&
        (columnSplitter == null
            ? rows.last.trim().isEmpty
            : rows.last.isEmpty)) {
      rows.removeLast();
    }
    final parsedRows = rows
        .map((row) {
          final List<String> tokens;
          if (columnSplitter == null) {
            final trimmed = row.trim();
            tokens = trimmed.isEmpty
                ? const <String>[]
                : trimmed.split(_whitespacePattern);
          } else {
            tokens = row.isEmpty ? const <String>[] : row.split(columnSplitter);
          }
          return tokens.map(effectiveConverter).toList(growable: false);
        })
        .toList(growable: false);
    return Matrix<T>.fromRows(parsedRows, type: effectiveType);
  }

  /// Constructs a diagonal [Matrix] from [diagonal] vector.
  factory diagonal(Vector<T> diagonal) {
    final dim = diagonal.length;
    final dataType = diagonal.type;
    final zero = dataType.field.additiveIdentity;
    final result = Matrix<T>.filled(dim, dim, zero, type: dataType);
    for (var i = 0; i < dim; i++) {
      result.setUnchecked(i, i, diagonal.getUnchecked(i));
    }
    return result;
  }

  /// The underlying 2D tensor.
  final Tensor<T> tensor;

  @override
  int get rowCount => tensor.shape[0];

  @override
  int get columnCount => tensor.shape[1];

  @override
  DataType<T> get type => tensor.type;

  /// Returns `true` if this matrix has zero rows or zero columns.
  bool get isEmpty => rowCount == 0 || columnCount == 0;

  /// Returns `true` if this matrix has at least one row and one column.
  bool get isNotEmpty => !isEmpty;

  /// Returns an iterable over the elements in row-major traversal order.
  Iterable<T> get values => tensor.values;

  /// Gets the element at [row] and [col] without bounds checks.
  @pragma('vm:prefer-inline')
  T getUnchecked(int row, int col) => tensor.get2D(row, col);

  /// Sets the element at [row] and [col] to [value] without bounds checks.
  @pragma('vm:prefer-inline')
  void setUnchecked(int row, int col, T value) => tensor.set2D(row, col, value);

  /// Tests if [row] and [col] are within the bounds of this matrix
  /// (`0 <= row < rowCount` and `0 <= col < columnCount`).
  @pragma('vm:prefer-inline')
  bool isWithinBounds(int row, int col) =>
      0 <= row && row < rowCount && 0 <= col && col < columnCount;

  /// Gets the element at [row] and [col].
  T get(int row, int col) {
    RangeError.checkValidIndex(row, this, 'row', rowCount);
    RangeError.checkValidIndex(col, this, 'col', columnCount);
    return getUnchecked(row, col);
  }

  /// Sets the element at [row] and [col] to [value].
  void set(int row, int col, T value) {
    RangeError.checkValidIndex(row, this, 'row', rowCount);
    RangeError.checkValidIndex(col, this, 'col', columnCount);
    setUnchecked(row, col, value);
  }

  /// Returns a mutable [Vector] view of the given [row].
  ///
  /// This enables natural 2D indexing syntax `matrix[r][c]`:
  /// ```dart
  /// final matrix = Matrix<double>.identity(2);
  /// final val = matrix[0][1]; // 0.0
  /// matrix[0][1] = 42.0;
  /// ```
  @pragma('vm:prefer-inline')
  Vector<T> operator [](int row) {
    RangeError.checkValidIndex(row, this, 'row', rowCount);
    return this.row(row);
  }

  /// Sets the contents of the specified [row] to the elements of [values].
  ///
  /// Throws a [RangeError] if [row] is out of bounds, and an [ArgumentError] if
  /// [values] length does not match [columnCount].
  @pragma('vm:prefer-inline')
  void operator []=(int row, Vector<T> values) {
    RangeError.checkValidIndex(row, this, 'row', rowCount);
    if (values.length != columnCount) {
      throw ArgumentError.value(
        values.length,
        'values.length',
        'Length must match column count ($columnCount)',
      );
    }
    final targetRow = this.row(row);
    final src = sharesMemory(tensor.data, values.tensor.data)
        ? values.copy()
        : values;
    for (var col = 0; col < columnCount; col++) {
      targetRow.setUnchecked(col, src.getUnchecked(col));
    }
  }

  /// Slices the [row] index into a 1D [Vector].
  Vector<T> row(int row) => Vector(tensor[row]);

  /// Slices the [column] index into a 1D [Vector].
  Vector<T> column(int column) =>
      Vector(tensor.transpose(axes: [1, 0])[column]);

  /// Returns a zero-copy transposed view of this matrix.
  Matrix<T> get transposed => Matrix(tensor.transpose(axes: [1, 0]));

  /// Returns the conjugate transpose (Hermitian adjoint `A^* = (conj(A))^T`)
  /// of this matrix.
  Matrix<T> get conjugateTranspose {
    final field = type.field;
    return Matrix<T>.generate(
      columnCount,
      rowCount,
      (r, c) => field.conjugate(getUnchecked(c, r)),
      type: type,
    );
  }

  /// Returns a zero-copy 1D [Vector] view of the diagonal at [offset].
  ///
  /// An [offset] of `0` selects the main diagonal, negative offsets select
  /// superdiagonals above the main diagonal, and positive offsets select
  /// subdiagonals below it.
  ///
  /// Throws a [RangeError] if [offset] is outside
  /// `[-columnCount + 1, rowCount - 1]` (for empty matrices, only `offset: 0` is
  /// valid and yields an empty vector).
  Vector<T> diagonal({int offset = 0}) {
    if (rowCount == 0 || columnCount == 0) {
      if (offset != 0) {
        throw RangeError.value(
          offset,
          'offset',
          'Offset out of bounds for empty matrix ($rowCount x $columnCount)',
        );
      }
      return Vector<T>.filled(0, type.defaultValue, type: type);
    }
    RangeError.checkValueInInterval(
      offset,
      -columnCount + 1,
      rowCount - 1,
      'offset',
    );
    final startRow = offset > 0 ? offset : 0;
    final startCol = offset < 0 ? -offset : 0;
    final remRows = rowCount - startRow;
    final remCols = columnCount - startCol;
    final diagLen = remRows < remCols ? remRows : remCols;
    final diagStride = tensor.strides[0] + tensor.strides[1];
    final diagOffset =
        tensor.offset +
        startRow * tensor.strides[0] +
        startCol * tensor.strides[1];
    final diagLayout = Layout(
      shape: [diagLen],
      strides: [diagStride],
      offset: diagOffset,
    );
    return Vector(
      Tensor.internal(type: type, layout: diagLayout, data: tensor.data),
    );
  }

  /// Returns the trace of this square matrix: `sum(A[i, i])`.
  ///
  /// Throws an [ArgumentError] if the matrix is not square.
  T get trace {
    if (rowCount != columnCount) {
      throw ArgumentError(
        'Trace is only defined for square matrices, got $rowCount x $columnCount.',
      );
    }
    final field = type.field;
    var sum = field.additiveIdentity;
    for (var i = 0; i < rowCount; i++) {
      sum = field.add(sum, getUnchecked(i, i));
    }
    return sum;
  }

  /// Tests if this matrix is square (`rowCount == columnCount`).
  bool get isSquare => rowCount == columnCount;

  /// Tests if this matrix is symmetric (`A == A^T`).
  bool get isSymmetric {
    if (!isSquare) return false;
    final eq = type.equality;
    for (var row = 1; row < rowCount; row++) {
      for (var col = 0; col < row; col++) {
        if (!eq.isEqual(getUnchecked(row, col), getUnchecked(col, row))) {
          return false;
        }
      }
    }
    return true;
  }

  /// Tests if this matrix is Hermitian (`A == A^*`).
  bool get isHermitian {
    if (!isSquare) return false;
    final eq = type.equality;
    final field = type.field;
    for (var row = 0; row < rowCount; row++) {
      final diag = getUnchecked(row, row);
      if (!eq.isEqual(diag, field.conjugate(diag))) {
        return false;
      }
      for (var col = 0; col < row; col++) {
        if (!eq.isEqual(
          getUnchecked(row, col),
          field.conjugate(getUnchecked(col, row)),
        )) {
          return false;
        }
      }
    }
    return true;
  }

  /// Tests if this matrix is a diagonal matrix (`a_ij == 0` for `i != j`).
  bool get isDiagonal {
    final eq = type.equality;
    final zero = type.defaultValue;
    for (var row = 0; row < rowCount; row++) {
      for (var col = 0; col < columnCount; col++) {
        if (row != col && !eq.isEqual(getUnchecked(row, col), zero)) {
          return false;
        }
      }
    }
    return true;
  }

  /// Tests if this matrix is lower triangular (`a_ij == 0` for `j > i`).
  bool get isLowerTriangular {
    final eq = type.equality;
    final zero = type.defaultValue;
    for (var row = 0; row < rowCount; row++) {
      for (var col = row + 1; col < columnCount; col++) {
        if (!eq.isEqual(getUnchecked(row, col), zero)) {
          return false;
        }
      }
    }
    return true;
  }

  /// Tests if this matrix is upper triangular (`a_ij == 0` for `i > j`).
  bool get isUpperTriangular {
    final eq = type.equality;
    final zero = type.defaultValue;
    for (var row = 1; row < rowCount; row++) {
      for (var col = 0; col < columnCount && col < row; col++) {
        if (!eq.isEqual(getUnchecked(row, col), zero)) {
          return false;
        }
      }
    }
    return true;
  }

  /// Horizontally flipped view of this matrix.
  Matrix<T> flippedHorizontal() => Matrix(tensor.flip(axis: 1));

  /// Vertically flipped view of this matrix.
  Matrix<T> flippedVertical() => Matrix(tensor.flip(axis: 0));

  /// Rotates this matrix clockwise by 90 degrees times [count].
  Matrix<T> rotated({int count = 1}) {
    final normalized = count % 4;
    return switch (normalized) {
      0 => this,
      1 => transposed.flippedHorizontal(),
      2 => flippedHorizontal().flippedVertical(),
      3 => transposed.flippedVertical(),
      _ => this,
    };
  }

  /// Concatenates [other] horizontally to the right of this matrix.
  Matrix<T> concatHorizontal(Matrix<T> other) {
    if (rowCount != other.rowCount) {
      throw ArgumentError(
        'Row counts must match to concatenate horizontally: $rowCount vs ${other.rowCount}.',
      );
    }
    return Matrix.generate(
      rowCount,
      columnCount + other.columnCount,
      (row, col) => col < columnCount
          ? getUnchecked(row, col)
          : other.getUnchecked(row, col - columnCount),
      type: type,
    );
  }

  /// Concatenates [other] vertically to the bottom of this matrix.
  Matrix<T> concatVertical(Matrix<T> other) {
    if (columnCount != other.columnCount) {
      throw ArgumentError(
        'Column counts must match to concatenate vertically: $columnCount vs ${other.columnCount}.',
      );
    }
    return Matrix.generate(
      rowCount + other.rowCount,
      columnCount,
      (row, col) => row < rowCount
          ? getUnchecked(row, col)
          : other.getUnchecked(row - rowCount, col),
      type: type,
    );
  }

  /// Solves the linear system `A * x = b` or linear least-squares problem
  /// `A * x ~= b` for a vector right-hand side [b].
  ///
  /// For square matrices (`m == n`), the system is solved via LU decomposition
  /// with partial pivoting (`dgesv` or pure-Dart LU). For rectangular matrices
  /// (`m != n`), the least-squares solution is computed via QR/LQ
  /// decomposition (`dgels` or pure-Dart QR).
  ///
  /// ```dart
  /// final a = Matrix<double>.fromRows([
  ///   [2.0, 1.0],
  ///   [1.0, 3.0],
  /// ]);
  /// final b = Vector<double>.fromList([4.0, 7.0]);
  /// final x = a.solveVector(b); // [1.0, 2.0]
  /// ```
  Vector<T> solveVector(Vector<T> b) {
    if (b.length != rowCount) {
      throw ArgumentError(
        'Dimension mismatch: Matrix $rowCount x $columnCount, Vector ${b.length}',
      );
    }
    if (rowCount == 0) {
      return Vector<T>.filled(
        columnCount,
        type.field.additiveIdentity,
        type: type,
      );
    }
    return solve(b.toMatrix()).column(0).copy();
  }

  /// Solves the linear system `A * X = B` or linear least-squares problem
  /// `A * X ~= B` for a matrix right-hand side [b].
  ///
  /// For square matrices (`m == n`), the system is solved via LU decomposition
  /// with partial pivoting (`dgesv` or pure-Dart LU). For rectangular matrices
  /// (`m != n`), the least-squares solution is computed via QR/LQ
  /// decomposition (`dgels` or pure-Dart QR).
  ///
  /// ```dart
  /// final a = Matrix<double>.fromRows([
  ///   [2.0, 1.0],
  ///   [1.0, 3.0],
  /// ]);
  /// final b = Matrix<double>.fromRows([
  ///   [4.0, 5.0],
  ///   [7.0, 5.0],
  /// ]);
  /// final x = a.solve(b);
  /// ```
  Matrix<T> solve(Matrix<T> b) => solveDirect(this, b);

  /// Slices a submatrix over the given row and column ranges.
  Matrix<T> subMatrix({
    int rowStart = 0,
    int? rowEnd,
    int columnStart = 0,
    int? columnEnd,
  }) {
    final rEnd = rowEnd ?? rowCount;
    final cEnd = columnEnd ?? columnCount;
    final rowSlice = tensor.layout.getRange(
      axis: 0,
      start: rowStart,
      end: rEnd,
    );
    final subLayout = rowSlice.getRange(axis: 1, start: columnStart, end: cEnd);
    return Matrix(
      Tensor.internal(type: type, layout: subLayout, data: tensor.data),
    );
  }

  /// Element-wise matrix addition.
  Matrix<T> operator +(Matrix<T> other) => Matrix(tensor + other.tensor);

  /// Element-wise matrix subtraction.
  Matrix<T> operator -(Matrix<T> other) => Matrix(tensor - other.tensor);

  /// Unary matrix negation.
  Matrix<T> operator -() => Matrix(-tensor);

  /// Scales every element by [scalar].
  Matrix<T> scale(T scalar) {
    final field = type.field;
    return Matrix(
      tensor.unaryOperation((val) => field.mul(val, scalar), type: type),
    );
  }

  /// Element-wise Hadamard product.
  Matrix<T> hadamard(Matrix<T> other) => Matrix(tensor * other.tensor);

  /// Computes the Kronecker product `A (x) B` with [other].
  ///
  /// Conceptually, the Kronecker product replaces each element `a_ij` of
  /// this matrix with the block `a_ij * B`. If this matrix is `m x n` and
  /// [other] is `p x q`, the resulting matrix has size `(m * p) x (n * q)`.
  Matrix<T> kronecker(Matrix<T> other) {
    final m = rowCount;
    final n = columnCount;
    final p = other.rowCount;
    final q = other.columnCount;
    final outRows = m * p;
    final outCols = n * q;
    final field = type.field;
    final res = Matrix<T>.filled(
      outRows,
      outCols,
      field.additiveIdentity,
      type: type,
    );
    for (var i = 0; i < m; i++) {
      final rowOffset = i * p;
      for (var j = 0; j < n; j++) {
        final aVal = getUnchecked(i, j);
        final colOffset = j * q;
        for (var k = 0; k < p; k++) {
          for (var l = 0; l < q; l++) {
            res.setUnchecked(
              rowOffset + k,
              colOffset + l,
              field.mul(aVal, other.getUnchecked(k, l)),
            );
          }
        }
      }
    }
    return res;
  }

  /// Computes matrix multiplication (or operator composition) A * B.
  Matrix<T> operator *(Matrix<T> other) => matrixMultiply(other) as Matrix<T>;

  @override
  LinearOperator<T> matrixMultiply(LinearOperator<T> other) {
    if (columnCount != other.rowCount) {
      throw ArgumentError(
        'Dimension mismatch: Matrix ($rowCount x $columnCount) * Operator (${other.rowCount} x ${other.columnCount})',
      );
    }
    if (other is Matrix<T>) {
      return Matrix(tensor.matrixMultiply(other.tensor));
    }
    // Generic column-by-column composition
    final field = type.field;
    final result = Matrix<T>.filled(
      rowCount,
      other.columnCount,
      field.additiveIdentity,
      type: type,
    );
    final eJ = Vector<T>.filled(
      other.columnCount,
      field.additiveIdentity,
      type: type,
    );
    for (var j = 0; j < other.columnCount; j++) {
      if (j > 0) eJ[j - 1] = field.additiveIdentity;
      eJ[j] = field.multiplicativeIdentity;
      final colJ = other.apply(eJ);
      final outColJ = apply(colJ);
      for (var i = 0; i < rowCount; i++) {
        result.setUnchecked(i, j, outColJ.getUnchecked(i));
      }
    }
    return result;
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
    if (rowCount == 0 || columnCount == 0) return res;

    // Fast-path: hardware-accelerated DGEMV / SGEMV
    if (T == double && x.tensor.strides[0] > 0 && res.tensor.strides[0] > 0) {
      final s0 = tensor.strides[0];
      final s1 = tensor.strides[1];
      BlasTranspose? transA;
      int? mVal;
      int? nVal;
      int? lda;
      if (s1 == 1 && (s0 >= columnCount || rowCount == 1)) {
        transA = BlasTranspose.none;
        mVal = rowCount;
        nVal = columnCount;
        lda = rowCount == 1 ? (columnCount > 0 ? columnCount : 1) : s0;
      } else if (s0 == 1 && (s1 >= rowCount || columnCount == 1)) {
        transA = BlasTranspose.transpose;
        mVal = columnCount;
        nVal = rowCount;
        lda = columnCount == 1 ? (rowCount > 0 ? rowCount : 1) : s1;
      }

      if (transA != null && lda != null && mVal != null && nVal != null) {
        if (_tryAcceleratedGemv(
          transA: transA,
          m: mVal,
          n: nVal,
          lda: lda,
          x: x,
          res: res,
        )) {
          return res;
        }
      }
    }

    final xContig = x.tensor.isContiguous;
    final xData = x.tensor.data;
    final xOffset = x.tensor.offset;

    if (tensor.isContiguous && xContig) {
      final mData = tensor.data;
      var mOffset = tensor.offset;
      for (var i = 0; i < rowCount; i++) {
        var sum = field.additiveIdentity;
        for (var j = 0; j < columnCount; j++) {
          sum = field.add(
            sum,
            field.mul(mData[mOffset + j], xData[xOffset + j]),
          );
        }
        res[i] = sum;
        mOffset += columnCount;
      }
    } else {
      for (var i = 0; i < rowCount; i++) {
        var sum = field.additiveIdentity;
        for (var j = 0; j < columnCount; j++) {
          sum = field.add(
            sum,
            field.mul(getUnchecked(i, j), x.getUnchecked(j)),
          );
        }
        res.setUnchecked(i, sum);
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
    final res = Vector<T>.filled(
      columnCount,
      field.additiveIdentity,
      type: type,
    );
    if (rowCount == 0 || columnCount == 0) return res;

    // Fast-path: hardware-accelerated DGEMV / SGEMV
    if (T == double && x.tensor.strides[0] > 0 && res.tensor.strides[0] > 0) {
      final s0 = tensor.strides[0];
      final s1 = tensor.strides[1];
      BlasTranspose? transA;
      int? mVal;
      int? nVal;
      int? lda;
      if (s1 == 1 && (s0 >= columnCount || rowCount == 1)) {
        transA = BlasTranspose.transpose;
        mVal = rowCount;
        nVal = columnCount;
        lda = rowCount == 1 ? (columnCount > 0 ? columnCount : 1) : s0;
      } else if (s0 == 1 && (s1 >= rowCount || columnCount == 1)) {
        transA = BlasTranspose.none;
        mVal = columnCount;
        nVal = rowCount;
        lda = columnCount == 1 ? (rowCount > 0 ? rowCount : 1) : s1;
      }

      if (transA != null && lda != null && mVal != null && nVal != null) {
        if (_tryAcceleratedGemv(
          transA: transA,
          m: mVal,
          n: nVal,
          lda: lda,
          x: x,
          res: res,
        )) {
          return res;
        }
      }
    }

    for (var i = 0; i < rowCount; i++) {
      final xi = x.getUnchecked(i);
      for (var j = 0; j < columnCount; j++) {
        res.setUnchecked(
          j,
          field.add(res.getUnchecked(j), field.mul(getUnchecked(i, j), xi)),
        );
      }
    }
    return res;
  }

  @override
  Vector<T> applyConjugateTranspose(Vector<T> x) {
    if (T == double || T == int || T == num) {
      return applyTranspose(x);
    }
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
    if (rowCount == 0 || columnCount == 0) return res;

    for (var i = 0; i < rowCount; i++) {
      final xi = x.getUnchecked(i);
      for (var j = 0; j < columnCount; j++) {
        res.setUnchecked(
          j,
          field.add(
            res.getUnchecked(j),
            field.mul(field.conjugate(getUnchecked(i, j)), xi),
          ),
        );
      }
    }
    return res;
  }

  /// Computes symmetric rank-k update `C = alpha * A * A^T + beta * C` (or
  /// `A^T * A`).
  Matrix<T> symmetricRankKUpdate({
    double alpha = 1.0,
    double beta = 0.0,
    bool transpose = false,
    Matrix<T>? target,
  }) {
    final dim = transpose ? columnCount : rowCount;
    final kDim = transpose ? rowCount : columnCount;
    final field = type.field;
    if (target != null &&
        (target.rowCount != dim || target.columnCount != dim)) {
      throw ArgumentError(
        'Target matrix dimensions must match $dim x $dim, got ${target.rowCount} x ${target.columnCount}',
      );
    }
    final result =
        target ??
        Matrix<T>.filled(dim, dim, field.additiveIdentity, type: type);
    if (dim == 0 || kDim == 0 || alpha == 0.0) {
      if (beta == 0.0 && target != null) {
        final zero = field.additiveIdentity;
        for (var r = 0; r < dim; r++) {
          for (var c = 0; c < dim; c++) {
            result.setUnchecked(r, c, zero);
          }
        }
      } else if (beta != 1.0) {
        final scaled = result.scale(
          field.scale(field.multiplicativeIdentity, beta),
        );
        scaled.tensor.copy(target: result.tensor);
      }
      return result;
    }
    if (T == double) {
      final s0 = tensor.strides[0];
      final s1 = tensor.strides[1];
      BlasTranspose? effectiveTrans;
      int? lda;
      if (s1 == 1 && (s0 >= columnCount || rowCount == 1)) {
        effectiveTrans = transpose
            ? BlasTranspose.transpose
            : BlasTranspose.none;
        lda = rowCount == 1 ? (columnCount > 0 ? columnCount : 1) : s0;
      } else if (s0 == 1 && (s1 >= rowCount || columnCount == 1)) {
        effectiveTrans = transpose
            ? BlasTranspose.none
            : BlasTranspose.transpose;
        lda = columnCount == 1 ? (rowCount > 0 ? rowCount : 1) : s1;
      }

      if (effectiveTrans != null &&
          lda != null &&
          result.tensor.isContiguous &&
          !sharesMemory(tensor.data, result.tensor.data)) {
        if (tensor.data is Float64List && result.tensor.data is Float64List) {
          final success = Blas.dsyrk(
            uplo: MatrixTriangle.upper,
            trans: effectiveTrans,
            n: dim,
            k: kDim,
            alpha: alpha,
            a: tensor.data as Float64List,
            aOffset: tensor.offset,
            lda: lda,
            beta: beta,
            c: result.tensor.data as Float64List,
            cOffset: result.tensor.offset,
            ldc: dim,
          );
          if (success) return result;
        } else if (tensor.data is Float32List &&
            result.tensor.data is Float32List) {
          final success = Blas.ssyrk(
            uplo: MatrixTriangle.upper,
            trans: effectiveTrans,
            n: dim,
            k: kDim,
            alpha: alpha,
            a: tensor.data as Float32List,
            aOffset: tensor.offset,
            lda: lda,
            beta: beta,
            c: result.tensor.data as Float32List,
            cOffset: result.tensor.offset,
            ldc: dim,
          );
          if (success) return result;
        }
      }
    }
    final aOp = transpose ? transposed : this;
    final aOther = transpose ? this : transposed;
    final prod = (aOp * aOther).scale(
      field.scale(field.multiplicativeIdentity, alpha),
    );
    if (target != null) {
      if (beta != 0.0) {
        final scaledTarget = result.scale(
          field.scale(field.multiplicativeIdentity, beta),
        );
        final combined = prod + scaledTarget;
        combined.copy(target: result);
      } else {
        prod.copy(target: result);
      }
      return result;
    }
    return prod;
  }

  /// Creates a deep contiguous copy of this matrix.
  Matrix<T> copy({Matrix<T>? target}) {
    if (target != null) {
      tensor.copy(target: target.tensor);
      return target;
    }
    return Matrix(tensor.copy());
  }

  /// Converts this matrix into nested rows.
  List<List<T>> toNestedList() => List<List<T>>.generate(
    rowCount,
    (row) => List<T>.generate(columnCount, (col) => getUnchecked(row, col)),
  );

  /// Returns whether this matrix is element-wise close to [other] within
  /// absolute tolerance [epsilon].
  bool isClose(Matrix<Object?> other, {double epsilon = 1e-9}) =>
      tensor.isClose(other.tensor, epsilon: epsilon);

  @override
  String toString() => 'Matrix($rowCount x $columnCount, ${toNestedList()})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Matrix && other.tensor == tensor;

  @override
  int get hashCode => tensor.hashCode;

  bool _tryAcceleratedGemv({
    required BlasTranspose transA,
    required int m,
    required int n,
    required int lda,
    required Vector<T> x,
    required Vector<T> res,
  }) {
    if (tensor.data is Float64List &&
        x.tensor.data is Float64List &&
        res.tensor.data is Float64List) {
      return Blas.dgemv(
        transA: transA,
        m: m,
        n: n,
        alpha: 1.0,
        a: tensor.data as Float64List,
        aOffset: tensor.offset,
        lda: lda,
        x: x.tensor.data as Float64List,
        xOffset: x.tensor.offset,
        incX: x.tensor.strides[0],
        beta: 0.0,
        y: res.tensor.data as Float64List,
        yOffset: res.tensor.offset,
        incY: res.tensor.strides[0],
      );
    } else if (tensor.data is Float32List &&
        x.tensor.data is Float32List &&
        res.tensor.data is Float32List) {
      return Blas.sgemv(
        transA: transA,
        m: m,
        n: n,
        alpha: 1.0,
        a: tensor.data as Float32List,
        aOffset: tensor.offset,
        lda: lda,
        x: x.tensor.data as Float32List,
        xOffset: x.tensor.offset,
        incX: x.tensor.strides[0],
        beta: 0.0,
        y: res.tensor.data as Float32List,
        yOffset: res.tensor.offset,
        incY: res.tensor.strides[0],
      );
    } else if (tensor.data is Float64ComplexList &&
        x.tensor.data is Float64ComplexList &&
        res.tensor.data is Float64ComplexList) {
      return Blas.zgemv(
        transA: transA,
        m: m,
        n: n,
        a: tensor.data as Float64ComplexList,
        aOffset: tensor.offset,
        lda: lda,
        x: x.tensor.data as Float64ComplexList,
        xOffset: x.tensor.offset,
        incX: x.tensor.strides[0],
        y: res.tensor.data as Float64ComplexList,
        yOffset: res.tensor.offset,
        incY: res.tensor.strides[0],
      );
    }
    return false;
  }
}

/// Conversion extension for numeric matrices.
extension NumericMatrixToDoubleExtension<T extends num> on Matrix<T> {
  /// Converts this numeric matrix to [Matrix<double>], reusing this instance if already [Matrix<double>].
  Matrix<double> toDoubleMatrix() => this is Matrix<double>
      ? this as Matrix<double>
      : Matrix<double>.generate(
          rowCount,
          columnCount,
          (r, c) => getUnchecked(r, c).toDouble(),
          type: DataType.float64,
        );
}

final _newlinePattern = RegExp(r'\r?\n');
final _whitespacePattern = RegExp(r'\s+');
