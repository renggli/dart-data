import '../layout.dart';
import '../tensor.dart';

/// Structural tensor manipulation and concatenation operations.
extension ManipulationTensorExtension<T> on Tensor<T> {
  /// Concatenates this tensor with [other] along [axis].
  ///
  /// Conceptually, this joins two tensors side-by-side or end-to-end along
  /// [axis].
  ///
  /// Formally, this forms a direct concatenation along coordinate axis `k`.
  ///
  /// ```dart
  /// final a = Tensor<int>.fromObject([[1, 2]]);
  /// final b = Tensor<int>.fromObject([[3, 4]]);
  /// final c = a.concatenate(b, axis: 0);
  /// // c has shape [2, 2] and values [[1, 2], [3, 4]]
  /// ```
  Tensor<T> concatenate(Tensor<T> other, {int axis = 0}) =>
      concatenateAll([this, other], axis: axis);

  /// Concatenates a list of [tensors] along the specified [axis].
  static Tensor<E> concatenateAll<E>(List<Tensor<E>> tensors, {int axis = 0}) {
    if (tensors.isEmpty) throw ArgumentError('Tensors list cannot be empty');
    final first = tensors.first;
    final rank = first.rank;
    final normalizedAxis = axis < 0 ? axis + rank : axis;
    if (normalizedAxis < 0 || normalizedAxis >= rank) {
      throw RangeError.value(axis, 'axis', 'Axis out of bounds [0, $rank)');
    }

    var axisTotal = 0;
    for (final tensor in tensors) {
      if (tensor.rank != rank) {
        throw ArgumentError(
          'All tensors must have rank $rank, got ${tensor.rank}',
        );
      }
      for (var i = 0; i < rank; i++) {
        if (i != normalizedAxis &&
            tensor.layout.shape[i] != first.layout.shape[i]) {
          throw ArgumentError(
            'Mismatched shape along non-concatenation axis $i',
          );
        }
      }
      axisTotal += tensor.layout.shape[normalizedAxis];
    }

    final outShape = List<int>.from(first.layout.shape);
    outShape[normalizedAxis] = axisTotal;

    final result = Tensor<E>.filled(
      first.type.defaultValue,
      shape: outShape,
      type: first.type,
    );
    final resultData = result.data;
    final outerDim = outShape
        .sublist(0, normalizedAxis)
        .fold(1, (prod, d) => prod * d);
    final innerDim = outShape
        .sublist(normalizedAxis + 1)
        .fold(1, (prod, d) => prod * d);
    final resultOuterStride = outShape[normalizedAxis] * innerDim;
    final resultStrides = result.layout.strides;

    var axisOffset = 0;
    for (final tensor in tensors) {
      final tLen = tensor.layout.shape[normalizedAxis];
      if (tLen == 0 || tensor.length == 0) {
        axisOffset += tLen;
        continue;
      }
      if (tensor.layout.isContiguous) {
        final tData = tensor.data;
        final tOffset = tensor.layout.offset;
        final sliceLen = tLen * innerDim;
        final tOuterStride = sliceLen;
        for (var o = 0; o < outerDim; o++) {
          final rStart = o * resultOuterStride + axisOffset * innerDim;
          final tStart = tOffset + o * tOuterStride;
          resultData.setRange(rStart, rStart + sliceLen, tData, tStart);
        }
      } else {
        _copyStrided(
          srcData: tensor.data,
          srcLayout: tensor.layout,
          dstData: resultData,
          dstBaseOffset: axisOffset * resultStrides[normalizedAxis],
          dstAxisStrides: resultStrides,
        );
      }
      axisOffset += tLen;
    }
    return result;
  }

  /// Stacks this tensor with [other] along a new [axis].
  ///
  /// Conceptually, this aligns tensors of identical shape along a newly created
  /// dimension [axis].
  ///
  /// Formally, this embeds the tensors into a new dimension axis.
  ///
  /// ```dart
  /// final a = Tensor<int>.fromObject([1, 2]);
  /// final b = Tensor<int>.fromObject([3, 4]);
  /// final c = a.stack(b, axis: 0);
  /// // c has shape [2, 2] and values [[1, 2], [3, 4]]
  /// ```
  Tensor<T> stack(Tensor<T> other, {int axis = 0}) =>
      stackAll([this, other], axis: axis);

  /// Stacks a list of [tensors] along a new [axis].
  static Tensor<E> stackAll<E>(List<Tensor<E>> tensors, {int axis = 0}) {
    if (tensors.isEmpty) throw ArgumentError('Tensors list cannot be empty');
    final first = tensors.first;
    final rank = first.rank;
    final newRank = rank + 1;
    final normalizedAxis = axis < 0 ? axis + newRank : axis;
    if (normalizedAxis < 0 || normalizedAxis >= newRank) {
      throw RangeError.value(axis, 'axis', 'Axis out of bounds [0, $newRank)');
    }

    for (final tensor in tensors) {
      if (!areShapesEqual(tensor.layout.shape, first.layout.shape)) {
        throw ArgumentError(
          'All tensors must have matching shape ${first.layout.shape}, got ${tensor.layout.shape}',
        );
      }
    }

    final outShape = List<int>.from(first.layout.shape);
    outShape.insert(normalizedAxis, tensors.length);

    final result = Tensor<E>.filled(
      first.type.defaultValue,
      shape: outShape,
      type: first.type,
    );
    final resultData = result.data;
    final outerDim = outShape
        .sublist(0, normalizedAxis)
        .fold(1, (prod, d) => prod * d);
    final innerDim = outShape
        .sublist(normalizedAxis + 1)
        .fold(1, (prod, d) => prod * d);
    final resultOuterStride = tensors.length * innerDim;
    final resultStrides = result.layout.strides;
    final dstMappedStrides = List<int>.generate(
      rank,
      (a) => resultStrides[a < normalizedAxis ? a : a + 1],
    );

    for (var i = 0; i < tensors.length; i++) {
      final tensor = tensors[i];
      if (tensor.length == 0) {
        continue;
      }
      if (tensor.layout.isContiguous) {
        final tData = tensor.data;
        final tOffset = tensor.layout.offset;
        final sliceLen = innerDim;
        for (var o = 0; o < outerDim; o++) {
          final rStart = o * resultOuterStride + i * innerDim;
          final tStart = tOffset + o * sliceLen;
          resultData.setRange(rStart, rStart + sliceLen, tData, tStart);
        }
      } else {
        _copyStrided(
          srcData: tensor.data,
          srcLayout: tensor.layout,
          dstData: resultData,
          dstBaseOffset: i * resultStrides[normalizedAxis],
          dstAxisStrides: dstMappedStrides,
        );
      }
    }
    return result;
  }

  /// Repeats this tensor along each axis according to [reps].
  ///
  /// Conceptually, this replicates the tensor repeatedly along each axis
  /// according to [reps].
  ///
  /// Formally, this computes the periodic extension along axes by [reps].
  ///
  /// ```dart
  /// final a = Tensor<int>.fromObject([1, 2]);
  /// final b = a.tile([2]);
  /// // b has shape [4] and values [1, 2, 1, 2]
  /// ```
  Tensor<T> tile(List<int> reps) {
    if (reps.length < rank) {
      throw ArgumentError(
        'reps length (${reps.length}) must be >= rank ($rank)',
      );
    }
    for (final rep in reps) {
      if (rep < 0) {
        throw ArgumentError.value(reps, 'reps', 'Repetitions must be >= 0');
      }
    }
    final paddedShape = [
      ...List<int>.filled(reps.length - rank, 1),
      ...layout.shape,
    ];
    final outShape = List<int>.generate(
      reps.length,
      (i) => paddedShape[i] * reps[i],
    );
    final result = Tensor<T>.filled(
      type.defaultValue,
      shape: outShape,
      type: type,
    );
    final numDims = reps.length;
    final totalElements = result.length;
    if (totalElements == 0) return result;

    final inDims = paddedShape;
    final inStrides = [
      ...List<int>.filled(reps.length - rank, 0),
      ...layout.strides,
    ];
    final inReset = [
      for (var d = 0; d < numDims; d++) -(inDims[d] - 1) * inStrides[d],
    ];

    final resultData = result.data;
    final thisData = data;
    var inOffset = layout.offset;
    final inCoords = List<int>.filled(numDims, 0);
    final outCoords = List<int>.filled(numDims, 0);

    for (var outOffset = 0; outOffset < totalElements; outOffset++) {
      resultData[outOffset] = thisData[inOffset];
      for (var d = numDims - 1; d >= 0; d--) {
        outCoords[d]++;
        if (++inCoords[d] == inDims[d]) {
          inCoords[d] = 0;
          inOffset += inReset[d];
        } else {
          inOffset += inStrides[d];
        }
        if (outCoords[d] < outShape[d]) {
          break;
        }
        outCoords[d] = 0;
      }
    }
    return result;
  }

  /// Pads this tensor with [fillValue] according to [padding] per dimension.
  ///
  /// Conceptually, this expands the boundaries of the tensor by padding with
  /// [fillValue].
  ///
  /// Formally, this embeds the tensor into an enlarged index domain with
  /// constant boundary values.
  ///
  /// ```dart
  /// final a = Tensor<int>.fromObject([1, 2]);
  /// final b = a.pad([[1, 1]], fillValue: 0);
  /// // b has shape [4] and values [0, 1, 2, 0]
  /// ```
  Tensor<T> pad(List<List<int>> padding, {T? fillValue}) {
    if (padding.length != rank) {
      throw ArgumentError('padding length must match rank $rank');
    }
    for (var i = 0; i < rank; i++) {
      final p = padding[i];
      if (p.length != 2 || p[0] < 0 || p[1] < 0) {
        throw ArgumentError.value(
          padding,
          'padding',
          'Each axis padding must be [before, after] with non-negative values',
        );
      }
    }
    final padVal = fillValue ?? type.defaultValue;
    final outShape = List<int>.generate(
      rank,
      (i) => layout.shape[i] + padding[i][0] + padding[i][1],
    );
    final result = Tensor<T>.filled(padVal, shape: outShape, type: type);
    final totalElements = length;
    if (totalElements == 0) return result;

    final resultStrides = result.layout.strides;
    var resultBaseOffset = 0;
    for (var i = 0; i < rank; i++) {
      resultBaseOffset += padding[i][0] * resultStrides[i];
    }

    _copyStrided(
      srcData: data,
      srcLayout: layout,
      dstData: result.data,
      dstBaseOffset: resultBaseOffset,
      dstAxisStrides: resultStrides,
    );
    return result;
  }

  /// Splits this tensor into [parts] equal chunks along [axis].
  ///
  /// Conceptually, this partitions the tensor into [parts] equally sized slices
  /// along [axis].
  ///
  /// Formally, this partitions the index domain along axis `k` into `p` equal
  /// subdomains.
  ///
  /// ```dart
  /// final a = Tensor<int>.fromObject([1, 2, 3, 4]);
  /// final parts = a.split(2);
  /// // parts has 2 tensors: [1, 2] and [3, 4]
  /// ```
  ///
  /// Throws [ArgumentError] if [parts] is not positive or if the dimension
  /// along [axis] is not evenly divisible by [parts].
  List<Tensor<T>> split(int parts, {int axis = 0}) {
    if (parts <= 0) {
      throw ArgumentError.value(
        parts,
        'parts',
        'Number of parts must be positive',
      );
    }
    final normAxis = axis < 0 ? axis + rank : axis;
    if (normAxis < 0 || normAxis >= rank) {
      throw RangeError.value(axis, 'axis', 'Axis out of bounds [0, $rank)');
    }
    final dim = shape[normAxis];
    if (dim % parts != 0) {
      throw ArgumentError(
        'Dimension size ($dim) along axis $axis must be divisible by parts ($parts)',
      );
    }
    final partSize = dim ~/ parts;
    return List<Tensor<T>>.generate(parts, (i) {
      final start = i * partSize;
      return getRange(axis: normAxis, start: start, end: start + partSize);
    });
  }

  /// Splits this tensor into chunks along [axis] with lengths given by
  /// [splitSizes].
  ///
  /// Conceptually, this partitions the tensor into slices along [axis] with
  /// lengths given by [splitSizes].
  ///
  /// Formally, this partitions the index domain along axis `k` according to the
  /// integer partition [splitSizes].
  ///
  /// ```dart
  /// final a = Tensor<int>.fromObject([1, 2, 3, 4, 5]);
  /// final parts = a.splitWithSizes([2, 3]);
  /// // parts has 2 tensors: [1, 2] and [3, 4, 5]
  /// ```
  ///
  /// Throws [ArgumentError] if any size in [splitSizes] is negative or if the
  /// sum of [splitSizes] does not match the dimension length along [axis].
  List<Tensor<T>> splitWithSizes(List<int> splitSizes, {int axis = 0}) {
    final normAxis = axis < 0 ? axis + rank : axis;
    if (normAxis < 0 || normAxis >= rank) {
      throw RangeError.value(axis, 'axis', 'Axis out of bounds [0, $rank)');
    }
    var sum = 0;
    for (final size in splitSizes) {
      if (size < 0) {
        throw ArgumentError.value(
          size,
          'splitSizes',
          'Split sizes must be non-negative',
        );
      }
      sum += size;
    }
    final dim = shape[normAxis];
    if (sum != dim) {
      throw ArgumentError(
        'Sum of splitSizes ($sum) must equal dimension size ($dim) along axis $axis',
      );
    }
    final result = <Tensor<T>>[];
    var currentOffset = 0;
    for (final size in splitSizes) {
      result.add(
        getRange(
          axis: normAxis,
          start: currentOffset,
          end: currentOffset + size,
        ),
      );
      currentOffset += size;
    }
    return result;
  }

  /// Selects elements where [mask] is `true`, returning a flat 1D [Tensor].
  ///
  /// Throws an [ArgumentError] if [mask] does not have the same [shape] as
  /// this tensor.
  Tensor<T> filter(Tensor<bool> mask) {
    if (!areShapesEqual(shape, mask.shape)) {
      throw ArgumentError(
        'Mask shape ${mask.shape} must match tensor shape $shape',
      );
    }
    if (length == 0) {
      return Tensor<T>.internal(
        type: type,
        layout: Layout.empty,
        data: type.newList(0),
      );
    }
    if (layout.isContiguous && mask.layout.isContiguous) {
      final len = length;
      final srcData = data;
      final maskData = mask.data;
      final srcOff = offset;
      final maskOff = mask.offset;
      var count = 0;
      for (var i = 0; i < len; i++) {
        if (maskData[maskOff + i]) count++;
      }
      final outData = type.newList(count);
      var outIdx = 0;
      for (var i = 0; i < len; i++) {
        if (maskData[maskOff + i]) {
          outData[outIdx++] = srcData[srcOff + i];
        }
      }
      return Tensor<T>.internal(
        type: type,
        layout: Layout(shape: [count]),
        data: outData,
      );
    }
    final kept = <T>[];
    final valIt = layout.indices.iterator;
    final maskIt = mask.layout.indices.iterator;
    while (valIt.moveNext() && maskIt.moveNext()) {
      if (mask.data[maskIt.current]) {
        kept.add(data[valIt.current]);
      }
    }
    final outData = type.newList(kept.length);
    for (var i = 0; i < kept.length; i++) {
      outData[i] = kept[i];
    }
    return Tensor<T>.internal(
      type: type,
      layout: Layout(shape: [kept.length]),
      data: outData,
    );
  }

  /// Gathers elements along [axis] at positions given by [indices].
  ///
  /// The [indices] tensor must have the same [rank] as this tensor and match
  /// every dimension size except along [axis]. Negative indices wrap relative
  /// to `shape[axis]`.
  Tensor<T> gather(int axis, Tensor<int> indices) {
    final normAxis = _normalizeManipulationAxis(axis, rank);
    if (indices.rank != rank) {
      throw ArgumentError(
        'indices rank (${indices.rank}) must match tensor rank ($rank)',
      );
    }
    for (var d = 0; d < rank; d++) {
      if (d != normAxis && indices.shape[d] != shape[d]) {
        throw ArgumentError(
          'indices shape ${indices.shape} must match tensor shape $shape on non-gather axis $d',
        );
      }
    }

    final outShape = List<int>.from(indices.shape);
    final outLen = indices.length;
    final outData = type.newList(outLen);
    if (outLen == 0) {
      return Tensor<T>.internal(
        type: type,
        layout: Layout(shape: outShape),
        data: outData,
      );
    }

    final axisDim = shape[normAxis];
    final axisStride = strides[normAxis];
    final srcNoAxisStrides = List<int>.from(strides)..[normAxis] = 0;
    final srcReset = [
      for (var d = 0; d < rank; d++) -(outShape[d] - 1) * srcNoAxisStrides[d],
    ];
    final idxStrides = indices.strides;
    final idxReset = [
      for (var d = 0; d < rank; d++) -(outShape[d] - 1) * idxStrides[d],
    ];

    final coords = List<int>.filled(rank, 0);
    var srcBaseOffset = offset;
    var idxOffset = indices.offset;
    final srcData = data;
    final idxData = indices.data;

    for (var outOffset = 0; outOffset < outLen; outOffset++) {
      final rawIdx = idxData[idxOffset];
      final resolved = rawIdx < 0 ? rawIdx + axisDim : rawIdx;
      if (resolved < 0 || resolved >= axisDim) {
        throw RangeError.range(rawIdx, -axisDim, axisDim - 1, 'indices');
      }
      outData[outOffset] = srcData[srcBaseOffset + resolved * axisStride];
      for (var d = rank - 1; d >= 0; d--) {
        if (++coords[d] < outShape[d]) {
          srcBaseOffset += srcNoAxisStrides[d];
          idxOffset += idxStrides[d];
          break;
        }
        coords[d] = 0;
        srcBaseOffset += srcReset[d];
        idxOffset += idxReset[d];
      }
    }

    return Tensor<T>.internal(
      type: type,
      layout: Layout(shape: outShape),
      data: outData,
    );
  }

  /// Returns a copy of this tensor with [values] scattered along [axis] at
  /// positions given by [indices].
  ///
  /// Throws an [ArgumentError] if [indices] and [values] shapes differ, if
  /// `indices.rank != rank`, or if non-[axis] dimensions differ from [shape].
  Tensor<T> scatter(int axis, Tensor<int> indices, Tensor<T> values) {
    final normAxis = _normalizeManipulationAxis(axis, rank);
    if (indices.rank != rank) {
      throw ArgumentError(
        'indices rank (${indices.rank}) must match tensor rank ($rank)',
      );
    }
    if (!areShapesEqual(indices.shape, values.shape)) {
      throw ArgumentError(
        'indices shape ${indices.shape} must match values shape ${values.shape}',
      );
    }
    for (var d = 0; d < rank; d++) {
      if (d != normAxis && indices.shape[d] != shape[d]) {
        throw ArgumentError(
          'indices shape ${indices.shape} must match tensor shape $shape on non-scatter axis $d',
        );
      }
    }

    final result = copy();
    final total = indices.length;
    if (total == 0) return result;

    final iterShape = indices.shape;
    final axisDim = shape[normAxis];
    final outAxisStride = result.strides[normAxis];
    final outNoAxisStrides = List<int>.from(result.strides)..[normAxis] = 0;
    final outReset = [
      for (var d = 0; d < rank; d++) -(iterShape[d] - 1) * outNoAxisStrides[d],
    ];
    final idxStrides = indices.strides;
    final idxReset = [
      for (var d = 0; d < rank; d++) -(iterShape[d] - 1) * idxStrides[d],
    ];
    final valStrides = values.strides;
    final valReset = [
      for (var d = 0; d < rank; d++) -(iterShape[d] - 1) * valStrides[d],
    ];

    final coords = List<int>.filled(rank, 0);
    var outBaseOffset = result.offset;
    var idxOffset = indices.offset;
    var valOffset = values.offset;
    final outData = result.data;
    final idxData = indices.data;
    final valData = values.data;

    for (var step = 0; step < total; step++) {
      final rawIdx = idxData[idxOffset];
      final resolved = rawIdx < 0 ? rawIdx + axisDim : rawIdx;
      if (resolved < 0 || resolved >= axisDim) {
        throw RangeError.range(rawIdx, -axisDim, axisDim - 1, 'indices');
      }
      outData[outBaseOffset + resolved * outAxisStride] = valData[valOffset];
      for (var d = rank - 1; d >= 0; d--) {
        if (++coords[d] < iterShape[d]) {
          outBaseOffset += outNoAxisStrides[d];
          idxOffset += idxStrides[d];
          valOffset += valStrides[d];
          break;
        }
        coords[d] = 0;
        outBaseOffset += outReset[d];
        idxOffset += idxReset[d];
        valOffset += valReset[d];
      }
    }

    return result;
  }

  /// Selects elements by [indices] along [axis], or from the flattened tensor
  /// when [axis] is `null`.
  ///
  /// The output shape replaces dimension [axis] with `indices.shape` (or equals
  /// `indices.shape` when [axis] is `null`). Negative indices wrap relative to
  /// the indexed dimension.
  Tensor<T> take(Tensor<int> indices, {int? axis}) {
    if (axis == null) {
      final flatLen = length;
      final outShape = List<int>.from(indices.shape);
      final outLen = indices.length;
      final outData = type.newList(outLen);
      if (outLen == 0) {
        return Tensor<T>.internal(
          type: type,
          layout: Layout(shape: outShape),
          data: outData,
        );
      }
      if (flatLen == 0) {
        throw RangeError('Cannot take non-empty indices from an empty tensor');
      }
      final srcContiguous = layout.isContiguous ? data : toFlatList();
      final baseOff = layout.isContiguous ? offset : 0;
      var outPos = 0;
      for (final rawIdx in indices.values) {
        final resolved = rawIdx < 0 ? rawIdx + flatLen : rawIdx;
        if (resolved < 0 || resolved >= flatLen) {
          throw RangeError.range(rawIdx, -flatLen, flatLen - 1, 'indices');
        }
        outData[outPos++] = srcContiguous[baseOff + resolved];
      }
      return Tensor<T>.internal(
        type: type,
        layout: Layout(shape: outShape),
        data: outData,
      );
    }

    final normAxis = _normalizeManipulationAxis(axis, rank);
    final axisDim = shape[normAxis];
    final outShape = [
      ...shape.sublist(0, normAxis),
      ...indices.shape,
      ...shape.sublist(normAxis + 1),
    ];
    final outLayout = Layout(shape: outShape);
    final outLen = outLayout.length;
    final outData = type.newList(outLen);
    if (outLen == 0) {
      // Still validate indices when indices is non-empty but another axis is 0
      if (indices.isNotEmpty) {
        if (axisDim == 0) {
          throw RangeError('Cannot take non-empty indices from an empty axis');
        }
        for (final rawIdx in indices.values) {
          final resolved = rawIdx < 0 ? rawIdx + axisDim : rawIdx;
          if (resolved < 0 || resolved >= axisDim) {
            throw RangeError.range(rawIdx, -axisDim, axisDim - 1, 'indices');
          }
        }
      }
      return Tensor<T>.internal(type: type, layout: outLayout, data: outData);
    }
    if (axisDim == 0) {
      throw RangeError('Cannot take non-empty indices from an empty axis');
    }

    final resolvedIndices = List<int>.filled(indices.length, 0);
    var k = 0;
    for (final rawIdx in indices.values) {
      final resolved = rawIdx < 0 ? rawIdx + axisDim : rawIdx;
      if (resolved < 0 || resolved >= axisDim) {
        throw RangeError.range(rawIdx, -axisDim, axisDim - 1, 'indices');
      }
      resolvedIndices[k++] = resolved;
    }

    final outerDim = shape.sublist(0, normAxis).fold(1, (p, d) => p * d);
    final innerDim = shape.sublist(normAxis + 1).fold(1, (p, d) => p * d);
    final idxCount = resolvedIndices.length;

    if (layout.isContiguous) {
      final srcData = data;
      final srcOff = offset;
      final srcOuterStride = axisDim * innerDim;
      var dstPos = 0;
      for (var o = 0; o < outerDim; o++) {
        final oBase = srcOff + o * srcOuterStride;
        for (var m = 0; m < idxCount; m++) {
          final sBase = oBase + resolvedIndices[m] * innerDim;
          outData.setRange(dstPos, dstPos + innerDim, srcData, sBase);
          dstPos += innerDim;
        }
      }
    } else {
      final srcKey = List<int>.filled(rank, 0);
      final outCoords = List<int>.filled(rank + indices.rank - 1, 0);
      final outRank = outCoords.length;
      final idxRank = indices.rank;
      for (var pos = 0; pos < outLen; pos++) {
        for (var d = 0; d < normAxis; d++) {
          srcKey[d] = outCoords[d];
        }
        var flatM = 0;
        for (var d = 0; d < idxRank; d++) {
          flatM = flatM * indices.shape[d] + outCoords[normAxis + d];
        }
        srcKey[normAxis] = resolvedIndices[flatM];
        for (var d = normAxis + 1; d < rank; d++) {
          srcKey[d] = outCoords[d + idxRank - 1];
        }
        outData[pos] = data[layout.toIndex(srcKey)];
        for (var d = outRank - 1; d >= 0; d--) {
          if (++outCoords[d] < outShape[d]) break;
          outCoords[d] = 0;
        }
      }
    }

    return Tensor<T>.internal(type: type, layout: outLayout, data: outData);
  }

  /// Repeats each element [repeats] times along [axis], or flattened when
  /// [axis] is `null`.
  ///
  /// Throws an [ArgumentError] if [repeats] is negative.
  Tensor<T> repeat(int repeats, {int? axis}) {
    if (repeats < 0) {
      throw ArgumentError.value(repeats, 'repeats', 'Repeats must be >= 0');
    }
    if (axis == null) {
      final outLen = length * repeats;
      final outData = type.newList(outLen);
      if (outLen > 0) {
        var pos = 0;
        for (final value in values) {
          for (var r = 0; r < repeats; r++) {
            outData[pos++] = value;
          }
        }
      }
      return Tensor<T>.internal(
        type: type,
        layout: Layout(shape: [outLen]),
        data: outData,
      );
    }

    final normAxis = _normalizeManipulationAxis(axis, rank);
    final outShape = List<int>.from(shape);
    outShape[normAxis] = shape[normAxis] * repeats;
    final outLayout = Layout(shape: outShape);
    final outData = type.newList(outLayout.length);
    if (outLayout.length == 0) {
      return Tensor<T>.internal(type: type, layout: outLayout, data: outData);
    }

    final contiguous = layout.isContiguous ? this : copy();
    final outerDim = shape.sublist(0, normAxis).fold(1, (p, d) => p * d);
    final axisDim = shape[normAxis];
    final innerDim = shape.sublist(normAxis + 1).fold(1, (p, d) => p * d);
    final srcData = contiguous.data;
    final srcOff = contiguous.offset;
    var dstPos = 0;
    for (var o = 0; o < outerDim; o++) {
      for (var a = 0; a < axisDim; a++) {
        final sBase = srcOff + (o * axisDim + a) * innerDim;
        for (var r = 0; r < repeats; r++) {
          outData.setRange(dstPos, dstPos + innerDim, srcData, sBase);
          dstPos += innerDim;
        }
      }
    }

    return Tensor<T>.internal(type: type, layout: outLayout, data: outData);
  }

  static void _copyStrided<E>({
    required List<E> srcData,
    required Layout srcLayout,
    required List<E> dstData,
    required int dstBaseOffset,
    required List<int> dstAxisStrides,
  }) {
    final r = srcLayout.rank;
    final total = srcLayout.length;
    if (r == 0) {
      dstData[dstBaseOffset] = srcData[srcLayout.offset];
      return;
    }
    final shape = srcLayout.shape;
    final srcStrides = srcLayout.strides;
    final srcReset = [
      for (var d = 0; d < r; d++) -(shape[d] - 1) * srcStrides[d],
    ];
    final dstReset = [
      for (var d = 0; d < r; d++) -(shape[d] - 1) * dstAxisStrides[d],
    ];
    final coords = List<int>.filled(r, 0);
    var srcOffset = srcLayout.offset;
    var dstOffset = dstBaseOffset;

    for (var step = 0; step < total; step++) {
      dstData[dstOffset] = srcData[srcOffset];
      for (var d = r - 1; d >= 0; d--) {
        if (++coords[d] < shape[d]) {
          srcOffset += srcStrides[d];
          dstOffset += dstAxisStrides[d];
          break;
        }
        coords[d] = 0;
        srcOffset += srcReset[d];
        dstOffset += dstReset[d];
      }
    }
  }

  static int _normalizeManipulationAxis(int axis, int rank) {
    if (rank == 0) {
      throw ArgumentError('Operation requires tensor rank >= 1');
    }
    final normalized = axis < 0 ? axis + rank : axis;
    if (normalized < 0 || normalized >= rank) {
      throw RangeError.range(axis, -rank, rank - 1, 'axis');
    }
    return normalized;
  }
}
