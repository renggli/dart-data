import 'dart:math' as math;
import 'dart:typed_data';

import '../acceleration/blas/blas.dart';
import '../acceleration/utils/norm_accumulator.dart';
import '../tensor/layout.dart';
import '../tensor/operations/operation.dart';
import '../tensor/tensor.dart';
import '../type/data_type.dart';
import 'matrix.dart';

/// 1-dimensional mathematical vector backed by a 1D [Tensor].
///
/// Conceptually, a vector is an ordered list of numbers with a magnitude
/// (length) and direction, like a geometric arrow `(x, y, z)`. Mathematically,
/// a vector represents an element of a finite-dimensional vector space `T^n`
/// over the scalar field `T`.
///
/// ```dart
/// final v = Vector<double>.fromList([1.0, 2.0, 3.0]);
/// final len = v.length; // 3
/// ```
final class Vector<T> {
  /// Creates a [Vector] wrapping a 1-dimensional [tensor].
  ///
  /// ```dart
  /// final t = Tensor<int>.fromIterable([1, 2, 3]);
  /// final v = Vector<int>(t);
  /// ```
  new(this.tensor)
    : assert(tensor.rank == 1, 'Tensor must have rank 1, got ${tensor.rank}');

  /// Constructs a [Vector] filled with [value].
  factory filled(int length, T value, {DataType<T>? type}) {
    final effectiveType = type ?? DataType.fromInstance(value);
    final tensor = Tensor<T>.filled(
      value,
      shape: [length],
      type: effectiveType,
    );
    return Vector(tensor);
  }

  /// Constructs a [Vector] populated by [generator].
  factory generate(
    int length,
    T Function(int index) generator, {
    DataType<T>? type,
  }) {
    final effectiveType = type ?? DataType.fromType<T>();
    final data = effectiveType.newList(length);
    for (var i = 0; i < length; i++) {
      data[i] = generator(i);
    }
    return Vector(
      Tensor.internal(
        type: effectiveType,
        layout: Layout(shape: [length]),
        data: data,
      ),
    );
  }

  /// Constructs a [Vector] from a list of elements.
  factory fromList(List<T> list, {DataType<T>? type}) {
    final effectiveType = type ?? DataType.fromIterable(list);
    final tensor = Tensor<T>.fromIterable(
      list,
      shape: [list.length],
      type: effectiveType,
    );
    return Vector(tensor);
  }

  /// Constructs a [Vector] from an iterable of elements.
  factory fromIterable(Iterable<T> iterable, {DataType<T>? type}) =>
      Vector.fromList(iterable.toList(growable: false), type: type);

  /// Constructs a [Vector] from a [source] string.
  ///
  /// An optional [converter] maps each extracted token to [T]; by default, the
  /// standard converter of [type] (or `DataType.fromType<T>()`) is used.
  ///
  /// [splitter] separates values within [source]. By default, leading and
  /// trailing whitespace is trimmed and values are separated by runs of
  /// whitespace.
  ///
  /// ```dart
  /// final vector = Vector.fromString('1 2 3', type: DataType.int32);
  /// print(vector); // Vector([1, 2, 3])
  /// ```
  factory fromString(
    String source, {
    T Function(String)? converter,
    Pattern? splitter,
    DataType<T>? type,
  }) {
    final effectiveType = type ?? DataType.fromType<T>();
    final effectiveConverter = converter ?? effectiveType.cast;
    final List<String> tokens;
    if (splitter == null) {
      final trimmed = source.trim();
      tokens = trimmed.isEmpty
          ? const <String>[]
          : trimmed.split(_whitespacePattern);
    } else {
      tokens = source.isEmpty ? const <String>[] : source.split(splitter);
    }
    return Vector<T>.fromList(
      tokens.map(effectiveConverter).toList(growable: false),
      type: effectiveType,
    );
  }

  /// The underlying 1D [Tensor].
  final Tensor<T> tensor;

  /// The number of elements in this vector.
  int get length => tensor.length;

  /// Returns `true` if this vector has zero elements.
  bool get isEmpty => length == 0;

  /// Returns `true` if this vector has at least one element.
  bool get isNotEmpty => length > 0;

  /// The data type of the elements.
  DataType<T> get type => tensor.type;

  /// Returns an iterable over the elements of this vector.
  Iterable<T> get values => tensor.values;

  /// Gets the element at [index] without bounds checks.
  @pragma('vm:prefer-inline')
  T getUnchecked(int index) => tensor.get1D(index);

  /// Sets the element at [index] to [value] without bounds checks.
  @pragma('vm:prefer-inline')
  void setUnchecked(int index, T value) => tensor.set1D(index, value);

  /// Tests if [index] is within the bounds of this vector
  /// (`0 <= index < length`).
  @pragma('vm:prefer-inline')
  bool isWithinBounds(int index) => 0 <= index && index < length;

  /// Gets the element at [index].
  T operator [](int index) {
    RangeError.checkValidIndex(index, this, 'index', length);
    return getUnchecked(index);
  }

  /// Sets the element at [index] to [value].
  void operator []=(int index, T value) {
    RangeError.checkValidIndex(index, this, 'index', length);
    setUnchecked(index, value);
  }

  /// Element-wise vector addition.
  Vector<T> operator +(Vector<T> other) => Vector(tensor + other.tensor);

  /// Element-wise vector subtraction.
  Vector<T> operator -(Vector<T> other) => Vector(tensor - other.tensor);

  /// Element-wise Hadamard product.
  Vector<T> operator *(Vector<T> other) => Vector(tensor * other.tensor);

  /// Element-wise division.
  Vector<T> operator /(Vector<T> other) => Vector(tensor / other.tensor);

  /// Unary negation.
  Vector<T> operator -() => Vector(-tensor);

  /// Multiplies every element by [scalar].
  Vector<T> scale(T scalar) {
    final field = type.field;
    return Vector(
      tensor.unaryOperation((val) => field.mul(val, scalar), type: type),
    );
  }

  /// Computes the algebraic inner product (dot product) with [other].
  ///
  /// Conceptually, the dot product multiplies corresponding components and sums
  /// them: `u · v = u_1 v_1 + u_2 v_2 + ...`. If the dot product is zero, the
  /// vectors are orthogonal (perpendicular). More formally, this calculates
  /// the standard Hermitian inner product `⟨u, v⟩ = sum(conj(u_i) * v_i)`,
  /// using conjugate multiplication for complex fields and hardware BLAS
  /// acceleration when available.
  ///
  /// ```dart
  /// final a = Vector<double>.fromList([1.0, 2.0, 3.0]);
  /// final b = Vector<double>.fromList([4.0, 5.0, 6.0]);
  /// final d = a.dot(b); // 32.0
  /// ```
  T dot(Vector<T> other) {
    if (length != other.length) {
      throw ArgumentError(
        'Vector lengths must match: $length vs ${other.length}',
      );
    }
    if (T == double &&
        tensor.strides[0] > 0 &&
        other.tensor.strides[0] > 0 &&
        tensor.data is Float64List &&
        other.tensor.data is Float64List) {
      final res = Blas.ddot(
        n: length,
        x: tensor.data as Float64List,
        xOffset: tensor.offset,
        incX: tensor.strides[0],
        y: other.tensor.data as Float64List,
        yOffset: other.tensor.offset,
        incY: other.tensor.strides[0],
      );
      return res as T;
    } else if (T == double &&
        tensor.strides[0] > 0 &&
        other.tensor.strides[0] > 0 &&
        tensor.data is Float32List &&
        other.tensor.data is Float32List) {
      final res = Blas.sdot(
        n: length,
        x: tensor.data as Float32List,
        xOffset: tensor.offset,
        incX: tensor.strides[0],
        y: other.tensor.data as Float32List,
        yOffset: other.tensor.offset,
        incY: other.tensor.strides[0],
      );
      return res as T;
    }

    final field = type.field;
    var sum = field.additiveIdentity;
    final t1 = tensor;
    final t2 = other.tensor;
    if (t1.isContiguous && t2.isContiguous) {
      final d1 = t1.data, d2 = t2.data;
      final o1 = t1.offset, o2 = t2.offset;
      for (var i = 0; i < length; i++) {
        sum = field.add(
          sum,
          field.mul(field.conjugate(d1[o1 + i]), d2[o2 + i]),
        );
      }
    } else {
      for (var i = 0; i < length; i++) {
        sum = field.add(
          sum,
          field.mul(field.conjugate(getUnchecked(i)), other.getUnchecked(i)),
        );
      }
    }
    return sum;
  }

  /// Computes the outer product with [other], producing an `M x N` matrix.
  ///
  /// Conceptually, this multiplies each element of the first vector by each
  /// element of the second vector, producing a full rank-2 [Matrix]. Formally,
  /// this calculates the rank-1 tensor product `u ⊗ v = u * v^T`.
  ///
  /// ```dart
  /// final a = Vector<int>.fromList([1, 2]);
  /// final b = Vector<int>.fromList([3, 4, 5]);
  /// final m = a.outer(b); // 2x3 matrix
  /// ```
  Matrix<T> outer(Vector<T> other) {
    final rows = length;
    final cols = other.length;
    final field = type.field;
    final res = Matrix<T>.filled(rows, cols, type.defaultValue, type: type);
    for (var i = 0; i < rows; i++) {
      final xi = getUnchecked(i);
      for (var j = 0; j < cols; j++) {
        res.setUnchecked(i, j, field.mul(xi, other.getUnchecked(j)));
      }
    }
    return res;
  }

  /// Computes the 3-dimensional vector cross product `u × v` with [other].
  ///
  /// Conceptually, the cross product produces a vector perpendicular to both
  /// input vectors in 3-dimensional space:
  /// `(u_2 v_3 - u_3 v_2, u_3 v_1 - u_1 v_3, u_1 v_2 - u_2 v_1)`.
  ///
  /// Throws an [ArgumentError] if either vector does not have length 3.
  ///
  /// ```dart
  /// final u = Vector<double>.fromList([1.0, 0.0, 0.0]);
  /// final v = Vector<double>.fromList([0.0, 1.0, 0.0]);
  /// final w = u.cross(v); // [0.0, 0.0, 1.0]
  /// ```
  Vector<T> cross(Vector<T> other) {
    if (length != 3 || other.length != 3) {
      throw ArgumentError(
        'Cross product is only defined for 3D vectors, got $length and ${other.length}.',
      );
    }
    final field = type.field;
    final u0 = getUnchecked(0);
    final u1 = getUnchecked(1);
    final u2 = getUnchecked(2);
    final v0 = other.getUnchecked(0);
    final v1 = other.getUnchecked(1);
    final v2 = other.getUnchecked(2);
    return Vector<T>.fromList([
      field.sub(field.mul(u1, v2), field.mul(u2, v1)),
      field.sub(field.mul(u2, v0), field.mul(u0, v2)),
      field.sub(field.mul(u0, v1), field.mul(u1, v0)),
    ], type: type);
  }

  /// Computes the `L_p` norm (length or magnitude) of this vector.
  ///
  /// Conceptually, the default norm (`p = 2`) is the standard Euclidean length
  /// `sqrt(x^2 + y^2 + ...)`. Formally, this calculates `||v||_p = (sum(|v_i|^p))^(1/p)`,
  /// supporting `p = 1` (Manhattan norm), `p = 2` (Euclidean norm), and
  /// `p = infinity` (Chebyshev norm), with max-abs scaling for finite `p`.
  ///
  /// ```dart
  /// final v = Vector<double>.fromList([3.0, 4.0]);
  /// final length = v.norm(); // 5.0
  /// ```
  double norm({num pNorm = 2}) {
    if (pNorm.isNaN || pNorm < 1) {
      throw ArgumentError.value(pNorm, 'pNorm', 'pNorm must be >= 1');
    }
    final field = type.field;
    if (pNorm == double.infinity) {
      var maxVal = 0.0;
      for (var i = 0; i < length; i++) {
        final val = field.norm(getUnchecked(i));
        if (val.isNaN) return double.nan;
        if (val > maxVal) maxVal = val;
      }
      return maxVal;
    }
    if (pNorm == 1) {
      var sum = 0.0;
      for (var i = 0; i < length; i++) {
        sum += field.norm(getUnchecked(i));
      }
      return sum;
    }
    if (pNorm == 2) {
      if (length == 0) return 0.0;
      final stride = tensor.strides[0];
      if (T == double && stride != 0 && tensor.data is Float64List) {
        return Blas.dnrm2(
          n: length,
          x: tensor.data as Float64List,
          xOffset: stride > 0
              ? tensor.offset
              : tensor.offset + (length - 1) * stride,
          incX: stride.abs(),
        );
      } else if (T == double && stride != 0 && tensor.data is Float32List) {
        return Blas.snrm2(
          n: length,
          x: tensor.data as Float32List,
          xOffset: stride > 0
              ? tensor.offset
              : tensor.offset + (length - 1) * stride,
          incX: stride.abs(),
        );
      }

      final acc = ScaledNormAccumulator();
      for (var i = 0; i < length; i++) {
        acc.addAbs(field.norm(getUnchecked(i)));
      }
      return acc.norm;
    }
    var maxAbs = 0.0;
    for (var i = 0; i < length; i++) {
      final val = field.norm(getUnchecked(i));
      if (val.isNaN) return double.nan;
      if (val > maxAbs) maxAbs = val;
    }
    if (maxAbs == 0.0 || maxAbs.isInfinite) return maxAbs;
    var sumP = 0.0;
    for (var i = 0; i < length; i++) {
      sumP += math.pow(field.norm(getUnchecked(i)) / maxAbs, pNorm);
    }
    return maxAbs * math.pow(sumP, 1.0 / pNorm).toDouble();
  }

  /// Computes the `L_p` distance `||this - other||_p` between this vector and
  /// [other].
  ///
  /// Conceptually, the default metric (`pNorm = 2`) is the straight-line
  /// Euclidean distance between two points. Formally, this computes
  /// `||u - v||_p = (sum(|u_i - v_i|^p))^(1/p)` without allocating an
  /// intermediate difference vector, supporting `pNorm = 1` (Manhattan),
  /// `pNorm = 2` (Euclidean), and `pNorm = double.infinity` (Chebyshev).
  ///
  /// Throws an [ArgumentError] if vector lengths differ or `pNorm < 1` / `NaN`.
  ///
  /// ```dart
  /// final a = Vector<double>.fromList([1.0, 2.0]);
  /// final b = Vector<double>.fromList([4.0, 6.0]);
  /// final d = a.distanceTo(b); // 5.0
  /// ```
  double distanceTo(Vector<T> other, {num pNorm = 2}) {
    if (length != other.length) {
      throw ArgumentError(
        'Vector lengths must match: $length vs ${other.length}',
      );
    }
    if (pNorm.isNaN || pNorm < 1) {
      throw ArgumentError.value(pNorm, 'pNorm', 'pNorm must be >= 1');
    }
    if (length == 0) return 0.0;
    final t1 = tensor;
    final t2 = other.tensor;
    final isContiguousFloat =
        T == double &&
        t1.isContiguous &&
        t2.isContiguous &&
        (t1.data is Float64List || t1.data is Float32List) &&
        (t2.data is Float64List || t2.data is Float32List);
    if (isContiguousFloat) {
      return _distanceToFloat(
        t1.data as List<double>,
        t1.offset,
        t2.data as List<double>,
        t2.offset,
        pNorm,
      );
    }
    final field = type.field;
    if (pNorm == double.infinity) {
      var maxVal = 0.0;
      for (var i = 0; i < length; i++) {
        final val = field.norm(
          field.sub(getUnchecked(i), other.getUnchecked(i)),
        );
        if (val.isNaN) return double.nan;
        if (val > maxVal) maxVal = val;
      }
      return maxVal;
    }
    if (pNorm == 1) {
      var sum = 0.0;
      for (var i = 0; i < length; i++) {
        sum += field.norm(field.sub(getUnchecked(i), other.getUnchecked(i)));
      }
      return sum;
    }
    if (pNorm == 2) {
      final acc = ScaledNormAccumulator();
      for (var i = 0; i < length; i++) {
        acc.addAbs(
          field.norm(field.sub(getUnchecked(i), other.getUnchecked(i))),
        );
      }
      return acc.norm;
    }
    var maxAbs = 0.0;
    for (var i = 0; i < length; i++) {
      final val = field.norm(field.sub(getUnchecked(i), other.getUnchecked(i)));
      if (val.isNaN) return double.nan;
      if (val > maxAbs) maxAbs = val;
    }
    if (maxAbs == 0.0 || maxAbs.isInfinite) return maxAbs;
    var sumP = 0.0;
    for (var i = 0; i < length; i++) {
      final val = field.norm(field.sub(getUnchecked(i), other.getUnchecked(i)));
      sumP += math.pow(val / maxAbs, pNorm);
    }
    return maxAbs * math.pow(sumP, 1.0 / pNorm).toDouble();
  }

  /// Adds scaled [other] vector in-place: `y <- y + alpha * x`.
  void addScaled(Vector<T> other, T alpha) {
    if (length != other.length) {
      throw ArgumentError(
        'Vector lengths must match: $length vs ${other.length}',
      );
    }
    if (T == double &&
        alpha is num &&
        tensor.strides[0] > 0 &&
        other.tensor.strides[0] > 0 &&
        tensor.data is Float64List &&
        other.tensor.data is Float64List) {
      final success = Blas.daxpy(
        n: length,
        alpha: alpha.toDouble(),
        x: other.tensor.data as Float64List,
        xOffset: other.tensor.offset,
        incX: other.tensor.strides[0],
        y: tensor.data as Float64List,
        yOffset: tensor.offset,
        incY: tensor.strides[0],
      );
      if (success) return;
    } else if (T == double &&
        alpha is num &&
        tensor.strides[0] > 0 &&
        other.tensor.strides[0] > 0 &&
        tensor.data is Float32List &&
        other.tensor.data is Float32List) {
      final success = Blas.saxpy(
        n: length,
        alpha: alpha.toDouble(),
        x: other.tensor.data as Float32List,
        xOffset: other.tensor.offset,
        incX: other.tensor.strides[0],
        y: tensor.data as Float32List,
        yOffset: tensor.offset,
        incY: tensor.strides[0],
      );
      if (success) return;
    }
    final field = type.field;
    for (var i = 0; i < length; i++) {
      setUnchecked(
        i,
        field.add(getUnchecked(i), field.mul(alpha, other.getUnchecked(i))),
      );
    }
  }

  /// Scales every element in-place by [scalar]: `x <- alpha * x`.
  void scaleInPlace(T scalar) {
    if (T == double &&
        scalar is num &&
        tensor.strides[0] > 0 &&
        tensor.data is Float64List) {
      final success = Blas.dscal(
        n: length,
        alpha: scalar.toDouble(),
        x: tensor.data as Float64List,
        xOffset: tensor.offset,
        incX: tensor.strides[0],
      );
      if (success) return;
    } else if (T == double &&
        scalar is num &&
        tensor.strides[0] > 0 &&
        tensor.data is Float32List) {
      final success = Blas.sscal(
        n: length,
        alpha: scalar.toDouble(),
        x: tensor.data as Float32List,
        xOffset: tensor.offset,
        incX: tensor.strides[0],
      );
      if (success) return;
    }
    final field = type.field;
    for (var i = 0; i < length; i++) {
      setUnchecked(i, field.mul(getUnchecked(i), scalar));
    }
  }

  /// Returns the unit vector in the same direction.
  ///
  /// Throws a [StateError] if this is the zero vector. Handles subnormal and
  /// large finite vectors without reciprocal overflow.
  Vector<T> normalized() {
    final normVal = norm();
    if (normVal == 0.0) throw StateError('Cannot normalize zero vector');
    final field = type.field;
    if (normVal.isInfinite) {
      var maxAbs = 0.0;
      for (var i = 0; i < length; i++) {
        final a = field.norm(getUnchecked(i));
        if (a.isNaN || a.isInfinite) {
          maxAbs = double.nan;
          break;
        }
        if (a > maxAbs) maxAbs = a;
      }
      if (maxAbs.isFinite && maxAbs > 0.0) {
        final scaleT = field.scale(field.multiplicativeIdentity, maxAbs);
        final scaled = Vector(
          tensor.unaryOperation((val) => field.div(val, scaleT), type: type),
        );
        return scaled.normalized();
      }
    }
    final normT = field.scale(field.multiplicativeIdentity, normVal);
    return Vector(
      tensor.unaryOperation((val) => field.div(val, normT), type: type),
    );
  }

  /// Converts this vector into a matrix (as column `N x 1` or row `1 x N`).
  Matrix<T> toMatrix({bool asColumn = true}) {
    final shape = asColumn ? [length, 1] : [1, length];
    return Matrix(tensor.reshape(shape));
  }

  /// Slices a subvector from [start] to [end].
  Vector<T> subVector(int start, [int? end]) {
    final actualEnd = end ?? length;
    final slicedLayout = tensor.layout.getRange(
      axis: 0,
      start: start,
      end: actualEnd,
    );
    return Vector(
      Tensor.internal(type: type, layout: slicedLayout, data: tensor.data),
    );
  }

  /// Creates a deep contiguous copy of this vector.
  Vector<T> copy({Vector<T>? target}) {
    if (target != null) {
      tensor.copy(target: target.tensor);
      return target;
    }
    return Vector(tensor.copy());
  }

  /// Sum of all elements in this vector.
  T get sum {
    final field = type.field;
    var acc = field.additiveIdentity;
    for (var i = 0; i < length; i++) {
      acc = field.add(acc, getUnchecked(i));
    }
    return acc;
  }

  /// Computes the cumulative sum (prefix sum) along this vector.
  ///
  /// Each element at index `i` in the resulting vector is the sum of all
  /// elements from index `0` to `i`.
  ///
  /// If [target] is provided, writes the result into [target] (which may be
  /// `this` for in-place computation) and returns it.
  ///
  /// ```dart
  /// final v = Vector<int>.fromList([1, 2, 3, 4]);
  /// final result = v.cumulativeSum();
  /// print(result); // Vector([1, 3, 6, 10])
  /// ```
  Vector<T> cumulativeSum({Vector<T>? target}) {
    final field = type.field;
    return _scan(field.additiveIdentity, field.add, target: target);
  }

  /// Computes the cumulative product (prefix product) along this vector.
  ///
  /// Each element at index `i` in the resulting vector is the product of all
  /// elements from index `0` to `i`.
  ///
  /// If [target] is provided, writes the result into [target] (which may be
  /// `this` for in-place computation) and returns it.
  ///
  /// ```dart
  /// final v = Vector<int>.fromList([1, 2, 3, 4]);
  /// final result = v.cumulativeProduct();
  /// print(result); // Vector([1, 2, 6, 24])
  /// ```
  Vector<T> cumulativeProduct({Vector<T>? target}) {
    final field = type.field;
    return _scan(field.multiplicativeIdentity, field.mul, target: target);
  }

  /// Returns a flat list of elements.
  List<T> toList() => tensor.toFlatList();

  /// Returns whether this vector is element-wise close to [other] within
  /// absolute tolerance [epsilon].
  bool isClose(Vector<Object?> other, {double epsilon = 1e-9}) =>
      tensor.isClose(other.tensor, epsilon: epsilon);

  @override
  String toString() => 'Vector(${toList()})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Vector && other.tensor == tensor;

  @override
  int get hashCode => tensor.hashCode;

  Vector<T> _scan(
    T initial,
    T Function(T acc, T value) combine, {
    Vector<T>? target,
  }) {
    if (target != null && target.length != length) {
      throw ArgumentError(
        'Target vector length must match: $length vs ${target.length}',
      );
    }
    final result =
        target ?? Vector<T>.filled(length, type.defaultValue, type: type);
    if (length == 0) return result;
    final Vector<T> effectiveSource;
    if (target != null &&
        (target.tensor.sharesMemoryWith(tensor) &&
            (!identical(this, target) ||
                tensor.strides[0] <= 0 ||
                target.tensor.strides[0] <= 0))) {
      effectiveSource = copy();
    } else {
      effectiveSource = this;
    }
    final srcTensor = effectiveSource.tensor;
    final dstTensor = result.tensor;
    if (srcTensor.isContiguous && dstTensor.isContiguous) {
      final src = srcTensor.data;
      final dst = dstTensor.data;
      final srcOffset = srcTensor.offset;
      final dstOffset = dstTensor.offset;
      var acc = initial;
      for (var i = 0; i < length; i++) {
        acc = combine(acc, src[srcOffset + i]);
        dst[dstOffset + i] = acc;
      }
      return result;
    }
    var acc = initial;
    for (var i = 0; i < length; i++) {
      acc = combine(acc, effectiveSource.getUnchecked(i));
      result.setUnchecked(i, acc);
    }
    return result;
  }

  double _distanceToFloat(
    List<double> d1,
    int o1,
    List<double> d2,
    int o2,
    num pNorm,
  ) {
    if (pNorm == double.infinity) {
      var maxVal = 0.0;
      for (var i = 0; i < length; i++) {
        final val = (d1[o1 + i] - d2[o2 + i]).abs();
        if (val.isNaN) return double.nan;
        if (val > maxVal) maxVal = val;
      }
      return maxVal;
    }
    if (pNorm == 1) {
      var sum = 0.0;
      for (var i = 0; i < length; i++) {
        sum += (d1[o1 + i] - d2[o2 + i]).abs();
      }
      return sum;
    }
    if (pNorm == 2) {
      final acc = ScaledNormAccumulator();
      for (var i = 0; i < length; i++) {
        acc.add(d1[o1 + i] - d2[o2 + i]);
      }
      return acc.norm;
    }
    var maxAbs = 0.0;
    for (var i = 0; i < length; i++) {
      final val = (d1[o1 + i] - d2[o2 + i]).abs();
      if (val.isNaN) return double.nan;
      if (val > maxAbs) maxAbs = val;
    }
    if (maxAbs == 0.0 || maxAbs.isInfinite) return maxAbs;
    var sumP = 0.0;
    for (var i = 0; i < length; i++) {
      sumP += math.pow((d1[o1 + i] - d2[o2 + i]).abs() / maxAbs, pNorm);
    }
    return maxAbs * math.pow(sumP, 1.0 / pNorm).toDouble();
  }
}

final _whitespacePattern = RegExp(r'\s+');
