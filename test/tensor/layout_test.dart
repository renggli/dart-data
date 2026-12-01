import 'package:checks/checks.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Layout', () {
    group('immutability', () {
      test('shape is unmodifiable', () {
        final layout = Layout(shape: [2, 3]);
        check(() => layout.shape[0] = 999).throws<UnsupportedError>();
      });

      test('strides is unmodifiable', () {
        final layout = Layout(shape: [2, 3]);
        check(() => layout.strides[0] = 999).throws<UnsupportedError>();
      });

      test('rejects negative offset', () {
        check(() => Layout(shape: [3], offset: -5)).throws<ArgumentError>();
      });

      test('contiguous layout normalizes singleton strides to canonical', () {
        final layout = Layout(shape: [1, 3], strides: [100, 1]);
        check(layout.isContiguous).isTrue;
        check(layout.strides).deepEquals([3, 1]);
      });

      test('layout with non-positive strides is not contiguous', () {
        final layout = Layout(shape: [1, 3], strides: [0, 1]);
        check(layout.isContiguous).isFalse;
      });

      test('isEmpty and isNotEmpty report element emptiness', () {
        final empty = Layout(shape: [0, 3]);
        check(empty.isEmpty).isTrue;
        check(empty.isNotEmpty).isFalse;
        final nonEmpty = Layout(shape: [2, 3]);
        check(nonEmpty.isEmpty).isFalse;
        check(nonEmpty.isNotEmpty).isTrue;
      });
    });

    group('swapAxes, squeeze, and unsqueeze', () {
      test('swapAxes swaps arbitrary and negative axes', () {
        final layout = Layout(shape: [2, 3, 4], offset: 5);
        final swapped = layout.swapAxes(0, -1);
        check(swapped.shape).deepEquals([4, 3, 2]);
        check(swapped.strides).deepEquals([1, 4, 12]);
        check(swapped.offset).equals(5);
        check(identical(layout.swapAxes(1, 1), layout)).isTrue;
        check(() => layout.swapAxes(0, 5)).throws<RangeError>();
        check(() => layout.swapAxes(-5, 0)).throws<RangeError>();
      });

      test('squeeze removes singleton dimensions or specified axis', () {
        final layout = Layout(shape: [1, 3, 1, 2], offset: 2);
        final allSqueezed = layout.squeeze();
        check(allSqueezed.shape).deepEquals([3, 2]);
        check(allSqueezed.strides).deepEquals([2, 1]);
        check(allSqueezed.offset).equals(2);

        final singleSqueezed = layout.squeeze(axis: -2);
        check(singleSqueezed.shape).deepEquals([1, 3, 2]);
        check(singleSqueezed.strides).deepEquals([6, 2, 1]);

        final noSingletons = Layout(shape: [2, 3]);
        check(identical(noSingletons.squeeze(), noSingletons)).isTrue;
        check(() => layout.squeeze(axis: 1)).throws<ArgumentError>();
        check(() => layout.squeeze(axis: 5)).throws<RangeError>();
      });

      test(
        'unsqueeze inserts singleton axis on contiguous and strided layouts',
        () {
          final contig = Layout(shape: [2, 3], offset: 4);
          final u0 = contig.unsqueeze(0);
          check(u0.shape).deepEquals([1, 2, 3]);
          check(u0.offset).equals(4);
          check(contig.unsqueeze(-1).shape).deepEquals([2, 3, 1]);

          final strided = Layout(shape: [2, 3], strides: [6, 2], offset: 1);
          final uStrided = strided.unsqueeze(1);
          check(uStrided.shape).deepEquals([2, 1, 3]);
          check(uStrided.strides).deepEquals([6, 6, 2]);
          check(strided.unsqueeze(-1).strides).deepEquals([6, 2, 1]);

          check(() => contig.unsqueeze(4)).throws<RangeError>();
          check(() => contig.unsqueeze(-5)).throws<RangeError>();
        },
      );
    });

    group('transpose', () {
      test('default axes reverses rank', () {
        final layout = Layout(shape: [2, 3, 4]);
        final transposed = layout.transpose();
        check(transposed.shape).deepEquals([4, 3, 2]);
        check(transposed.strides).deepEquals([1, 4, 12]);
      });

      test('valid permutation succeeds', () {
        final layout = Layout(shape: [2, 3, 4]);
        final transposed = layout.transpose(axes: [1, 2, 0]);
        check(transposed.shape).deepEquals([3, 4, 2]);
        check(transposed.strides).deepEquals([4, 1, 12]);
      });

      test('negative axes permutation succeeds', () {
        final layout = Layout(shape: [2, 3, 4]);
        final transposed = layout.transpose(axes: [-1, -2, -3]);
        check(transposed.shape).deepEquals([4, 3, 2]);
        check(transposed.strides).deepEquals([1, 4, 12]);
      });

      test('throws on duplicate axes', () {
        final layout = Layout(shape: [2, 3]);
        check(() => layout.transpose(axes: [0, 0])).throws<ArgumentError>();
        check(() => layout.transpose(axes: [1, -1])).throws<ArgumentError>();
      });

      test('throws on out-of-range axis', () {
        final layout = Layout(shape: [2, 3]);
        check(() => layout.transpose(axes: [0, 2])).throws<ArgumentError>();
        check(() => layout.transpose(axes: [-3, 0])).throws<ArgumentError>();
      });

      test('throws on length mismatch', () {
        final layout = Layout(shape: [2, 3]);
        check(() => layout.transpose(axes: [0])).throws<ArgumentError>();
        check(() => layout.transpose(axes: [1, 0, 2])).throws<ArgumentError>();
      });
    });

    group('broadcast', () {
      test('broadcast with 0-extent and 1-extent', () {
        final layout0 = Layout(shape: [0]);
        final layout1 = Layout(shape: [1]);
        final (self: b0, other: b1) = layout0.broadcast(layout1);
        check(b0.shape).deepEquals([0]);
        check(b0.length).equals(0);
        check(b0.strides).deepEquals([1]);
        check(b1.shape).deepEquals([0]);
        check(b1.length).equals(0);
        check(b1.strides).deepEquals([0]);
      });

      test('broadcast with 1-extent and 0-extent (reverse)', () {
        final layout1 = Layout(shape: [1]);
        final layout0 = Layout(shape: [0]);
        final (self: b1, other: b0) = layout1.broadcast(layout0);
        check(b1.shape).deepEquals([0]);
        check(b1.length).equals(0);
        check(b1.strides).deepEquals([0]);
        check(b0.shape).deepEquals([0]);
        check(b0.length).equals(0);
        check(b0.strides).deepEquals([1]);
      });

      test('broadcast multi-dimensional with 0-extent', () {
        final layoutA = Layout(shape: [2, 0, 3]);
        final layoutB = Layout(shape: [1, 1, 3]);
        final (self: bA, other: bB) = layoutA.broadcast(layoutB);
        check(bA.shape).deepEquals([2, 0, 3]);
        check(bA.length).equals(0);
        check(bB.shape).deepEquals([2, 0, 3]);
        check(bB.length).equals(0);
        check(bB.strides).deepEquals([0, 0, 1]);
      });

      test('broadcast 0-extent with non-1 extent throws', () {
        final layout0 = Layout(shape: [0]);
        final layout2 = Layout(shape: [2]);
        check(() => layout0.broadcast(layout2)).throws<ArgumentError>();
        check(() => layout2.broadcast(layout0)).throws<ArgumentError>();
      });

      test('standard broadcasting', () {
        final layout1 = Layout(shape: [1, 3]);
        final layout2 = Layout(shape: [4, 1]);
        final (self: b1, other: b2) = layout1.broadcast(layout2);
        check(b1.shape).deepEquals([4, 3]);
        check(b1.strides).deepEquals([0, 1]);
        check(b2.shape).deepEquals([4, 3]);
        check(b2.strides).deepEquals([1, 0]);
      });
    });

    group('tensor operation with 0-extent broadcasting', () {
      test('addition with 0-extent and 1-extent', () {
        final t0 = Tensor<int>.filled(0, shape: [0]);
        final t1 = Tensor<int>.filled(5, shape: [1]);
        final result = t0 + t1;
        check(result.shape).deepEquals([0]);
        check(result.length).equals(0);
      });
    });

    group('toKey', () {
      test('rank 0', () {
        final layout = Layout(shape: const []);
        check(layout.toKey(0)).deepEquals([]);
        check(() => layout.toKey(-1)).throws<RangeError>();
        check(() => layout.toKey(1)).throws<RangeError>();
      });

      test('rank 1', () {
        final layout = Layout(shape: [4]);
        check(layout.toKey(0)).deepEquals([0]);
        check(layout.toKey(2)).deepEquals([2]);
        check(layout.toKey(3)).deepEquals([3]);
        check(() => layout.toKey(-1)).throws<RangeError>();
        check(() => layout.toKey(4)).throws<RangeError>();
      });

      test('rank 3', () {
        final layout = Layout(shape: [2, 3, 4]);
        check(layout.toKey(0)).deepEquals([0, 0, 0]);
        check(layout.toKey(14)).deepEquals([1, 0, 2]);
        check(layout.toKey(23)).deepEquals([1, 2, 3]);
        for (var i = 0; i < layout.length; i++) {
          check(layout.toIndex(layout.toKey(i))).equals(i);
        }
      });
    });

    group('indices', () {
      test('empty layout', () {
        final layout = Layout(shape: [0, 5]);
        check(layout.indices.toList()).isEmpty;
      });

      test('rank 0 layout', () {
        final layout = Layout(shape: const [], offset: 7);
        check(layout.indices.toList()).deepEquals([7]);
      });

      test('contiguous layout', () {
        final layout = Layout(shape: [2, 3], offset: 10);
        check(layout.isContiguous).isTrue;
        check(layout.indices.toList()).deepEquals([10, 11, 12, 13, 14, 15]);
      });

      test('non-contiguous transposed layout matches keys', () {
        final layout = Layout(
          shape: [2, 3, 4],
          offset: 5,
        ).transpose(axes: [2, 0, 1]);
        check(layout.isContiguous).isFalse;
        final expected = [for (final k in layout.keys) layout.toIndex(k)];
        check(layout.indices.toList()).deepEquals(expected);
      });

      test('non-contiguous strided layout with step matches keys', () {
        final base = Layout(shape: [6, 8], offset: 2);
        final sliced = base.slice([
          const Slice(start: 1, end: 5, step: 2),
          const Slice(start: 6, end: 1, step: -2),
        ]);
        check(sliced.isContiguous).isFalse;
        final expected = [for (final k in sliced.keys) sliced.toIndex(k)];
        check(sliced.indices.toList()).deepEquals(expected);
      });
    });

    group('reshape and flip edge cases', () {
      test('reshape with -1 and 0 dimension throws ArgumentError', () {
        final empty = Layout(shape: [0, 4]);
        check(() => empty.reshape([0, -1])).throws<ArgumentError>();
        check(empty.reshape([-1, 4]).shape).deepEquals([0, 4]);
      });

      test('flip on 0 or 1 dimension preserves offset', () {
        final empty = Layout(shape: [0, 3], offset: 5);
        final flippedEmpty = empty.flip(axis: 0);
        check(flippedEmpty.offset).equals(5);
        check(flippedEmpty.shape).deepEquals([0, 3]);

        final single = Layout(shape: [1, 3], offset: 5);
        final flippedSingle = single.flip(axis: 0);
        check(flippedSingle.offset).equals(5);
      });

      test('getRange on empty flipped slice preserves valid offset and transpose throws RangeError', () {
        final flipped = Layout(shape: [3]).flip(axis: 0);
        final emptyRange = flipped.getRange(axis: 0, start: 3, end: 3);
        check(emptyRange.shape).deepEquals([0]);
        check(emptyRange.offset).equals(2);

        final tensor = Tensor<double>.fromIterable([1.0, 2.0, 3.0]).flip();
        final emptySlice = tensor.getRange(axis: 0, start: 3, end: 3).copy();
        check(emptySlice.shape).deepEquals([0]);

        check(() => Layout(shape: [2, 2]).transpose(axes: [2, 0]))
            .throws<RangeError>();
        final l1 = Layout(shape: [2, 3]);
        final l2 = Layout(shape: [2, 3]);
        final l3 = Layout(shape: [3, 2]);
        check(l1 == l2).isTrue;
        check(l1.hashCode).equals(l2.hashCode);
        check(l1 == l3).isFalse;
        check(l1 == Object()).isFalse;

        final t1 = Tensor<int>.fromIterable(List.generate(12, (i) => i));
        check(t1.hashCode).equals(
          Tensor<int>.fromIterable(List.generate(12, (i) => i)).hashCode,
        );
        check(t1.toString()).contains('...');

        final f32NonContig = Tensor<double>.fromIterable(
          [1.0, 2.0, 3.0, 4.0],
          shape: [2, 2],
          type: DataType.float32,
        ).transpose();
        final f64Copied = Float64Tensor.fromDoubleTensor(f32NonContig);
        check(f64Copied.getValue([0, 1])).equals(3.0);
      });
    });
  });
}
