import 'dart:typed_data';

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
