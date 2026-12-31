import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../../acceleration/test_utils.dart';

void main() {
  group('matrixMultiply', () {
    accelerationTest('2D Float64 matrix multiplication', () {
      final a = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        shape: [2, 3],
        type: DataType.float64,
      );
      final b = Tensor<double>.fromIterable(
        [7.0, 8.0, 9.0, 10.0, 11.0, 12.0],
        shape: [3, 2],
        type: DataType.float64,
      );

      final c = a.matrixMultiply(b);
      check(c.shape).deepEquals([2, 2]);
      // [1*7 + 2*9 + 3*11, 1*8 + 2*10 + 3*12] = [58, 64]
      // [4*7 + 5*9 + 6*11, 4*8 + 5*10 + 6*12] = [139, 154]
      check(c.getValue([0, 0])).isCloseTo(58.0, 1e-10);
      check(c.getValue([0, 1])).isCloseTo(64.0, 1e-10);
      check(c.getValue([1, 0])).isCloseTo(139.0, 1e-10);
      check(c.getValue([1, 1])).isCloseTo(154.0, 1e-10);
    }, isSupported: Blas.isAvailable);

    accelerationTest('2D Float32 matrix multiplication', () {
      final a = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0],
        shape: [2, 2],
        type: DataType.float32,
      );
      final b = Tensor<double>.fromIterable(
        [2.0, 0.0, 1.0, 2.0],
        shape: [2, 2],
        type: DataType.float32,
      );

      final c = a.matrixMultiply(b);
      check(c.shape).deepEquals([2, 2]);
      check(c.getValue([0, 0])).isCloseTo(4.0, 1e-5);
      check(c.getValue([0, 1])).isCloseTo(4.0, 1e-5);
      check(c.getValue([1, 0])).isCloseTo(10.0, 1e-5);
      check(c.getValue([1, 1])).isCloseTo(8.0, 1e-5);
    }, isSupported: Blas.isAvailable);

    test('generic int matrix multiplication', () {
      final a = Tensor<int>.fromIterable(
        [1, 2, 3, 4],
        shape: [2, 2],
        type: DataType.int32,
      );
      final b = Tensor<int>.fromIterable(
        [2, 0, 1, 2],
        shape: [2, 2],
        type: DataType.int32,
      );

      final c = a.matrixMultiply(b);
      check(c.shape).deepEquals([2, 2]);
      check(c.getValue([0, 0])).equals(4);
      check(c.getValue([0, 1])).equals(4);
      check(c.getValue([1, 0])).equals(10);
      check(c.getValue([1, 1])).equals(8);
    });

    accelerationTest('transposed combinations', () {
      final a = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        shape: [3, 2],
        type: DataType.float64,
      );
      final b = Tensor<double>.fromIterable(
        [7.0, 8.0, 9.0, 10.0, 11.0, 12.0],
        shape: [3, 2],
        type: DataType.float64,
      );

      // A^T [2, 3] * B [3, 2] -> [2, 2]
      final aT = a.transpose();
      final c1 = aT.matrixMultiply(b);
      check(c1.shape).deepEquals([2, 2]);
      // [1*7 + 3*9 + 5*11, 1*8 + 3*10 + 5*12] = [89, 98]
      // [2*7 + 4*9 + 6*11, 2*8 + 4*10 + 6*12] = [116, 128]
      check(c1.getValue([0, 0])).isCloseTo(89.0, 1e-10);
      check(c1.getValue([0, 1])).isCloseTo(98.0, 1e-10);
      check(c1.getValue([1, 0])).isCloseTo(116.0, 1e-10);
      check(c1.getValue([1, 1])).isCloseTo(128.0, 1e-10);

      // A [3, 2] * B^T [2, 3] -> [3, 3]
      final bT = b.transpose();
      final c2 = a.matrixMultiply(bT);
      check(c2.shape).deepEquals([3, 3]);
      check(c2.getValue([0, 0])).isCloseTo(23.0, 1e-10);
      check(c2.getValue([2, 2])).isCloseTo(127.0, 1e-10);
    }, isSupported: Blas.isAvailable);

    accelerationTest('batched matrix multiplication with broadcasting', () {
      final a = Tensor<double>.generate(
        (idx) => (idx[0] + 1) * 1.0,
        shape: [2, 1, 2, 2],
        type: DataType.float64,
      );
      final b = Tensor<double>.filled(
        1.0,
        shape: [1, 3, 2, 2],
        type: DataType.float64,
      );

      final c = a.matrixMultiply(b);
      check(c.shape).deepEquals([2, 3, 2, 2]);
      for (var b0 = 0; b0 < 2; b0++) {
        for (var b1 = 0; b1 < 3; b1++) {
          final expected = (b0 + 1) * 2.0;
          check(c.getValue([b0, b1, 0, 0])).isCloseTo(expected, 1e-10);
          check(c.getValue([b0, b1, 1, 1])).isCloseTo(expected, 1e-10);
        }
      }
    }, isSupported: Blas.isAvailable);

    test('zero dimensions and inner dimension 0', () {
      final aZeroK = Tensor<double>.filled(
        1.0,
        shape: [2, 0],
        type: DataType.float64,
      );
      final bZeroK = Tensor<double>.filled(
        1.0,
        shape: [0, 3],
        type: DataType.float64,
      );
      final cZeroK = aZeroK.matrixMultiply(bZeroK);
      check(cZeroK.shape).deepEquals([2, 3]);
      for (var i = 0; i < 2; i++) {
        for (var j = 0; j < 3; j++) {
          check(cZeroK.getValue([i, j])).equals(0.0);
        }
      }

      final aEmpty = Tensor<double>.filled(
        1.0,
        shape: [0, 2],
        type: DataType.float64,
      );
      final bEmpty = Tensor<double>.filled(
        1.0,
        shape: [2, 3],
        type: DataType.float64,
      );
      final cEmpty = aEmpty.matrixMultiply(bEmpty);
      check(cEmpty.shape).deepEquals([0, 3]);
    });

    test('in-place target and aliasing hazard', () {
      final a = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0],
        shape: [2, 2],
        type: DataType.float64,
      );
      final b = Tensor<double>.fromIterable(
        [2.0, 0.0, 1.0, 2.0],
        shape: [2, 2],
        type: DataType.float64,
      );

      // Explicit target
      final target = Tensor<double>.filled(
        0.0,
        shape: [2, 2],
        type: DataType.float64,
      );
      final res = a.matrixMultiply(b, target: target);
      check(identical(res, target)).isTrue;
      check(target.getValue([0, 0])).isCloseTo(4.0, 1e-10);
      check(target.getValue([1, 1])).isCloseTo(8.0, 1e-10);

      // Target aliases input: a.matrixMultiply(b, target: a)
      final aliasedRes = a.matrixMultiply(b, target: a);
      check(identical(aliasedRes, a)).isTrue;
      check(a.getValue([0, 0])).isCloseTo(4.0, 1e-10);
      check(a.getValue([0, 1])).isCloseTo(4.0, 1e-10);
      check(a.getValue([1, 0])).isCloseTo(10.0, 1e-10);
      check(a.getValue([1, 1])).isCloseTo(8.0, 1e-10);
    });

    test('validation errors', () {
      final t1D = Tensor<double>.filled(1.0, shape: [3]);
      final t2D = Tensor<double>.filled(1.0, shape: [3, 3]);
      check(() => t1D.matrixMultiply(t2D)).throws<ArgumentError>();
      check(() => t2D.matrixMultiply(t1D)).throws<ArgumentError>();

      final mismatch = Tensor<double>.filled(1.0, shape: [4, 2]);
      check(() => t2D.matrixMultiply(mismatch)).throws<ArgumentError>();

      final badTargetRank = Tensor<double>.filled(0.0, shape: [3]);
      check(() => t2D.matrixMultiply(t2D, target: badTargetRank))
          .throws<ArgumentError>();

      final badTargetShape = Tensor<double>.filled(0.0, shape: [2, 2]);
      check(() => t2D.matrixMultiply(t2D, target: badTargetShape))
          .throws<ArgumentError>();

      // Inner dimension 0 (e.g. [2, 0] * [0, 3] -> [2, 3] zeros)
      final a20 = Tensor<double>.filled(0.0, shape: [2, 0]);
      final b03 = Tensor<double>.filled(0.0, shape: [0, 3]);
      final c23 = a20.matrixMultiply(b03);
      check(c23.shape).deepEquals([2, 3]);
      check(c23.toFlatList()).deepEquals([0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);

      // Transposed 1-column matrix (innerDim == 1, strides[0] == 1)
      final a31 = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0],
        shape: [1, 3],
      ).transpose(axes: [1, 0]);
      final b12 = Tensor<double>.fromIterable([4.0, 5.0], shape: [1, 2]);
      check(a31.matrixMultiply(b12).shape).deepEquals([3, 2]);

      // Non-contiguous target in batched matrixMultiply with innerDim == 0
      final batchA = Tensor<double>.filled(0.0, shape: [2, 2, 0]);
      final batchB = Tensor<double>.filled(0.0, shape: [2, 0, 2]);
      final fullTarget = Tensor<double>.filled(1.0, shape: [2, 2, 4]);
      final slicedTarget = fullTarget.getRange(axis: 2, start: 0, end: 2);
      batchA.matrixMultiply(batchB, target: slicedTarget);
      check(slicedTarget.toFlatList()).every(.it()..equals(0.0));

      // Incompatible batch shapes
      final badBatchA = Tensor<double>.filled(1.0, shape: [2, 2, 2]);
      final badBatchB = Tensor<double>.filled(1.0, shape: [3, 2, 2]);
      check(() => badBatchA.matrixMultiply(badBatchB)).throws<ArgumentError>();
    });

    accelerationTest('2D Complex matrix multiplication', () {
      final a = Tensor<Complex>.fromIterable(
        const [Complex(1, 2), Complex(3, -1), Complex(0, 4), Complex(2, 1)],
        shape: const [2, 2],
        type: DataType.complex,
      );
      final b = Tensor<Complex>.fromIterable(
        const [Complex(2, 0), Complex(1, 1), Complex(-1, 3), Complex(0, -2)],
        shape: const [2, 2],
        type: DataType.complex,
      );

      final c = a.matrixMultiply(b);
      check(c.shape).deepEquals([2, 2]);
      // c[0,0] = (1+2i)*2 + (3-i)*(-1+3i) = (2+4i) + (0+10i) = 2+14i
      // c[0,1] = (1+2i)*(1+i) + (3-i)*(-2i) = (-1+3i) + (-2-6i) = -3-3i
      // c[1,0] = (4i)*2 + (2+i)*(-1+3i) = 8i + (-5+5i) = -5+13i
      // c[1,1] = (4i)*(1+i) + (2+i)*(-2i) = (-4+4i) + (2-4i) = -2+0i
      check(c.getValue([0, 0]).a).isCloseTo(2.0, 1e-10);
      check(c.getValue([0, 0]).b).isCloseTo(14.0, 1e-10);
      check(c.getValue([0, 1]).a).isCloseTo(-3.0, 1e-10);
      check(c.getValue([0, 1]).b).isCloseTo(-3.0, 1e-10);
      check(c.getValue([1, 0]).a).isCloseTo(-5.0, 1e-10);
      check(c.getValue([1, 0]).b).isCloseTo(13.0, 1e-10);
      check(c.getValue([1, 1]).a).isCloseTo(-2.0, 1e-10);
      check(c.getValue([1, 1]).b).isCloseTo(0.0, 1e-10);
    }, isSupported: Blas.isAvailable);

    accelerationTest('batched Float32 matrix multiplication', () {
      final a = Tensor<double>.fromIterable(
        const [1.0, 2.0, 3.0, 4.0, 2.0, 0.0, 0.0, 2.0],
        shape: const [2, 2, 2],
        type: DataType.float32,
      );
      final b = Tensor<double>.fromIterable(
        const [1.0, 0.0, 0.0, 1.0],
        shape: const [1, 2, 2],
        type: DataType.float32,
      );

      final c = a.matrixMultiply(b);
      check(c.shape).deepEquals([2, 2, 2]);
      check(c.getValue([0, 0, 0])).isCloseTo(1.0, 1e-5);
      check(c.getValue([0, 1, 1])).isCloseTo(4.0, 1e-5);
      check(c.getValue([1, 0, 0])).isCloseTo(2.0, 1e-5);
      check(c.getValue([1, 1, 1])).isCloseTo(2.0, 1e-5);
    }, isSupported: Blas.isAvailable);

    accelerationTest('batched Complex matrix multiplication', () {
      final a = Tensor<Complex>.fromIterable(
        const [
          Complex(1, 1),
          Complex(2, 0),
          Complex(0, -1),
          Complex(3, 2),
          Complex(2, -1),
          Complex(0, 1),
          Complex(1, 0),
          Complex(1, 1),
        ],
        shape: const [2, 2, 2],
        type: DataType.complex,
      );
      final b = Tensor<Complex>.fromIterable(
        const [Complex.one, Complex.zero, Complex.zero, Complex(0, 1)],
        shape: const [1, 2, 2],
        type: DataType.complex,
      );

      final c = a.matrixMultiply(b);
      check(c.shape).deepEquals([2, 2, 2]);
      check(c.getValue([0, 0, 0]).a).isCloseTo(1.0, 1e-10);
      check(c.getValue([0, 0, 0]).b).isCloseTo(1.0, 1e-10);
      check(c.getValue([0, 0, 1]).a).isCloseTo(0.0, 1e-10);
      check(c.getValue([0, 0, 1]).b).isCloseTo(2.0, 1e-10);
      check(c.getValue([1, 1, 1]).a).isCloseTo(-1.0, 1e-10);
      check(c.getValue([1, 1, 1]).b).isCloseTo(1.0, 1e-10);
    }, isSupported: Blas.isAvailable);

    accelerationTest('batched matrix multiplication with aliased target', () {
      final a = Tensor<double>.fromIterable(
        const [1.0, 2.0, 3.0, 4.0, 2.0, 0.0, 1.0, 3.0],
        shape: const [2, 2, 2],
        type: DataType.float64,
      );
      final b = Tensor<double>.fromIterable(
        const [2.0, 0.0, 1.0, 2.0, 1.0, 1.0, 0.0, 1.0],
        shape: const [2, 2, 2],
        type: DataType.float64,
      );

      final res = a.matrixMultiply(b, target: a);
      check(identical(res, a)).isTrue;
      check(a.getValue([0, 0, 0])).isCloseTo(4.0, 1e-10);
      check(a.getValue([0, 0, 1])).isCloseTo(4.0, 1e-10);
      check(a.getValue([0, 1, 0])).isCloseTo(10.0, 1e-10);
      check(a.getValue([0, 1, 1])).isCloseTo(8.0, 1e-10);
      check(a.getValue([1, 0, 0])).isCloseTo(2.0, 1e-10);
      check(a.getValue([1, 0, 1])).isCloseTo(2.0, 1e-10);
      check(a.getValue([1, 1, 0])).isCloseTo(1.0, 1e-10);
      check(a.getValue([1, 1, 1])).isCloseTo(4.0, 1e-10);
    }, isSupported: Blas.isAvailable);

    test('batched generic int fallback with broadcasting', () {
      final a = Tensor<int>.fromIterable(
        const [1, 2, 3, 4, 5, 6, 7, 8],
        shape: const [2, 2, 2],
        type: DataType.int32,
      );
      final b = Tensor<int>.fromIterable(
        const [1, 0, 0, 2],
        shape: const [1, 2, 2],
        type: DataType.int32,
      );

      final c = a.matrixMultiply(b);
      check(c.shape).deepEquals([2, 2, 2]);
      check(c.toFlatList()).deepEquals([1, 4, 3, 8, 5, 12, 7, 16]);
    });

    test('batched non-unit-strided double fallback with aliased target', () {
      final backing = Tensor<double>.fromIterable(
        List<double>.generate(16, (i) => (i + 1).toDouble()),
        shape: const [2, 2, 4],
        type: DataType.float64,
      );
      final stridedA = backing.slice(const [
        Slice.all,
        Slice.all,
        Slice(start: 0, end: 4, step: 2),
      ]);
      final stridedB = Tensor<double>.fromIterable(
        const [1.0, 0.0, 0.0, 1.0],
        shape: const [1, 2, 2],
        type: DataType.float64,
      );

      final out = stridedA.matrixMultiply(stridedB, target: stridedA);
      check(identical(out, stridedA)).isTrue;
      check(stridedA.getValue([0, 0, 0])).isCloseTo(1.0, 1e-10);
      check(stridedA.getValue([0, 0, 1])).isCloseTo(3.0, 1e-10);
      check(stridedA.getValue([0, 1, 0])).isCloseTo(5.0, 1e-10);
      check(stridedA.getValue([0, 1, 1])).isCloseTo(7.0, 1e-10);
      check(stridedA.getValue([1, 0, 0])).isCloseTo(9.0, 1e-10);
      check(stridedA.getValue([1, 0, 1])).isCloseTo(11.0, 1e-10);
      check(stridedA.getValue([1, 1, 0])).isCloseTo(13.0, 1e-10);
      check(stridedA.getValue([1, 1, 1])).isCloseTo(15.0, 1e-10);
    });
  });
}
