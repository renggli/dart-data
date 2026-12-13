import 'dart:math' as math;
import 'dart:typed_data';

import '../../acceleration/blas/blas.dart';
import '../../acceleration/utils/norm_accumulator.dart';
import '../../acceleration/vforce/vforce.dart';
import '../../type/data_type.dart';
import '../../type/utils/memory.dart';
import '../layout.dart';
import '../tensor.dart';

/// Multi-axis reduction and aggregation operations on tensors.
extension ReductionTensorExtension<T> on Tensor<T> {
  /// Computes the sum of elements over the given [axis], or all elements if
  /// [axis] is `null`.
  Tensor<T> sum({int? axis, bool keepDims = false, Tensor<T>? target}) {
    if (axis == null && layout.isContiguous && data is Float64List) {
      final outShape = keepDims ? List<int>.filled(rank, 1) : <int>[];
      _validateTargetShape(target, outShape);
      final double result;
      if (length == 0) {
        result = 0.0;
      } else {
        final f64Data = data as Float64List;
        final view = (layout.offset == 0 && length == f64Data.length)
            ? f64Data
            : Float64List.sublistView(
                f64Data,
                layout.offset,
                layout.offset + length,
              );
        result = Vforce.sum(x: view);
      }
      if (target != null) {
        target.setValue(List<int>.filled(outShape.length, 0), result as T);
        return target;
      }
      return Tensor<T>.filled(result as T, shape: outShape, type: type);
    }
    final field = type.field;
    return _reduceAxis(
      axis: axis,
      keepDims: keepDims,
      target: target,
      initialValue: field.additiveIdentity,
      combine: field.add,
    );
  }

  /// Computes the product of elements over the given [axis], or all elements
  /// if [axis] is `null`.
  Tensor<T> prod({int? axis, bool keepDims = false, Tensor<T>? target}) {
    final field = type.field;
    return _reduceAxis(
      axis: axis,
      keepDims: keepDims,
      target: target,
      initialValue: field.multiplicativeIdentity,
      combine: field.mul,
    );
  }

  /// Computes the arithmetic mean over the given [axis], or all elements if
  /// [axis] is `null`.
  ///
  /// Uses overflow-safe summation fallback when direct summation overflows on
  /// large finite inputs.
  Tensor<double> mean({
    int? axis,
    bool keepDims = false,
    Tensor<double>? target,
  }) {
    if (axis == null) {
      final count = length;
      if (count == 0) throw StateError('Cannot compute mean of empty tensor');
      final outShape = keepDims ? List<int>.filled(rank, 1) : <int>[];
      _validateTargetShape(target, outShape);
      final double result;
      if (data is Float64List && layout.isContiguous) {
        final f64Data = data as Float64List;
        final view = (layout.offset == 0 && count == f64Data.length)
            ? f64Data
            : Float64List.sublistView(
                f64Data,
                layout.offset,
                layout.offset + count,
              );
        result = Vforce.mean(x: view);
      } else {
        result = _safeMeanIterable(values, count);
      }
      if (target != null) {
        target.setValue(List<int>.filled(outShape.length, 0), result);
        return target;
      }
      return Tensor<double>.filled(
        result,
        shape: outShape,
        type: DataType.float64,
      );
    }

    final (:normalizedAxis, :outTensor, :outShape, :count, :axisStride) =
        _prepareAxisFloatReduction(axis, keepDims, target);
    if (count == 0) throw StateError('Cannot compute mean of empty tensor');

    final outLayout = Layout(shape: outShape);

    for (final key in outLayout.keys) {
      final baseOffset = _fiberBaseOffset(key, normalizedAxis, keepDims);
      outTensor.setValue(
        key,
        _safeMeanFiber(data, baseOffset, count, axisStride),
      );
    }

    if (target != null && !identical(outTensor, target)) {
      outTensor.copy(target: target);
      return target;
    }
    return outTensor;
  }

  /// Computes the minimum value over the given [axis], or all elements if
  /// [axis] is `null`.
  Tensor<T> min({int? axis, bool keepDims = false, Tensor<T>? target}) {
    if (axis == null && length == 0) {
      throw StateError('Cannot compute min of empty tensor');
    }
    final cmp = type.comparator;
    return _reduceAxis(
      axis: axis,
      keepDims: keepDims,
      target: target,
      combine: (a, b) {
        if (a is double && a.isNaN) return a;
        if (b is double && b.isNaN) return b;
        return cmp(a, b) <= 0 ? a : b;
      },
    );
  }

  /// Computes the maximum value over the given [axis], or all elements if
  /// [axis] is `null`.
  Tensor<T> max({int? axis, bool keepDims = false, Tensor<T>? target}) {
    if (axis == null && length == 0) {
      throw StateError('Cannot compute max of empty tensor');
    }
    final cmp = type.comparator;
    return _reduceAxis(
      axis: axis,
      keepDims: keepDims,
      target: target,
      combine: (a, b) {
        if (a is double && a.isNaN) return a;
        if (b is double && b.isNaN) return b;
        return cmp(a, b) >= 0 ? a : b;
      },
    );
  }

  /// Computes the variance over the given [axis], or all elements if [axis] is
  /// `null`.
  ///
  /// Conceptually, variance measures how spread out the values are from their
  /// arithmetic mean. A variance of zero indicates all values are identical.
  ///
  /// Computes sample variance (`(1 / (N - 1)) * ∑ (x_i - mean)^2`) by default,
  /// or population variance (`(1 / N) * ∑ (x_i - mean)^2`) when [population]
  /// is `true`.
  ///
  /// Throws a [StateError] if degrees of freedom (`N` for population, `N - 1`
  /// for sample) is `<= 0`.
  ///
  /// ```dart
  /// final t = Tensor<double>.fromIterable(
  ///   [2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0],
  /// );
  /// final v = t.variance(population: true).toFlatList().first; // 4.0
  /// ```
  Tensor<double> variance({
    int? axis,
    bool keepDims = false,
    bool population = false,
    Tensor<double>? target,
  }) {
    if (axis == null) {
      final count = length;
      final denom = population ? count : count - 1;
      if (denom <= 0) throw StateError('Degrees of freedom <= 0');

      final outShape = keepDims ? List<int>.filled(rank, 1) : <int>[];
      _validateTargetShape(target, outShape);

      final double v;
      if (data is Float64List && layout.isContiguous) {
        final f64Data = data as Float64List;
        final view = (layout.offset == 0 && count == f64Data.length)
            ? f64Data
            : Float64List.sublistView(
                f64Data,
                layout.offset,
                layout.offset + count,
              );
        v = Vforce.variance(x: view, population: population);
      } else {
        final meanVal = _safeMeanIterable(values, count);
        var sumSq = 0.0;
        for (final val in values) {
          final diff = _toDouble(val) - meanVal;
          sumSq += diff * diff;
        }
        v = sumSq / denom;
      }

      if (target != null) {
        target.setValue(List<int>.filled(outShape.length, 0), v);
        return target;
      }
      return Tensor<double>.filled(v, shape: outShape, type: DataType.float64);
    }

    final (:normalizedAxis, :outTensor, :outShape, :count, :axisStride) =
        _prepareAxisFloatReduction(axis, keepDims, target);
    final denom = population ? count : count - 1;
    if (denom <= 0) throw StateError('Degrees of freedom <= 0');

    final outLayout = Layout(shape: outShape);

    for (final key in outLayout.keys) {
      final baseOffset = _fiberBaseOffset(key, normalizedAxis, keepDims);
      final meanVal = _safeMeanFiber(data, baseOffset, count, axisStride);

      var sumSq = 0.0;
      var offset = baseOffset;
      for (var k = 0; k < count; k++) {
        final diff = _toDouble(data[offset]) - meanVal;
        sumSq += diff * diff;
        offset += axisStride;
      }
      outTensor.setValue(key, sumSq / denom);
    }

    if (target != null && !identical(outTensor, target)) {
      outTensor.copy(target: target);
      return target;
    }
    return outTensor;
  }

  /// Computes the standard deviation over the given [axis].
  ///
  /// Uses [ScaledNormAccumulator] fallback when squaring deviations overflows
  /// or underflows for finite inputs.
  Tensor<double> standardDeviation({
    int? axis,
    bool keepDims = false,
    bool population = false,
    Tensor<double>? target,
  }) {
    final hasHazard = target != null && sharesMemory(target.data, data);
    final safeTarget = hasHazard ? null : target;
    final outTensor = variance(
      axis: axis,
      keepDims: keepDims,
      population: population,
      target: safeTarget,
    );

    if (axis == null) {
      final v = outTensor.data[outTensor.layout.offset];
      final double s;
      if (v.isFinite && v > 0.0) {
        s = math.sqrt(v);
      } else {
        final denom = population ? length : length - 1;
        s = _safeStdIterable(values, length, denom);
      }
      outTensor.data[outTensor.layout.offset] = s;
    } else {
      final normalizedAxis = _normalizeReductionAxis(axis, rank);
      final count = layout.shape[normalizedAxis];
      final denom = population ? count : count - 1;
      final axisStride = layout.strides[normalizedAxis];
      for (final key in outTensor.layout.keys) {
        final v = outTensor.getValue(key);
        if (v.isFinite && v > 0.0) {
          outTensor.setValue(key, math.sqrt(v));
        } else {
          final baseOffset = _fiberBaseOffset(key, normalizedAxis, keepDims);
          outTensor.setValue(
            key,
            _safeStdFiber(data, baseOffset, count, axisStride, denom),
          );
        }
      }
    }

    if (hasHazard) {
      outTensor.copy(target: target);
      return target;
    }
    return outTensor;
  }

  /// Computes the `L_p` norm of this tensor.
  double norm({num pNorm = 2}) {
    if (pNorm.isNaN || pNorm < 1) {
      throw ArgumentError.value(pNorm, 'pNorm', 'pNorm must be >= 1');
    }
    if (length == 0) return 0.0;
    if (pNorm == double.infinity) {
      var maxVal = 0.0;
      for (final val in values) {
        final absVal = type.field.norm(val);
        if (absVal.isNaN) return double.nan;
        if (absVal > maxVal) maxVal = absVal;
      }
      return maxVal;
    } else if (pNorm == 1) {
      var sum = 0.0;
      for (final val in values) {
        sum += type.field.norm(val);
      }
      return sum;
    } else if (pNorm == 2) {
      if (layout.isContiguous && data is Float64List) {
        return Blas.dnrm2(
          n: length,
          x: data as Float64List,
          xOffset: offset,
          incX: 1,
        );
      } else if (layout.isContiguous && data is Float32List) {
        return Blas.snrm2(
          n: length,
          x: data as Float32List,
          xOffset: offset,
          incX: 1,
        );
      }
      final acc = ScaledNormAccumulator();
      for (final val in values) {
        acc.addAbs(type.field.norm(val));
      }
      return acc.norm;
    } else {
      var maxVal = 0.0;
      for (final val in values) {
        final absVal = type.field.norm(val);
        if (absVal.isNaN) return double.nan;
        if (absVal > maxVal) maxVal = absVal;
      }
      if (maxVal == 0.0 || maxVal.isInfinite) return maxVal;
      var sum = 0.0;
      for (final val in values) {
        final scaled = type.field.norm(val) / maxVal;
        sum += math.pow(scaled, pNorm);
      }
      return maxVal * math.pow(sum, 1.0 / pNorm).toDouble();
    }
  }

  /// Finds the index of the minimum value along [axis], or globally when
  /// [axis] is `null`.
  Tensor<int> argMin({int? axis, bool keepDims = false, Tensor<int>? target}) =>
      _argReduceAxis(
        axis: axis,
        keepDims: keepDims,
        findMin: true,
        target: target,
      );

  /// Finds the index of the maximum value along [axis], or globally when
  /// [axis] is `null`.
  Tensor<int> argMax({int? axis, bool keepDims = false, Tensor<int>? target}) =>
      _argReduceAxis(
        axis: axis,
        keepDims: keepDims,
        findMin: false,
        target: target,
      );

  /// Computes the cumulative sum of elements along [axis], or over flattened
  /// row-major order when [axis] is `null`.
  Tensor<T> cumulativeSum({int? axis, Tensor<T>? target}) =>
      _cumulativeScan(isProduct: false, axis: axis, target: target);

  /// Computes the cumulative product of elements along [axis], or over flattened
  /// row-major order when [axis] is `null`.
  Tensor<T> cumulativeProduct({int? axis, Tensor<T>? target}) =>
      _cumulativeScan(isProduct: true, axis: axis, target: target);

  /// Returns a sorted copy of this tensor along [axis], ordering values in
  /// ascending order by default and placing `NaN` values last.
  ///
  /// Uses a deterministic stable sort. Throws an [ArgumentError] if [rank]
  /// is `0`.
  Tensor<T> sort({int axis = -1, bool ascending = true}) =>
      _sortAxis<T>(axis: axis, ascending: ascending, returnIndices: false);

  /// Returns the integer indices that would stably sort this tensor along
  /// [axis], placing `NaN` values last.
  ///
  /// Throws an [ArgumentError] if [rank] is `0`.
  Tensor<int> sortIndices({int axis = -1, bool ascending = true}) =>
      _sortAxis<int>(axis: axis, ascending: ascending, returnIndices: true);

  Tensor<T> _reduceAxis({
    int? axis,
    required bool keepDims,
    Tensor<T>? target,
    T? initialValue,
    required T Function(T a, T b) combine,
  }) {
    if (axis == null) {
      final outShape = keepDims ? List<int>.filled(rank, 1) : <int>[];
      _validateTargetShape(target, outShape);
      T result;
      if (layout.isContiguous && length > 0) {
        final start = layout.offset;
        final srcData = data;
        result = initialValue ?? srcData[start];
        final i0 = initialValue == null ? start + 1 : start;
        for (var i = i0; i < start + length; i++) {
          result = combine(result, srcData[i]);
        }
      } else {
        final it = values.iterator;
        if (!it.moveNext()) {
          result =
              initialValue ??
              // coverage:ignore-start
              (throw StateError(
                'Cannot reduce empty tensor without initialValue',
              ));
          // coverage:ignore-end
        } else {
          result = initialValue == null
              ? it.current
              : combine(initialValue, it.current);
          while (it.moveNext()) {
            result = combine(result, it.current);
          }
        }
      }
      if (target != null) {
        target.setValue(List<int>.filled(outShape.length, 0), result);
        return target;
      }
      return Tensor<T>.filled(result, shape: outShape, type: type);
    }

    final normalizedAxis = _normalizeReductionAxis(axis, rank);
    final axisLen = layout.shape[normalizedAxis];
    if (axisLen == 0 && initialValue == null) {
      throw StateError('Cannot reduce empty axis without initialValue');
    }
    final outShape = _reducedShape(layout.shape, normalizedAxis, keepDims);
    _validateTargetShape(target, outShape);

    final outLayout = Layout(shape: outShape);
    final hasHazard = target != null && sharesMemory(target.data, data);
    final outTensor = (target != null && !hasHazard)
        ? target
        : Tensor<T>.filled(type.defaultValue, shape: outShape, type: type);

    final axisStride = layout.strides[normalizedAxis];
    for (final key in outLayout.keys) {
      var offset = _fiberBaseOffset(key, normalizedAxis, keepDims);
      T acc;
      if (initialValue != null) {
        acc = initialValue;
        for (var k = 0; k < axisLen; k++) {
          acc = combine(acc, data[offset]);
          offset += axisStride;
        }
      } else {
        acc = data[offset];
        offset += axisStride;
        for (var k = 1; k < axisLen; k++) {
          acc = combine(acc, data[offset]);
          offset += axisStride;
        }
      }
      outTensor.setValue(key, acc);
    }
    if (hasHazard) {
      outTensor.copy(target: target);
      return target;
    }
    return outTensor;
  }

  Tensor<int> _argReduceAxis({
    int? axis,
    required bool keepDims,
    required bool findMin,
    Tensor<int>? target,
  }) {
    final cmp = type.comparator;
    if (axis == null) {
      if (length == 0) throw StateError('Cannot arg-reduce empty tensor');
      final outShape = keepDims ? List<int>.filled(rank, 1) : <int>[];
      _validateTargetShape(target, outShape);

      final it = values.iterator..moveNext();
      var bestIdx = 0;
      var bestVal = it.current;
      if (bestVal is! double || !bestVal.isNaN) {
        var idx = 1;
        while (it.moveNext()) {
          final val = it.current;
          if (val is double && val.isNaN) {
            bestIdx = idx;
            break;
          }
          final isBetter = findMin
              ? cmp(val, bestVal) < 0
              : cmp(val, bestVal) > 0;
          if (isBetter) {
            bestVal = val;
            bestIdx = idx;
          }
          idx++;
        }
      }
      if (target != null) {
        target.setValue(List<int>.filled(outShape.length, 0), bestIdx);
        return target;
      }
      return Tensor<int>.filled(bestIdx, shape: outShape, type: DataType.int32);
    }

    final normalizedAxis = _normalizeReductionAxis(axis, rank);
    final axisLen = layout.shape[normalizedAxis];
    if (axisLen == 0) {
      throw StateError('Cannot arg-reduce empty axis');
    }
    final outShape = _reducedShape(layout.shape, normalizedAxis, keepDims);
    _validateTargetShape(target, outShape);

    final outLayout = Layout(shape: outShape);
    final hasHazard = target != null && sharesMemory(target.data, data);
    final outTensor = (target != null && !hasHazard)
        ? target
        : Tensor<int>.filled(0, shape: outShape, type: DataType.int32);

    final axisStride = layout.strides[normalizedAxis];
    for (final key in outLayout.keys) {
      var offset = _fiberBaseOffset(key, normalizedAxis, keepDims);
      var bestIdx = 0;
      var bestVal = data[offset];
      if (bestVal is! double || !bestVal.isNaN) {
        offset += axisStride;
        for (var k = 1; k < axisLen; k++) {
          final currentVal = data[offset];
          if (currentVal is double && currentVal.isNaN) {
            bestIdx = k;
            break;
          }
          final isBetter = findMin
              ? cmp(currentVal, bestVal) < 0
              : cmp(currentVal, bestVal) > 0;
          if (isBetter) {
            bestVal = currentVal;
            bestIdx = k;
          }
          offset += axisStride;
        }
      }
      outTensor.setValue(key, bestIdx);
    }
    if (hasHazard) {
      outTensor.copy(target: target);
      return target;
    }
    return outTensor;
  }

  int _fiberBaseOffset(List<int> outKey, int normalizedAxis, bool keepDims) {
    final inKey = List<int>.from(outKey);
    if (!keepDims) {
      inKey.insert(normalizedAxis, 0);
    } else {
      inKey[normalizedAxis] = 0;
    }
    return layout.toIndex(inKey);
  }

  ({
    int normalizedAxis,
    Tensor<double> outTensor,
    List<int> outShape,
    int count,
    int axisStride,
  })
  _prepareAxisFloatReduction(int axis, bool keepDims, Tensor<double>? target) {
    final normalizedAxis = _normalizeReductionAxis(axis, rank);
    final count = layout.shape[normalizedAxis];
    final outShape = _reducedShape(layout.shape, normalizedAxis, keepDims);
    _validateTargetShape(target, outShape);
    final hasHazard = target != null && sharesMemory(target.data, data);
    final outTensor = (target != null && !hasHazard)
        ? target
        : Tensor<double>.filled(0.0, shape: outShape, type: DataType.float64);
    return (
      normalizedAxis: normalizedAxis,
      outTensor: outTensor,
      outShape: outShape,
      count: count,
      axisStride: layout.strides[normalizedAxis],
    );
  }

  Tensor<T> _cumulativeScan({
    required bool isProduct,
    int? axis,
    Tensor<T>? target,
  }) {
    final field = type.field;
    if (axis == null) {
      final outShape = [length];
      _validateTargetShape(target, outShape);
      final hasHazard = target != null && sharesMemory(target.data, data);
      final outTensor = (target != null && !hasHazard)
          ? target
          : Tensor<T>.filled(type.defaultValue, shape: outShape, type: type);
      if (length == 0) {
        return target ?? outTensor;
      }

      if (layout.isContiguous &&
          outTensor.layout.isContiguous &&
          data is Float64List &&
          outTensor.data is Float64List) {
        final src = data as Float64List;
        final dst = outTensor.data as Float64List;
        final sOff = offset;
        final dOff = outTensor.offset;
        var acc = src[sOff];
        dst[dOff] = acc;
        if (isProduct) {
          for (var i = 1; i < length; i++) {
            acc *= src[sOff + i];
            dst[dOff + i] = acc;
          }
        } else {
          for (var i = 1; i < length; i++) {
            acc += src[sOff + i];
            dst[dOff + i] = acc;
          }
        }
      } else {
        final dstData = outTensor.data;
        final dstIt = outTensor.layout.indices.iterator;
        var isFirst = true;
        var acc = type.defaultValue;
        for (final val in values) {
          acc = isFirst
              ? val
              : (isProduct ? field.mul(acc, val) : field.add(acc, val));
          isFirst = false;
          dstIt.moveNext();
          dstData[dstIt.current] = acc;
        }
      }

      if (hasHazard) {
        outTensor.copy(target: target);
        return target;
      }
      return outTensor;
    }

    if (rank == 0) {
      throw ArgumentError('Cumulative scan along axis requires rank >= 1');
    }
    final normAxis = _normalizeReductionAxis(axis, rank);
    final outShape = layout.shape;
    _validateTargetShape(target, outShape);
    final hasHazard = target != null && sharesMemory(target.data, data);
    final outTensor = (target != null && !hasHazard)
        ? target
        : Tensor<T>.filled(type.defaultValue, shape: outShape, type: type);

    final axisLen = outShape[normAxis];
    if (length == 0 || axisLen == 0) {
      return target ?? outTensor;
    }

    final srcData = data;
    final dstData = outTensor.data;
    final srcAxisStride = strides[normAxis];
    final dstAxisStride = outTensor.strides[normAxis];
    final fiberShape = _reducedShape(outShape, normAxis, false);
    final fiberLayout = Layout(shape: fiberShape);

    if (srcData is Float64List && dstData is Float64List) {
      final srcF64 = srcData as Float64List;
      final dstF64 = dstData as Float64List;
      final fiberRank = fiberShape.length;
      final totalFibers = fiberLayout.length;
      final srcFiberStrides = Int32List(fiberRank);
      final dstFiberStrides = Int32List(fiberRank);
      var f = 0;
      for (var d = 0; d < rank; d++) {
        if (d == normAxis) continue;
        srcFiberStrides[f] = strides[d];
        dstFiberStrides[f] = outTensor.strides[d];
        f++;
      }
      final coords = Int32List(fiberRank);
      var sBase = offset;
      var dBase = outTensor.offset;
      for (var fiber = 0; fiber < totalFibers; fiber++) {
        var sOff = sBase;
        var dOff = dBase;
        var acc = srcF64[sOff];
        dstF64[dOff] = acc;
        if (isProduct) {
          for (var k = 1; k < axisLen; k++) {
            sOff += srcAxisStride;
            dOff += dstAxisStride;
            acc *= srcF64[sOff];
            dstF64[dOff] = acc;
          }
        } else {
          for (var k = 1; k < axisLen; k++) {
            sOff += srcAxisStride;
            dOff += dstAxisStride;
            acc += srcF64[sOff];
            dstF64[dOff] = acc;
          }
        }
        for (var d = fiberRank - 1; d >= 0; d--) {
          coords[d]++;
          sBase += srcFiberStrides[d];
          dBase += dstFiberStrides[d];
          if (coords[d] < fiberShape[d]) break;
          sBase -= fiberShape[d] * srcFiberStrides[d];
          dBase -= fiberShape[d] * dstFiberStrides[d];
          coords[d] = 0;
        }
      }
    } else {
      for (final key in fiberLayout.keys) {
        var sOff = _fiberBaseOffset(key, normAxis, false);
        final inKey = List<int>.from(key)..insert(normAxis, 0);
        var dOff = outTensor.layout.toIndex(inKey);
        var acc = srcData[sOff];
        dstData[dOff] = acc;
        for (var k = 1; k < axisLen; k++) {
          sOff += srcAxisStride;
          dOff += dstAxisStride;
          final val = srcData[sOff];
          acc = isProduct ? field.mul(acc, val) : field.add(acc, val);
          dstData[dOff] = acc;
        }
      }
    }

    if (hasHazard) {
      outTensor.copy(target: target);
      return target;
    }
    return outTensor;
  }

  Tensor<R> _sortAxis<R>({
    required int axis,
    required bool ascending,
    required bool returnIndices,
  }) {
    if (rank == 0) {
      throw ArgumentError('Cannot sort a rank-0 scalar tensor');
    }
    final normAxis = _normalizeReductionAxis(axis, rank);
    final outShape = layout.shape;
    final outType = returnIndices
        ? DataType.int32 as DataType<R>
        : type as DataType<R>;
    final outTensor = Tensor<R>.filled(
      outType.defaultValue,
      shape: outShape,
      type: outType,
    );
    if (length == 0) return outTensor;

    final axisLen = outShape[normAxis];
    final srcAxisStride = strides[normAxis];
    final outAxisStride = outTensor.strides[normAxis];
    final srcData = data;
    final outData = outTensor.data;
    final fiberShape = _reducedShape(outShape, normAxis, false);
    final fiberLayout = Layout(shape: fiberShape);

    if (!returnIndices && srcData is Float64List && outData is Float64List) {
      final srcF64 = srcData as Float64List;
      final outF64 = outData as Float64List;
      final fiberRank = fiberShape.length;
      final totalFibers = fiberLayout.length;
      final srcFiberStrides = Int32List(fiberRank);
      final outFiberStrides = Int32List(fiberRank);
      var f = 0;
      for (var d = 0; d < rank; d++) {
        if (d == normAxis) continue;
        srcFiberStrides[f] = strides[d];
        outFiberStrides[f] = outTensor.strides[d];
        f++;
      }
      final coords = Int32List(fiberRank);
      var sBase = offset;
      var dBase = outTensor.offset;
      final scratch = outAxisStride == 1 ? null : Float64List(axisLen);
      for (var fiber = 0; fiber < totalFibers; fiber++) {
        if (scratch == null) {
          if (srcAxisStride == 1) {
            outF64.setRange(dBase, dBase + axisLen, srcF64, sBase);
          } else {
            var sOff = sBase;
            for (var k = 0; k < axisLen; k++) {
              outF64[dBase + k] = srcF64[sOff];
              sOff += srcAxisStride;
            }
          }
          _sortFloat64Range(outF64, dBase, dBase + axisLen, ascending);
        } else {
          var sOff = sBase;
          for (var k = 0; k < axisLen; k++) {
            scratch[k] = srcF64[sOff];
            sOff += srcAxisStride;
          }
          _sortFloat64Range(scratch, 0, axisLen, ascending);
          var dOff = dBase;
          for (var k = 0; k < axisLen; k++) {
            outF64[dOff] = scratch[k];
            dOff += outAxisStride;
          }
        }
        for (var d = fiberRank - 1; d >= 0; d--) {
          coords[d]++;
          sBase += srcFiberStrides[d];
          dBase += outFiberStrides[d];
          if (coords[d] < fiberShape[d]) break;
          sBase -= fiberShape[d] * srcFiberStrides[d];
          dBase -= fiberShape[d] * outFiberStrides[d];
          coords[d] = 0;
        }
      }
      return outTensor;
    }

    if (!returnIndices &&
        ((srcData is Int64List && outData is Int64List) ||
            (srcData is Int32List && outData is Int32List))) {
      final fiberRank = fiberShape.length;
      final totalFibers = fiberLayout.length;
      final srcFiberStrides = Int32List(fiberRank);
      final outFiberStrides = Int32List(fiberRank);
      var f = 0;
      for (var d = 0; d < rank; d++) {
        if (d == normAxis) continue;
        srcFiberStrides[f] = strides[d];
        outFiberStrides[f] = outTensor.strides[d];
        f++;
      }
      final coords = Int32List(fiberRank);
      var sBase = offset;
      var dBase = outTensor.offset;
      final srcInts = srcData as List<int>;
      final outInts = outData as List<int>;
      final scratch = outAxisStride == 1 ? null : List<int>.filled(axisLen, 0);
      for (var fiber = 0; fiber < totalFibers; fiber++) {
        if (scratch == null) {
          var sOff = sBase;
          for (var k = 0; k < axisLen; k++) {
            outInts[dBase + k] = srcInts[sOff];
            sOff += srcAxisStride;
          }
          _sortIntRange(outInts, dBase, dBase + axisLen, ascending);
        } else {
          var sOff = sBase;
          for (var k = 0; k < axisLen; k++) {
            scratch[k] = srcInts[sOff];
            sOff += srcAxisStride;
          }
          _sortIntRange(scratch, 0, axisLen, ascending);
          var dOff = dBase;
          for (var k = 0; k < axisLen; k++) {
            outInts[dOff] = scratch[k];
            dOff += outAxisStride;
          }
        }
        for (var d = fiberRank - 1; d >= 0; d--) {
          coords[d]++;
          sBase += srcFiberStrides[d];
          dBase += outFiberStrides[d];
          if (coords[d] < fiberShape[d]) break;
          sBase -= fiberShape[d] * srcFiberStrides[d];
          dBase -= fiberShape[d] * outFiberStrides[d];
          coords[d] = 0;
        }
      }
      return outTensor;
    }

    final cmp = type.comparator;
    final order = List<int>.filled(axisLen, 0);

    for (final key in fiberLayout.keys) {
      final sBase = _fiberBaseOffset(key, normAxis, false);
      final inKey = List<int>.from(key)..insert(normAxis, 0);
      final dBase = outTensor.layout.toIndex(inKey);
      for (var k = 0; k < axisLen; k++) {
        order[k] = k;
      }
      order.sort((i, j) {
        final a = srcData[sBase + i * srcAxisStride];
        final b = srcData[sBase + j * srcAxisStride];
        final aNan = a is num && a.isNaN;
        final bNan = b is num && b.isNaN;
        if (aNan && bNan) return i.compareTo(j);
        if (aNan) return 1;
        if (bNan) return -1;
        final c = cmp(a, b);
        if (c != 0) return ascending ? c : -c;
        return i.compareTo(j);
      });
      var dOff = dBase;
      if (returnIndices) {
        for (var k = 0; k < axisLen; k++) {
          outData[dOff] = order[k] as R;
          dOff += outAxisStride;
        }
      } else {
        for (var k = 0; k < axisLen; k++) {
          outData[dOff] = srcData[sBase + order[k] * srcAxisStride] as R;
          dOff += outAxisStride;
        }
      }
    }

    return outTensor;
  }
}

/// Boolean quantifier reductions on [Tensor<bool>].
extension LogicalReductionTensorExtension on Tensor<bool> {
  /// Returns whether all elements along [axis] (or the whole tensor) are
  /// `true`.
  Tensor<bool> all({int? axis, bool keepDims = false, Tensor<bool>? target}) =>
      _reduceAxis(
        axis: axis,
        keepDims: keepDims,
        target: target,
        initialValue: true,
        combine: (a, b) => a && b,
      );

  /// Returns whether any element along [axis] (or the whole tensor) is `true`.
  Tensor<bool> any({int? axis, bool keepDims = false, Tensor<bool>? target}) =>
      _reduceAxis(
        axis: axis,
        keepDims: keepDims,
        target: target,
        initialValue: false,
        combine: (a, b) => a || b,
      );
}

int _normalizeReductionAxis(int axis, int rank) {
  final normalized = axis < 0 ? axis + rank : axis;
  if (normalized < 0 || normalized >= rank) {
    throw RangeError.range(axis, -rank, rank - 1, 'axis');
  }
  return normalized;
}

List<int> _reducedShape(List<int> shape, int normalizedAxis, bool keepDims) {
  final outShape = <int>[];
  for (var i = 0; i < shape.length; i++) {
    if (i == normalizedAxis) {
      if (keepDims) outShape.add(1);
    } else {
      outShape.add(shape[i]);
    }
  }
  return outShape;
}

void _validateTargetShape<R>(Tensor<R>? target, List<int> expectedShape) {
  if (target != null && !areShapesEqual(target.layout.shape, expectedShape)) {
    throw ArgumentError(
      'Target shape ${target.layout.shape} does not match reduced shape $expectedShape',
    );
  }
}

double _safeMeanIterable(Iterable<Object?> items, int count) {
  var sum = 0.0;
  for (final val in items) {
    sum += _toDouble(val);
  }
  final avg = sum / count;
  if (avg.isFinite) return avg;
  for (final val in items) {
    if (!_toDouble(val).isFinite) return avg;
  }
  var welford = 0.0;
  var i = 0;
  for (final val in items) {
    welford += (_toDouble(val) - welford) / (++i);
  }
  return welford;
}

double _safeMeanFiber(
  List<Object?> data,
  int baseOffset,
  int count,
  int stride,
) {
  var sum = 0.0;
  var offset = baseOffset;
  for (var k = 0; k < count; k++) {
    sum += _toDouble(data[offset]);
    offset += stride;
  }
  final avg = sum / count;
  if (avg.isFinite) return avg;
  offset = baseOffset;
  for (var k = 0; k < count; k++) {
    if (!_toDouble(data[offset]).isFinite) return avg;
    offset += stride;
  }
  var welford = 0.0;
  offset = baseOffset;
  for (var k = 0; k < count; k++) {
    welford += (_toDouble(data[offset]) - welford) / (k + 1);
    offset += stride;
  }
  return welford;
}

double _safeStdIterable(Iterable<Object?> items, int count, int denom) {
  final meanVal = _safeMeanIterable(items, count);
  if (!meanVal.isFinite) return double.nan;
  final acc = ScaledNormAccumulator();
  for (final val in items) {
    acc.addAbs((_toDouble(val) - meanVal).abs());
  }
  return acc.norm / math.sqrt(denom);
}

double _safeStdFiber(
  List<Object?> data,
  int baseOffset,
  int count,
  int stride,
  int denom,
) {
  final meanVal = _safeMeanFiber(data, baseOffset, count, stride);
  if (!meanVal.isFinite) return double.nan;
  final acc = ScaledNormAccumulator();
  var offset = baseOffset;
  for (var k = 0; k < count; k++) {
    acc.addAbs((_toDouble(data[offset]) - meanVal).abs());
    offset += stride;
  }
  return acc.norm / math.sqrt(denom);
}

double _toDouble(Object? value) {
  if (value is num) return value.toDouble();
  return DataType.float64.cast(value);
}

void _sortFloat64Range(Float64List a, int start, int end, bool ascending) {
  // Partition NaN values to the tail so the main sort loop operates purely on
  // non-NaN doubles with hardware `<` / `>` comparisons.
  var write = start;
  var nanCount = 0;
  for (var i = start; i < end; i++) {
    final v = a[i];
    if (v.isNaN) {
      nanCount++;
    } else {
      a[write++] = v;
    }
  }
  for (var i = write; i < end; i++) {
    a[i] = double.nan;
  }
  if (write - start <= 1) return;
  _quicksortFloat64(a, start, write - 1, ascending);
  assert(end - write == nanCount);
}

void _quicksortFloat64(Float64List a, int lo, int hi, bool ascending) {
  while (hi - lo > 16) {
    final mid = lo + ((hi - lo) >> 1);
    final pivot = _median3Float64(a[lo], a[mid], a[hi]);
    var lt = lo;
    var i = lo;
    var gt = hi;
    if (ascending) {
      while (i <= gt) {
        final v = a[i];
        if (v < pivot) {
          a[i] = a[lt];
          a[lt] = v;
          lt++;
          i++;
        } else if (v > pivot) {
          a[i] = a[gt];
          a[gt] = v;
          gt--;
        } else {
          i++;
        }
      }
    } else {
      while (i <= gt) {
        final v = a[i];
        if (v > pivot) {
          a[i] = a[lt];
          a[lt] = v;
          lt++;
          i++;
        } else if (v < pivot) {
          a[i] = a[gt];
          a[gt] = v;
          gt--;
        } else {
          i++;
        }
      }
    }
    if (lt - lo < hi - gt) {
      if (lo < lt - 1) _quicksortFloat64(a, lo, lt - 1, ascending);
      lo = gt + 1;
    } else {
      if (gt + 1 < hi) _quicksortFloat64(a, gt + 1, hi, ascending);
      hi = lt - 1;
    }
  }
  // Insertion sort for small partition.
  if (ascending) {
    for (var i = lo + 1; i <= hi; i++) {
      final v = a[i];
      var j = i - 1;
      while (j >= lo && a[j] > v) {
        a[j + 1] = a[j];
        j--;
      }
      a[j + 1] = v;
    }
  } else {
    for (var i = lo + 1; i <= hi; i++) {
      final v = a[i];
      var j = i - 1;
      while (j >= lo && a[j] < v) {
        a[j + 1] = a[j];
        j--;
      }
      a[j + 1] = v;
    }
  }
}

double _median3Float64(double x, double y, double z) {
  if (x < y) {
    if (y < z) return y;
    return x < z ? z : x;
  }
  if (x < z) return x;
  return y < z ? z : y;
}

void _sortIntRange(List<int> a, int start, int end, bool ascending) {
  if (end - start <= 1) return;
  _quicksortInt(a, start, end - 1, ascending);
}

void _quicksortInt(List<int> a, int lo, int hi, bool ascending) {
  while (hi - lo > 16) {
    final mid = lo + ((hi - lo) >> 1);
    final x = a[lo];
    final y = a[mid];
    final z = a[hi];
    final pivot = x < y
        ? (y < z ? y : (x < z ? z : x))
        : (x < z ? x : (y < z ? z : y));
    var lt = lo;
    var i = lo;
    var gt = hi;
    if (ascending) {
      while (i <= gt) {
        final v = a[i];
        if (v < pivot) {
          a[i] = a[lt];
          a[lt] = v;
          lt++;
          i++;
        } else if (v > pivot) {
          a[i] = a[gt];
          a[gt] = v;
          gt--;
        } else {
          i++;
        }
      }
    } else {
      while (i <= gt) {
        final v = a[i];
        if (v > pivot) {
          a[i] = a[lt];
          a[lt] = v;
          lt++;
          i++;
        } else if (v < pivot) {
          a[i] = a[gt];
          a[gt] = v;
          gt--;
        } else {
          i++;
        }
      }
    }
    if (lt - lo < hi - gt) {
      if (lo < lt - 1) _quicksortInt(a, lo, lt - 1, ascending);
      lo = gt + 1;
    } else {
      if (gt + 1 < hi) _quicksortInt(a, gt + 1, hi, ascending);
      hi = lt - 1;
    }
  }
  if (ascending) {
    for (var i = lo + 1; i <= hi; i++) {
      final v = a[i];
      var j = i - 1;
      while (j >= lo && a[j] > v) {
        a[j + 1] = a[j];
        j--;
      }
      a[j + 1] = v;
    }
  } else {
    for (var i = lo + 1; i <= hi; i++) {
      final v = a[i];
      var j = i - 1;
      while (j >= lo && a[j] < v) {
        a[j + 1] = a[j];
        j--;
      }
      a[j + 1] = v;
    }
  }
}
