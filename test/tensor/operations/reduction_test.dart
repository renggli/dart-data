import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../../test_utils.dart';

void main() {
  group('reduction', () {
    accelerationTest('sum global and along axis', () {
      final t = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        shape: [2, 3],
        type: DataType.float64,
      );

      // Global sum (routes to Vforce.sum for contiguous Float64)
      final globalSum = t.sum();
      check(globalSum.shape).isEmpty;
      check(globalSum.getValue([])).isCloseTo(21.0, 1e-10);

      // keepDims = true
      final globalKeep = t.sum(keepDims: true);
      check(globalKeep.shape).deepEquals([1, 1]);
      check(globalKeep.getValue([0, 0])).isCloseTo(21.0, 1e-10);

      // Axis 0: reduce rows -> [3]
      final sumAxis0 = t.sum(axis: 0);
      check(sumAxis0.shape).deepEquals([3]);
      check(sumAxis0.getValue([0])).isCloseTo(5.0, 1e-10);
      check(sumAxis0.getValue([1])).isCloseTo(7.0, 1e-10);
      check(sumAxis0.getValue([2])).isCloseTo(9.0, 1e-10);

      // Axis 1: reduce columns -> [2]
      final sumAxis1 = t.sum(axis: 1);
      check(sumAxis1.shape).deepEquals([2]);
      check(sumAxis1.getValue([0])).isCloseTo(6.0, 1e-10);
      check(sumAxis1.getValue([1])).isCloseTo(15.0, 1e-10);

      // Sliced Float64List (offset > 0) for sum/mean/variance/std and target
      final sliced = t[1]; // [4.0, 5.0, 6.0] with offset 3
      final sumTarget = Tensor<double>.filled(0.0, shape: []);
      check(sliced.sum(target: sumTarget).getValue([])).isCloseTo(15.0, 1e-10);
      final meanTarget = Tensor<double>.filled(0.0, shape: []);
      check(sliced.mean(target: meanTarget).getValue([])).isCloseTo(5.0, 1e-10);
      final varTarget = Tensor<double>.filled(0.0, shape: []);
      check(sliced.variance(target: varTarget).getValue([]))
          .isCloseTo(1.0, 1e-10);
      check(sliced.standardDeviation().getValue([])).isCloseTo(1.0, 1e-10);
    }, isSupported: Vforce.isAvailable);

    test('prod, all, and any reductions', () {
      final t = Tensor<int>.fromIterable([1, 2, 3, 4], shape: [2, 2]);
      check(t.product().getValue([])).equals(24);
      check(t.product(axis: 0).toFlatList()).deepEquals([3, 8]);
      check(t.product(axis: 1, keepDims: true).shape).deepEquals([2, 1]);

      final b = Tensor<bool>.fromObject([
        [true, false],
        [true, true],
      ]);
      check(b.all().getValue([])).isFalse;
      check(b.any().getValue([])).isTrue;
      check(b.all(axis: 1).toFlatList()).deepEquals([false, true]);
      check(b.any(axis: 0).toFlatList()).deepEquals([true, true]);
    });

    accelerationTest('mean along axis and global', () {
      final t = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        shape: [2, 3],
        type: DataType.float64,
      );

      final m = t.mean();
      check(m.shape).isEmpty;
      check(m.getValue([])).isCloseTo(3.5, 1e-10);

      final mKeep = t.mean(keepDims: true);
      check(mKeep.shape).deepEquals([1, 1]);
      check(mKeep.getValue([0, 0])).isCloseTo(3.5, 1e-10);

      final m0 = t.mean(axis: 0);
      check(m0.shape).deepEquals([3]);
      check(m0.getValue([0])).isCloseTo(2.5, 1e-10);
      check(m0.getValue([1])).isCloseTo(3.5, 1e-10);
      check(m0.getValue([2])).isCloseTo(4.5, 1e-10);

      final m1Keep = t.mean(axis: 1, keepDims: true);
      check(m1Keep.shape).deepEquals([2, 1]);
      check(m1Keep.getValue([0, 0])).isCloseTo(2.0, 1e-10);
      check(m1Keep.getValue([1, 0])).isCloseTo(5.0, 1e-10);

      // Target support
      final target = Tensor<double>.filled(0.0, shape: [3]);
      final ret = t.mean(axis: 0, target: target);
      check(ret).equals(target);
      check(target.getValue([0])).isCloseTo(2.5, 1e-10);

      // Non-contiguous transposed view
      final tTrans = t.transpose(axes: [1, 0]);
      final mTrans = tTrans.mean();
      check(mTrans.getValue([])).isCloseTo(3.5, 1e-10);
    }, isSupported: Vforce.isAvailable);

    accelerationTest('variance and std', () {
      final t = Tensor<double>.fromIterable([
        2.0,
        4.0,
        4.0,
        4.0,
        5.0,
        5.0,
        7.0,
        9.0,
      ], type: DataType.float64);

      // Population variance (population: true): mean is 5.0, sum of sq diff is 32.0, var = 4.0
      final vPop = t.variance(population: true);
      check(vPop.getValue([])).isCloseTo(4.0, 1e-10);

      // Sample variance (default, population: false): 32.0 / 7 = 4.5714285714
      final vSamp = t.variance();
      check(vSamp.getValue([])).isCloseTo(32.0 / 7.0, 1e-10);

      // standardDeviation: sqrt(4.0) = 2.0 (population), sqrt(32/7) (sample)
      final sPop = t.standardDeviation(population: true);
      check(sPop.getValue([])).isCloseTo(2.0, 1e-10);
      check(t.standardDeviation().getValue([]))
          .isCloseTo(math.sqrt(32.0 / 7.0), 1e-10);

      // Multi-dimensional axis variance and std
      final t2D = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        shape: [2, 3],
        type: DataType.float64,
      );
      // Axis 1: row 0 is [1, 2, 3], mean 2, diffs [-1, 0, 1], sumsq 2, population -> 2/3, sample -> 1
      final vAxis1 = t2D.variance(axis: 1, population: true);
      check(vAxis1.shape).deepEquals([2]);
      check(vAxis1.getValue([0])).isCloseTo(2.0 / 3.0, 1e-10);
      check(vAxis1.getValue([1])).isCloseTo(2.0 / 3.0, 1e-10);

      final sAxis1 = t2D.standardDeviation(axis: 1, population: true);
      check(sAxis1.getValue([0])).isCloseTo(math.sqrt(2.0 / 3.0), 1e-10);
      check(sAxis1.getValue([1])).isCloseTo(math.sqrt(2.0 / 3.0), 1e-10);

      // keepDims = true (default sample variance: 2 / 2 = 1.0)
      final vKeep = t2D.variance(axis: 1, keepDims: true);
      check(vKeep.shape).deepEquals([2, 1]);
      check(vKeep.getValue([0, 0])).isCloseTo(1.0, 1e-10);

      // Target with memory hazard
      final targetHazard = Tensor<double>.internal(
        type: DataType.float64,
        layout: Layout(shape: [2]),
        data: t2D.data,
      );
      final vTarget = t2D.variance(
        axis: 1,
        population: true,
        target: targetHazard,
      );
      check(vTarget).equals(targetHazard);
      check(targetHazard.getValue([0])).isCloseTo(2.0 / 3.0, 1e-10);

      // Int tensor variance
      final intTensor = Tensor<int>.fromIterable([
        2,
        4,
        4,
        4,
        5,
        5,
        7,
        9,
      ], type: DataType.int32);
      check(intTensor.variance(population: true).getValue([]))
          .isCloseTo(4.0, 1e-10);
      check(intTensor.standardDeviation(population: true).getValue([]))
          .isCloseTo(2.0, 1e-10);
    }, isSupported: Vforce.isAvailable);

    test('min, max, argmin, argmax', () {
      final t = Tensor<double>.fromIterable(
        [5.0, 1.0, 9.0, 3.0, 8.0, 2.0],
        shape: [2, 3],
        type: DataType.float64,
      );

      check(t.min().getValue([])).equals(1.0);
      check(t.max().getValue([])).equals(9.0);

      final minAxis1 = t.min(axis: 1);
      check(minAxis1.shape).deepEquals([2]);
      check(minAxis1.getValue([0])).equals(1.0);
      check(minAxis1.getValue([1])).equals(2.0);

      final argminGlobal = t.argMin();
      check(argminGlobal.shape).isEmpty;
      check(argminGlobal.getValue([])).equals(1);

      final argmaxGlobal = t.argMax();
      check(argmaxGlobal.shape).isEmpty;
      check(argmaxGlobal.getValue([])).equals(2);

      final argminAxis1 = t.argMin(axis: 1);
      check(argminAxis1.shape).deepEquals([2]);
      check(argminAxis1.getValue([0])).equals(1);
      check(argminAxis1.getValue([1])).equals(2);
    });

    accelerationTest('norm L1, L2, Linf, and general Lp', () {
      final t64 = Tensor<double>.fromIterable([
        3.0,
        -4.0,
      ], type: DataType.float64);
      check(t64.norm(pNorm: 1)).isCloseTo(7.0, 1e-10);
      check(t64.norm(pNorm: 2)).isCloseTo(5.0, 1e-10);
      check(t64.norm(pNorm: double.infinity)).isCloseTo(4.0, 1e-10);
      check(t64.norm(pNorm: 3))
          .isCloseTo(math.pow(27.0 + 64.0, 1.0 / 3.0), 1e-10);

      final t32 = Tensor<double>.fromIterable([
        3.0,
        -4.0,
      ], type: DataType.float32);
      check(t32.norm(pNorm: 2)).isCloseTo(5.0, 1e-5);
    }, isSupported: Blas.isAvailable);

    test('edge cases on empty tensors and target validation', () {
      final empty = Tensor<double>.filled(0.0, shape: [0]);
      check(empty.sum().getValue([])).equals(0.0);
      check(empty.norm(pNorm: 2)).equals(0.0);

      check(empty.mean).throws<StateError>();
      check(empty.min).throws<StateError>();
      check(empty.max).throws<StateError>();
      check(empty.argMin).throws<StateError>();
      check(empty.argMax).throws<StateError>();

      final empty2D = Tensor<double>.filled(0.0, shape: [2, 0]);
      check(() => empty2D.argMin(axis: 1)).throws<StateError>();
      check(() => empty2D.argMax(axis: 1)).throws<StateError>();
      check(() => empty2D.min(axis: 1)).throws<StateError>();
      check(() => empty2D.max(axis: 1)).throws<StateError>();

      final t = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0],
        shape: [2, 2],
      );
      check(() => t.mean(axis: 5)).throws<RangeError>();
      check(() => t.mean(axis: -5)).throws<RangeError>();
      check(() => t.variance(axis: 5)).throws<RangeError>();
      check(() => t.variance(axis: -5)).throws<RangeError>();

      final badTarget = Tensor<double>.filled(0.0, shape: [3]);
      check(() => t.sum(target: badTarget)).throws<ArgumentError>();
      check(() => t.sum(axis: 0, target: badTarget)).throws<ArgumentError>();
      check(() => t.min(target: badTarget)).throws<ArgumentError>();
      check(() => t.max(axis: 0, target: badTarget)).throws<ArgumentError>();

      final fracTensor = Tensor<Fraction>.fromIterable([
        Fraction(1, 2),
        Fraction(3, 2),
      ]);
      check(fracTensor.mean().getValue([])).equals(1.0);
      check(fracTensor.variance().getValue([])).equals(0.5);
      check(fracTensor.variance(population: true).getValue([])).equals(0.25);

      // NaN propagation in min, max, argmin, argmax, and norm(infinity)
      final nanTensor = Tensor<double>.fromIterable(
        [1.0, double.nan, 3.0, 4.0],
        shape: [2, 2],
      );
      check(nanTensor.min().getValue([]).isNaN).isTrue;
      check(nanTensor.max().getValue([]).isNaN).isTrue;
      check(nanTensor.min(axis: 1).toFlatList()[0].isNaN).isTrue;
      check(nanTensor.max(axis: 1).toFlatList()[0].isNaN).isTrue;
      check(nanTensor.argMin().getValue([])).equals(1);
      check(nanTensor.argMax().getValue([])).equals(1);
      check(nanTensor.argMin(axis: 1).toFlatList()).deepEquals([1, 0]);
      check(nanTensor.argMax(axis: 1).toFlatList()).deepEquals([1, 1]);
      check(nanTensor.norm(pNorm: double.infinity).isNaN).isTrue;

      // min/max along non-empty axis on [0, 3] tensor returns [0] tensor
      final emptyRows = Tensor<double>.filled(0.0, shape: [0, 3]);
      check(emptyRows.min(axis: 1).shape).deepEquals([0]);
      check(emptyRows.max(axis: 1).shape).deepEquals([0]);
      check(() => emptyRows.min(axis: 0)).throws<StateError>();
      check(() => emptyRows.max(axis: 0)).throws<StateError>();

      // Complex 2-norm, min with target and memory hazard, and out-of-range axis
      final cTensor = Tensor<Complex>.fromIterable([
        const Complex(3, 4),
      ], type: DataType.complex);
      check(cTensor.norm(pNorm: 2)).isCloseTo(5.0, 1e-12);
      final scalarTarget = Tensor<double>.filled(0.0, shape: []);
      check(t.min(target: scalarTarget)).equals(scalarTarget);
      check(() => t.min(axis: 5)).throws<RangeError>();
      final sharedTarget = Tensor<double>.internal(
        type: DataType.float64,
        layout: Layout(shape: [2]),
        data: t.data,
      );
      check(t.min(axis: 1, target: sharedTarget)).equals(sharedTarget);
    });

    test(
      'norm validates pNorm >= 1 and scaled summation prevents overflow',
      () {
        final t = Tensor<double>.fromIterable([3.0, 4.0]);
        check(() => t.norm(pNorm: 0)).throws<ArgumentError>();
        check(() => t.norm(pNorm: -1)).throws<ArgumentError>();
        check(() => t.norm(pNorm: double.nan)).throws<ArgumentError>();

        // Non-contiguous tensor falls back to non-BLAS loop, where scaled summation prevents overflow
        final largeStrided = Tensor<double>.internal(
          type: DataType.float64,
          layout: Layout(shape: [2], strides: [2]),
          data: [3e160, 0.0, 4e160, 0.0],
        );
        check(largeStrided.norm(pNorm: 2)).isCloseTo(5e160, 1e148);
        check(largeStrided.norm(pNorm: 3))
            .isCloseTo(math.pow(27 + 64, 1 / 3) * 1e160, 1e148);
        check(
          Tensor<double>.fromIterable([1.0, double.nan]).norm(pNorm: 3).isNaN,
        ).isTrue;
        check(Tensor<double>.fromIterable([0.0, 0.0]).norm(pNorm: 3))
            .equals(0.0);
      },
    );

    test('overflow-safe mean, overflow/underflow-safe std, ddof validation, and argmin/argmax targets', () {
      // Non-Float64List and axis mean with near-max finite values
      final hugeF32 = Tensor<double>.fromIterable(
        [1e308, 1e308],
        shape: [1, 2],
        type: DataType.float32,
      );
      // float32 cannot hold 1e308, so use Fraction / ObjectDataType<double> for finite 1e308
      final hugeObj = Tensor<double>.internal(
        type: const ObjectDataType<double>(),
        layout: Layout(shape: [1, 2]),
        data: [1e308, 1e308],
      );
      check(hugeObj.mean().getValue([])).isCloseTo(1e308, 1e295);
      check(hugeObj.mean(axis: 1).getValue([0])).isCloseTo(1e308, 1e295);
      check(hugeF32.mean().getValue([]).isInfinite).isTrue;

      // Overflowing variance -> finite std via ScaledNormAccumulator (global and per-axis)
      final hugeStd = Tensor<double>.fromIterable(
        [1e200, 2e200, 1e-200, 2e-200],
        shape: [2, 2],
      );
      check(hugeStd[0].standardDeviation(population: true).getValue([]))
          .isCloseTo(5e199, 1e186);
      check(hugeStd[1].standardDeviation(population: true).getValue([]))
          .isCloseTo(5e-201, 1e-214);
      final axisStd = hugeStd.standardDeviation(axis: 1, population: true);
      check(axisStd.getValue([0])).isCloseTo(5e199, 1e186);
      check(axisStd.getValue([1])).isCloseTo(5e-201, 1e-214);
      check(
        Tensor<double>.fromIterable([double.infinity, 1.0])
            .standardDeviation()
            .getValue([])
            .isNaN,
      ).isTrue;

      // Insufficient degrees of freedom throws StateError
      final singleVal = Tensor<double>.fromIterable([42.0]);
      check(singleVal.variance).throws<StateError>();
      check(singleVal.standardDeviation).throws<StateError>();
      check(singleVal.variance(population: true).getValue([])).equals(0.0);

      // Hazard-safe std and argMin/argMax target support
      final t2D = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0],
        shape: [2, 2],
      );
      final sharedDoubleTarget = Tensor<double>.internal(
        type: DataType.float64,
        layout: Layout(shape: [2]),
        data: t2D.data,
      );
      check(
        t2D.standardDeviation(
          axis: 1,
          population: true,
          target: sharedDoubleTarget,
        ),
      ).equals(sharedDoubleTarget);
      check(sharedDoubleTarget.getValue([0])).isCloseTo(0.5, 1e-12);

      final argGlobalTarget = Tensor<int>.filled(-1, shape: []);
      check(t2D.argMin(target: argGlobalTarget)).equals(argGlobalTarget);
      check(argGlobalTarget.getValue([])).equals(0);

      final intGrid = Tensor<int>.fromIterable([5, 2, 1, 9], shape: [2, 2]);
      final sharedArgTarget = Tensor<int>.internal(
        type: DataType.int32,
        layout: Layout(shape: [2]),
        data: intGrid.data,
      );
      check(intGrid.argMax(axis: 1, target: sharedArgTarget))
          .equals(sharedArgTarget);
      check(sharedArgTarget.getValue([0])).equals(0);
      check(sharedArgTarget.getValue([1])).equals(1);

      check(() => t2D.argMin(target: Tensor<int>.filled(0, shape: [2])))
          .throws<ArgumentError>();

      // Shared-memory target in axis mean and non-contiguous global min (initialValue == null)
      final fresh2D = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0],
        shape: [2, 2],
      );
      final sharedMeanTarget = Tensor<double>.internal(
        type: DataType.float64,
        layout: Layout(shape: [2]),
        data: fresh2D.data,
      );
      check(fresh2D.mean(axis: 0, target: sharedMeanTarget))
          .equals(sharedMeanTarget);
      check(sharedMeanTarget.toFlatList()).deepEquals([2.0, 3.0]);

      final freshIntGrid = Tensor<int>.fromIterable(
        [5, 2, 1, 9],
        shape: [2, 2],
      );
      final intMin = freshIntGrid.transpose(axes: [1, 0]).min();
      check(intMin.getValue([])).equals(1);
    });
  });

  group('Tensor cumulative scans and sorting', () {
    test(
      'cumsum and cumprod operate flatly, along axis, strided, and hazard-safe',
      () {
        final a = Tensor<double>.fromIterable(
          [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
          shape: [2, 3],
        );

        check(a.cumulativeSum().toFlatList())
            .deepEquals([1.0, 3.0, 6.0, 10.0, 15.0, 21.0]);
        check(a.cumulativeProduct().toFlatList())
            .deepEquals([1.0, 2.0, 6.0, 24.0, 120.0, 720.0]);

        check(a.cumulativeSum(axis: 0).toNestedList() as List).deepEquals([
          [1.0, 2.0, 3.0],
          [5.0, 7.0, 9.0],
        ]);
        check(a.cumulativeProduct(axis: -1).toNestedList() as List).deepEquals([
          [1.0, 2.0, 6.0],
          [4.0, 20.0, 120.0],
        ]);

        // Strided transposed input and hazard-safe target
        final aT = a.transpose(); // [[1, 4], [2, 5], [3, 6]]
        check(aT.cumulativeSum().toFlatList())
            .deepEquals([1.0, 5.0, 7.0, 12.0, 15.0, 21.0]);
        check(aT.cumulativeSum(axis: 1).toNestedList() as List).deepEquals([
          [1.0, 5.0],
          [2.0, 7.0],
          [3.0, 9.0],
        ]);

        final sharedFlat = Tensor<double>.internal(
          type: DataType.float64,
          layout: Layout(shape: [6]),
          data: a.data,
        );
        check(a.cumulativeSum(target: sharedFlat)).equals(sharedFlat);
        check(sharedFlat.toFlatList())
            .deepEquals([1.0, 3.0, 6.0, 10.0, 15.0, 21.0]);

        final b = Tensor<int>.fromIterable([1, 2, 3, 4], shape: [2, 2]);
        final sharedAxis = Tensor<int>.internal(
          type: DataType.int32,
          layout: Layout(shape: [2, 2]),
          data: b.data,
        );
        check(b.cumulativeProduct(axis: 0, target: sharedAxis))
            .equals(sharedAxis);
        check(sharedAxis.toFlatList()).deepEquals([1, 2, 3, 8]);

        // Empty and scalar edge cases
        check(Tensor<double>.zeros([0]).cumulativeSum().shape).deepEquals([0]);
        check(Tensor<double>.zeros([0, 2]).cumulativeSum(axis: 1).shape)
            .deepEquals([0, 2]);
        check(
          () => Tensor<double>.filled(
            1.0,
            shape: const [],
          ).cumulativeSum(axis: 0),
        ).throws<ArgumentError>();
      },
    );

    test(
      'sort and sortIndices sort fibers deterministically with NaN last',
      () {
        final t = Tensor<double>.fromIterable(
          [3.0, double.nan, 1.0, 2.0, 2.0, -5.0],
          shape: [2, 3],
        );

        final asc = t.sort(axis: 1);
        check(asc.getValue([0, 0])).equals(1.0);
        check(asc.getValue([0, 1])).equals(3.0);
        check(asc.getValue([0, 2]).isNaN).isTrue;
        check(asc.getValue([1, 0])).equals(-5.0);
        check(asc.getValue([1, 1])).equals(2.0);
        check(asc.getValue([1, 2])).equals(2.0);

        final idxAsc = t.sortIndices(axis: 1);
        check(idxAsc.toNestedList() as List).deepEquals([
          [2, 0, 1],
          [2, 0, 1], // tie preserves original index order 0 before 1
        ]);

        final desc = t.sort(axis: -1, ascending: false);
        check(desc.getValue([0, 0])).equals(3.0);
        check(desc.getValue([0, 1])).equals(1.0);
        check(desc.getValue([0, 2]).isNaN).isTrue; // NaN always last

        final idxDesc = t.sortIndices(axis: 1, ascending: false);
        check(idxDesc.toNestedList() as List).deepEquals([
          [0, 2, 1],
          [0, 1, 2], // stable tie preserves 0 before 1
        ]);

        // Transposed non-contiguous sort and empty sort
        final ints = Tensor<int>.fromIterable(
          [4, 1, 3, 2],
          shape: [2, 2],
        ).transpose();
        check(ints.sort(axis: 0).toNestedList() as List).deepEquals([
          [1, 2],
          [4, 3],
        ]);
        check(Tensor<int>.zeros([2, 0]).sort().shape).deepEquals([2, 0]);
        check(() => Tensor<int>.filled(1, shape: const []).sort())
            .throws<ArgumentError>();
        check(() => Tensor<int>.filled(1, shape: const []).sortIndices())
            .throws<ArgumentError>();

        final twoNans = Tensor<double>.fromIterable([double.nan, double.nan]);
        check(twoNans.sortIndices().toFlatList()).deepEquals([0, 1]);
      },
    );

    test('sort matches double.compareTo on signed zeros and handles large introsort inputs', () {
      final signedZeros = Tensor<double>.fromIterable([
        0.0,
        -1.0,
        -0.0,
        double.nan,
        0.0,
        -0.0,
        1.0,
      ]);

      final asc = signedZeros.sort(ascending: true).toFlatList();
      check(asc[0]).equals(-1.0);
      check(asc[1] == 0.0 && asc[1].isNegative).isTrue;
      check(asc[2] == 0.0 && asc[2].isNegative).isTrue;
      check(asc[3] == 0.0 && !asc[3].isNegative).isTrue;
      check(asc[4] == 0.0 && !asc[4].isNegative).isTrue;
      check(asc[5]).equals(1.0);
      check(asc[6].isNaN).isTrue;

      final desc = signedZeros.sort(ascending: false).toFlatList();
      check(desc[0]).equals(1.0);
      check(desc[1] == 0.0 && !desc[1].isNegative).isTrue;
      check(desc[2] == 0.0 && !desc[2].isNegative).isTrue;
      check(desc[3] == 0.0 && desc[3].isNegative).isTrue;
      check(desc[4] == 0.0 && desc[4].isNegative).isTrue;
      check(desc[5]).equals(-1.0);
      check(desc[6].isNaN).isTrue;

      // Verify ascending/descending parity with sortIndices on signed zeros.
      final idxAsc = signedZeros.sortIndices(ascending: true).toFlatList();
      for (var i = 0; i < asc.length - 1; i++) {
        final byIdx = signedZeros.getValue([idxAsc[i]]);
        check(asc[i]).equals(byIdx);
        check(asc[i].isNegative).equals(byIdx.isNegative);
      }

      // Large organ-pipe / sawtooth float & int tensors exercise introsort partitioning.
      final largeFloats = Tensor<double>.fromIterable([
        for (var i = 0; i < 256; i++) ((i * 73) % 31).toDouble() - 15.0,
      ]);
      final sortedFloats = largeFloats.sort().toFlatList();
      for (var i = 1; i < sortedFloats.length; i++) {
        check(sortedFloats[i - 1]).isLessOrEqual(sortedFloats[i]);
      }

      final largeInts = Tensor<int>.fromIterable([
        for (var i = 0; i < 256; i++) (i * 97) % 29 - 14,
      ]);
      final sortedInts = largeInts.sort(ascending: false).toFlatList();
      for (var i = 1; i < sortedInts.length; i++) {
        check(sortedInts[i - 1]).isGreaterOrEqual(sortedInts[i]);
      }
    });

    test('sort triggers heapsort fallback on adversarial median-of-3 killer input', () {
      // Build McIlroy median-of-3 killer permutation of length 64 so introsort
      // exhausts its 2 * bitLength depth limit and falls back to heapsort.
      const n = 64;
      final idx = List<int>.generate(n, (i) => i);
      final vals = List<int>.filled(n, -1);
      var nextVal = 0;
      var candidate = -1;
      int cmp(int i, int j) {
        if (vals[i] == -1 && vals[j] == -1) {
          if (i == candidate) {
            vals[i] = nextVal++;
          } else {
            vals[j] = nextVal++;
          }
        }
        if (vals[i] == -1) {
          candidate = i;
          return 1;
        }
        if (vals[j] == -1) {
          candidate = j;
          return -1;
        }
        return vals[i].compareTo(vals[j]);
      }

      int med3(int x, int y, int z) => cmp(x, y) < 0
          ? (cmp(y, z) < 0 ? y : (cmp(x, z) < 0 ? z : x))
          : (cmp(x, z) < 0 ? x : (cmp(y, z) < 0 ? z : y));
      void simulate(int lo, int hi) {
        while (hi - lo > 16) {
          final mid = lo + ((hi - lo) >> 1);
          final pivot = med3(idx[lo], idx[mid], idx[hi]);
          var lt = lo;
          var i = lo;
          var gt = hi;
          while (i <= gt) {
            final c = cmp(idx[i], pivot);
            if (c < 0) {
              final tmp = idx[i];
              idx[i] = idx[lt];
              idx[lt] = tmp;
              lt++;
              i++;
            } else if (c > 0) {
              final tmp = idx[i];
              idx[i] = idx[gt];
              idx[gt] = tmp;
              gt--;
            } else {
              i++;
            }
          }
          if (lt - lo < hi - gt) {
            if (lo < lt - 1) simulate(lo, lt - 1);
            lo = gt + 1;
          } else {
            if (gt + 1 < hi) simulate(gt + 1, hi);
            hi = lt - 1;
          }
        }
      }

      simulate(0, n - 1);
      for (var i = 0; i < n; i++) {
        if (vals[i] == -1) vals[i] = nextVal++;
      }
      final negVals = [for (final v in vals) n - 1 - v];

      final floatAsc = Tensor<double>.fromIterable([
        for (final v in vals) v.toDouble(),
      ]).sort(ascending: true).toFlatList();
      final floatDesc = Tensor<double>.fromIterable([
        for (final v in negVals) v.toDouble(),
      ]).sort(ascending: false).toFlatList();
      final intAsc = Tensor<int>.fromIterable(vals)
          .sort(ascending: true)
          .toFlatList();
      final intDesc = Tensor<int>.fromIterable(negVals)
          .sort(ascending: false)
          .toFlatList();

      for (var i = 0; i < n; i++) {
        check(floatAsc[i]).equals(i.toDouble());
        check(floatDesc[i]).equals((n - 1 - i).toDouble());
        check(intAsc[i]).equals(i);
        check(intDesc[i]).equals(n - 1 - i);
      }
    });
  });
}
