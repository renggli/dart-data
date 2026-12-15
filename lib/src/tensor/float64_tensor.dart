import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../acceleration/blas/blas.dart';
import '../acceleration/utils/norm_accumulator.dart';
import '../acceleration/vforce/vforce.dart';
import '../type/data_type.dart';
import 'layout.dart';
import 'operations/matmul.dart';
import 'operations/operation.dart';
import 'operations/reduction.dart';
import 'tensor.dart';

/// Zero-cost extension type wrapping [Tensor] with direct [Float64List] buffer
/// access.
///
/// Conceptually, this is an N-dimensional grid of decimal numbers optimized
/// for speed and direct memory access.
///
/// Formally, this provides an unboxed multi-dimensional array over
/// `R^(d_0 × ... × d_{k-1})` backed by flat IEEE-754 double-precision buffers
/// with strided index layouts.
///
/// ```dart
/// final t = Float64Tensor.filled(0.0, shape: [2, 3]);
/// print(t.rank); // 2
/// ```
extension type Float64Tensor._(Tensor<double> _tensor)
    implements Tensor<double> {
  /// Constructs a [Float64Tensor] wrapping [tensor], normalizing `tensor.type`
  /// to [DataType.float64].
  ///
  /// Throws an [ArgumentError] if `tensor.data` is not a [Float64List].
  factory(Tensor<double> tensor) {
    if (tensor.data is! Float64List) {
      throw ArgumentError.value(
        tensor,
        'tensor',
        'Float64Tensor requires underlying data to be Float64List, got ${tensor.data.runtimeType}',
      );
    }
    final normalized = tensor.type == DataType.float64
        ? tensor
        : Tensor.internal(
            type: DataType.float64,
            layout: tensor.layout,
            data: tensor.data,
          );
    return Float64Tensor._(normalized);
  }

  /// Constructs a [Float64Tensor] from any [Tensor<double>], copying elements
  /// to a [Float64List] if not already backed by one and normalizing
  /// [Tensor.type] to [DataType.float64].
  factory fromDoubleTensor(Tensor<double> tensor) {
    if (tensor.data is Float64List) {
      return Float64Tensor(tensor);
    }
    final len = tensor.length;
    final copy = Float64List(len);
    if (tensor.isContiguous) {
      final data = tensor.data;
      final off = tensor.offset;
      for (var i = 0; i < len; i++) {
        copy[i] = data[off + i];
      }
    } else {
      var i = 0;
      for (final val in tensor.values) {
        copy[i++] = val;
      }
    }
    return Float64Tensor._(
      Tensor.internal(
        type: DataType.float64,
        layout: Layout(shape: tensor.shape),
        data: copy,
      ),
    );
  }

  /// Constructs a [Float64Tensor] filled with [value].
  factory filled(double value, {List<int>? shape}) => Float64Tensor._(
    Tensor<double>.filled(value, shape: shape, type: DataType.float64),
  );

  /// Constructs a [Float64Tensor] using [generator] for each coordinate key.
  factory generate(
    double Function(List<int> key) generator, {
    required List<int> shape,
  }) => Float64Tensor._(
    Tensor<double>.generate(generator, shape: shape, type: DataType.float64),
  );

  /// Constructs a [Float64Tensor] from an [iterable].
  factory fromIterable(Iterable<double> iterable, {List<int>? shape}) =>
      Float64Tensor._(
        Tensor<double>.fromIterable(
          iterable,
          shape: shape,
          type: DataType.float64,
        ),
      );

  /// Constructs a [Float64Tensor] from nested Dart iterables or scalar objects.
  factory fromObject(Object? object) => Float64Tensor._(
    Tensor<double>.fromObject(object, type: DataType.float64),
  );

  /// Constructs a [Float64Tensor] of [shape] filled with zeros (`0.0`).
  factory zeros(List<int> shape) =>
      Float64Tensor._(Tensor<double>.zeros(shape, type: DataType.float64));

  /// Constructs a [Float64Tensor] of [shape] filled with ones (`1.0`).
  factory ones(List<int> shape) =>
      Float64Tensor._(Tensor<double>.ones(shape, type: DataType.float64));

  /// Constructs a 2D identity [Float64Tensor] of shape `[rows, cols ?? rows]`
  /// with ones on diagonal [offset] and zeros elsewhere.
  factory identity(int rows, {int? cols, int offset = 0}) => Float64Tensor._(
    Tensor<double>.identity(
      rows,
      cols: cols,
      offset: offset,
      type: DataType.float64,
    ),
  );

  /// Constructs a 1D [Float64Tensor] over `[start, stop)` stepping by [step].
  static Float64Tensor range(double start, double stop, {double step = 1.0}) =>
      Float64Tensor._(
        Tensor.range(start, stop, step: step, type: DataType.float64),
      );

  /// Constructs a 1D [Float64Tensor] of [count] linearly spaced values across
  /// `[start, stop]`.
  static Float64Tensor linearSpaced(
    double start,
    double stop, {
    int count = 50,
    bool endpoint = true,
  }) => Float64Tensor._(
    Tensor.linearSpaced(
      start,
      stop,
      count: count,
      endpoint: endpoint,
      type: DataType.float64,
    ),
  );

  /// Selects elements from [onTrue] where [condition] is `true`, and from
  /// [onFalse] otherwise, broadcasting all three operands.
  static Float64Tensor select(
    Tensor<bool> condition,
    Tensor<double> onTrue,
    Tensor<double> onFalse,
  ) =>
      Float64Tensor.fromDoubleTensor(Tensor.select(condition, onTrue, onFalse));

  /// Direct zero-copy access to the underlying [Float64List] buffer.
  Float64List get asTypedList => _tensor.data as Float64List;

  /// Fast element access for 1D tensors.
  @pragma('vm:prefer-inline')
  @redeclare
  double get1D(int index) => asTypedList[offset + index * strides[0]];

  /// Fast element mutation for 1D tensors.
  @pragma('vm:prefer-inline')
  @redeclare
  void set1D(int index, double value) =>
      asTypedList[offset + index * strides[0]] = value;

  /// Fast element access for 2D tensors.
  @pragma('vm:prefer-inline')
  @redeclare
  double get2D(int row, int col) =>
      asTypedList[offset + row * strides[0] + col * strides[1]];

  /// Fast element mutation for 2D tensors.
  @pragma('vm:prefer-inline')
  @redeclare
  void set2D(int row, int col, double value) =>
      asTypedList[offset + row * strides[0] + col * strides[1]] = value;

  /// Slices the first axis at [index] as [Float64Tensor].
  @redeclare
  Float64Tensor operator [](int index) => Float64Tensor._(_tensor[index]);

  /// Returns a reshaped view as [Float64Tensor].
  @redeclare
  Float64Tensor reshape(List<int> newShape) =>
      Float64Tensor._(_tensor.reshape(newShape));

  /// Returns a transposed view as [Float64Tensor].
  @redeclare
  Float64Tensor transpose({List<int>? axes}) =>
      Float64Tensor._(_tensor.transpose(axes: axes));

  /// Returns a view swapping [axis1] and [axis2] as [Float64Tensor].
  @redeclare
  Float64Tensor swapAxes(int axis1, int axis2) =>
      Float64Tensor._(_tensor.swapAxes(axis1, axis2));

  /// Returns a squeezed view as [Float64Tensor].
  @redeclare
  Float64Tensor squeeze({int? axis}) =>
      Float64Tensor._(_tensor.squeeze(axis: axis));

  /// Returns an unsqueezed view as [Float64Tensor].
  @redeclare
  Float64Tensor unsqueeze(int axis) => Float64Tensor._(_tensor.unsqueeze(axis));

  /// Returns a flipped view along [axis] as [Float64Tensor].
  @redeclare
  Float64Tensor flip({int axis = 0}) =>
      Float64Tensor._(_tensor.flip(axis: axis));

  /// Slices a range along [axis] as [Float64Tensor].
  @redeclare
  Float64Tensor getRange({
    required int axis,
    int? start,
    int? end,
    int step = 1,
  }) => Float64Tensor._(
    _tensor.getRange(axis: axis, start: start, end: end, step: step),
  );

  /// Returns a zero-copy strided multi-axis slice as [Float64Tensor].
  @redeclare
  Float64Tensor slice(List<Slice> slices) =>
      Float64Tensor._(_tensor.slice(slices));

  /// Creates a contiguous deep copy of this tensor as [Float64Tensor].
  @redeclare
  Float64Tensor copy({Float64Tensor? target}) {
    if (target != null) {
      _tensor.copy(target: target._tensor);
      return target;
    }
    return Float64Tensor._(_tensor.copy());
  }

  /// Inlined contiguous element-wise addition.
  Float64Tensor operator +(Tensor<double> other) =>
      _binaryOp(other, 0, (a, b) => a + b);

  /// Inlined contiguous element-wise subtraction.
  Float64Tensor operator -(Tensor<double> other) =>
      _binaryOp(other, 1, (a, b) => a - b);

  /// Inlined contiguous element-wise multiplication.
  Float64Tensor operator *(Tensor<double> other) =>
      _binaryOp(other, 2, (a, b) => a * b);

  /// Inlined contiguous element-wise division.
  Float64Tensor operator /(Tensor<double> other) =>
      _binaryOp(other, 3, (a, b) => a / b);

  /// Inlined unary negation.
  Float64Tensor operator -() {
    if (isContiguous) {
      final a = asTypedList;
      final out = Float64List(length);
      final aOff = offset;
      for (var i = 0; i < length; i++) {
        out[i] = -a[aOff + i];
      }
      return Float64Tensor._(
        Tensor.internal(
          type: DataType.float64,
          layout: Layout(shape: shape),
          data: out,
        ),
      );
    }
    return Float64Tensor._(-_tensor);
  }

  /// Scales all elements by [scalar].
  Float64Tensor scale(double scalar) {
    if (isContiguous) {
      final a = asTypedList;
      final out = Float64List(length);
      final aOff = offset;
      for (var i = 0; i < length; i++) {
        out[i] = a[aOff + i] * scalar;
      }
      return Float64Tensor._(
        Tensor.internal(
          type: DataType.float64,
          layout: Layout(shape: shape),
          data: out,
        ),
      );
    }
    return Float64Tensor._(_tensor.unaryOperation((val) => val * scalar));
  }

  /// Unboxed matrix multiplication with [other], dispatching contiguous and
  /// transposed slices through BLAS `dgemm`.
  Float64Tensor matrixMultiply(Tensor<double> other, {Float64Tensor? target}) =>
      Float64Tensor._(_tensor.matrixMultiply(other, target: target?._tensor));

  /// Computes the sum of all elements as an unboxed `double` (`0.0` when
  /// empty), using [Vforce.sum] on contiguous buffers.
  double sumAll() {
    if (length == 0) return 0.0;
    if (isContiguous) return Vforce.sum(x: _contiguousView());
    var acc = 0.0;
    for (final v in values) {
      acc += v;
    }
    return acc;
  }

  /// Computes the arithmetic mean of all elements as an unboxed `double`,
  /// using [Vforce.mean] on contiguous buffers and overflow-safe Welford
  /// fallback on strided buffers.
  double meanAll() {
    if (length == 0) throw StateError('Cannot compute mean of empty tensor');
    if (isContiguous) return Vforce.mean(x: _contiguousView());
    return _safeMean(values, length);
  }

  /// Computes the minimum element as an unboxed `double`, propagating `NaN`.
  double minAll() {
    if (length == 0) throw StateError('Cannot compute min of empty tensor');
    if (isContiguous) {
      final a = asTypedList;
      final off = offset;
      var best = a[off];
      if (best.isNaN) return best;
      for (var i = 1; i < length; i++) {
        final v = a[off + i];
        if (v.isNaN) return v;
        if (v < best) best = v;
      }
      return best;
    }
    final it = values.iterator..moveNext();
    var best = it.current;
    if (best.isNaN) return best;
    while (it.moveNext()) {
      final v = it.current;
      if (v.isNaN) return v;
      if (v < best) best = v;
    }
    return best;
  }

  /// Computes the maximum element as an unboxed `double`, propagating `NaN`.
  double maxAll() {
    if (length == 0) throw StateError('Cannot compute max of empty tensor');
    if (isContiguous) {
      final a = asTypedList;
      final off = offset;
      var best = a[off];
      if (best.isNaN) return best;
      for (var i = 1; i < length; i++) {
        final v = a[off + i];
        if (v.isNaN) return v;
        if (v > best) best = v;
      }
      return best;
    }
    final it = values.iterator..moveNext();
    var best = it.current;
    if (best.isNaN) return best;
    while (it.moveNext()) {
      final v = it.current;
      if (v.isNaN) return v;
      if (v > best) best = v;
    }
    return best;
  }

  /// Computes the sample (default) or population variance over all elements as
  /// an unboxed `double`.
  double varianceAll({bool population = false}) {
    final denom = population ? length : length - 1;
    if (denom <= 0) throw StateError('Degrees of freedom <= 0');
    if (isContiguous) {
      final view = _contiguousView();
      return Vforce.variance(x: view, population: population);
    }
    final meanVal = _safeMean(values, length);
    var sumSq = 0.0;
    for (final v in values) {
      final d = v - meanVal;
      sumSq += d * d;
    }
    return sumSq / denom;
  }

  /// Computes the sample (default) or population standard deviation over all
  /// elements as an unboxed `double` with overflow/underflow safety.
  double standardDeviationAll({bool population = false}) {
    final v = varianceAll(population: population);
    if (v.isFinite && v > 0.0) return math.sqrt(v);
    final meanVal = _safeMean(values, length);
    if (!meanVal.isFinite) return double.nan;
    final acc = ScaledNormAccumulator();
    for (final val in values) {
      acc.addAbs((val - meanVal).abs());
    }
    final denom = population ? length : length - 1;
    return acc.norm / math.sqrt(denom);
  }

  /// Computes the `L_p` norm of this tensor, dispatching `pNorm == 2` to
  /// [Blas.dnrm2] on contiguous buffers.
  double norm({num pNorm = 2}) {
    if (isContiguous && pNorm == 2 && length > 0) {
      return Blas.dnrm2(n: length, x: asTypedList, xOffset: offset, incX: 1);
    }
    return _tensor.norm(pNorm: pNorm);
  }

  /// Computes the sum of elements along [axis], or globally if `null`.
  Float64Tensor sum({
    int? axis,
    bool keepDims = false,
    Float64Tensor? target,
  }) => Float64Tensor._(
    _tensor.sum(axis: axis, keepDims: keepDims, target: target?._tensor),
  );

  /// Computes the product of elements along [axis], or globally if `null`.
  Float64Tensor product({
    int? axis,
    bool keepDims = false,
    Float64Tensor? target,
  }) => Float64Tensor._(
    _tensor.product(axis: axis, keepDims: keepDims, target: target?._tensor),
  );

  /// Computes the arithmetic mean along [axis], or globally if `null`.
  Float64Tensor mean({
    int? axis,
    bool keepDims = false,
    Float64Tensor? target,
  }) => Float64Tensor._(
    _tensor.mean(axis: axis, keepDims: keepDims, target: target?._tensor),
  );

  /// Computes the minimum value along [axis], or globally if `null`.
  Float64Tensor min({
    int? axis,
    bool keepDims = false,
    Float64Tensor? target,
  }) => Float64Tensor._(
    _tensor.min(axis: axis, keepDims: keepDims, target: target?._tensor),
  );

  /// Computes the maximum value along [axis], or globally if `null`.
  Float64Tensor max({
    int? axis,
    bool keepDims = false,
    Float64Tensor? target,
  }) => Float64Tensor._(
    _tensor.max(axis: axis, keepDims: keepDims, target: target?._tensor),
  );

  /// Computes the variance along [axis], or globally if `null`.
  Float64Tensor variance({
    int? axis,
    bool keepDims = false,
    bool population = false,
    Float64Tensor? target,
  }) => Float64Tensor._(
    _tensor.variance(
      axis: axis,
      keepDims: keepDims,
      population: population,
      target: target?._tensor,
    ),
  );

  /// Computes the standard deviation along [axis], or globally if `null`.
  Float64Tensor standardDeviation({
    int? axis,
    bool keepDims = false,
    bool population = false,
    Float64Tensor? target,
  }) => Float64Tensor._(
    _tensor.standardDeviation(
      axis: axis,
      keepDims: keepDims,
      population: population,
      target: target?._tensor,
    ),
  );

  /// Computes the cumulative sum along [axis], or flattened if `null`.
  Float64Tensor cumulativeSum({int? axis, Float64Tensor? target}) =>
      Float64Tensor._(
        _tensor.cumulativeSum(axis: axis, target: target?._tensor),
      );

  /// Computes the cumulative product along [axis], or flattened if `null`.
  Float64Tensor cumulativeProduct({int? axis, Float64Tensor? target}) =>
      Float64Tensor._(
        _tensor.cumulativeProduct(axis: axis, target: target?._tensor),
      );

  /// Unboxed element-wise absolute value.
  Float64Tensor abs() {
    if (isContiguous) {
      final a = asTypedList;
      final n = length;
      final out = Float64List(n);
      final off = offset;
      for (var i = 0; i < n; i++) {
        out[i] = a[off + i].abs();
      }
      return _wrapBuffer(out);
    }
    return Float64Tensor._(_tensor.abs());
  }

  /// Unboxed element-wise square root via [Vforce.vsqrt].
  Float64Tensor sqrt() => _vforceUnary(Vforce.vsqrt, _tensor.sqrt);

  /// Unboxed element-wise exponential via [Vforce.vexp].
  Float64Tensor exp() => _vforceUnary(Vforce.vexp, _tensor.exp);

  /// Unboxed element-wise natural logarithm via [Vforce.vlog].
  Float64Tensor log() => _vforceUnary(Vforce.vlog, _tensor.log);

  /// Unboxed element-wise sine via [Vforce.vsin].
  Float64Tensor sin() => _vforceUnary(Vforce.vsin, _tensor.sin);

  /// Unboxed element-wise cosine via [Vforce.vcos].
  Float64Tensor cos() => _vforceUnary(Vforce.vcos, _tensor.cos);

  /// Unboxed element-wise tangent.
  Float64Tensor tan() => _mapContiguous(math.tan, _tensor.tan);

  /// Unboxed element-wise power raising each element to [exponent].
  Float64Tensor pow(double exponent) {
    if (isContiguous) {
      if (exponent == 2.0) {
        final a = asTypedList;
        final out = Float64List(length);
        final off = offset;
        for (var i = 0; i < length; i++) {
          final x = a[off + i];
          out[i] = x * x;
        }
        return _wrapBuffer(out);
      }
      final expBuf = Float64List(length)..fillRange(0, length, exponent);
      return _wrapBuffer(
        Vforce.vpow(base: _contiguousView(), exponent: expBuf),
      );
    }
    return Float64Tensor._(_tensor.pow(exponent));
  }

  /// Unboxed element-wise power with tensor [exponent], supporting
  /// broadcasting.
  Float64Tensor powTensor(Tensor<double> exponent) {
    if (isContiguous &&
        exponent.isContiguous &&
        exponent.data is Float64List &&
        areShapesEqual(shape, exponent.shape)) {
      final expList = exponent.data as Float64List;
      final expView = (exponent.offset == 0 && length == expList.length)
          ? expList
          : Float64List.sublistView(
              expList,
              exponent.offset,
              exponent.offset + length,
            );
      return _wrapBuffer(
        Vforce.vpow(base: _contiguousView(), exponent: expView),
      );
    }
    return Float64Tensor._(_tensor.powTensor(exponent));
  }

  /// Clamps every element into `[lowerLimit, upperLimit]`, preserving `NaN`.
  Float64Tensor clamp(double lowerLimit, double upperLimit) {
    if (lowerLimit.isNaN || upperLimit.isNaN || lowerLimit > upperLimit) {
      throw ArgumentError(
        'Invalid clamp bounds: lowerLimit ($lowerLimit) must be <= upperLimit ($upperLimit)',
      );
    }
    if (isContiguous) {
      final a = asTypedList;
      final n = length;
      final out = Float64List(n);
      final off = offset;
      for (var i = 0; i < n; i++) {
        final v = a[off + i];
        out[i] = v < lowerLimit
            ? lowerLimit
            : (v > upperLimit ? upperLimit : v);
      }
      return _wrapBuffer(out);
    }
    return Float64Tensor._(_tensor.clamp(lowerLimit, upperLimit));
  }

  /// Unboxed element-wise floor.
  Float64Tensor floor() {
    if (isContiguous) {
      final a = asTypedList;
      final n = length;
      final out = Float64List(n);
      final off = offset;
      for (var i = 0; i < n; i++) {
        out[i] = a[off + i].floorToDouble();
      }
      return _wrapBuffer(out);
    }
    return Float64Tensor._(_tensor.floor());
  }

  /// Unboxed element-wise ceiling.
  Float64Tensor ceil() {
    if (isContiguous) {
      final a = asTypedList;
      final n = length;
      final out = Float64List(n);
      final off = offset;
      for (var i = 0; i < n; i++) {
        out[i] = a[off + i].ceilToDouble();
      }
      return _wrapBuffer(out);
    }
    return Float64Tensor._(_tensor.ceil());
  }

  /// Unboxed element-wise rounding.
  Float64Tensor round() {
    if (isContiguous) {
      final a = asTypedList;
      final n = length;
      final out = Float64List(n);
      final off = offset;
      for (var i = 0; i < n; i++) {
        out[i] = a[off + i].roundToDouble();
      }
      return _wrapBuffer(out);
    }
    return Float64Tensor._(_tensor.round());
  }

  Float64List _contiguousView() {
    final raw = asTypedList;
    return (offset == 0 && length == raw.length)
        ? raw
        : Float64List.sublistView(raw, offset, offset + length);
  }

  Float64Tensor _wrapBuffer(Float64List buffer) => Float64Tensor._(
    Tensor<double>.internal(
      type: DataType.float64,
      layout: Layout(shape: shape),
      data: buffer,
    ),
  );

  Float64Tensor _vforceUnary(
    Float64List Function({required Float64List input, Float64List? output}) op,
    Tensor<double> Function() fallback,
  ) {
    if (isContiguous) {
      return _wrapBuffer(op(input: _contiguousView()));
    }
    return Float64Tensor._(fallback());
  }

  Float64Tensor _mapContiguous(
    double Function(double value) op,
    Tensor<double> Function() fallback,
  ) {
    if (isContiguous) {
      final a = asTypedList;
      final out = Float64List(length);
      final off = offset;
      for (var i = 0; i < length; i++) {
        out[i] = op(a[off + i]);
      }
      return _wrapBuffer(out);
    }
    return Float64Tensor._(fallback());
  }

  static double _safeMean(Iterable<double> items, int count) {
    var sum = 0.0;
    for (final v in items) {
      sum += v;
    }
    final avg = sum / count;
    if (avg.isFinite) return avg;
    for (final v in items) {
      if (!v.isFinite) return avg;
    }
    var welford = 0.0;
    var i = 0;
    for (final v in items) {
      welford += (v - welford) / (++i);
    }
    return welford;
  }

  Float64Tensor _binaryOp(
    Tensor<double> other,
    int op,
    Tensor<double> Function(Tensor<double> a, Tensor<double> b) fallback,
  ) {
    if (isContiguous &&
        other.isContiguous &&
        areShapesEqual(shape, other.shape)) {
      final a = asTypedList;
      final bRaw = other.data;
      final n = length;
      final out = Float64List(n);
      final aOff = offset;
      final bOff = other.offset;
      if (bRaw is Float64List) {
        switch (op) {
          case 0:
            for (var i = 0; i < n; i++) {
              out[i] = a[aOff + i] + bRaw[bOff + i];
            }
          case 1:
            for (var i = 0; i < n; i++) {
              out[i] = a[aOff + i] - bRaw[bOff + i];
            }
          case 2:
            for (var i = 0; i < n; i++) {
              out[i] = a[aOff + i] * bRaw[bOff + i];
            }
          case 3:
            for (var i = 0; i < n; i++) {
              out[i] = a[aOff + i] / bRaw[bOff + i];
            }
        }
      } else {
        switch (op) {
          case 0:
            for (var i = 0; i < n; i++) {
              out[i] = a[aOff + i] + bRaw[bOff + i];
            }
          case 1:
            for (var i = 0; i < n; i++) {
              out[i] = a[aOff + i] - bRaw[bOff + i];
            }
          case 2:
            for (var i = 0; i < n; i++) {
              out[i] = a[aOff + i] * bRaw[bOff + i];
            }
          case 3:
            for (var i = 0; i < n; i++) {
              out[i] = a[aOff + i] / bRaw[bOff + i];
            }
        }
      }
      return Float64Tensor._(
        Tensor.internal(
          type: DataType.float64,
          layout: Layout(shape: shape),
          data: out,
        ),
      );
    }
    return Float64Tensor._(fallback(_tensor, other));
  }
}
