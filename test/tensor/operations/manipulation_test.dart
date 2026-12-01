import 'package:checks/checks.dart';
import 'package:data/tensor.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Slice', () {
    test('defaults and Slice.all', () {
      const slice = Slice();
      check(slice.start).isNull;
      check(slice.end).isNull;
      check(slice.step).equals(1);

      check(Slice.all.start).isNull;
      check(Slice.all.end).isNull;
      check(Slice.all.step).equals(1);
      check(Slice.all).equals(const Slice());
    });

    test('custom start, end, and step', () {
      const slice = Slice(start: 2, end: 8, step: 2);
      check(slice.start).equals(2);
      check(slice.end).equals(8);
      check(slice.step).equals(2);
      check(slice.toString()).equals('Slice(2, 8, 2)');
    });

    test('equality and hashCode', () {
      const s1 = Slice(start: 1, end: 5, step: 2);
      const s2 = Slice(start: 1, end: 5, step: 2);
      const s3 = Slice(start: 1, end: 5, step: 1);
      check(s1).equals(s2);
      check(s1.hashCode).equals(s2.hashCode);
      check(s1 == s3).isFalse;
    });

    test('zero step assertion/exception', () {
      check(() => Slice(start: 0, end: 5, step: 0)).throws<AssertionError>();
      final layout = Layout(shape: [5]);
      // Also verify Layout.slice throws ArgumentError when step is 0
      check(
        () => layout.slice([
          const Slice(start: 0, end: 2, step: 1),
          const Slice(start: 0, end: 2, step: 1),
        ]),
      ).throws<ArgumentError>();
    });
  });

  group('Layout.slice', () {
    test('1D strided slicing and isContiguous', () {
      final layout = Layout(shape: [10]);
      final sub = layout.slice(const [Slice(start: 2, end: 8, step: 2)]);
      check(sub.shape).deepEquals([3]);
      check(sub.strides).deepEquals([2]);
      check(sub.offset).equals(2);
      check(sub.length).equals(3);
      check(sub.isContiguous).isFalse;
      check(sub.indices.toList()).deepEquals([2, 4, 6]);
    });

    test('1D contiguous sub-slice', () {
      final layout = Layout(shape: [10]);
      final sub = layout.slice(const [Slice(start: 2, end: 7, step: 1)]);
      check(sub.shape).deepEquals([5]);
      check(sub.strides).deepEquals([1]);
      check(sub.offset).equals(2);
      check(sub.isContiguous).isTrue;
      check(sub.indices.toList()).deepEquals([2, 3, 4, 5, 6]);
    });

    test('1D full reversal with negative step', () {
      final layout = Layout(shape: [5]);
      final rev = layout.slice(const [Slice(start: null, end: null, step: -1)]);
      check(rev.shape).deepEquals([5]);
      check(rev.strides).deepEquals([-1]);
      check(rev.offset).equals(4);
      check(rev.length).equals(5);
      check(rev.isContiguous).isFalse;
      check(rev.indices.toList()).deepEquals([4, 3, 2, 1, 0]);
    });

    test('1D partial negative step slicing', () {
      final layout = Layout(shape: [5]);
      // [4, 2] -> indices 4, 2
      final sub = layout.slice(const [Slice(start: 4, end: 1, step: -2)]);
      check(sub.shape).deepEquals([2]);
      check(sub.strides).deepEquals([-2]);
      check(sub.offset).equals(4);
      check(sub.indices.toList()).deepEquals([4, 2]);
    });

    test('negative indices relative to dimension length', () {
      final layout = Layout(shape: [10]);
      // -7 -> 3, -2 -> 8, step 2 -> indices 3, 5, 7
      final sub = layout.slice(const [Slice(start: -7, end: -2, step: 2)]);
      check(sub.shape).deepEquals([3]);
      check(sub.offset).equals(3);
      check(sub.indices.toList()).deepEquals([3, 5, 7]);
    });

    test('negative indices with negative step', () {
      final layout = Layout(shape: [5]);
      // -2 -> 3, -5 -> 0, step -1 -> indices 3, 2, 1
      final sub = layout.slice(const [Slice(start: -2, end: -5, step: -1)]);
      check(sub.shape).deepEquals([3]);
      check(sub.offset).equals(3);
      check(sub.indices.toList()).deepEquals([3, 2, 1]);
    });

    test('clamping of out-of-bounds indices', () {
      final layout = Layout(shape: [5]);
      // Clamped to [0, 5) -> all 5 elements
      final subPos = layout.slice(const [
        Slice(start: -100, end: 100, step: 1),
      ]);
      check(subPos.shape).deepEquals([5]);
      check(subPos.offset).equals(0);
      check(subPos.indices.toList()).deepEquals([0, 1, 2, 3, 4]);

      // Negative step clamped from high to low -> all 5 elements reversed
      final subNeg = layout.slice(const [
        Slice(start: 100, end: -100, step: -1),
      ]);
      check(subNeg.shape).deepEquals([5]);
      check(subNeg.offset).equals(4);
      check(subNeg.indices.toList()).deepEquals([4, 3, 2, 1, 0]);
    });

    test('empty slices produce zero length', () {
      final layout = Layout(shape: [5]);
      final emptyPos = layout.slice(const [Slice(start: 4, end: 2, step: 1)]);
      check(emptyPos.shape).deepEquals([0]);
      check(emptyPos.length).equals(0);
      check(emptyPos.indices.toList()).isEmpty;

      final emptyNeg = layout.slice(const [Slice(start: 2, end: 4, step: -1)]);
      check(emptyNeg.shape).deepEquals([0]);
      check(emptyNeg.length).equals(0);
      check(emptyNeg.indices.toList()).isEmpty;
    });

    test('omitted trailing slices default to Slice.all', () {
      final layout = Layout(shape: [3, 4]);
      final sub = layout.slice(const [Slice(start: 1, end: 3)]);
      check(sub.shape).deepEquals([2, 4]);
      check(sub.strides).deepEquals([4, 1]);
      check(sub.offset).equals(4);
      check(sub.isContiguous).isTrue;
    });

    test('0-rank scalar slicing', () {
      final scalar = Layout(shape: const []);
      final sliced = scalar.slice(const []);
      check(sliced.rank).equals(0);
      check(sliced.length).equals(1);

      check(() => scalar.slice(const [Slice.all])).throws<ArgumentError>();
    });

    test('too many slices throws ArgumentError', () {
      final layout = Layout(shape: [2, 3]);
      check(() => layout.slice(const [Slice.all, Slice.all, Slice.all]))
          .throws<ArgumentError>();
    });
  });

  group('Tensor.slice', () {
    test('multi-axis strided slice', () {
      final tensor = Tensor<int>.fromObject([
        [0, 1, 2, 3, 4],
        [5, 6, 7, 8, 9],
        [10, 11, 12, 13, 14],
        [15, 16, 17, 18, 19],
      ]);
      // Rows: 0..4 step 2 -> rows 0, 2
      // Cols: 1..5 step 2 -> cols 1, 3
      final sliced = tensor.slice(const [
        Slice(start: 0, end: 4, step: 2),
        Slice(start: 1, end: 5, step: 2),
      ]);
      check(sliced.shape).deepEquals([2, 2]);
      check(sliced.toNestedList() as List).deepEquals([
        [1, 3],
        [11, 13],
      ]);
    });

    test('multi-axis negative step and Slice.all', () {
      final tensor = Tensor<int>.fromObject([
        [1, 2, 3],
        [4, 5, 6],
      ]);
      // Reverse rows, keep columns
      final revRows = tensor.slice(const [
        Slice(start: null, end: null, step: -1),
        Slice.all,
      ]);
      check(revRows.toNestedList() as List).deepEquals([
        [4, 5, 6],
        [1, 2, 3],
      ]);

      // Keep rows, reverse columns
      final revCols = tensor.slice(const [
        Slice.all,
        Slice(start: null, end: null, step: -1),
      ]);
      check(revCols.toNestedList() as List).deepEquals([
        [3, 2, 1],
        [6, 5, 4],
      ]);

      // Reverse both
      final revBoth = tensor.slice(const [
        Slice(start: null, end: null, step: -1),
        Slice(start: null, end: null, step: -1),
      ]);
      check(revBoth.toNestedList() as List).deepEquals([
        [6, 5, 4],
        [3, 2, 1],
      ]);
    });

    test('zero-copy view mutation propagates to original tensor', () {
      final tensor = Tensor<int>.fromObject([
        [1, 2, 3],
        [4, 5, 6],
        [7, 8, 9],
      ]);
      final sub = tensor.slice(const [
        Slice(start: 1, end: 3),
        Slice(start: 1, end: 3),
      ]);
      check(sub.sharesMemoryWith(tensor)).isTrue;
      check(sub.toNestedList() as List).deepEquals([
        [5, 6],
        [8, 9],
      ]);

      // Modify sub-view
      sub.setValue([0, 0], 99);
      // Original at [1, 1] should reflect the change
      check(tensor.getValue([1, 1])).equals(99);
      check(tensor.toNestedList() as List).deepEquals([
        [1, 2, 3],
        [4, 99, 6],
        [7, 8, 9],
      ]);
    });

    test('zero-copy negative step view mutation', () {
      final tensor = Tensor.fromIterable([10, 20, 30, 40, 50]);
      final rev = tensor.slice(const [Slice(start: null, end: null, step: -1)]);
      check(rev.sharesMemoryWith(tensor)).isTrue;
      check(rev.toFlatList()).deepEquals([50, 40, 30, 20, 10]);

      // Modify element at index 0 of reversed view (which corresponds to index
      // 4 of original)
      rev.setValue([0], 999);
      check(tensor.getValue([4])).equals(999);
      check(rev.toFlatList()).deepEquals([999, 40, 30, 20, 10]);
    });
  });

  group('Tensor.split', () {
    test('equal parts split along axis 0', () {
      final tensor = Tensor<int>.fromObject([
        [1, 2],
        [3, 4],
        [5, 6],
        [7, 8],
      ]);
      final parts = tensor.split(2, axis: 0);
      check(parts.length).equals(2);
      check(parts[0].shape).deepEquals([2, 2]);
      check(parts[0].toNestedList() as List).deepEquals([
        [1, 2],
        [3, 4],
      ]);
      check(parts[1].shape).deepEquals([2, 2]);
      check(parts[1].toNestedList() as List).deepEquals([
        [5, 6],
        [7, 8],
      ]);

      // Zero-copy verification
      check(parts[0].sharesMemoryWith(tensor)).isTrue;
      parts[0].setValue([0, 0], 100);
      check(tensor.getValue([0, 0])).equals(100);
    });

    test('equal parts split along axis 1 and negative axis', () {
      final tensor = Tensor<int>.fromObject([
        [1, 2, 3, 4],
        [5, 6, 7, 8],
      ]);
      final parts = tensor.split(2, axis: 1);
      check(parts.length).equals(2);
      check(parts[0].shape).deepEquals([2, 2]);
      check(parts[0].toNestedList() as List).deepEquals([
        [1, 2],
        [5, 6],
      ]);
      check(parts[1].shape).deepEquals([2, 2]);
      check(parts[1].toNestedList() as List).deepEquals([
        [3, 4],
        [7, 8],
      ]);

      final partsNeg = tensor.split(2, axis: -1);
      check(partsNeg.length).equals(2);
      check(partsNeg[0].toNestedList() as List).deepEquals([
        [1, 2],
        [5, 6],
      ]);
    });

    test('single part split returns view of entire tensor', () {
      final tensor = Tensor.fromIterable([1, 2, 3]);
      final parts = tensor.split(1);
      check(parts.length).equals(1);
      check(parts[0].toFlatList()).deepEquals([1, 2, 3]);
      check(parts[0].sharesMemoryWith(tensor)).isTrue;
    });

    test('split error validation: non-positive parts, uneven dimension, axis out of bounds', () {
      final tensor = Tensor<int>.fromObject([
        [1, 2, 3],
        [4, 5, 6],
      ]);
      // Non-positive parts
      check(() => tensor.split(0)).throws<ArgumentError>();
      check(() => tensor.split(-1)).throws<ArgumentError>();

      // Uneven split
      check(() => tensor.split(3, axis: 0)).throws<ArgumentError>();
      check(() => tensor.split(2, axis: 1)).throws<ArgumentError>();

      // Axis out of bounds
      check(() => tensor.split(2, axis: 2)).throws<RangeError>();
      check(() => tensor.split(2, axis: -3)).throws<RangeError>();
    });
  });

  group('Tensor.splitWithSizes', () {
    test('exact partitions along axis 0', () {
      final tensor = Tensor.fromIterable([10, 20, 30, 40, 50, 60]);
      final parts = tensor.splitWithSizes([1, 3, 2]);
      check(parts.length).equals(3);
      check(parts[0].toFlatList()).deepEquals([10]);
      check(parts[1].toFlatList()).deepEquals([20, 30, 40]);
      check(parts[2].toFlatList()).deepEquals([50, 60]);

      // Zero-copy verification
      check(parts[1].sharesMemoryWith(tensor)).isTrue;
      parts[1].setValue([0], 999);
      check(tensor.getValue([1])).equals(999);
    });

    test('exact partitions along axis 1 with zero-size partition', () {
      final tensor = Tensor<int>.fromObject([
        [1, 2, 3, 4],
        [5, 6, 7, 8],
      ]);
      final parts = tensor.splitWithSizes([2, 0, 2], axis: 1);
      check(parts.length).equals(3);
      check(parts[0].shape).deepEquals([2, 2]);
      check(parts[0].toNestedList() as List).deepEquals([
        [1, 2],
        [5, 6],
      ]);
      check(parts[1].shape).deepEquals([2, 0]);
      check(parts[2].shape).deepEquals([2, 2]);
      check(parts[2].toNestedList() as List).deepEquals([
        [3, 4],
        [7, 8],
      ]);
    });

    test('negative axis normalization', () {
      final tensor = Tensor<int>.fromObject([
        [1, 2, 3],
        [4, 5, 6],
      ]);
      final parts = tensor.splitWithSizes([2, 1], axis: -1);
      check(parts.length).equals(2);
      check(parts[0].toNestedList() as List).deepEquals([
        [1, 2],
        [4, 5],
      ]);
      check(parts[1].toNestedList() as List).deepEquals([
        [3],
        [6],
      ]);
    });

    test('splitWithSizes error validation: negative sizes, sum mismatch, axis out of bounds', () {
      final tensor = Tensor.fromIterable([1, 2, 3, 4, 5]);

      // Negative size
      check(() => tensor.splitWithSizes([3, -1, 3])).throws<ArgumentError>();

      // Sum mismatch: too small or too large
      check(() => tensor.splitWithSizes([2, 2])).throws<ArgumentError>();
      check(() => tensor.splitWithSizes([2, 4])).throws<ArgumentError>();

      // Axis out of bounds
      check(() => tensor.splitWithSizes([5], axis: 1)).throws<RangeError>();
      check(() => tensor.splitWithSizes([5], axis: -2)).throws<RangeError>();
    });

    test(
      'split and splitWithSizes on 4D tensor along internal and negative axes',
      () {
        final tensor = Tensor<int>.fromIterable(
          List.generate(2 * 3 * 4 * 5, (i) => i),
          shape: [2, 3, 4, 5],
        );

        // Split along axis 2 (dim size 4) into 2 parts of shape [2, 3, 2, 5]
        final splitParts = tensor.split(2, axis: 2);
        check(splitParts.length).equals(2);
        check(splitParts[0].shape).deepEquals([2, 3, 2, 5]);
        check(splitParts[1].shape).deepEquals([2, 3, 2, 5]);
        check(splitParts[0].getValue([0, 0, 0, 0])).equals(0);
        check(splitParts[1].getValue([0, 0, 0, 0])).equals(10); // 2 * 5

        // Split along axis -1 (dim size 5) with splitSizes [2, 1, 2]
        final sizeParts = tensor.splitWithSizes([2, 1, 2], axis: -1);
        check(sizeParts.length).equals(3);
        check(sizeParts[0].shape).deepEquals([2, 3, 4, 2]);
        check(sizeParts[1].shape).deepEquals([2, 3, 4, 1]);
        check(sizeParts[2].shape).deepEquals([2, 3, 4, 2]);
        check(sizeParts[1].getValue([0, 0, 0, 0])).equals(2);
        check(sizeParts[2].getValue([0, 0, 0, 0])).equals(3);
      },
    );
  });

  group('Advanced multi-axis strided slicing', () {
    test(
      '4D multi-axis strided slicing with mixed positive and negative strides',
      () {
        // Shape: [2, 3, 4, 5] = 120 elements
        final tensor = Tensor<int>.fromIterable(
          List.generate(120, (i) => i),
          shape: [2, 3, 4, 5],
        );

        // Slices:
        // Axis 0: reverse [Slice(start: null, end: null, step: -1)] -> indices [1, 0] (len 2)
        // Axis 1: step 2 [Slice(start: 0, end: 3, step: 2)] -> indices [0, 2] (len 2)
        // Axis 2: sub-range step 2 [Slice(start: 1, end: 4, step: 2)] -> indices [1, 3] (len 2)
        // Axis 3: reverse step -2 [Slice(start: null, end: null, step: -2)] -> indices [4, 2, 0]
        // (len 3)
        final sliced = tensor.slice(const [
          Slice(start: null, end: null, step: -1),
          Slice(start: 0, end: 3, step: 2),
          Slice(start: 1, end: 4, step: 2),
          Slice(start: null, end: null, step: -2),
        ]);

        check(sliced.shape).deepEquals([2, 2, 2, 3]);
        check(sliced.rank).equals(4);
        check(sliced.length).equals(24);
        check(sliced.isContiguous).isFalse;

        // Check specific element coordinates:
        // sliced[0, 0, 0, 0] -> tensor[1, 0, 1, 4]:
        // 1*60 + 0*20 + 1*5 + 4 = 69
        check(sliced.getValue([0, 0, 0, 0])).equals(69);

        // sliced[1, 1, 1, 2] -> tensor[0, 2, 3, 0]:
        // 0*60 + 2*20 + 3*5 + 0 = 55
        check(sliced.getValue([1, 1, 1, 2])).equals(55);

        // Zero-copy mutation check
        sliced.setValue([0, 0, 0, 0], 9999);
        check(tensor.getValue([1, 0, 1, 4])).equals(9999);
      },
    );

    test('chained slicing correctly composes offsets and strides', () {
      final tensor = Tensor<int>.fromIterable(
        List.generate(20, (i) => i),
        shape: [4, 5],
      );

      // First slice: rows 1..4 (len 3), cols 1..5 step 2 (len 2: cols 1, 3)
      final s1 = tensor.slice(const [
        Slice(start: 1, end: 4),
        Slice(start: 1, end: 5, step: 2),
      ]);
      check(s1.shape).deepEquals([3, 2]);
      // s1 rows: [ [6, 8], [11, 13], [16, 18] ]

      // Second slice: reverse rows, take col 1
      final s2 = s1.slice(const [
        Slice(start: null, end: null, step: -1),
        Slice(start: 1, end: 2),
      ]);
      check(s2.shape).deepEquals([3, 1]);
      check(s2.toFlatList()).deepEquals([18, 13, 8]);

      // Third slice: reverse again (should restore ascending order 8, 13, 18)
      final s3 = s2.slice(const [Slice(start: null, end: null, step: -1)]);
      check(s3.shape).deepEquals([3, 1]);
      check(s3.toFlatList()).deepEquals([8, 13, 18]);

      // Zero-copy verification through 3 levels of slicing
      s3.setValue([1, 0], -77);
      check(tensor.getValue([2, 3])).equals(-77);
    });

    test(
      'slicing transposed layout preserves zero-copy coordinate mapping',
      () {
        final tensor = Tensor<int>.fromIterable(
          List.generate(6, (i) => i),
          shape: [2, 3],
        );
        // [[0, 1, 2], [3, 4, 5]]
        // Transpose -> [[0, 3], [1, 4], [2, 5]] shape [3, 2]
        final transposed = tensor.transpose();
        check(transposed.shape).deepEquals([3, 2]);

        // Slice rows 1..3, reverse cols -> rows [ [1, 4], [2, 5] ] reversed
        // cols -> [ [4, 1], [5, 2] ]
        final sliced = transposed.slice(const [
          Slice(start: 1, end: 3),
          Slice(start: null, end: null, step: -1),
        ]);
        check(sliced.shape).deepEquals([2, 2]);
        check(sliced.toNestedList() as List).deepEquals([
          [4, 1],
          [5, 2],
        ]);

        // Mutation propagates to original tensor
        sliced.setValue([0, 0], 44);
        check(tensor.getValue([1, 1])).equals(44);
      },
    );

    test(
      'multi-dimensional empty slice produces 0 length and empty indices',
      () {
        final tensor = Tensor<int>.fromIterable(
          List.generate(24, (i) => i),
          shape: [2, 3, 4],
        );
        // Empty slice on axis 1
        final empty = tensor.slice(const [
          Slice.all,
          Slice(start: 2, end: 2),
          Slice.all,
        ]);
        check(empty.shape).deepEquals([2, 0, 4]);
        check(empty.length).equals(0);
        check(empty.layout.indices.toList()).isEmpty;
        check(empty.toNestedList() as List).deepEquals([[], []]);
      },
    );

    test('stackAll, pad, and tile validation errors', () {
      final t1 = Tensor<int>.fromIterable([1, 2, 3], shape: [3]);
      final t2 = Tensor<int>.fromIterable([1, 2, 3, 4], shape: [4]);
      check(() => ManipulationTensorExtension.stackAll([t1, t2]))
          .throws<ArgumentError>();

      check(() => t1.tile([-1])).throws<ArgumentError>();
      check(t1.tile([0]).shape).deepEquals([0]);

      check(
        () => t1.pad([
          [1],
        ]),
      ).throws<ArgumentError>();
      check(
        () => t1.pad([
          [1, 2, 3],
        ]),
      ).throws<ArgumentError>();
      check(
        () => t1.pad([
          [-1, 1],
        ]),
      ).throws<ArgumentError>();
      check(
        () => t1.pad([
          [1, -1],
        ]),
      ).throws<ArgumentError>();
    });

    test('concatenateAll and stackAll with contiguous and strided inputs', () {
      final a = Tensor<int>.fromIterable([1, 2, 3, 4], shape: [2, 2]);
      final b = Tensor<int>.fromIterable([5, 6, 7, 8], shape: [2, 2]);
      final bT = b.transpose(
        axes: [1, 0],
      ); // non-contiguous view: [[5, 7], [6, 8]]

      // Concatenate along axis 0
      final cat0 = ManipulationTensorExtension.concatenateAll([a, bT], axis: 0);
      check(cat0.shape).deepEquals([4, 2]);
      check(cat0.toNestedList() as List).deepEquals([
        [1, 2],
        [3, 4],
        [5, 7],
        [6, 8],
      ]);

      // Concatenate with empty slice along axis 0
      final emptyAxis0 = Tensor<int>.filled(0, shape: [0, 2]);
      final catWithEmpty = ManipulationTensorExtension.concatenateAll([
        a,
        emptyAxis0,
        bT,
      ], axis: 0);
      check(catWithEmpty.shape).deepEquals([4, 2]);
      check(catWithEmpty.toNestedList() as List)
          .deepEquals(cat0.toNestedList() as List);

      // Concatenate along axis 1
      final cat1 = ManipulationTensorExtension.concatenateAll([a, bT], axis: 1);
      check(cat1.shape).deepEquals([2, 4]);
      check(cat1.toNestedList() as List).deepEquals([
        [1, 2, 5, 7],
        [3, 4, 6, 8],
      ]);

      // Stack along axis 0
      final stack0 = ManipulationTensorExtension.stackAll([a, bT], axis: 0);
      check(stack0.shape).deepEquals([2, 2, 2]);
      check(stack0.toNestedList() as List).deepEquals([
        [
          [1, 2],
          [3, 4],
        ],
        [
          [5, 7],
          [6, 8],
        ],
      ]);

      // Stack along axis 1
      final stack1 = ManipulationTensorExtension.stackAll([a, bT], axis: 1);
      check(stack1.shape).deepEquals([2, 2, 2]);
      check(stack1.toNestedList() as List).deepEquals([
        [
          [1, 2],
          [5, 7],
        ],
        [
          [3, 4],
          [6, 8],
        ],
      ]);

      // Stacking 0D scalars
      final s1 = Tensor<int>.filled(42, shape: []);
      final s2 = Tensor<int>.filled(99, shape: []);
      final sStacked = ManipulationTensorExtension.stackAll([s1, s2]);
      check(sStacked.shape).deepEquals([2]);
      check(sStacked.toFlatList()).deepEquals([42, 99]);
    });

    test('tile with rank expansion and non-contiguous inputs', () {
      final a = Tensor<int>.fromIterable([1, 2, 3, 4], shape: [2, 2]);
      final aT = a.transpose(axes: [1, 0]); // [[1, 3], [2, 4]]

      // Tile 2D with reps [2, 3] -> [4, 6]
      final tiled = aT.tile([2, 3]);
      check(tiled.shape).deepEquals([4, 6]);
      check(tiled.getValue([0, 0])).equals(1);
      check(tiled.getValue([0, 1])).equals(3);
      check(tiled.getValue([0, 2])).equals(1);
      check(tiled.getValue([1, 0])).equals(2);
      check(tiled.getValue([1, 1])).equals(4);

      // Rank expansion: reps [2, 1, 1] on shape [2, 2] -> [2, 2, 2]
      final expanded = a.tile([2, 1, 1]);
      check(expanded.shape).deepEquals([2, 2, 2]);
      check(expanded.getValue([0, 0, 0])).equals(1);
      check(expanded.getValue([1, 0, 0])).equals(1);
    });

    test('pad on multidimensional and strided tensors', () {
      final a = Tensor<int>.fromIterable([1, 2, 3, 4], shape: [2, 2]);
      final aT = a.transpose(axes: [1, 0]); // [[1, 3], [2, 4]]

      final padded = aT.pad([
        [1, 1],
        [2, 1],
      ], fillValue: 0);
      check(padded.shape).deepEquals([4, 5]);
      // Row 0 is pad
      check(padded.getValue([0, 0])).equals(0);
      // Row 1 has padded [[1, 3]] starting at col 2
      check(padded.getValue([1, 2])).equals(1);
      check(padded.getValue([1, 3])).equals(3);
      // Row 2 has padded [[2, 4]] starting at col 2
      check(padded.getValue([2, 2])).equals(2);
      check(padded.getValue([2, 3])).equals(4);

      // Rank-0 scalar pad preserves value
      final paddedScalar = Tensor<int>.filled(9, shape: []).pad([]);
      check(paddedScalar.rank).equals(0);
      check(paddedScalar.getValue([])).equals(9);
    });

    test('Tensor.generate population order and flat buffer', () {
      final t = Tensor<int>.generate(
        (key) => key[0] * 100 + key[1] * 10 + key[2],
        shape: [2, 3, 4],
      );
      check(t.shape).deepEquals([2, 3, 4]);
      check(t.length).equals(24);
      check(t.getValue([0, 0, 0])).equals(0);
      check(t.getValue([1, 2, 3])).equals(123);
      check(t.toFlatList().first).equals(0);
      check(t.toFlatList().last).equals(123);

      // Scalar generate
      final scalar = Tensor<int>.generate((key) => 42, shape: []);
      check(scalar.shape).isEmpty;
      check(scalar.getValue([])).equals(42);
    });
  });

  group('Tensor filtering, indexing, and repeat', () {
    test(
      'filter selects masked elements across contiguous and strided tensors',
      () {
        final a = Tensor<int>.fromIterable(
          [10, 20, 30, 40, 50, 60],
          shape: [2, 3],
        );
        final mask = Tensor<bool>.fromIterable(
          [true, false, true, false, true, false],
          shape: [2, 3],
        );
        final kept = a.filter(mask);
        check(kept.shape).deepEquals([3]);
        check(kept.toFlatList()).deepEquals([10, 30, 50]);

        // Non-contiguous transposed tensor and transposed mask
        final stridedA = a.transpose(); // shape [3, 2]
        final stridedMask = Tensor<bool>.fromIterable(
          [false, true, true, false, false, true],
          shape: [2, 3],
        ).transpose();
        check(stridedA.filter(stridedMask).toFlatList())
            .deepEquals([20, 30, 60]);

        // Empty filter and shape mismatch
        final empty = Tensor<int>.zeros([0, 2]);
        check(empty.filter(Tensor<bool>.filled(false, shape: [0, 2])).shape)
            .deepEquals([0]);
        check(() => a.filter(Tensor<bool>.filled(true, shape: [3, 2])))
            .throws<ArgumentError>();
      },
    );

    test(
      'gather indexes along axes with negative indices and strided inputs',
      () {
        final x = Tensor<int>.fromIterable([1, 2, 3, 4, 5, 6], shape: [2, 3]);
        final idx1 = Tensor<int>.fromObject([
          [2, 0],
          [-1, 1],
        ]);
        final g1 = x.gather(1, idx1);
        check(g1.shape).deepEquals([2, 2]);
        check(g1.toNestedList() as List).deepEquals([
          [3, 1],
          [6, 5],
        ]);

        // Non-contiguous transposed source & negative axis
        final xT = x.transpose(); // [3, 2]: [[1, 4], [2, 5], [3, 6]]
        final idx0 = Tensor<int>.fromObject([
          [2, 0],
          [1, 1],
        ]);
        final g0 = xT.gather(-2, idx0);
        check(g0.toNestedList() as List).deepEquals([
          [3, 4],
          [2, 5],
        ]);

        // Empty gather
        final emptyIdx = Tensor<int>.zeros([2, 0]);
        check(x.gather(1, emptyIdx).shape).deepEquals([2, 0]);

        // Validation errors
        check(() => Tensor<int>.filled(1, shape: const []).gather(0, idx0))
            .throws<ArgumentError>();
        check(() => x.gather(0, Tensor<int>.zeros([2])))
            .throws<ArgumentError>();
        check(() => x.gather(0, Tensor<int>.zeros([2, 2])))
            .throws<ArgumentError>();
        check(() => x.gather(1, Tensor<int>.filled(5, shape: [2, 1])))
            .throws<RangeError>();
      },
    );

    test('scatter writes values at index positions along axis', () {
      final base = Tensor<int>.zeros([2, 3]);
      final indices = Tensor<int>.fromObject([
        [2, 0],
        [1, -1],
      ]);
      final values = Tensor<int>.fromObject([
        [9, 7],
        [5, 8],
      ]);
      final out = base.scatter(1, indices, values);
      check(out.toNestedList() as List).deepEquals([
        [7, 0, 9],
        [0, 5, 8],
      ]);
      // Original unchanged
      check(base.toFlatList()).deepEquals([0, 0, 0, 0, 0, 0]);

      // Empty scatter returns copy
      check(
        base
            .scatter(1, Tensor<int>.zeros([2, 0]), Tensor<int>.zeros([2, 0]))
            .shape,
      ).deepEquals([2, 3]);

      // Validation errors
      check(() => base.scatter(0, indices, Tensor<int>.zeros([2, 1])))
          .throws<ArgumentError>();
      check(
        () => base.scatter(0, Tensor<int>.zeros([2]), Tensor<int>.zeros([2])),
      ).throws<ArgumentError>();
      check(
        () => base.scatter(
          0,
          Tensor<int>.zeros([2, 2]),
          Tensor<int>.zeros([2, 2]),
        ),
      ).throws<ArgumentError>();
      check(
        () => base.scatter(
          1,
          Tensor<int>.filled(4, shape: [2, 1]),
          Tensor<int>.filled(1, shape: [2, 1]),
        ),
      ).throws<RangeError>();
    });

    test('take selects flattened or axis-aligned slices', () {
      final x = Tensor<int>.fromObject([
        [10, 20, 30],
        [40, 50, 60],
      ]);

      // Flattened take with multi-dim indices and negative index
      final flatTake = x.take(
        Tensor<int>.fromObject([
          [0, -1],
          [2, 3],
        ]),
      );
      check(flatTake.shape).deepEquals([2, 2]);
      check(flatTake.toNestedList() as List).deepEquals([
        [10, 60],
        [30, 40],
      ]);

      // Axis take on contiguous and strided transposed inputs
      final contigTake = x.take(Tensor<int>.fromIterable([-1, 0]), axis: 1);
      check(contigTake.shape).deepEquals([2, 2]);
      check(contigTake.toNestedList() as List).deepEquals([
        [30, 10],
        [60, 40],
      ]);

      final xT = x.transpose(); // [[10, 40], [20, 50], [30, 60]]
      final axisTake = xT.take(Tensor<int>.fromIterable([-1, 0]), axis: 0);
      check(axisTake.shape).deepEquals([2, 2]);
      check(axisTake.toNestedList() as List).deepEquals([
        [30, 60],
        [10, 40],
      ]);
      final stridedTake1 = xT.take(Tensor<int>.fromIterable([1, 0]), axis: 1);
      check(stridedTake1.toNestedList() as List).deepEquals([
        [40, 10],
        [50, 20],
        [60, 30],
      ]);

      // Empty take and validation
      check(x.take(Tensor<int>.zeros([0])).shape).deepEquals([0]);
      check(x.take(Tensor<int>.zeros([0]), axis: 1).shape).deepEquals([2, 0]);
      check(() => Tensor<int>.zeros([0]).take(Tensor<int>.fromIterable([0])))
          .throws<RangeError>();
      check(() => x.take(Tensor<int>.fromIterable([6]))).throws<RangeError>();
      check(() => x.take(Tensor<int>.fromIterable([3]), axis: 1))
          .throws<RangeError>();
      check(() => x.take(Tensor<int>.fromIterable([0]), axis: 5))
          .throws<RangeError>();
      check(
        () =>
            Tensor<int>.zeros([0, 0])
                .take(Tensor<int>.fromIterable([0]), axis: 1),
      ).throws<RangeError>();
      check(
        () =>
            Tensor<int>.zeros([2, 0])
                .take(Tensor<int>.fromIterable([0]), axis: 1),
      ).throws<RangeError>();
      check(() => x.take(Tensor<int>.fromIterable([5]), axis: 1))
          .throws<RangeError>();
      // Non-empty indices on non-empty axis with another 0-dim still validates indices
      check(
        () =>
            Tensor<int>.zeros([0, 2])
                .take(Tensor<int>.fromIterable([5]), axis: 1),
      ).throws<RangeError>();
    });

    test('repeat duplicates elements flatly or along axis', () {
      final x = Tensor<int>.fromObject([
        [1, 2],
        [3, 4],
      ]);
      check(x.repeat(2).toFlatList()).deepEquals([1, 1, 2, 2, 3, 3, 4, 4]);
      check(x.repeat(0).shape).deepEquals([0]);

      final r0 = x.repeat(2, axis: 0);
      check(r0.shape).deepEquals([4, 2]);
      check(r0.toNestedList() as List).deepEquals([
        [1, 2],
        [1, 2],
        [3, 4],
        [3, 4],
      ]);

      final r1 = x.transpose().repeat(3, axis: -1);
      check(r1.shape).deepEquals([2, 6]);
      check(r1.toNestedList() as List).deepEquals([
        [1, 1, 1, 3, 3, 3],
        [2, 2, 2, 4, 4, 4],
      ]);

      check(x.repeat(0, axis: 1).shape).deepEquals([2, 0]);
      check(() => x.repeat(-1)).throws<ArgumentError>();
      check(() => Tensor<int>.filled(1, shape: const []).repeat(2, axis: 0))
          .throws<ArgumentError>();
    });
  });
}
