import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../acceleration/blas/blas.dart';
import '../tensor/layout.dart';
import '../tensor/tensor.dart';
import '../type/data_type.dart';
import 'vector.dart';

/// Zero-cost extension type wrapping [Vector<double>] with direct [Float32List]
/// buffer access.
///
/// This provides a 1D vector optimized to store 32-bit single-precision
/// floating-point numbers in contiguous memory for compact storage and
/// BLAS level 1/2 acceleration (`snrm2`, `sdot`, `saxpy`, `sscal`, `sgemv`).
///
/// ```dart
/// final v = Float32Vector.filled(3, 2.5);
/// print(v.length); // 3
/// ```
extension type Float32Vector._(Vector<double> _vector)
    implements Vector<double> {
  /// Constructs a [Float32Vector] wrapping [vector].
  ///
  /// Throws an [ArgumentError] if `vector.tensor.data` is not a [Float32List].
  factory(Vector<double> vector) {
    if (vector.tensor.data is! Float32List) {
      throw ArgumentError.value(
        vector,
        'vector',
        'Float32Vector requires underlying data to be Float32List, got ${vector.tensor.data.runtimeType}',
      );
    }
    final normalized = vector.type == DataType.float32
        ? vector
        : Vector(
            Tensor.internal(
              type: DataType.float32,
              layout: vector.tensor.layout,
              data: vector.tensor.data,
            ),
          );
    return Float32Vector._(normalized);
  }

  /// Constructs a [Float32Vector] from any [Vector<double>], copying elements
  /// to a [Float32List] if not already backed by one.
  factory fromDoubleVector(Vector<double> vector) {
    if (vector.tensor.data is Float32List) {
      return Float32Vector(vector);
    }
    return Float32Vector._(
      Vector<double>.generate(
        vector.length,
        (i) => vector[i],
        type: DataType.float32,
      ),
    );
  }

  /// Constructs a [Float32Vector] filled with [value].
  factory filled(int length, double value) => Float32Vector._(
    Vector<double>.filled(length, value, type: DataType.float32),
  );

  /// Constructs a [Float32Vector] populated by [generator].
  factory generate(int length, double Function(int index) generator) =>
      Float32Vector._(
        Vector<double>.generate(length, generator, type: DataType.float32),
      );

  /// Constructs a [Float32Vector] from a list of elements.
  factory fromList(List<double> list) =>
      Float32Vector._(Vector<double>.fromList(list, type: DataType.float32));

  /// Constructs a [Float32Vector] from an iterable of elements.
  factory fromIterable(Iterable<double> iterable) => Float32Vector._(
    Vector<double>.fromIterable(iterable, type: DataType.float32),
  );

  /// Constructs a [Float32Vector] from a [source] string.
  factory fromString(
    String source, {
    double Function(String)? converter,
    Pattern? splitter,
  }) => Float32Vector._(
    Vector<double>.fromString(
      source,
      converter: converter,
      splitter: splitter,
      type: DataType.float32,
    ),
  );

  /// Direct zero-copy access to the underlying [Float32List] buffer.
  Float32List get asTypedList => _vector.tensor.data as Float32List;

  /// Fast element access at [index] without bounds checking.
  @pragma('vm:prefer-inline')
  @redeclare
  double getUnchecked(int index) {
    final t = _vector.tensor;
    return asTypedList[t.offset + index * t.strides[0]];
  }

  /// Fast element mutation at [index] without bounds checking.
  @pragma('vm:prefer-inline')
  @redeclare
  void setUnchecked(int index, double value) {
    final t = _vector.tensor;
    asTypedList[t.offset + index * t.strides[0]] = value;
  }

  /// Fast element access at [index].
  @pragma('vm:prefer-inline')
  @redeclare
  double operator [](int index) {
    RangeError.checkValidIndex(index, this, 'index', length);
    return getUnchecked(index);
  }

  /// Fast element mutation at [index].
  @pragma('vm:prefer-inline')
  @redeclare
  void operator []=(int index, double value) {
    RangeError.checkValidIndex(index, this, 'index', length);
    setUnchecked(index, value);
  }

  /// Returns a zero-copy subvector view from [start] to [end] as [Float32Vector].
  @redeclare
  Float32Vector subVector(int start, [int? end]) =>
      Float32Vector._(_vector.subVector(start, end));

  /// Algebraic inner dot product routing to BLAS `sdot`.
  @redeclare
  double dot(Vector<double> other) => _vector.dot(other);

  /// Computes the `p`-norm of this vector.
  ///
  /// For `p = 2` (default Euclidean norm), routes directly to BLAS `snrm2`.
  @redeclare
  double norm({num pNorm = 2}) {
    if (pNorm == 2) {
      if (length == 0) return 0.0;
      final t = _vector.tensor;
      final stride = t.strides[0];
      if (stride > 0) {
        return Blas.snrm2(
          n: length,
          x: asTypedList,
          xOffset: t.offset,
          incX: stride,
        );
      } else if (stride < 0) {
        return Blas.snrm2(
          n: length,
          x: asTypedList,
          xOffset: t.offset + (length - 1) * stride,
          incX: -stride,
        );
      }
    }
    return _vector.norm(pNorm: pNorm);
  }

  /// Inlined vector addition.
  @redeclare
  Float32Vector operator +(Vector<double> other) {
    if (length != other.length) {
      throw ArgumentError(
        'Vector lengths must match: $length vs ${other.length}',
      );
    }
    final tA = _vector.tensor;
    final tB = other.tensor;
    final dataB = tB.data;
    if (tA.isContiguous && tB.isContiguous && dataB is Float32List) {
      final a = asTypedList;
      final aOff = tA.offset;
      final bOff = tB.offset;
      final out = Float32List(length);
      for (var i = 0; i < length; i++) {
        out[i] = a[aOff + i] + dataB[bOff + i];
      }
      return _fromBuffer(out);
    }
    return Float32Vector.fromDoubleVector(_vector + other);
  }

  /// Inlined vector subtraction.
  @redeclare
  Float32Vector operator -(Vector<double> other) {
    if (length != other.length) {
      throw ArgumentError(
        'Vector lengths must match: $length vs ${other.length}',
      );
    }
    final tA = _vector.tensor;
    final tB = other.tensor;
    final dataB = tB.data;
    if (tA.isContiguous && tB.isContiguous && dataB is Float32List) {
      final a = asTypedList;
      final aOff = tA.offset;
      final bOff = tB.offset;
      final out = Float32List(length);
      for (var i = 0; i < length; i++) {
        out[i] = a[aOff + i] - dataB[bOff + i];
      }
      return _fromBuffer(out);
    }
    return Float32Vector.fromDoubleVector(_vector - other);
  }

  /// Inlined Hadamard (element-wise) multiplication.
  @redeclare
  Float32Vector operator *(Vector<double> other) {
    if (length != other.length) {
      throw ArgumentError(
        'Vector lengths must match: $length vs ${other.length}',
      );
    }
    final tA = _vector.tensor;
    final tB = other.tensor;
    final dataB = tB.data;
    if (tA.isContiguous && tB.isContiguous && dataB is Float32List) {
      final a = asTypedList;
      final aOff = tA.offset;
      final bOff = tB.offset;
      final out = Float32List(length);
      for (var i = 0; i < length; i++) {
        out[i] = a[aOff + i] * dataB[bOff + i];
      }
      return _fromBuffer(out);
    }
    return Float32Vector.fromDoubleVector(_vector * other);
  }

  /// Inlined element-wise division.
  @redeclare
  Float32Vector operator /(Vector<double> other) {
    if (length != other.length) {
      throw ArgumentError(
        'Vector lengths must match: $length vs ${other.length}',
      );
    }
    final tA = _vector.tensor;
    final tB = other.tensor;
    final dataB = tB.data;
    if (tA.isContiguous && tB.isContiguous && dataB is Float32List) {
      final a = asTypedList;
      final aOff = tA.offset;
      final bOff = tB.offset;
      final out = Float32List(length);
      for (var i = 0; i < length; i++) {
        out[i] = a[aOff + i] / dataB[bOff + i];
      }
      return _fromBuffer(out);
    }
    return Float32Vector.fromDoubleVector(_vector / other);
  }

  /// Inlined vector negation.
  @redeclare
  Float32Vector operator -() {
    final t = _vector.tensor;
    if (t.isContiguous) {
      final out = Float32List(length);
      final a = asTypedList;
      final aOff = t.offset;
      for (var i = 0; i < length; i++) {
        out[i] = -a[aOff + i];
      }
      return _fromBuffer(out);
    }
    return Float32Vector.fromDoubleVector(-_vector);
  }

  /// Returns the unit vector in the same direction.
  @redeclare
  Float32Vector normalized() => Float32Vector._(_vector.normalized());

  /// Computes the 3-dimensional vector cross product `u x v` with [other].
  @redeclare
  Float32Vector cross(Vector<double> other) =>
      Float32Vector.fromDoubleVector(_vector.cross(other));

  /// Inlined vector scaling.
  @redeclare
  Float32Vector scale(double scalar) {
    final t = _vector.tensor;
    if (t.isContiguous) {
      final out = Float32List(length);
      final a = asTypedList;
      final aOff = t.offset;
      for (var i = 0; i < length; i++) {
        out[i] = a[aOff + i] * scalar;
      }
      return _fromBuffer(out);
    }
    return Float32Vector.fromDoubleVector(_vector.scale(scalar));
  }

  /// Creates a deep contiguous copy of this vector as [Float32Vector].
  @redeclare
  Float32Vector copy({Float32Vector? target}) {
    if (target != null) {
      _vector.copy(target: target._vector);
      return target;
    }
    return Float32Vector._(_vector.copy());
  }

  /// Computes the cumulative sum (prefix sum) along this vector.
  @redeclare
  Float32Vector cumulativeSum({Float32Vector? target}) {
    if (target != null) {
      _vector.cumulativeSum(target: target._vector);
      return target;
    }
    return Float32Vector._(_vector.cumulativeSum());
  }

  /// Computes the cumulative product (prefix product) along this vector.
  @redeclare
  Float32Vector cumulativeProduct({Float32Vector? target}) {
    if (target != null) {
      _vector.cumulativeProduct(target: target._vector);
      return target;
    }
    return Float32Vector._(_vector.cumulativeProduct());
  }

  Float32Vector _fromBuffer(Float32List out) => Float32Vector._(
    Vector(
      Tensor.internal(
        type: DataType.float32,
        layout: Layout(shape: [length]),
        data: out,
      ),
    ),
  );
}
