import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../tensor/layout.dart';
import '../tensor/tensor.dart';
import '../type/data_type.dart';
import '../type/utils/memory.dart';
import 'decomposition/lu.dart';
import 'decomposition/svd.dart';
import 'float32_vector.dart';
import 'matrix.dart';
import 'vector.dart';

/// Zero-cost extension type wrapping [Matrix] with direct [Float32List] buffer
/// access.
///
/// This provides a 2D matrix optimized to store 32-bit single-precision
/// floating-point numbers in contiguous memory for high-throughput linear
/// algebra backed by BLAS/LAPACK single-precision kernels (`sgemm`, `sgemv`,
/// `ssyrk`, `sgesv`).
///
/// ```dart
/// final m = Float32Matrix.filled(2, 2, 1.5);
/// print(m.rowCount); // 2
/// ```
extension type Float32Matrix._(Matrix<double> _matrix)
    implements Matrix<double> {
  /// Constructs a [Float32Matrix] wrapping [matrix].
  ///
  /// Throws an [ArgumentError] if `matrix.tensor.data` is not a [Float32List].
  factory(Matrix<double> matrix) {
    if (matrix.tensor.data is! Float32List) {
      throw ArgumentError.value(
        matrix,
        'matrix',
        'Float32Matrix requires underlying data to be Float32List, got ${matrix.tensor.data.runtimeType}',
      );
    }
    final normalized = matrix.type == DataType.float32
        ? matrix
        : Matrix(
            Tensor.internal(
              type: DataType.float32,
              layout: matrix.tensor.layout,
              data: matrix.tensor.data,
            ),
          );
    return Float32Matrix._(normalized);
  }

  /// Constructs a [Float32Matrix] from any [Matrix<double>], copying elements
  /// to a [Float32List] if not already backed by one.
  factory fromDoubleMatrix(Matrix<double> matrix) {
    if (matrix.tensor.data is Float32List) {
      return Float32Matrix(matrix);
    }
    return Float32Matrix._(
      Matrix<double>.generate(
        matrix.rowCount,
        matrix.columnCount,
        (r, c) => matrix.get(r, c),
        type: DataType.float32,
      ),
    );
  }

  /// Constructs a [rowCount] by [columnCount] [Float32Matrix] filled with [value].
  factory filled(int rowCount, int columnCount, double value) =>
      Float32Matrix._(
        Matrix<double>.filled(
          rowCount,
          columnCount,
          value,
          type: DataType.float32,
        ),
      );

  /// Constructs a [rowCount] by [columnCount] [Float32Matrix] using [generator].
  factory generate(
    int rowCount,
    int columnCount,
    double Function(int row, int col) generator,
  ) => Float32Matrix._(
    Matrix<double>.generate(
      rowCount,
      columnCount,
      generator,
      type: DataType.float32,
    ),
  );

  /// Constructs a [Float32Matrix] from row vectors or row iterables.
  factory fromRows(Iterable<Iterable<double>> rows) =>
      Float32Matrix._(Matrix<double>.fromRows(rows, type: DataType.float32));

  /// Constructs a [Float32Matrix] from column vectors or column iterables.
  factory fromColumns(Iterable<Iterable<double>> cols) =>
      Float32Matrix._(Matrix<double>.fromColumns(cols, type: DataType.float32));

  /// Constructs a [Float32Matrix] from an iterable of packed row-major
  /// [values].
  factory fromPackedRows(
    int rowCount,
    int columnCount,
    Iterable<double> values,
  ) => Float32Matrix._(
    Matrix<double>.fromPackedRows(
      rowCount,
      columnCount,
      values,
      type: DataType.float32,
    ),
  );

  /// Constructs a [Float32Matrix] from an iterable of packed column-major
  /// [values].
  factory fromPackedColumns(
    int rowCount,
    int columnCount,
    Iterable<double> values,
  ) => Float32Matrix._(
    Matrix<double>.fromPackedColumns(
      rowCount,
      columnCount,
      values,
      type: DataType.float32,
    ),
  );

  /// Constructs a [Float32Matrix] from a [source] string.
  factory fromString(
    String source, {
    double Function(String)? converter,
    Pattern? rowSplitter,
    Pattern? columnSplitter,
  }) => Float32Matrix._(
    Matrix<double>.fromString(
      source,
      converter: converter,
      rowSplitter: rowSplitter,
      columnSplitter: columnSplitter,
      type: DataType.float32,
    ),
  );

  /// Constructs an identity matrix of dimension [size] by [size].
  factory identity(int size) =>
      Float32Matrix._(Matrix<double>.identity(size, type: DataType.float32));

  /// Constructs a diagonal matrix from [diagonal] vector.
  factory diagonal(Vector<double> diagonal) {
    final dim = diagonal.length;
    final data = Float32List(dim * dim);
    for (var i = 0; i < dim; i++) {
      data[i * dim + i] = diagonal.getUnchecked(i);
    }
    return Float32Matrix._(
      Matrix(
        Tensor.internal(
          type: DataType.float32,
          layout: Layout(shape: [dim, dim]),
          data: data,
        ),
      ),
    );
  }

  /// Direct zero-copy access to the underlying [Float32List] buffer.
  Float32List get asTypedList => _matrix.tensor.data as Float32List;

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

  /// Returns a mutable [Float32Vector] view of the given [row].
  ///
  /// Enables natural 2D indexing `matrix[r][c]`.
  @pragma('vm:prefer-inline')
  @redeclare
  Float32Vector operator [](int row) {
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

  /// Slices [row] index into a 1D [Float32Vector].
  @redeclare
  Float32Vector row(int row) => Float32Vector(_matrix.row(row));

  /// Slices [column] index into a 1D [Float32Vector].
  @redeclare
  Float32Vector column(int column) => Float32Vector(_matrix.column(column));

  /// Returns a zero-copy submatrix view as [Float32Matrix].
  @redeclare
  Float32Matrix subMatrix({
    int rowStart = 0,
    int? rowEnd,
    int columnStart = 0,
    int? columnEnd,
  }) => Float32Matrix._(
    _matrix.subMatrix(
      rowStart: rowStart,
      rowEnd: rowEnd,
      columnStart: columnStart,
      columnEnd: columnEnd,
    ),
  );

  /// Returns a zero-copy transposed view as [Float32Matrix].
  @redeclare
  Float32Matrix get transposed => Float32Matrix._(_matrix.transposed);

  /// Returns a zero-copy conjugate transpose view as [Float32Matrix].
  @redeclare
  Float32Matrix get conjugateTranspose => transposed;

  /// Returns a zero-copy 1D view of the diagonal at [offset].
  @redeclare
  Float32Vector diagonal({int offset = 0}) =>
      Float32Vector(_matrix.diagonal(offset: offset));

  /// Computes the determinant of this matrix.
  double get determinant => _matrix.determinant;

  /// Computes the multiplicative inverse of this square, non-singular matrix.
  Float32Matrix get inverse => Float32Matrix.fromDoubleMatrix(_matrix.inverse);

  /// High-performance matrix multiplication routing to BLAS `sgemm`.
  @redeclare
  Float32Matrix operator *(Matrix<double> other) =>
      Float32Matrix.fromDoubleMatrix(_matrix * other);

  /// High-performance matrix-vector multiplication routing to BLAS `sgemv`.
  @redeclare
  Float32Vector apply(Vector<double> x) =>
      Float32Vector.fromDoubleVector(_matrix.apply(x));

  /// Inlined matrix scaling.
  @redeclare
  Float32Matrix scale(double scalar) {
    final t = _matrix.tensor;
    final len = rowCount * columnCount;
    if (t.isContiguous) {
      final out = Float32List(len);
      final data = asTypedList;
      final aOff = t.offset;
      for (var i = 0; i < len; i++) {
        out[i] = data[aOff + i] * scalar;
      }
      return _fromBuffer(out);
    }
    return Float32Matrix.fromDoubleMatrix(_matrix.scale(scalar));
  }

  /// Inlined matrix addition.
  @redeclare
  Float32Matrix operator +(Matrix<double> other) {
    if (rowCount != other.rowCount || columnCount != other.columnCount) {
      throw ArgumentError(
        'Matrix shape mismatch: ($rowCount x $columnCount) vs (${other.rowCount} x ${other.columnCount})',
      );
    }
    final tA = _matrix.tensor;
    final tB = other.tensor;
    final dataB = tB.data;
    if (tA.isContiguous && tB.isContiguous && dataB is Float32List) {
      final len = rowCount * columnCount;
      final a = asTypedList;
      final aOff = tA.offset;
      final bOff = tB.offset;
      final out = Float32List(len);
      for (var i = 0; i < len; i++) {
        out[i] = a[aOff + i] + dataB[bOff + i];
      }
      return _fromBuffer(out);
    }
    return Float32Matrix.fromDoubleMatrix(_matrix + other);
  }

  /// Inlined matrix subtraction.
  @redeclare
  Float32Matrix operator -(Matrix<double> other) {
    if (rowCount != other.rowCount || columnCount != other.columnCount) {
      throw ArgumentError(
        'Matrix shape mismatch: ($rowCount x $columnCount) vs (${other.rowCount} x ${other.columnCount})',
      );
    }
    final tA = _matrix.tensor;
    final tB = other.tensor;
    final dataB = tB.data;
    if (tA.isContiguous && tB.isContiguous && dataB is Float32List) {
      final len = rowCount * columnCount;
      final a = asTypedList;
      final aOff = tA.offset;
      final bOff = tB.offset;
      final out = Float32List(len);
      for (var i = 0; i < len; i++) {
        out[i] = a[aOff + i] - dataB[bOff + i];
      }
      return _fromBuffer(out);
    }
    return Float32Matrix.fromDoubleMatrix(_matrix - other);
  }

  /// Inlined matrix negation.
  @redeclare
  Float32Matrix operator -() {
    final t = _matrix.tensor;
    final len = rowCount * columnCount;
    if (t.isContiguous) {
      final out = Float32List(len);
      final a = asTypedList;
      final aOff = t.offset;
      for (var i = 0; i < len; i++) {
        out[i] = -a[aOff + i];
      }
      return _fromBuffer(out);
    }
    return Float32Matrix.fromDoubleMatrix(-_matrix);
  }

  /// Creates a deep contiguous copy of this matrix as [Float32Matrix].
  @redeclare
  Float32Matrix copy({Float32Matrix? target}) {
    if (target != null) {
      _matrix.copy(target: target._matrix);
      return target;
    }
    return Float32Matrix._(_matrix.copy());
  }

  /// Element-wise Hadamard product as [Float32Matrix].
  @redeclare
  Float32Matrix hadamard(Matrix<double> other) =>
      Float32Matrix.fromDoubleMatrix(_matrix.hadamard(other));

  /// Computes the Kronecker product `A (x) B` with [other] as [Float32Matrix].
  @redeclare
  Float32Matrix kronecker(Matrix<double> other) =>
      Float32Matrix.fromDoubleMatrix(_matrix.kronecker(other));

  /// Computes the Moore-Penrose pseudoinverse `A^+` using SVD as [Float32Matrix].
  Float32Matrix pseudoinverse({double tolerance = 1e-6}) =>
      Float32Matrix.fromDoubleMatrix(
        _matrix.pseudoinverse(tolerance: tolerance),
      );

  /// Horizontally flipped view of this matrix as [Float32Matrix].
  @redeclare
  Float32Matrix flippedHorizontal() =>
      Float32Matrix._(_matrix.flippedHorizontal());

  /// Vertically flipped view of this matrix as [Float32Matrix].
  @redeclare
  Float32Matrix flippedVertical() => Float32Matrix._(_matrix.flippedVertical());

  /// Rotates this matrix clockwise by 90 degrees times [count] as [Float32Matrix].
  @redeclare
  Float32Matrix rotated({int count = 1}) =>
      Float32Matrix._(_matrix.rotated(count: count));

  /// Concatenates [other] horizontally to the right of this matrix.
  @redeclare
  Float32Matrix concatHorizontal(Matrix<double> other) =>
      Float32Matrix.fromDoubleMatrix(_matrix.concatHorizontal(other));

  /// Concatenates [other] vertically to the bottom of this matrix.
  @redeclare
  Float32Matrix concatVertical(Matrix<double> other) =>
      Float32Matrix.fromDoubleMatrix(_matrix.concatVertical(other));

  /// Solves `A * X = B` or `A * X ~= B` as [Float32Matrix].
  @redeclare
  Float32Matrix solve(Matrix<double> b) =>
      Float32Matrix.fromDoubleMatrix(_matrix.solve(b));

  /// Solves `A * x = b` or `A * x ~= b` as [Float32Vector].
  @redeclare
  Float32Vector solveVector(Vector<double> b) =>
      Float32Vector.fromDoubleVector(_matrix.solveVector(b));

  /// Computes `A^T * x` as [Float32Vector].
  @redeclare
  Float32Vector applyTranspose(Vector<double> x) =>
      Float32Vector.fromDoubleVector(_matrix.applyTranspose(x));

  /// Computes `A^H * x` as [Float32Vector].
  @redeclare
  Float32Vector applyConjugateTranspose(Vector<double> x) =>
      Float32Vector.fromDoubleVector(_matrix.applyConjugateTranspose(x));

  /// Computes symmetric rank-k update as [Float32Matrix] via BLAS `ssyrk`.
  @redeclare
  Float32Matrix symmetricRankKUpdate({
    double alpha = 1.0,
    double beta = 0.0,
    bool transpose = false,
    Float32Matrix? target,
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
    return Float32Matrix._(
      _matrix.symmetricRankKUpdate(
        alpha: alpha,
        beta: beta,
        transpose: transpose,
      ),
    );
  }

  Float32Matrix _fromBuffer(Float32List out) => Float32Matrix._(
    Matrix(
      Tensor.internal(
        type: DataType.float32,
        layout: Layout(shape: [rowCount, columnCount]),
        data: out,
      ),
    ),
  );
}
