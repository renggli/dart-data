import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../tensor/float64_tensor.dart';
import '../tensor/layout.dart';
import '../tensor/tensor.dart';
import '../type/data_type.dart';
import '../type/utils/memory.dart';
import 'decomposition/lu.dart';
import 'decomposition/svd.dart';
import 'float64_vector.dart';
import 'matrix.dart';
import 'vector.dart';

/// Zero-cost extension type wrapping [Matrix] with direct [Float64List] buffer
/// access.
///
/// This provides a 2D matrix optimized to store 64-bit floating-point numbers
/// in contiguous memory for high-performance linear algebra. Formally, it
/// provides an unboxed matrix representation over the real field `double`
/// backed by flat IEEE 754 double-precision arrays compatible with BLAS level 3
/// operations.
///
/// ```dart
/// final m = Float64Matrix.filled(2, 2, 1.5);
/// print(m.rowCount); // 2
/// ```
extension type Float64Matrix._(Matrix<double> _matrix)
    implements Matrix<double> {
  /// Constructs a [Float64Matrix] wrapping [matrix].
  ///
  /// Throws an [ArgumentError] if `matrix.tensor.data` is not a [Float64List].
  factory(Matrix<double> matrix) {
    if (matrix.tensor.data is! Float64List) {
      throw ArgumentError.value(
        matrix,
        'matrix',
        'Float64Matrix requires underlying data to be Float64List, got ${matrix.tensor.data.runtimeType}',
      );
    }
    final normalized = matrix.type == DataType.float64
        ? matrix
        : Matrix(
            Tensor.internal(
              type: DataType.float64,
              layout: matrix.tensor.layout,
              data: matrix.tensor.data,
            ),
          );
    return Float64Matrix._(normalized);
  }

  /// Constructs a [Float64Matrix] from any [Matrix<double>], copying elements
  /// to a [Float64List] if not already backed by one.
  factory fromDoubleMatrix(Matrix<double> matrix) {
    if (matrix.tensor.data is Float64List) {
      return Float64Matrix(matrix);
    }
    return Float64Matrix._(
      Matrix<double>.generate(
        matrix.rowCount,
        matrix.columnCount,
        (r, c) => matrix.get(r, c),
        type: DataType.float64,
      ),
    );
  }

  /// Constructs a [rowCount] by [columnCount] [Float64Matrix] filled with [value].
  factory filled(int rowCount, int columnCount, double value) =>
      Float64Matrix._(
        Matrix<double>.filled(
          rowCount,
          columnCount,
          value,
          type: DataType.float64,
        ),
      );

  /// Constructs a [rowCount] by [columnCount] [Float64Matrix] using [generator].
  factory generate(
    int rowCount,
    int columnCount,
    double Function(int row, int col) generator,
  ) => Float64Matrix._(
    Matrix<double>.generate(
      rowCount,
      columnCount,
      generator,
      type: DataType.float64,
    ),
  );

  /// Constructs a [Float64Matrix] from row vectors or row iterables.
  factory fromRows(Iterable<Iterable<double>> rows) =>
      Float64Matrix._(Matrix<double>.fromRows(rows, type: DataType.float64));

  /// Constructs a [Float64Matrix] from column vectors or column iterables.
  factory fromColumns(Iterable<Iterable<double>> cols) =>
      Float64Matrix._(Matrix<double>.fromColumns(cols, type: DataType.float64));

  /// Constructs a [Float64Matrix] from an iterable of packed row-major
  /// [values].
  factory fromPackedRows(
    int rowCount,
    int columnCount,
    Iterable<double> values,
  ) => Float64Matrix._(
    Matrix<double>.fromPackedRows(
      rowCount,
      columnCount,
      values,
      type: DataType.float64,
    ),
  );

  /// Constructs a [Float64Matrix] from an iterable of packed column-major
  /// [values].
  factory fromPackedColumns(
    int rowCount,
    int columnCount,
    Iterable<double> values,
  ) => Float64Matrix._(
    Matrix<double>.fromPackedColumns(
      rowCount,
      columnCount,
      values,
      type: DataType.float64,
    ),
  );

  /// Constructs a [Float64Matrix] from a [source] string.
  factory fromString(
    String source, {
    double Function(String)? converter,
    Pattern? rowSplitter,
    Pattern? columnSplitter,
  }) => Float64Matrix._(
    Matrix<double>.fromString(
      source,
      converter: converter,
      rowSplitter: rowSplitter,
      columnSplitter: columnSplitter,
      type: DataType.float64,
    ),
  );

  /// Constructs an identity matrix of dimension [size] by [size].
  factory identity(int size) =>
      Float64Matrix._(Matrix<double>.identity(size, type: DataType.float64));

  /// Constructs a diagonal matrix from [diagonal] vector.
  factory diagonal(Vector<double> diagonal) {
    final dim = diagonal.length;
    final data = Float64List(dim * dim);
    for (var i = 0; i < dim; i++) {
      data[i * dim + i] = diagonal.getUnchecked(i);
    }
    return Float64Matrix._(
      Matrix(
        Tensor.internal(
          type: DataType.float64,
          layout: Layout(shape: [dim, dim]),
          data: data,
        ),
      ),
    );
  }

  /// Direct zero-copy access to the underlying [Float64List] buffer.
  Float64List get asTypedList => _matrix.tensor.data as Float64List;

  /// Fast element access at [row] and [col] without bounds checking.
  @pragma('vm:prefer-inline')
  @redeclare
  double getUnchecked(int row, int col) {
    final t = _matrix.tensor;
    return asTypedList[t.offset + row * t.strides[0] + col * t.strides[1]];
  }

  /// Fast element mutation at [row] and [col] without bounds checking.
  @pragma('vm:prefer-inline')
  @redeclare
  void setUnchecked(int row, int col, double value) {
    final t = _matrix.tensor;
    asTypedList[t.offset + row * t.strides[0] + col * t.strides[1]] = value;
  }

  /// Fast element access at [row] and [col].
  @pragma('vm:prefer-inline')
  @redeclare
  double get(int row, int col) {
    RangeError.checkValidIndex(row, this, 'row', rowCount);
    RangeError.checkValidIndex(col, this, 'col', columnCount);
    return getUnchecked(row, col);
  }

  /// Fast element mutation at [row] and [col].
  @pragma('vm:prefer-inline')
  @redeclare
  void set(int row, int col, double value) {
    RangeError.checkValidIndex(row, this, 'row', rowCount);
    RangeError.checkValidIndex(col, this, 'col', columnCount);
    setUnchecked(row, col, value);
  }

  /// Returns a mutable [Float64Vector] view of the given [row].
  ///
  /// This enables natural 2D indexing syntax `matrix[r][c]`:
  /// ```dart
  /// final matrix = Float64Matrix.identity(2);
  /// final val = matrix[0][1]; // 0.0
  /// matrix[0][1] = 42.0;
  /// ```
  @pragma('vm:prefer-inline')
  @redeclare
  Float64Vector operator [](int row) {
    RangeError.checkValidIndex(row, this, 'row', rowCount);
    return this.row(row);
  }

  /// Sets the contents of the specified [row] to the elements of [values].
  ///
  /// Throws a [RangeError] if [row] is out of bounds, and an [ArgumentError] if
  /// [values] length does not match [columnCount].
  @pragma('vm:prefer-inline')
  @redeclare
  void operator []=(int row, Vector<double> values) {
    RangeError.checkValidIndex(row, this, 'row', rowCount);
    if (values.length != columnCount) {
      throw ArgumentError.value(
        values.length,
        'values.length',
        'Length must match column count ($columnCount)',
      );
    }
    final targetRow = this.row(row);
    final src = sharesMemory(_matrix.tensor.data, values.tensor.data)
        ? values.copy()
        : values;
    for (var col = 0; col < columnCount; col++) {
      targetRow.setUnchecked(col, src.getUnchecked(col));
    }
  }

  /// Slices [row] index into a 1D [Float64Vector].
  @redeclare
  Float64Vector row(int row) => Float64Vector(_matrix.row(row));

  /// Slices [column] index into a 1D [Float64Vector].
  @redeclare
  Float64Vector column(int column) => Float64Vector(_matrix.column(column));

  /// Returns a zero-copy submatrix view as [Float64Matrix].
  @redeclare
  Float64Matrix subMatrix({
    int rowStart = 0,
    int? rowEnd,
    int columnStart = 0,
    int? columnEnd,
  }) => Float64Matrix._(
    _matrix.subMatrix(
      rowStart: rowStart,
      rowEnd: rowEnd,
      columnStart: columnStart,
      columnEnd: columnEnd,
    ),
  );

  /// Returns a zero-copy transposed view as [Float64Matrix].
  @redeclare
  Float64Matrix get transposed => Float64Matrix._(_matrix.transposed);

  /// Returns a zero-copy conjugate transpose view as [Float64Matrix].
  @redeclare
  Float64Matrix get conjugateTranspose => transposed;

  /// Returns a zero-copy 1D view of the diagonal at [offset].
  @redeclare
  Float64Vector diagonal({int offset = 0}) =>
      Float64Vector(_matrix.diagonal(offset: offset));

  /// Computes the determinant of this matrix.
  double get determinant => _matrix.determinant;

  /// Computes the multiplicative inverse of this square, non-singular matrix.
  Float64Matrix get inverse => Float64Matrix._(_matrix.inverse);

  /// High-performance matrix multiplication routing to BLAS `dgemm`.
  @redeclare
  Float64Matrix operator *(Matrix<double> other) =>
      Float64Matrix._(_matrix * other);

  /// High-performance matrix-vector multiplication routing to BLAS `dgemv`.
  @redeclare
  Float64Vector apply(Vector<double> x) => Float64Vector(_matrix.apply(x));

  /// Inlined matrix scaling.
  @redeclare
  Float64Matrix scale(double scalar) {
    final t = _matrix.tensor;
    final len = rowCount * columnCount;
    if (t.isContiguous) {
      final out = Float64List(len);
      final data = asTypedList;
      final aOff = t.offset;
      for (var i = 0; i < len; i++) {
        out[i] = data[aOff + i] * scalar;
      }
      return Float64Matrix._(
        Matrix(
          Tensor.internal(
            type: DataType.float64,
            layout: Layout(shape: [rowCount, columnCount]),
            data: out,
          ),
        ),
      );
    }
    return Float64Matrix._(_matrix.scale(scalar));
  }

  /// Inlined matrix addition.
  @redeclare
  Float64Matrix operator +(Matrix<double> other) {
    if (rowCount != other.rowCount || columnCount != other.columnCount) {
      throw ArgumentError(
        'Matrix shape mismatch: ($rowCount x $columnCount) vs (${other.rowCount} x ${other.columnCount})',
      );
    }
    return Float64Matrix._(
      Matrix(Float64Tensor(_matrix.tensor) + other.tensor),
    );
  }

  /// Inlined matrix subtraction.
  @redeclare
  Float64Matrix operator -(Matrix<double> other) {
    if (rowCount != other.rowCount || columnCount != other.columnCount) {
      throw ArgumentError(
        'Matrix shape mismatch: ($rowCount x $columnCount) vs (${other.rowCount} x ${other.columnCount})',
      );
    }
    return Float64Matrix._(
      Matrix(Float64Tensor(_matrix.tensor) - other.tensor),
    );
  }

  /// Inlined matrix negation.
  @redeclare
  Float64Matrix operator -() {
    final t = _matrix.tensor;
    final len = rowCount * columnCount;
    if (t.isContiguous) {
      final out = Float64List(len);
      final a = asTypedList;
      final aOff = t.offset;
      for (var i = 0; i < len; i++) {
        out[i] = -a[aOff + i];
      }
      return Float64Matrix._(
        Matrix(
          Tensor.internal(
            type: DataType.float64,
            layout: Layout(shape: [rowCount, columnCount]),
            data: out,
          ),
        ),
      );
    }
    return Float64Matrix._(-_matrix);
  }

  /// Creates a deep contiguous copy of this matrix as [Float64Matrix].
  @redeclare
  Float64Matrix copy({Float64Matrix? target}) {
    if (target != null) {
      _matrix.copy(target: target._matrix);
      return target;
    }
    return Float64Matrix._(_matrix.copy());
  }

  /// Element-wise Hadamard product as [Float64Matrix].
  @redeclare
  Float64Matrix hadamard(Matrix<double> other) =>
      Float64Matrix._(_matrix.hadamard(other));

  /// Computes the Kronecker product `A (x) B` with [other] as [Float64Matrix].
  @redeclare
  Float64Matrix kronecker(Matrix<double> other) =>
      Float64Matrix._(_matrix.kronecker(other));

  /// Computes the Moore-Penrose pseudoinverse `A^+` using SVD as [Float64Matrix].
  Float64Matrix pseudoinverse({double tolerance = 1e-15}) =>
      Float64Matrix._(_matrix.pseudoinverse(tolerance: tolerance));

  /// Horizontally flipped view of this matrix as [Float64Matrix].
  @redeclare
  Float64Matrix flippedHorizontal() =>
      Float64Matrix._(_matrix.flippedHorizontal());

  /// Vertically flipped view of this matrix as [Float64Matrix].
  @redeclare
  Float64Matrix flippedVertical() => Float64Matrix._(_matrix.flippedVertical());

  /// Rotates this matrix clockwise by 90 degrees times [count] as [Float64Matrix].
  @redeclare
  Float64Matrix rotated({int count = 1}) =>
      Float64Matrix._(_matrix.rotated(count: count));

  /// Concatenates [other] horizontally to the right of this matrix.
  @redeclare
  Float64Matrix concatHorizontal(Matrix<double> other) =>
      Float64Matrix._(_matrix.concatHorizontal(other));

  /// Concatenates [other] vertically to the bottom of this matrix.
  @redeclare
  Float64Matrix concatVertical(Matrix<double> other) =>
      Float64Matrix._(_matrix.concatVertical(other));

  /// Solves `A * X = B` or `A * X ~= B` as [Float64Matrix].
  @redeclare
  Float64Matrix solve(Matrix<double> b) => Float64Matrix._(_matrix.solve(b));

  /// Solves `A * x = b` or `A * x ~= b` as [Float64Vector].
  @redeclare
  Float64Vector solveVector(Vector<double> b) =>
      Float64Vector(_matrix.solveVector(b));

  /// Computes `A^T * x` as [Float64Vector].
  @redeclare
  Float64Vector applyTranspose(Vector<double> x) =>
      Float64Vector(_matrix.applyTranspose(x));

  /// Computes `A^H * x` as [Float64Vector].
  @redeclare
  Float64Vector applyConjugateTranspose(Vector<double> x) =>
      Float64Vector(_matrix.applyConjugateTranspose(x));

  /// Computes symmetric rank-k update as [Float64Matrix].
  @redeclare
  Float64Matrix symmetricRankKUpdate({
    double alpha = 1.0,
    double beta = 0.0,
    bool transpose = false,
    Float64Matrix? target,
  }) {
    if (target != null) {
      _matrix.symmetricRankKUpdate(
        alpha: alpha,
        beta: beta,
        transpose: transpose,
        target: target._matrix,
      );
      return target;
    }
    return Float64Matrix._(
      _matrix.symmetricRankKUpdate(
        alpha: alpha,
        beta: beta,
        transpose: transpose,
      ),
    );
  }
}
