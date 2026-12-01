import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../../test_utils.dart';

void main() {
  group('MatrixNormExtension', () {
    test('normFrobenius computes Euclidean length across elements', () {
      final m = Matrix<double>.fromRows([
        [3.0, 0.0],
        [0.0, 4.0],
      ], type: DataType.float64);
      check(m.normFrobenius).isCloseTo(5.0, 1e-10);

      final zero = Matrix<double>.fromRows([
        [0.0, 0.0],
        [0.0, 0.0],
      ], type: DataType.float64);
      check(zero.normFrobenius).equals(0.0);
    });

    test('norm1 computes maximum absolute column sum', () {
      final m = Matrix<double>.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
      ], type: DataType.float64);
      // col 0: |1| + |3| = 4, col 1: |2| + |4| = 6
      check(m.norm1).isCloseTo(6.0, 1e-10);
    });

    test('norm2 computes spectral norm (largest singular value)', () {
      final m = Matrix<double>.fromRows([
        [2.0, 0.0],
        [0.0, 5.0],
      ], type: DataType.float64);
      check(m.norm2).isCloseTo(5.0, 1e-10);

      final empty = Matrix<double>.fromRows(const [], type: DataType.float64);
      check(empty.norm2).equals(0.0);
    });

    test('normInfinity computes maximum absolute row sum', () {
      final m = Matrix<double>.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
      ], type: DataType.float64);
      // row 0: |1| + |2| = 3, row 1: |3| + |4| = 7
      check(m.normInfinity).isCloseTo(7.0, 1e-10);
    });

    test('cond computes 2-norm condition number', () {
      final id = Matrix<double>.identity(3, type: DataType.float64);
      check(id.conditionNumber).isCloseTo(1.0, 1e-10);

      final singular = Matrix<double>.fromRows([
        [1.0, 2.0],
        [2.0, 4.0],
      ], type: DataType.float64);
      check(singular.conditionNumber).equals(double.infinity);

      final empty = Matrix<double>.fromRows(const [], type: DataType.float64);
      check(empty.conditionNumber).equals(0.0);
    });

    test('rank computes effective numerical rank via SVD', () {
      final fullRank = Matrix<double>.identity(4, type: DataType.float64);
      check(fullRank.rank).equals(4);

      final rankDeficient = Matrix<double>.fromRows([
        [1.0, 2.0, 3.0],
        [2.0, 4.0, 6.0],
        [0.0, 0.0, 1.0],
      ], type: DataType.float64);
      check(rankDeficient.rank).equals(2);

      final zero = Matrix<double>.fromRows([
        [0.0, 0.0],
        [0.0, 0.0],
      ], type: DataType.float64);
      check(zero.rank).equals(0);

      final empty = Matrix<double>.fromRows(const [], type: DataType.float64);
      check(empty.rank).equals(0);
    });

    test('handles rectangular zero-dimension and non-finite inputs', () {
      final zeroByThree = Matrix<double>.filled(0, 3, 0.0);
      final threeByZero = Matrix<double>.filled(3, 0, 0.0);
      for (final m in [zeroByThree, threeByZero]) {
        check(m.normFrobenius).equals(0.0);
        check(m.norm1).equals(0.0);
        check(m.norm2).equals(0.0);
        check(m.normInfinity).equals(0.0);
        check(m.conditionNumber).equals(0.0);
        check(m.rank).equals(0);
      }

      final nanMat = Matrix<double>.fromRows([
        [double.nan, 1.0],
        [2.0, 3.0],
      ]);
      check(nanMat.normFrobenius.isNaN).isTrue;
      check(nanMat.norm1.isNaN).isTrue;
      check(nanMat.normInfinity.isNaN).isTrue;
      check(nanMat.norm2.isNaN).isTrue;

      final infMat = Matrix<double>.fromRows([
        [double.infinity, 1.0],
        [2.0, 3.0],
      ]);
      check(infMat.norm1).equals(double.infinity);
      check(infMat.normInfinity).equals(double.infinity);
    });

    accelerationTest(
      'normFrobenius on contiguous float64 matrix via dnrm2',
      () {
        final m = Matrix<double>.fromRows([
          [3.0, 0.0, 12.0],
          [0.0, 4.0, 0.0],
        ], type: DataType.float64);
        check(m.normFrobenius).isCloseTo(13.0, 1e-10);
      },
      isSupported: Blas.isAvailable,
    );

    accelerationTest(
      'normFrobenius on contiguous float32 matrix via snrm2',
      () {
        final m = Matrix<double>.fromRows([
          [3.0, 0.0, 12.0],
          [0.0, 4.0, 0.0],
        ], type: DataType.float32);
        check(m.normFrobenius).isCloseTo(13.0, 1e-5);
      },
      isSupported: Blas.isAvailable,
    );

    test('normFrobenius on transposed non-contiguous view', () {
      final m = Matrix<double>.fromRows([
        [3.0, 0.0],
        [0.0, 4.0],
        [12.0, 0.0],
      ], type: DataType.float64).transposed;
      check(m.tensor.isContiguous).isFalse;
      check(m.normFrobenius).isCloseTo(13.0, 1e-10);
    });

    test('nullSpace returns orthonormal basis on rank-deficient matrix', () {
      final a = Matrix<double>.fromRows([
        [1.0, 2.0, -1.0],
        [2.0, 4.0, -2.0],
      ]);
      final ns = a.nullSpace();
      check(ns.rowCount).equals(3);
      check(ns.columnCount).equals(2);
      check((a * ns).normFrobenius).isLessThan(1e-12);
      check(
        (ns.transposed * ns).isClose(
          Matrix<double>.identity(2),
          epsilon: 1e-12,
        ),
      ).isTrue;

      final strictNs = Matrix<double>.fromRows([
        [1.0, 0.0],
        [0.0, 1e-4],
      ]).nullSpace(tolerance: 1e-2);
      check(strictNs.columnCount).equals(1);
    });
  });
}
