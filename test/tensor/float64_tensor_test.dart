import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../test_utils.dart';

void main() {
  group('Float64Tensor', () {
    test('filled constructor', () {
      final t = Float64Tensor.filled(3.5, shape: [2, 3]);
      check(t.shape).deepEquals([2, 3]);
      check(t.length).equals(6);
      check(t.asTypedList).isA<Float64List>();
      check(t.asTypedList).deepEquals([3.5, 3.5, 3.5, 3.5, 3.5, 3.5]);
      check(t.get2D(0, 0)).equals(3.5);
      check(t.get2D(1, 2)).equals(3.5);
    });

    test('generate constructor', () {
      final t = Float64Tensor.generate(
        (key) => (key[0] * 3 + key[1]).toDouble(),
        shape: [2, 3],
      );
      check(t.asTypedList).deepEquals([0.0, 1.0, 2.0, 3.0, 4.0, 5.0]);
      check(t.get2D(1, 1)).equals(4.0);
    });

    test('fromIterable constructor', () {
      final t = Float64Tensor.fromIterable([1.0, 2.0, 3.0, 4.0], shape: [4]);
      check(t.length).equals(4);
      check(t.get1D(2)).equals(3.0);
      t.set1D(2, 42.0);
      check(t.get1D(2)).equals(42.0);
      check(t.asTypedList[2]).equals(42.0);
    });

    test('get2D and set2D fast access', () {
      final t = Float64Tensor.filled(0.0, shape: [2, 2]);
      t.set2D(0, 1, 7.5);
      t.set2D(1, 0, -2.5);
      check(t.get2D(0, 1)).equals(7.5);
      check(t.get2D(1, 0)).equals(-2.5);
      check(t.asTypedList[1]).equals(7.5);
      check(t.asTypedList[2]).equals(-2.5);
    });

    test('reshape and transpose', () {
      final t = Float64Tensor.generate(
        (key) => (key[0] * 3 + key[1]).toDouble(),
        shape: [2, 3],
      );
      final r = t.reshape([3, 2]);
      check(r.shape).deepEquals([3, 2]);
      check(r.get2D(0, 0)).equals(0.0);
      check(r.get2D(1, 0)).equals(2.0);

      final tr = t.transpose(axes: [1, 0]);
      check(tr.shape).deepEquals([3, 2]);
      check(tr.get2D(0, 1)).equals(3.0);
    });

    test('contiguous vectorized arithmetic operators', () {
      final a = Float64Tensor.fromIterable([1.0, 2.0, 3.0, 4.0], shape: [2, 2]);
      final b = Float64Tensor.fromIterable(
        [10.0, 20.0, 30.0, 40.0],
        shape: [2, 2],
      );

      final sum = a + b;
      check(sum.asTypedList).deepEquals([11.0, 22.0, 33.0, 44.0]);

      final diff = b - a;
      check(diff.asTypedList).deepEquals([9.0, 18.0, 27.0, 36.0]);

      final prod = a * b;
      check(prod.asTypedList).deepEquals([10.0, 40.0, 90.0, 160.0]);

      final div = b / a;
      check(div.asTypedList).deepEquals([10.0, 10.0, 10.0, 10.0]);

      final neg = -a;
      check(neg.asTypedList).deepEquals([-1.0, -2.0, -3.0, -4.0]);

      final scaled = a.scale(2.5);
      check(scaled.asTypedList).deepEquals([2.5, 5.0, 7.5, 10.0]);
    });

    test('non-contiguous arithmetic fallback', () {
      final a = Float64Tensor.generate(
        (key) => (key[0] * 2 + key[1]).toDouble(),
        shape: [2, 2],
      ).transpose(axes: [1, 0]);
      final b = Float64Tensor.filled(1.0, shape: [2, 2]);

      final resSum = a + b;
      check(resSum.shape).deepEquals([2, 2]);
      check(resSum.getValue([0, 1])).equals(3.0);

      final resDiff = a - b;
      check(resDiff.getValue([0, 1])).equals(1.0);

      final resProd = a * b;
      check(resProd.getValue([0, 1])).equals(2.0);

      final resDiv = a / b;
      check(resDiv.getValue([0, 1])).equals(2.0);

      final resNeg = -a;
      check(resNeg.getValue([0, 1])).equals(-2.0);

      final resScale = a.scale(3.0);
      check(resScale.getValue([0, 1])).equals(6.0);
    });

    test('pure Dart fallback execution mode', () {
      final prev = AccelerationManager.mode;
      try {
        AccelerationManager.mode = AccelerationMode.dart;
        final a = Float64Tensor.fromIterable(
          [1.0, 2.0, 3.0, 4.0],
          shape: [2, 2],
        );
        final b = Float64Tensor.fromIterable(
          [10.0, 20.0, 30.0, 40.0],
          shape: [2, 2],
        );

        check((a + b).asTypedList).deepEquals([11.0, 22.0, 33.0, 44.0]);
        check((b - a).asTypedList).deepEquals([9.0, 18.0, 27.0, 36.0]);
        check((a * b).asTypedList).deepEquals([10.0, 40.0, 90.0, 160.0]);
        check((b / a).asTypedList).deepEquals([10.0, 10.0, 10.0, 10.0]);
        check((-a).asTypedList).deepEquals([-1.0, -2.0, -3.0, -4.0]);
        check(a.scale(2.5).asTypedList).deepEquals([2.5, 5.0, 7.5, 10.0]);
      } finally {
        AccelerationManager.mode = prev;
      }
    });

    test(
      'constructor rejects non-Float64List backing and fromDoubleTensor copies',
      () {
        final f32Tensor = Tensor<double>.filled(
          1.0,
          shape: [2, 2],
          type: DataType.float32,
        );
        check(() => Float64Tensor(f32Tensor)).throws<ArgumentError>();

        final copied = Float64Tensor.fromDoubleTensor(f32Tensor);
        check(copied.shape).deepEquals([2, 2]);
        check(copied.asTypedList).isA<Float64List>();
        check(copied.asTypedList).deepEquals([1.0, 1.0, 1.0, 1.0]);
        copied.set2D(0, 0, 42.0);
        check(copied.get2D(0, 0)).equals(42.0);
        check(f32Tensor.getValue([0, 0])).equals(1.0);

        // View/sliced non-Float64List tensor copies only the view
        final largeF32 = Tensor<double>.fromIterable(
          [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
          shape: [2, 3],
          type: DataType.float32,
        );
        final slicedF32 = largeF32[1]; // shape: [3], offset: 3, length: 3
        final copiedSlice = Float64Tensor.fromDoubleTensor(slicedF32);
        check(copiedSlice.shape).deepEquals([3]);
        check(copiedSlice.length).equals(3);
        check(copiedSlice.asTypedList.length).equals(3);
        check(copiedSlice.asTypedList).deepEquals([4.0, 5.0, 6.0]);
      },
    );

    test('arithmetic with non-Float64List contiguous operand', () {
      final a = Float64Tensor.fromIterable([10.0, 20.0, 30.0], shape: [3]);
      final b = Tensor<double>.fromIterable(
        [2.0, 4.0, 5.0],
        shape: [3],
        type: DataType.float32,
      );

      check((a + b).asTypedList).deepEquals([12.0, 24.0, 35.0]);
      check((a - b).asTypedList).deepEquals([8.0, 16.0, 25.0]);
      check((a * b).asTypedList).deepEquals([20.0, 80.0, 150.0]);
      check((a / b).asTypedList).deepEquals([5.0, 5.0, 6.0]);
    });

    test('fromObject and redeclared view methods return Float64Tensor', () {
      final t = Float64Tensor.fromObject([
        [1.0, 2.0, 3.0],
        [4.0, 5.0, 6.0],
      ]);
      check(t.shape).deepEquals([2, 3]);
      check(t.asTypedList).deepEquals([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);

      final row0 = t[0];
      check(row0.asTypedList).identicalTo(t.asTypedList);
      check(row0.toFlatList()).deepEquals([1.0, 2.0, 3.0]);

      final flipped = t.flip(axis: 0);
      check(flipped.asTypedList).identicalTo(t.asTypedList);
      check(flipped.toFlatList()).deepEquals([4.0, 5.0, 6.0, 1.0, 2.0, 3.0]);

      final range = t.getRange(axis: 1, start: 1, end: 3);
      check(range.asTypedList).identicalTo(t.asTypedList);
      check(range.toFlatList()).deepEquals([2.0, 3.0, 5.0, 6.0]);

      final sliced = t.slice(const [Slice.all, Slice(start: 0, end: 2)]);
      check(sliced.asTypedList).identicalTo(t.asTypedList);
      check(sliced.toFlatList()).deepEquals([1.0, 2.0, 4.0, 5.0]);

      final copied = t[1].copy();
      check(copied.offset).equals(0);
      check(copied.asTypedList).deepEquals([4.0, 5.0, 6.0]);
    });

    test('copy into Float64Tensor target retains identity', () {
      final source = Float64Tensor.fromIterable([1.0, 2.0, 3.0]);
      final target = Float64Tensor.fromIterable([0.0, 0.0, 0.0]);
      final result = source.copy(target: target);
      check(identical(result, target)).isTrue;
      check(target.toFlatList()).deepEquals([1.0, 2.0, 3.0]);
    });

    test('normalizes tensor.type to DataType.float64', () {
      final raw = Tensor<double>.internal(
        type: const ObjectDataType<double>(),
        layout: Layout(shape: [2, 2]),
        data: Float64List.fromList([1.0, 2.0, 3.0, 4.0]),
      );
      final f64 = Float64Tensor(raw);
      check(f64.type).equals(DataType.float64);

      final tr = f64.transpose();
      final sum = tr + tr;
      check(sum.type).equals(DataType.float64);
      check(sum.asTypedList).isA<Float64List>();
      check(sum.toFlatList()).deepEquals([2.0, 6.0, 4.0, 8.0]);

      final fromExisting = Float64Tensor.fromDoubleTensor(raw);
      check(fromExisting.type).equals(DataType.float64);
      check(fromExisting.asTypedList).identicalTo(raw.data as Float64List);
    });

    test('swapAxes, squeeze, and unsqueeze return Float64Tensor views', () {
      final t = Float64Tensor.fromIterable(
        [1.0, 2.0, 3.0, 4.0],
        shape: [1, 2, 2],
      );
      final squeezed = t.squeeze();
      check(squeezed.shape).deepEquals([2, 2]);
      check(squeezed.asTypedList).identicalTo(t.asTypedList);

      final swapped = squeezed.swapAxes(0, 1);
      check(swapped.shape).deepEquals([2, 2]);
      check(swapped.get2D(0, 1)).equals(3.0);

      final unsqueezed = swapped.unsqueeze(2);
      check(unsqueezed.shape).deepEquals([2, 2, 1]);
      check(unsqueezed.asTypedList).identicalTo(t.asTypedList);
    });
  });

  group('Float64Tensor factories and select', () {
    test(
      'zeros, ones, identity, range, linearSpaced, and select work unboxed',
      () {
        final z = Float64Tensor.zeros([2, 3]);
        check(z.shape).deepEquals([2, 3]);
        check(z.asTypedList).deepEquals([0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);

        final o = Float64Tensor.ones([2, 2]);
        check(o.asTypedList).deepEquals([1.0, 1.0, 1.0, 1.0]);

        final eye = Float64Tensor.identity(2, cols: 3, offset: 1);
        check(eye.asTypedList).deepEquals([0.0, 1.0, 0.0, 0.0, 0.0, 1.0]);

        final r = Float64Tensor.range(0.0, 1.5, step: 0.5);
        check(r.asTypedList).deepEquals([0.0, 0.5, 1.0]);

        final ls = Float64Tensor.linearSpaced(0.0, 1.0, count: 3);
        check(ls.asTypedList).deepEquals([0.0, 0.5, 1.0]);

        final cond = Tensor<bool>.fromIterable([true, false, true]);
        final sel = Float64Tensor.select(cond, ls, r);
        check(sel.asTypedList).deepEquals([0.0, 0.5, 1.0]);
      },
    );
  });

  group('Float64Tensor unboxed matrixMultiply, reductions, and math ops', () {
    accelerationTest(
      'matrixMultiply delegates contiguous and target calls via Float64Tensor',
      () {
        final a = Float64Tensor.fromObject([
          [1.0, 2.0, 3.0],
          [4.0, 5.0, 6.0],
        ]);
        final b = Float64Tensor.fromObject([
          [7.0, 8.0],
          [9.0, 10.0],
          [11.0, 12.0],
        ]);
        final target = Float64Tensor.zeros([2, 2]);
        final out = a.matrixMultiply(b, target: target);
        check(out.asTypedList).identicalTo(target.asTypedList);
        check(out.asTypedList).deepEquals([58.0, 64.0, 139.0, 154.0]);
      },
      isSupported: Blas.isAvailable,
    );

    accelerationTest('scalar reductions sumAll, meanAll, minAll, maxAll, varianceAll, stdAll, and norm handle contiguous, offset, strided, and overflow cases', () {
      final full = Float64Tensor.fromIterable([1.0, 2.0, 4.0, 4.0, 5.0, 7.0]);
      final slice = full.getRange(axis: 0, start: 1, end: 5); // [2, 4, 4, 5]
      check(slice.sumAll()).equals(15.0);
      check(slice.meanAll()).isCloseTo(3.75, 1e-12);
      check(slice.minAll()).equals(2.0);
      check(slice.maxAll()).equals(5.0);
      check(slice.varianceAll(population: true)).isCloseTo(1.1875, 1e-12);
      check(slice.varianceAll()).isCloseTo(4.75 / 3.0, 1e-12);
      check(slice.standardDeviationAll(population: true))
          .isCloseTo(math.sqrt(1.1875), 1e-12);
      check(slice.standardDeviationAll())
          .isCloseTo(math.sqrt(4.75 / 3.0), 1e-12);
      check(slice.norm()).isCloseTo(math.sqrt(4.0 + 16.0 + 16.0 + 25.0), 1e-12);

      // Strided non-contiguous fallbacks
      final strided = Float64Tensor.fromObject([
        [3.0, 1.0],
        [4.0, 2.0],
      ]).transpose(); // [[3, 4], [1, 2]]
      check(strided.sumAll()).equals(10.0);
      check(strided.meanAll()).equals(2.5);
      check(strided.minAll()).equals(1.0);
      check(strided.maxAll()).equals(4.0);
      check(strided.varianceAll(population: true)).isCloseTo(1.25, 1e-12);
      check(strided.varianceAll()).isCloseTo(5.0 / 3.0, 1e-12);
      check(strided.standardDeviationAll(population: true))
          .isCloseTo(math.sqrt(1.25), 1e-12);
      check(strided.standardDeviationAll())
          .isCloseTo(math.sqrt(5.0 / 3.0), 1e-12);
      check(strided.norm(pNorm: 1)).equals(10.0);

      // Huge overflow-safe meanAll and stdAll
      final huge = Float64Tensor.fromObject([
        [1e308, 1e308],
        [1e308, 1e308],
      ]).transpose();
      check(huge.meanAll()).isCloseTo(1e308, 1e295);
      check(huge.standardDeviationAll()).equals(0.0);

      // NaN propagation in minAll / maxAll and empty guards
      final withNan = Float64Tensor.fromIterable([1.0, double.nan, 3.0]);
      check(withNan.minAll().isNaN).isTrue;
      check(withNan.maxAll().isNaN).isTrue;
      check(Float64Tensor.fromIterable([double.nan, 2.0]).minAll().isNaN)
          .isTrue;
      check(Float64Tensor.fromIterable([double.nan, 2.0]).maxAll().isNaN)
          .isTrue;

      final empty = Float64Tensor.zeros([0]);
      check(empty.sumAll()).equals(0.0);
      check(empty.meanAll).throws<StateError>();
      check(empty.minAll).throws<StateError>();
      check(empty.maxAll).throws<StateError>();
      check(empty.varianceAll).throws<StateError>();
    }, isSupported: Vforce.isAvailable && Blas.isAvailable);

    test(
      'axis reductions and cumulative scans return unboxed Float64Tensor',
      () {
        final m = Float64Tensor.fromObject([
          [1.0, 2.0, 3.0],
          [4.0, 5.0, 6.0],
        ]);
        check(m.sum(axis: 0).asTypedList).deepEquals([5.0, 7.0, 9.0]);
        check(m.product(axis: 0).asTypedList).deepEquals([4.0, 10.0, 18.0]);
        check(m.mean(axis: 1).asTypedList).deepEquals([2.0, 5.0]);
        check(m.min(axis: 1).asTypedList).deepEquals([1.0, 4.0]);
        check(m.max(axis: 0).asTypedList).deepEquals([4.0, 5.0, 6.0]);
        check(m.variance(axis: 1, population: true).asTypedList[0])
            .isCloseTo(2.0 / 3.0, 1e-12);
        check(m.standardDeviation(axis: 1, population: true).asTypedList[0])
            .isCloseTo(math.sqrt(2.0 / 3.0), 1e-12);
        check(m.variance(axis: 1).asTypedList[0]).isCloseTo(1.0, 1e-12);
        check(m.standardDeviation(axis: 1).asTypedList[0])
            .isCloseTo(1.0, 1e-12);
        check(m.cumulativeSum().asTypedList)
            .deepEquals([1.0, 3.0, 6.0, 10.0, 15.0, 21.0]);
        check(m.cumulativeProduct(axis: 1).asTypedList)
            .deepEquals([1.0, 2.0, 6.0, 4.0, 20.0, 120.0]);
      },
    );

    accelerationTest('unboxed elementwise transcendentals, pow, clamp, and rounding work on contiguous and strided tensors', () {
      final v = Float64Tensor.fromIterable([-1.2, 0.5, 1.0, 2.7]);
      check(v.abs().asTypedList).deepEquals([1.2, 0.5, 1.0, 2.7]);
      check(v.floor().asTypedList).deepEquals([-2.0, 0.0, 1.0, 2.0]);
      check(v.ceil().asTypedList).deepEquals([-1.0, 1.0, 1.0, 3.0]);
      check(v.round().asTypedList).deepEquals([-1.0, 1.0, 1.0, 3.0]);
      check(v.clamp(0.0, 2.0).asTypedList).deepEquals([0.0, 0.5, 1.0, 2.0]);
      check(() => v.clamp(2.0, 1.0)).throws<ArgumentError>();

      final pos = Float64Tensor.fromIterable([0.5, 1.0, 4.0, 9.0]);
      final sq = pos.getRange(axis: 0, start: 1, end: 4);
      check(sq.sqrt().asTypedList).deepEquals([1.0, 2.0, 3.0]);
      check(sq.exp().asTypedList[0]).isCloseTo(math.e, 1e-12);
      check(sq.log().asTypedList[0]).isCloseTo(0.0, 1e-12);
      check(sq.sin().asTypedList[0]).isCloseTo(math.sin(1.0), 1e-12);
      check(sq.cos().asTypedList[0]).isCloseTo(math.cos(1.0), 1e-12);
      check(sq.tan().asTypedList[0]).isCloseTo(math.tan(1.0), 1e-12);
      check(sq.pow(2.0).asTypedList).deepEquals([1.0, 16.0, 81.0]);
      check(sq.pow(0.5).asTypedList[1]).isCloseTo(2.0, 1e-12);

      final expT = Float64Tensor.fromIterable([2.0, 0.5, 0.5]);
      final pt = sq.powTensor(expT).asTypedList;
      check(pt[0]).isCloseTo(1.0, 1e-12);
      check(pt[1]).isCloseTo(2.0, 1e-12);
      check(pt[2]).isCloseTo(3.0, 1e-12);

      final expOffset = pos.getRange(axis: 0, start: 1, end: 4);
      final ptOff = sq.powTensor(expOffset).asTypedList;
      check(ptOff[0]).isCloseTo(1.0, 1e-12);

      // Non-contiguous strided fallbacks
      final strided = pos.reshape([2, 2]).transpose(); // [0.5, 4.0, 1.0, 9.0]
      check(strided.sqrt().asTypedList[1]).equals(2.0);
      check(strided.sin().asTypedList[2]).isCloseTo(math.sin(1.0), 1e-12);
      check(strided.pow(2.0).asTypedList[1]).equals(16.0);
      check(
        strided
            .powTensor(Float64Tensor.fromIterable([2.0, 0.5], shape: [1, 2]))
            .asTypedList[1],
      ).equals(2.0);
      check(strided.clamp(1.0, 5.0).asTypedList)
          .deepEquals([1.0, 4.0, 1.0, 5.0]);
      check(strided.floor().asTypedList).deepEquals([0.0, 4.0, 1.0, 9.0]);
    }, isSupported: Vforce.isAvailable);
  });
}
