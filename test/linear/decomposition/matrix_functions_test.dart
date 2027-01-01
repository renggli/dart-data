import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('expm', () {
    test('handles zero, empty, diagonal, and nilpotent matrices', () {
      final empty = Matrix<double>.filled(0, 0, 0.0);
      final eEmpty = empty.expm();
      check(eEmpty.rowCount).equals(0);
      check(eEmpty.columnCount).equals(0);

      final zero = Matrix<double>.filled(3, 3, 0.0);
      check(zero.expm().isClose(Matrix<double>.identity(3))).isTrue;

      final diag = Matrix<double>.fromRows([
        [0.0, 0.0, 0.0],
        [0.0, 1.0, 0.0],
        [0.0, 0.0, -2.0],
      ]);
      check(
        diag.expm().isClose(
          Matrix<double>.fromRows([
            [1.0, 0.0, 0.0],
            [0.0, math.e, 0.0],
            [0.0, 0.0, math.exp(-2.0)],
          ]),
          epsilon: 1e-13,
        ),
      ).isTrue;

      // Strictly upper-triangular Jordan block: exp([[0,1,0],[0,0,1],[0,0,0]])
      final nilpotent = Matrix<double>.fromRows([
        [0.0, 1.0, 0.0],
        [0.0, 0.0, 1.0],
        [0.0, 0.0, 0.0],
      ]);
      check(
        nilpotent.expm().isClose(
          Matrix<double>.fromRows([
            [1.0, 1.0, 0.5],
            [0.0, 1.0, 1.0],
            [0.0, 0.0, 1.0],
          ]),
          epsilon: 1e-14,
        ),
      ).isTrue;
    });

    test('computes rotation matrix from skew-symmetric generator across Padé degrees', () {
      for (final theta in [0.005, 0.1, 0.5, 1.5, 4.0, 15.0]) {
        final generator = Matrix<double>.fromRows([
          [0.0, -theta],
          [theta, 0.0],
        ]);
        final c = math.cos(theta);
        final s = math.sin(theta);
        final expected = Matrix<double>.fromRows([
          [c, -s],
          [s, c],
        ]);
        check(generator.expm().isClose(expected, epsilon: 1e-11)).isTrue;
      }
    });

    test('satisfies inverse property and general nonsymmetric closed form', () {
      // exp([[2, 1], [0, 2]]) = e^2 * [[1, 1], [0, 1]]
      final jordan = Matrix<double>.fromRows([
        [2.0, 1.0],
        [0.0, 2.0],
      ]);
      final e2 = math.exp(2.0);
      check(
        jordan.expm().isClose(
          Matrix<double>.fromRows([
            [e2, e2],
            [0.0, e2],
          ]),
          epsilon: 1e-12,
        ),
      ).isTrue;

      final a = Matrix<double>.fromRows([
        [0.4, -0.3, 0.2],
        [0.1, 0.5, -0.4],
        [-0.2, 0.3, 0.6],
      ]);
      final expA = a.expm();
      final expNegA = a.scale(-1.0).expm();
      check(
        (expA * expNegA).isClose(Matrix<double>.identity(3), epsilon: 1e-12),
      ).isTrue;
    });

    test('handles NaN and validates squareness', () {
      final nonSquare = Matrix<double>.filled(2, 3, 1.0);
      check(nonSquare.expm).throws<ArgumentError>();

      final nanMat = Matrix<double>.fromRows([
        [1.0, double.nan],
        [0.0, 1.0],
      ]);
      check(nanMat.expm().get(0, 0).isNaN).isTrue;
    });
  });

  group('sqrtm', () {
    test('computes square root of empty, diagonal, and SPD matrices', () {
      final empty = Matrix<double>.filled(0, 0, 0.0);
      check(empty.sqrtm().rowCount).equals(0);

      final spd = Matrix<double>.fromRows([
        [5.0, 2.0, 0.0],
        [2.0, 5.0, 0.0],
        [0.0, 0.0, 9.0],
      ]);
      final root = spd.sqrtm();
      check((root * root).isClose(spd, epsilon: 1e-11)).isTrue;

      // Positive semidefinite matrix with zero eigenvalue succeeds.
      final psd = Matrix<double>.fromRows([
        [2.0, 2.0],
        [2.0, 2.0],
      ]);
      final psdRoot = psd.sqrtm();
      check((psdRoot * psdRoot).isClose(psd, epsilon: 1e-11)).isTrue;
    });

    test(
      'computes square root of general nonsymmetric invertible matrices',
      () {
        final a = Matrix<double>.fromRows([
          [4.0, 1.0, 0.2],
          [0.0, 9.0, 1.0],
          [0.5, 0.0, 16.0],
        ]);
        final root = a.sqrtm();
        check((root * root).isClose(a, epsilon: 1e-10)).isTrue;
        check(root.get(0, 0)).isGreaterThan(0.0);
        check(root.get(1, 1)).isGreaterThan(0.0);
        check(root.get(2, 2)).isGreaterThan(0.0);

        // Integer input converts seamlessly.
        final intMat = Matrix<int>.fromRows([
          [4, 2],
          [0, 9],
        ], type: DataType.int32);
        final intRoot = intMat.sqrtm();
        check(
          (intRoot * intRoot).isClose(intMat.toDoubleMatrix(), epsilon: 1e-10),
        ).isTrue;
      },
    );

    test('validates arguments, non-finite values, negative eigenvalues, and non-convergence', () {
      check(() => Matrix<double>.filled(2, 3, 1.0).sqrtm())
          .throws<ArgumentError>();
      check(() => Matrix<double>.identity(2).sqrtm(maxIterations: 0))
          .throws<ArgumentError>();
      check(() => Matrix<double>.identity(2).sqrtm(tolerance: -1e-6))
          .throws<ArgumentError>();
      check(() => Matrix<double>.identity(2).sqrtm(tolerance: double.nan))
          .throws<ArgumentError>();

      final nanMat = Matrix<double>.fromRows([
        [1.0, double.nan],
        [0.0, 1.0],
      ]);
      check(nanMat.sqrtm().get(0, 0).isNaN).isTrue;

      final negSym = Matrix<double>.fromRows([
        [-1.0, 0.0],
        [0.0, 4.0],
      ]);
      check(negSym.sqrtm).throws<StateError>();

      final singular = Matrix<double>.fromRows([
        [0.0, 1.0],
        [0.0, 0.0],
      ]);
      check(singular.sqrtm).throws<StateError>();

      final nonSym = Matrix<double>.fromRows([
        [10.0, 3.0],
        [0.0, 2.0],
      ]);
      check(() => nonSym.sqrtm(maxIterations: 1, tolerance: 1e-15))
          .throws<StateError>();
    });
  });

  group('logm', () {
    test('computes logarithm of empty, identity, and SPD matrices', () {
      final empty = Matrix<double>.filled(0, 0, 0.0);
      check(empty.logm().rowCount).equals(0);

      final eye = Matrix<double>.identity(3);
      check(eye.logm().isClose(Matrix<double>.filled(3, 3, 0.0))).isTrue;

      final spd = Matrix<double>.fromRows([
        [4.0, 1.0],
        [1.0, 3.0],
      ]);
      final l = spd.logm();
      check(l.expm().isClose(spd, epsilon: 1e-11)).isTrue;
    });

    test('inverts expm on nonsymmetric and rotation matrices', () {
      final a = Matrix<double>.fromRows([
        [0.5, 0.8, -0.2],
        [-0.1, 0.4, 0.6],
        [0.2, -0.3, 0.9],
      ]);
      final expA = a.expm();
      final recovered = expA.logm();
      check(recovered.isClose(a, epsilon: 1e-10)).isTrue;

      // Upper-triangular matrix requiring multiple square-root scalings:
      final b = Matrix<double>.fromRows([
        [1.2, 2.5],
        [-0.4, 0.8],
      ]);
      final logB = b.logm();
      check(logB.expm().isClose(b, epsilon: 1e-10)).isTrue;
    });

    test('validates arguments, non-finite entries, and non-positive-definite symmetric matrices', () {
      check(() => Matrix<double>.filled(3, 2, 1.0).logm())
          .throws<ArgumentError>();
      check(() => Matrix<double>.identity(2).logm(maxSquarings: 0))
          .throws<ArgumentError>();
      check(() => Matrix<double>.identity(2).logm(tolerance: 0.0))
          .throws<ArgumentError>();
      check(() => Matrix<double>.identity(2).logm(tolerance: double.nan))
          .throws<ArgumentError>();

      final nanMat = Matrix<double>.fromRows([
        [double.nan, 0.0],
        [0.0, 1.0],
      ]);
      check(nanMat.logm().get(0, 0).isNaN).isTrue;

      final indefiniteSym = Matrix<double>.fromRows([
        [-2.0, 0.0],
        [0.0, 3.0],
      ]);
      check(indefiniteSym.logm).throws<StateError>();

      final singularSym = Matrix<double>.fromRows([
        [1.0, 0.0],
        [0.0, 0.0],
      ]);
      check(singularSym.logm).throws<StateError>();

      final needsManySquarings = Matrix<double>.fromRows([
        [4.0, 3.0],
        [0.0, 2.0],
      ]);
      check(() => needsManySquarings.logm(maxSquarings: 1))
          .throws<StateError>();
    });
  });

  group('expm edge cases and non-contiguous views', () {
    test(
      'handles transposed non-contiguous view and small-norm Pade orders',
      () {
        final base = Matrix<double>.fromRows([
          [0.05, 0.12, -0.04],
          [0.08, -0.03, 0.09],
          [-0.02, 0.06, 0.04],
        ]);
        final transposedView = base.transposed;
        check(transposedView.tensor.isContiguous).isFalse;
        final expT = transposedView.expm();
        final expBaseT = base.expm().transposed;
        check(expT.isClose(expBaseT, epsilon: 1e-13)).isTrue;

        // Exercise Padé degrees 3, 5, 7, 9, and 13 scaling/squaring regimes
        for (final scale in const [0.005, 0.1, 0.5, 1.5, 6.0]) {
          final scaled = base.scale(scale);
          final res = scaled.expm();
          final inv = scaled.scale(-1.0).expm();
          check((res * inv).isClose(Matrix<double>.identity(3), epsilon: 1e-10))
              .isTrue;
        }
      },
    );

    test('propagates NaN cleanly when matrix entries are non-finite', () {
      final nanMat = Matrix<double>.fromRows([
        [double.nan, 1.0],
        [0.0, 2.0],
      ]);
      final res = nanMat.expm();
      check(res.get(0, 0).isNaN).isTrue;
    });
  });
}
