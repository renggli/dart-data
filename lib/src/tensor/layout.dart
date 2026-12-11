import 'dart:typed_data';

/// Range and step specification along an axis for multi-axis tensor slicing.
final class Slice {
  /// Creates a slice with optional [start], [end], and [step].
  const new({this.start, this.end, this.step = 1})
    : assert(step != 0, 'Slice step cannot be zero');

  /// A slice that selects all elements along an axis.
  static const all = Slice();

  /// Starting index along the axis (inclusive), or `null` for default.
  final int? start;

  /// Ending index along the axis (exclusive), or `null` for default.
  final int? end;

  /// Stride step along the axis. Defaults to `1`. Cannot be `0`.
  final int step;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Slice &&
          other.start == start &&
          other.end == end &&
          other.step == step;

  @override
  int get hashCode => Object.hash(start, end, step);

  @override
  String toString() => 'Slice($start, $end, $step)';
}

/// Immutable multi-dimensional layout descriptor with strided coordinate
/// mapping.
///
/// Conceptually, a layout specifies how a grid of dimensions (like 2 rows and 3
/// columns) maps into a single flat list in computer memory.
///
/// Formally, this defines an affine coordinate chart
/// `φ(k_0, ..., k_{n-1}) = offset + ∑_{i=0}^{n-1} k_i * s_i`.
///
/// ```dart
/// final layout = Layout(shape: [2, 3]);
/// final index = layout.toIndex([1, 2]); // 5
/// ```
final class Layout {
  /// Creates a strided multi-dimensional layout descriptor.
  ///
  /// Computes canonical row-major strides if [strides] is omitted.
  ///
  /// ```dart
  /// final layout = Layout(shape: [2, 3]);
  /// // layout.rank == 2, layout.length == 6, layout.strides == [3, 1]
  /// ```
  factory({Iterable<int>? shape, Iterable<int>? strides, int offset = 0}) {
    if (offset < 0) {
      throw ArgumentError.value(
        offset,
        'offset',
        'Offset must be non-negative',
      );
    }
    final shapeList = shape == null
        ? Int32List(0)
        : Int32List.fromList(shape.toList());
    for (final dim in shapeList) {
      if (dim < 0) {
        throw ArgumentError(
          'Shape dimensions must be non-negative: $shapeList',
        );
      }
    }
    final rank = shapeList.length;
    var length = 1;
    for (var i = 0; i < rank; i++) {
      length *= shapeList[i];
    }
    Int32List str;
    if (strides != null) {
      str = Int32List.fromList(strides.toList());
      if (str.length != rank) {
        throw ArgumentError(
          'Strides length (${str.length}) must match rank ($rank)',
        );
      }
    } else {
      str = Int32List(rank);
      var currentStride = 1;
      for (var i = rank - 1; i >= 0; i--) {
        str[i] = currentStride;
        currentStride *= shapeList[i];
      }
    }

    var isContiguous = true;
    if (rank > 0 && length > 0) {
      var expectedStride = 1;
      for (var i = rank - 1; i >= 0; i--) {
        if (str[i] <= 0 || (shapeList[i] > 1 && str[i] != expectedStride)) {
          isContiguous = false;
          break;
        }
        expectedStride *= shapeList[i];
      }
      if (isContiguous) {
        var canonicalStride = 1;
        for (var i = rank - 1; i >= 0; i--) {
          if (shapeList[i] <= 1) {
            str[i] = canonicalStride;
          }
          canonicalStride *= shapeList[i];
        }
      }
    }

    return Layout._(
      rank: rank,
      length: length,
      offset: offset,
      shape: shapeList.asUnmodifiableView(),
      strides: str.asUnmodifiableView(),
      isContiguous: isContiguous,
    );
  }

  const new _({
    required this.rank,
    required this.length,
    required this.offset,
    required this.shape,
    required this.strides,
    required this.isContiguous,
  });

  /// An empty layout with shape `[0]` and length `0`.
  static final Layout empty = Layout(shape: const [0]);

  /// The number of dimensions (axes) in this layout.
  final int rank;

  /// The total number of elements spanning this layout.
  final int length;

  /// Whether this layout contains zero elements (`length == 0`).
  bool get isEmpty => length == 0;

  /// Whether this layout contains at least one element (`length > 0`).
  bool get isNotEmpty => length > 0;

  /// The starting linear buffer offset for the origin key.
  final int offset;

  /// The dimension size along each axis.
  final List<int> shape;

  /// The step size in linear buffer indices per unit step along each axis.
  final List<int> strides;

  /// Whether the layout visits elements in contiguous row-major memory order.
  final bool isContiguous;

  /// The minimum and maximum linear buffer indices reachable by this layout.
  ({int minOffset, int maxOffset}) get memorySpan {
    var minIdx = offset;
    var maxIdx = offset;
    if (length > 0) {
      for (var i = 0; i < rank; i++) {
        final dim = shape[i];
        if (dim > 1) {
          final s = strides[i];
          if (s > 0) {
            maxIdx += (dim - 1) * s;
          } else if (s < 0) {
            minIdx += (dim - 1) * s;
          }
        }
      }
    }
    return (minOffset: minIdx, maxOffset: maxIdx);
  }

  /// Converts an N-dimensional [key] into a flat buffer index.
  ///
  /// Conceptually, this maps an N-dimensional coordinate (such as
  /// `[row, column]`) to its corresponding offset within the underlying flat
  /// storage buffer.
  ///
  /// Formally, this computes `offset + ∑_{i=0}^{n-1} k_i * s_i`.
  ///
  /// ```dart
  /// final layout = Layout(shape: [2, 3]);
  /// final idx = layout.toIndex([1, 2]); // 5
  /// ```
  int toIndex(List<int> key) {
    if (key.length != rank) {
      throw ArgumentError('Key length (${key.length}) must match rank ($rank)');
    }
    var index = offset;
    for (var i = 0; i < rank; i++) {
      final k = key[i];
      final dim = shape[i];
      final normalizedK = k < 0 ? k + dim : k;
      if (normalizedK < 0 || normalizedK >= dim) {
        throw RangeError.value(
          k,
          'key[$i]',
          'Index out of bounds for axis $i of size $dim',
        );
      }
      index += normalizedK * strides[i];
    }
    return index;
  }

  /// Converts a flat index (`0` to `length - 1`) to an N-dimensional key.
  List<int> toKey(int linearIndex) {
    if (linearIndex < 0 || linearIndex >= length) {
      throw RangeError.range(linearIndex, 0, length - 1, 'linearIndex');
    }
    final key = List<int>.filled(rank, 0);
    var remaining = linearIndex;
    for (var i = rank - 1; i >= 0; i--) {
      final dim = shape[i];
      key[i] = remaining % dim;
      remaining ~/= dim;
    }
    return key;
  }

  /// Slices the first axis at [index].
  Layout operator [](int index) {
    if (rank == 0) throw StateError('Cannot slice 0-rank layout');
    final dim = shape[0];
    final normalized = index < 0 ? index + dim : index;
    if (normalized < 0 || normalized >= dim) {
      throw RangeError.range(index, 0, dim - 1, 'index');
    }
    return Layout(
      shape: shape.skip(1),
      strides: strides.skip(1),
      offset: offset + normalized * strides[0],
    );
  }

  /// Transposes the layout by permuting the axes.
  Layout transpose({List<int>? axes}) {
    final perm = axes != null
        ? List<int>.from(axes)
        : List<int>.generate(rank, (i) => rank - 1 - i);
    if (perm.length != rank) {
      throw ArgumentError(
        'Permutation length (${perm.length}) must match rank ($rank)',
      );
    }
    final seen = List<bool>.filled(rank, false);
    for (var i = 0; i < rank; i++) {
      final axis = perm[i];
      final normAxis = _normalizeAxis(axis, rank, 'axes');
      if (seen[normAxis]) {
        throw ArgumentError('Duplicate axis $axis in permutation: $axes');
      }
      seen[normAxis] = true;
      perm[i] = normAxis;
    }
    final newShape = List<int>.generate(rank, (i) => shape[perm[i]]);
    final newStrides = List<int>.generate(rank, (i) => strides[perm[i]]);
    return Layout(shape: newShape, strides: newStrides, offset: offset);
  }

  /// Swaps two axes [axis1] and [axis2] (supporting negative indexing).
  Layout swapAxes(int axis1, int axis2) {
    final norm1 = _normalizeAxis(axis1, rank, 'axis1');
    final norm2 = _normalizeAxis(axis2, rank, 'axis2');
    if (norm1 == norm2) return this;
    final newShape = List<int>.from(shape);
    final newStrides = List<int>.from(strides);
    final tmpShape = newShape[norm1];
    newShape[norm1] = newShape[norm2];
    newShape[norm2] = tmpShape;
    final tmpStride = newStrides[norm1];
    newStrides[norm1] = newStrides[norm2];
    newStrides[norm2] = tmpStride;
    return Layout(shape: newShape, strides: newStrides, offset: offset);
  }

  /// Removes axes of length `1`.
  ///
  /// When [axis] is provided, only that axis (supporting negative indexing) is
  /// removed and an [ArgumentError] is thrown if `shape[axis] != 1`.
  Layout squeeze({int? axis}) {
    if (axis != null) {
      final normAxis = _normalizeAxis(axis, rank, 'axis');
      if (shape[normAxis] != 1) {
        throw ArgumentError.value(
          axis,
          'axis',
          'Cannot squeeze axis $axis of length ${shape[normAxis]} != 1',
        );
      }
      final newShape = <int>[];
      final newStrides = <int>[];
      for (var i = 0; i < rank; i++) {
        if (i != normAxis) {
          newShape.add(shape[i]);
          newStrides.add(strides[i]);
        }
      }
      return Layout(shape: newShape, strides: newStrides, offset: offset);
    }
    final newShape = <int>[];
    final newStrides = <int>[];
    for (var i = 0; i < rank; i++) {
      if (shape[i] != 1) {
        newShape.add(shape[i]);
        newStrides.add(strides[i]);
      }
    }
    if (newShape.length == rank) return this;
    return Layout(shape: newShape, strides: newStrides, offset: offset);
  }

  /// Inserts a singleton axis of length `1` at [axis] (supporting negative
  /// indexing in `[-rank - 1, rank]`).
  Layout unsqueeze(int axis) {
    final newRank = rank + 1;
    final normAxis = _normalizeAxis(axis, newRank, 'axis');
    final newShape = List<int>.from(shape)..insert(normAxis, 1);
    if (isContiguous) {
      return Layout(shape: newShape, offset: offset);
    }
    final insertedStride =
        normAxis < rank && shape[normAxis] > 0 && strides[normAxis] > 0
        ? shape[normAxis] * strides[normAxis]
        : 1;
    final newStrides = List<int>.from(strides)
      ..insert(normAxis, insertedStride);
    return Layout(shape: newShape, strides: newStrides, offset: offset);
  }

  /// Reshapes this contiguous layout to a [newShape].
  Layout reshape(List<int> newShape) {
    var newLength = 1;
    var inferredIndex = -1;
    for (var i = 0; i < newShape.length; i++) {
      final dim = newShape[i];
      if (dim == -1) {
        if (inferredIndex != -1) {
          throw ArgumentError('Can only infer one dimension');
        }
        inferredIndex = i;
      } else if (dim < 0) {
        throw ArgumentError(
          'Shape dimensions must be non-negative or -1: $newShape',
        );
      } else {
        newLength *= dim;
      }
    }
    final effectiveShape = List<int>.from(newShape);
    if (inferredIndex != -1) {
      if (newLength == 0) {
        throw ArgumentError.value(
          newShape,
          'newShape',
          'Cannot infer dimension (-1) when another dimension is 0',
        );
      }
      if (length % newLength != 0) {
        throw ArgumentError(
          'Cannot reshape tensor of length $length into $newShape',
        );
      }
      effectiveShape[inferredIndex] = length ~/ newLength;
      newLength = length;
    }
    if (newLength != length) {
      throw ArgumentError('Total elements must match: $length != $newLength');
    }
    if (!isContiguous) {
      throw StateError('Cannot reshape a non-contiguous layout without copy');
    }
    return Layout(shape: effectiveShape, offset: offset);
  }

  /// Flips layout along the specified [axis].
  Layout flip({int axis = 0}) {
    final normAxis = _normalizeAxis(axis, rank, 'axis');
    final dim = shape[normAxis];
    if (dim <= 1) return this;
    final newStrides = List<int>.from(strides);
    newStrides[normAxis] = -strides[normAxis];
    final newOffset = offset + (dim - 1) * strides[normAxis];
    return Layout(shape: shape, strides: newStrides, offset: newOffset);
  }

  /// Broadcasts this layout with [other] to a common shape.
  ({Layout self, Layout other}) broadcast(Layout other) {
    final maxRank = rank > other.rank ? rank : other.rank;
    final outShape = List<int>.filled(maxRank, 0);
    final thisStrides = List<int>.filled(maxRank, 0);
    final otherStrides = List<int>.filled(maxRank, 0);

    for (var i = 0; i < maxRank; i++) {
      final thisIdx = rank - 1 - i;
      final otherIdx = other.rank - 1 - i;
      final thisDim = thisIdx >= 0 ? shape[thisIdx] : 1;
      final otherDim = otherIdx >= 0 ? other.shape[otherIdx] : 1;

      if (thisDim != otherDim && thisDim != 1 && otherDim != 1) {
        throw ArgumentError(
          'Incompatible shapes for broadcasting: $shape and ${other.shape}',
        );
      }

      final outDim = thisDim == 1 ? otherDim : thisDim;
      outShape[maxRank - 1 - i] = outDim;

      thisStrides[maxRank - 1 - i] = thisDim == 1
          ? 0
          : (thisIdx >= 0 ? strides[thisIdx] : 0);
      otherStrides[maxRank - 1 - i] = otherDim == 1
          ? 0
          : (otherIdx >= 0 ? other.strides[otherIdx] : 0);
    }

    final outThis = Layout(
      shape: outShape,
      strides: thisStrides,
      offset: offset,
    );
    final outOther = Layout(
      shape: outShape,
      strides: otherStrides,
      offset: other.offset,
    );
    return (self: outThis, other: outOther);
  }

  /// Slices a range along [axis].
  Layout getRange({required int axis, int? start, int? end, int step = 1}) {
    final normAxis = _normalizeAxis(axis, rank, 'axis');
    final dim = shape[normAxis];
    final startIdx = start ?? 0;
    final endIdx = end ?? dim;
    if (startIdx < 0 || startIdx > dim) {
      throw RangeError.range(startIdx, 0, dim, 'start');
    }
    if (endIdx < startIdx || endIdx > dim) {
      throw RangeError.range(endIdx, startIdx, dim, 'end');
    }
    if (step <= 0) throw ArgumentError.value(step, 'step', 'Must be positive');

    final newShape = List<int>.from(shape);
    final newStrides = List<int>.from(strides);
    final count = ((endIdx - startIdx) + step - 1) ~/ step;
    newShape[normAxis] = count;
    newStrides[normAxis] = strides[normAxis] * step;
    final newOffset = count > 0
        ? offset + startIdx * strides[normAxis]
        : offset;

    return Layout(shape: newShape, strides: newStrides, offset: newOffset);
  }

  /// Returns a strided sub-layout specified by [slices] along each axis.
  ///
  /// Missing trailing slices default to [Slice.all]. Negative indices wrap
  /// around from the end of the dimension, and out-of-bounds indices are
  /// clamped conforming to Python/NumPy slicing rules.
  Layout slice(List<Slice> slices) {
    if (slices.length > rank) {
      throw ArgumentError(
        'Number of slices (${slices.length}) cannot exceed rank ($rank)',
      );
    }
    var newOffset = offset;
    final newShape = List<int>.filled(rank, 0);
    final newStrides = List<int>.filled(rank, 0);

    for (var i = 0; i < rank; i++) {
      final slice = i < slices.length ? slices[i] : Slice.all;
      final step = slice.step;
      if (step == 0) {
        // coverage:ignore-start
        throw ArgumentError.value(step, 'step', 'Slice step cannot be zero');
        // coverage:ignore-end
      }

      final dim = shape[i];
      final stride = strides[i];
      final start = slice.start;
      final end = slice.end;
      int startIdx;
      int endIdx;
      int count;

      if (step > 0) {
        if (start == null) {
          startIdx = 0;
        } else {
          startIdx = start < 0 ? start + dim : start;
          if (startIdx < 0) startIdx = 0;
          if (startIdx > dim) startIdx = dim;
        }

        if (end == null) {
          endIdx = dim;
        } else {
          endIdx = end < 0 ? end + dim : end;
          if (endIdx < 0) endIdx = 0;
          if (endIdx > dim) endIdx = dim;
        }

        count = startIdx >= endIdx ? 0 : (endIdx - startIdx + step - 1) ~/ step;
      } else {
        if (start == null) {
          startIdx = dim - 1;
        } else {
          startIdx = start < 0 ? start + dim : start;
          if (startIdx < -1) startIdx = -1;
          if (startIdx >= dim) startIdx = dim - 1;
        }

        if (end == null) {
          endIdx = -1;
        } else {
          endIdx = end < 0 ? end + dim : end;
          if (endIdx < -1) endIdx = -1;
          if (endIdx >= dim) endIdx = dim - 1;
        }

        final s = -step;
        count = startIdx <= endIdx ? 0 : (startIdx - endIdx + s - 1) ~/ s;
      }

      newShape[i] = count;
      newStrides[i] = stride * step;
      if (count > 0) {
        newOffset += startIdx * stride;
      }
    }

    return Layout(shape: newShape, strides: newStrides, offset: newOffset);
  }

  /// All index offsets in the underlying buffer.
  Iterable<int> get indices sync* {
    if (length == 0) return;
    if (rank == 0) {
      yield offset;
      return;
    }
    if (isContiguous) {
      for (var i = 0; i < length; i++) {
        yield offset + i;
      }
      return;
    }
    final current = List<int>.filled(rank, 0);
    var currentIndex = offset;
    while (true) {
      yield currentIndex;
      var pos = rank - 1;
      while (pos >= 0) {
        current[pos]++;
        currentIndex += strides[pos];
        if (current[pos] < shape[pos]) {
          break;
        }
        currentIndex -= current[pos] * strides[pos];
        current[pos] = 0;
        pos--;
      }
      if (pos < 0) break;
    }
  }

  /// All multi-dimensional coordinate keys.
  Iterable<List<int>> get keys sync* {
    if (length == 0) return;
    if (rank == 0) {
      yield const [];
      return;
    }
    final current = List<int>.filled(rank, 0);
    while (true) {
      yield List<int>.from(current);
      var pos = rank - 1;
      while (pos >= 0) {
        current[pos]++;
        if (current[pos] < shape[pos]) {
          break;
        }
        current[pos] = 0;
        pos--;
      }
      if (pos < 0) break;
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Layout) return false;
    if (rank != other.rank ||
        offset != other.offset ||
        length != other.length) {
      return false;
    }
    for (var i = 0; i < rank; i++) {
      if (shape[i] != other.shape[i] || strides[i] != other.strides[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode {
    var hash = Object.hash(rank, length, offset);
    for (var i = 0; i < rank; i++) {
      hash = Object.hash(hash, shape[i], strides[i]);
    }
    return hash;
  }

  @override
  String toString() =>
      'Layout(rank: $rank, length: $length, offset: $offset, shape: $shape, strides: $strides, isContiguous: $isContiguous)';

  static int _normalizeAxis(int axis, int rank, String name) {
    final normalized = axis < 0 ? axis + rank : axis;
    if (normalized < 0 || normalized >= rank) {
      throw RangeError.value(axis, name, 'Out of bounds [0, $rank)');
    }
    return normalized;
  }
}

/// Returns whether two shapes [a] and [b] are structurally identical.
bool areShapesEqual(List<int> a, List<int> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
