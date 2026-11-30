import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../acceleration/vforce/vforce.dart';
import '../../type/data_type.dart';
import '../../type/utils/memory.dart';
import '../layout.dart';
import '../tensor.dart';

/// Element-wise unary and binary operations, mapping, and broadcasting on
/// tensors.
extension OperationTensorExtension<T> on Tensor<T> {
  /// Element-wise unary operation evaluated into [target] or a new tensor.
  ///
  /// If [target] is provided, its layout shape must match [shape], otherwise an
  /// [ArgumentError] is thrown.
  Tensor<R> unaryOperation<R>(
    R Function(T value) function, {
    DataType<R>? type,
    Tensor<R>? target,
  }) {
    final resultType =
        type ??
        target?.type ??
        (R == T ? this.type as DataType<R> : DataType.fromType<R>());
    if (target == null) {
      final len = layout.length;
      final resultData = resultType.newList(len);
      if (layout.isContiguous) {
        final offset = layout.offset;
        final srcData = data;
        for (var i = 0; i < len; i++) {
          resultData[i] = function(srcData[offset + i]);
        }
      } else {
        var i = 0;
        for (final idx in layout.indices) {
          resultData[i++] = function(data[idx]);
        }
      }
      return Tensor<R>.internal(
        type: resultType,
        layout: Layout(shape: layout.shape),
        data: resultData,
      );
    } else {
      if (!areShapesEqual(target.layout.shape, layout.shape)) {
        throw ArgumentError(
          'Target shape ${target.layout.shape} does not match shape ${layout.shape}',
        );
      }
      final len = layout.length;
      final targetData = target.data;
      final hasHazard = _hasMemoryHazard(
        targetData,
        target.layout,
        data,
        layout,
      );

      if (hasHazard) {
        final temp = unaryOperation<R>(function, type: resultType);
        final targetIter = target.layout.indices.iterator;
        final tempIter = temp.layout.indices.iterator;
        while (targetIter.moveNext() && tempIter.moveNext()) {
          targetData[targetIter.current] = temp.data[tempIter.current];
        }
        return target;
      }

      if (layout.isContiguous && target.layout.isContiguous) {
        final sOffset = layout.offset;
        final tOffset = target.layout.offset;
        final srcData = data;
        for (var i = 0; i < len; i++) {
          targetData[tOffset + i] = function(srcData[sOffset + i]);
        }
      } else {
        final sIter = layout.indices.iterator;
        final tIter = target.layout.indices.iterator;
        while (sIter.moveNext() && tIter.moveNext()) {
          targetData[tIter.current] = function(data[sIter.current]);
        }
      }
      return target;
    }
  }

  /// Element-wise binary operation evaluated into [target] or a new tensor.
  ///
  /// If [target] is provided, its layout shape must match the broadcasted
  /// output shape, otherwise an [ArgumentError] is thrown.
  Tensor<R> binaryOperation<O, R>(
    Tensor<O> other,
    R Function(T a, O b) function, {
    DataType<R>? type,
    Tensor<R>? target,
  }) {
    final thisData = data;
    final otherData = other.data;

    final isTargetMatching =
        target == null ||
        (target.layout.isContiguous &&
            areShapesEqual(target.layout.shape, layout.shape));

    // Fast contiguous path without broadcasting
    if (layout.isContiguous &&
        other.layout.isContiguous &&
        areShapesEqual(layout.shape, other.layout.shape) &&
        isTargetMatching) {
      final len = layout.length;
      if (target == null) {
        final resultType = _resolveBinaryResultType<T, O, R>(
          this.type,
          other.type,
          type,
        );
        final resultData = resultType.newList(len);
        final s1 = layout.offset, s2 = other.layout.offset;
        for (var i = 0; i < len; i++) {
          resultData[i] = function(thisData[s1 + i], otherData[s2 + i]);
        }
        return Tensor<R>.internal(
          type: resultType,
          layout: Layout(shape: layout.shape),
          data: resultData,
        );
      } else if (target.layout.isContiguous &&
          !_hasMemoryHazard(target.data, target.layout, thisData, layout) &&
          !_hasMemoryHazard(
            target.data,
            target.layout,
            otherData,
            other.layout,
          )) {
        final targetData = target.data;
        final s1 = layout.offset,
            s2 = other.layout.offset,
            t = target.layout.offset;
        for (var i = 0; i < len; i++) {
          targetData[t + i] = function(thisData[s1 + i], otherData[s2 + i]);
        }
        return target;
      }
    }

    final (self: thisLayout, other: otherLayout) = layout.broadcast(
      other.layout,
    );

    if (target == null) {
      final resultType = _resolveBinaryResultType<T, O, R>(
        this.type,
        other.type,
        type,
      );
      final resultData = resultType.newList(thisLayout.length);
      final thisIter = thisLayout.indices.iterator;
      final otherIter = otherLayout.indices.iterator;
      for (
        var i = 0;
        i < thisLayout.length && thisIter.moveNext() && otherIter.moveNext();
        i++
      ) {
        resultData[i] = function(
          thisData[thisIter.current],
          otherData[otherIter.current],
        );
      }
      return Tensor<R>.internal(
        type: resultType,
        layout: Layout(shape: thisLayout.shape),
        data: resultData,
      );
    } else {
      final expectedShape = thisLayout.shape;
      if (!areShapesEqual(target.layout.shape, expectedShape)) {
        throw ArgumentError(
          'Target shape ${target.layout.shape} does not match broadcasted shape $expectedShape',
        );
      }

      final hasHazard =
          _hasMemoryHazard(target.data, target.layout, data, thisLayout) ||
          _hasMemoryHazard(target.data, target.layout, other.data, otherLayout);

      if (hasHazard) {
        final temp = binaryOperation<O, R>(
          other,
          function,
          type: type ?? target.type,
        );
        final targetData = target.data;
        final targetIter = target.layout.indices.iterator;
        final tempIter = temp.layout.indices.iterator;
        while (targetIter.moveNext() && tempIter.moveNext()) {
          targetData[targetIter.current] = temp.data[tempIter.current];
        }
        return target;
      }

      final thisIter = thisLayout.indices.iterator;
      final otherIter = otherLayout.indices.iterator;
      final targetData = target.data;
      final targetIter = target.layout.indices.iterator;
      while (targetIter.moveNext() &&
          thisIter.moveNext() &&
          otherIter.moveNext()) {
        targetData[targetIter.current] = function(
          thisData[thisIter.current],
          otherData[otherIter.current],
        );
      }
      return target;
    }
  }

  /// Computes the element-wise negation `(-A)`.
  Tensor<T> operator -() => unaryOperation<T>(type.field.neg, type: type);

  /// Computes element-wise addition `(A + B)` supporting broadcasting.
  Tensor<T> operator +(Tensor<T> other) =>
      binaryOperation<T, T>(other, type.field.add, type: type);

  /// Computes element-wise subtraction `(A - B)` supporting broadcasting.
  Tensor<T> operator -(Tensor<T> other) =>
      binaryOperation<T, T>(other, type.field.sub, type: type);

  /// Computes element-wise Hadamard multiplication `(A ⊙ B)` supporting
  /// broadcasting.
  Tensor<T> operator *(Tensor<T> other) =>
      binaryOperation<T, T>(other, type.field.mul, type: type);

  /// Computes element-wise division `(A / B)` supporting broadcasting.
  Tensor<T> operator /(Tensor<T> other) =>
      binaryOperation<T, T>(other, type.field.div, type: type);

  /// Computes the element-wise absolute value.
  Tensor<T> abs() => unaryOperation<T>(type.field.abs, type: type);

  /// Computes the element-wise square root.
  Tensor<T> sqrt() =>
      _unaryFloat64((input) => Vforce.vsqrt(input: input), type.field.sqrt);

  /// Computes the element-wise exponential.
  Tensor<T> exp() =>
      _unaryFloat64((input) => Vforce.vexp(input: input), type.field.exp);

  /// Computes the element-wise natural logarithm.
  Tensor<T> log() =>
      _unaryFloat64((input) => Vforce.vlog(input: input), type.field.log);

  /// Computes the element-wise sine.
  Tensor<T> sin() => _trigOp(
    vforceOp: (input) => Vforce.vsin(input: input),
    realOp: math.sin,
    complexOp: (z) => z.sin(),
    name: 'sin',
  );

  /// Computes the element-wise cosine.
  Tensor<T> cos() => _trigOp(
    vforceOp: (input) => Vforce.vcos(input: input),
    realOp: math.cos,
    complexOp: (z) => z.cos(),
    name: 'cos',
  );

  /// Computes the element-wise tangent.
  Tensor<T> tan() =>
      _trigOp(realOp: math.tan, complexOp: (z) => z.tan(), name: 'tan');

  /// Raises every element to the scalar [exponent].
  Tensor<T> pow(T exponent) {
    if (type.isFloat && layout.isContiguous && data is Float64List) {
      final f64Data = data as Float64List;
      final len = layout.length;
      final off = layout.offset;
      final expVal = (exponent as num).toDouble();
      if (expVal == 2.0) {
        final out = Float64List(len);
        for (var i = 0; i < len; i++) {
          final x = f64Data[off + i];
          out[i] = x * x;
        }
        return Tensor<T>.internal(
          type: type,
          layout: Layout(shape: layout.shape),
          data: out as List<T>,
        );
      }
      final view = (off == 0 && len == f64Data.length)
          ? f64Data
          : Float64List.sublistView(f64Data, off, off + len);
      final expBuf = Float64List(len)..fillRange(0, len, expVal);
      final out = Vforce.vpow(base: view, exponent: expBuf);
      return Tensor<T>.internal(
        type: type,
        layout: Layout(shape: layout.shape),
        data: out as List<T>,
      );
    }
    return unaryOperation<T>((v) => type.field.pow(v, exponent), type: type);
  }

  /// Raises each element to the corresponding element of [exponent],
  /// supporting broadcasting.
  Tensor<T> powTensor(Tensor<T> exponent) {
    if (type.isFloat &&
        layout.isContiguous &&
        exponent.layout.isContiguous &&
        data is Float64List &&
        exponent.data is Float64List &&
        areShapesEqual(layout.shape, exponent.layout.shape)) {
      final aData = data as Float64List;
      final bData = exponent.data as Float64List;
      final len = layout.length;
      final aView = (layout.offset == 0 && len == aData.length)
          ? aData
          : Float64List.sublistView(aData, layout.offset, layout.offset + len);
      final bView = (exponent.layout.offset == 0 && len == bData.length)
          ? bData
          : Float64List.sublistView(
              bData,
              exponent.layout.offset,
              exponent.layout.offset + len,
            );
      final out = Vforce.vpow(base: aView, exponent: bView);
      return Tensor<T>.internal(
        type: type,
        layout: Layout(shape: layout.shape),
        data: out as List<T>,
      );
    }
    return binaryOperation<T, T>(exponent, type.field.pow, type: type);
  }

  /// Clamps every element into the inclusive range `[lowerLimit, upperLimit]`.
  ///
  /// Preserves `NaN` entries in floating-point tensors. Throws an
  /// [ArgumentError] if [lowerLimit] or [upperLimit] is `NaN`, or if
  /// `lowerLimit > upperLimit`.
  Tensor<T> clamp(T lowerLimit, T upperLimit) {
    final DataType<Object?> dt = type;
    if (dt.isFloat || dt == DataType.numeric) {
      final lo = (lowerLimit as num).toDouble();
      final hi = (upperLimit as num).toDouble();
      if (lo.isNaN || hi.isNaN || lo > hi) {
        throw ArgumentError(
          'Invalid clamp bounds: lowerLimit ($lowerLimit) must be <= upperLimit ($upperLimit)',
        );
      }
      if (dt.isFloat) {
        return _unaryFloat64Map((v) => v < lo ? lo : (v > hi ? hi : v), (v) {
          final d = (v as num).toDouble();
          return (d < lo ? lo : (d > hi ? hi : d)) as T;
        });
      }
    } else if (type.comparator(lowerLimit, upperLimit) > 0) {
      throw ArgumentError(
        'Invalid clamp bounds: lowerLimit ($lowerLimit) must be <= upperLimit ($upperLimit)',
      );
    }
    final cmp = type.comparator;
    return unaryOperation<T>((v) {
      if (v is num && v.isNaN) return v;
      if (cmp(v, lowerLimit) < 0) return lowerLimit;
      if (cmp(v, upperLimit) > 0) return upperLimit;
      return v;
    }, type: type);
  }

  /// Computes the element-wise floor (greatest integer value `<= x`).
  Tensor<T> floor() => _roundingOp((v) => v.floorToDouble(), 'floor');

  /// Computes the element-wise ceiling (least integer value `>= x`).
  Tensor<T> ceil() => _roundingOp((v) => v.ceilToDouble(), 'ceil');

  /// Computes the element-wise nearest integer value, rounding halves away
  /// from zero.
  Tensor<T> round() => _roundingOp((v) => v.roundToDouble(), 'round');

  /// Computes element-wise strictly less-than `(A < B)` producing a boolean
  /// tensor.
  Tensor<bool> operator <(Tensor<T> other) => binaryOperation<T, bool>(
    other,
    (a, b) => a is num && b is num ? a < b : type.comparator(a, b) < 0,
  );

  /// Computes element-wise less-than or equal-to `(A <= B)` producing a
  /// boolean tensor.
  Tensor<bool> operator <=(Tensor<T> other) => binaryOperation<T, bool>(
    other,
    (a, b) => a is num && b is num ? a <= b : type.comparator(a, b) <= 0,
  );

  /// Computes element-wise strictly greater-than `(A > B)` producing a boolean
  /// tensor.
  Tensor<bool> operator >(Tensor<T> other) => binaryOperation<T, bool>(
    other,
    (a, b) => a is num && b is num ? a > b : type.comparator(a, b) > 0,
  );

  /// Computes element-wise greater-than or equal-to `(A >= B)` producing a
  /// boolean tensor.
  Tensor<bool> operator >=(Tensor<T> other) => binaryOperation<T, bool>(
    other,
    (a, b) => a is num && b is num ? a >= b : type.comparator(a, b) >= 0,
  );

  /// Computes element-wise equality `(A == B)` producing a boolean tensor.
  Tensor<bool> equalTo(Tensor<T> other) =>
      binaryOperation<T, bool>(other, (a, b) => type.equality.isEqual(a, b));

  /// Computes element-wise inequality `(A != B)` producing a boolean tensor.
  Tensor<bool> notEqualTo(Tensor<T> other) =>
      binaryOperation<T, bool>(other, (a, b) => !type.equality.isEqual(a, b));

  Tensor<T> _unaryFloat64(
    Float64List Function(Float64List input) accelerated,
    T Function(T value) fallback,
  ) {
    if (layout.isContiguous && data is Float64List) {
      final f64Data = data as Float64List;
      final len = layout.length;
      final view = (layout.offset == 0 && len == f64Data.length)
          ? f64Data
          : Float64List.sublistView(
              f64Data,
              layout.offset,
              layout.offset + len,
            );
      final out = accelerated(view);
      return Tensor<T>.internal(
        type: type,
        layout: Layout(shape: layout.shape),
        data: out as List<T>,
      );
    }
    return unaryOperation<T>(fallback, type: type);
  }

  Tensor<T> _unaryFloat64Map(
    double Function(double value) op,
    T Function(T value) fallback,
  ) {
    if (layout.isContiguous && data is Float64List) {
      final f64Data = data as Float64List;
      final len = layout.length;
      final off = layout.offset;
      final out = Float64List(len);
      for (var i = 0; i < len; i++) {
        out[i] = op(f64Data[off + i]);
      }
      return Tensor<T>.internal(
        type: type,
        layout: Layout(shape: layout.shape),
        data: out as List<T>,
      );
    }
    return unaryOperation<T>(fallback, type: type);
  }

  Tensor<T> _trigOp({
    Float64List Function(Float64List input)? vforceOp,
    required double Function(double value) realOp,
    required Complex Function(Complex value) complexOp,
    required String name,
  }) {
    final DataType<Object?> dt = type;
    if (dt.isFloat) {
      if (vforceOp != null) {
        return _unaryFloat64(
          vforceOp,
          (v) => realOp((v as num).toDouble()) as T,
        );
      }
      return _unaryFloat64Map(
        realOp,
        (v) => realOp((v as num).toDouble()) as T,
      );
    }
    if (dt == DataType.complex) {
      return unaryOperation<T>((v) => complexOp(v as Complex) as T, type: type);
    }
    if (dt == DataType.numeric) {
      return unaryOperation<T>(
        (v) => realOp((v as num).toDouble()) as T,
        type: type,
      );
    }
    throw UnsupportedError('$name is not supported for type $type.');
  }

  Tensor<T> _roundingOp(double Function(double value) op, String name) {
    final DataType<Object?> dt = type;
    if (dt.isFloat) {
      return _unaryFloat64Map(op, (v) => op((v as num).toDouble()) as T);
    }
    if (dt.isInteger || dt == DataType.bigInt) {
      return copy();
    }
    if (dt == DataType.numeric) {
      return unaryOperation<T>(
        (v) => op((v as num).toDouble()) as T,
        type: type,
      );
    }
    throw UnsupportedError('$name is not supported for type $type.');
  }
}

/// Logical bitwise operations on boolean tensors.
extension LogicalTensorExtension on Tensor<bool> {
  /// Computes element-wise logical NOT `(~A)`.
  Tensor<bool> operator ~() => unaryOperation<bool>((a) => !a, type: type);

  /// Computes element-wise logical AND `(A & B)` supporting broadcasting.
  Tensor<bool> operator &(Tensor<bool> other) =>
      binaryOperation<bool, bool>(other, (a, b) => a && b, type: type);

  /// Computes element-wise logical OR `(A | B)` supporting broadcasting.
  Tensor<bool> operator |(Tensor<bool> other) =>
      binaryOperation<bool, bool>(other, (a, b) => a || b, type: type);

  /// Computes element-wise logical XOR `(A ^ B)` supporting broadcasting.
  Tensor<bool> operator ^(Tensor<bool> other) =>
      binaryOperation<bool, bool>(other, (a, b) => a != b, type: type);
}

DataType<R> _resolveBinaryResultType<T, O, R>(
  DataType<T> leftType,
  DataType<O> rightType,
  DataType<R>? explicitType,
) =>
    explicitType ??
    (R == T
        ? leftType as DataType<R>
        : (R == O ? rightType as DataType<R> : DataType.fromType<R>()));

bool _hasMemoryHazard(
  List<Object?> targetData,
  Layout targetLayout,
  List<Object?> opData,
  Layout opLayout,
) {
  if (targetLayout.length == 0 || opLayout.length == 0) return false;
  if (!sharesMemory(targetData, opData)) return false;
  final targetSpan = targetLayout.memorySpan;
  final opSpan = opLayout.memorySpan;
  if (!hasOverlap(
    targetData,
    targetSpan.minOffset,
    opData,
    opSpan.minOffset,
    targetSpan.maxOffset - targetSpan.minOffset + 1,
    opSpan.maxOffset - opSpan.minOffset + 1,
  )) {
    return false;
  }
  return !(targetLayout.isContiguous &&
      opLayout.isContiguous &&
      sameStartAddress(
        targetData,
        targetLayout.offset,
        opData,
        opLayout.offset,
      ) &&
      areShapesEqual(targetLayout.strides, opLayout.strides));
}
