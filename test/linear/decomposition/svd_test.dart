import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Singular Value Decomposition (SVD)', () {
    test('diagonal factorization A = U * S * V^T', () {
      final a = Matrix<double>.fromRows([
        [1.0, 0.0, 0.0, 0.0, 2.0],
        [0.0, 0.0, 3.0, 0.0, 0.0],
        [0.0, 0.0, 0.0, 0.0, 0.0],
        [0.0, 4.0, 0.0, 0.0, 0.0],
      ], type: DataType.float64);

      final svd = a.svd();
      check(svd.s.length).equals(4);
      check(svd.rank).equals(3);

      // Singular values should be ordered descending
      for (var i = 0; i < svd.s.length - 1; i++) {
        check(svd.s[i]).isGreaterOrEqual(svd.s[i + 1]);
      }

      // Reconstruct A = U * Sigma * V^T
      final uMat = svd.u;
      final sigma = svd.sigma;
      final vtMat = svd.vt;

      final reconstructed = uMat * sigma * vtMat;
      for (var i = 0; i < a.rowCount; i++) {
        for (var j = 0; j < a.columnCount; j++) {
          check(reconstructed.get(i, j)).isCloseTo(a.get(i, j), 1e-6);
        }
      }
    });

    test('svd wide matrix in pure dart mode', () {
      final prev = AccelerationManager.mode;
      AccelerationManager.mode = AccelerationMode.dart;
      try {
        final a = Matrix<double>.fromRows([
          [1.0, 2.0, 3.0, 4.0],
          [5.0, 6.0, 7.0, 8.0],
        ]);
        final svd = a.svd();
        check(svd.s.length).equals(2);
        check(svd.u.rowCount).equals(2);
        check(svd.u.columnCount).equals(2);
        check(svd.v.rowCount).equals(4);
        check(svd.v.columnCount).equals(4);

        final uMat = svd.u;
        final sigma = svd.sigma;
        final vtMat = svd.vt;
        final reconstructed = uMat * sigma * vtMat;
        for (var i = 0; i < a.rowCount; i++) {
          for (var j = 0; j < a.columnCount; j++) {
            check(reconstructed.get(i, j)).isCloseTo(a.get(i, j), 1e-6);
          }
        }
      } finally {
        AccelerationManager.mode = prev;
      }
    });

    test('zero matrix SVD in pure dart mode', () {
      final prev = AccelerationManager.mode;
      AccelerationManager.mode = AccelerationMode.dart;
      try {
        final a = Matrix<double>.fromRows([
          [0.0, 0.0],
          [0.0, 0.0],
        ]);
        final svd = a.svd();
        check(svd.s[0]).equals(0.0);
        check(svd.s[1]).equals(0.0);
        check(svd.rank).equals(0);
        check(svd.u.get(0, 0).isNaN).isFalse;
        check(svd.vt.get(0, 0).isNaN).isFalse;
      } finally {
        AccelerationManager.mode = prev;
      }
    });

    test('least squares solve with SVD', () {
      final a = Matrix<double>.fromRows([
        [1.0, 1.0],
        [1.0, 2.0],
        [1.0, 3.0],
      ], type: DataType.float64);
      final b = Vector<double>.fromList([
        2.0,
        4.0,
        6.0,
      ], type: DataType.float64);

      final svd = a.svd();
      check(svd.norm2).isCloseTo(svd.s[0], 1e-6);
      check(svd.conditionNumber).isGreaterThan(1.0);
      check(svd.v.rowCount).equals(2);

      final x = svd.solveVector(b);
      check(x.length).equals(2);
      check(x[0]).isCloseTo(0.0, 1e-6);
      check(x[1]).isCloseTo(2.0, 1e-6);

      final bMat = Matrix<double>.fromRows([
        [2.0, 3.0],
        [4.0, 5.0],
        [6.0, 7.0],
      ], type: DataType.float64);
      final xMat = svd.solve(bMat);
      check(xMat.rowCount).equals(2);
      check(xMat.columnCount).equals(2);
      check(xMat.get(0, 0)).isCloseTo(0.0, 1e-6);
      check(xMat.get(1, 0)).isCloseTo(2.0, 1e-6);
      check(xMat.get(0, 1)).isCloseTo(1.0, 1e-6);
      check(xMat.get(1, 1)).isCloseTo(2.0, 1e-6);

      // Errors
      check(() => svd.solveVector(Vector<double>.fromList([1.0, 2.0])))
          .throws<ArgumentError>();
      check(() => svd.solve(Matrix<double>.filled(2, 1, 1.0)))
          .throws<ArgumentError>();

      final noVectors = SingularValueDecomposition(a, computeVectors: false);
      check(noVectors.hasVectors).equals(false);
      check(() => noVectors.u).throws<StateError>();
      check(() => noVectors.vt).throws<StateError>();
      check(() => noVectors.v).throws<StateError>();
      check(noVectors.s[0]).isCloseTo(svd.s[0], 1e-6);
      check(noVectors.s[1]).isCloseTo(svd.s[1], 1e-6);
      check(noVectors.norm2).isCloseTo(svd.norm2, 1e-6);
      check(noVectors.conditionNumber).isCloseTo(svd.conditionNumber, 1e-6);
      check(noVectors.rank).equals(svd.rank);
      check(() => noVectors.solveVector(b)).throws<StateError>();
      check(() => noVectors.solve(bMat)).throws<StateError>();
    });

    test('wide matrix SVD (rowCount < columnCount)', () {
      final a = Matrix<double>.fromRows([
        [1.0, 2.0, 3.0],
        [4.0, 5.0, 6.0],
      ], type: DataType.float64);
      final svd = a.svd();
      check(svd.s.length).equals(2);
      check(svd.u.rowCount).equals(2);
      check(svd.vt.columnCount).equals(3);

      final reconstructed = svd.u * svd.sigma * svd.vt;
      for (var i = 0; i < 2; i++) {
        for (var j = 0; j < 3; j++) {
          check(reconstructed.get(i, j)).isCloseTo(a.get(i, j), 1e-6);
        }
      }
    });

    test('rank-deficient matrix triggering internal zero paths', () {
      final a = Matrix<double>.fromRows([
        [0.0, 0.0, 0.0],
        [0.0, 2.0, 0.0],
        [0.0, 0.0, 3.0],
      ], type: DataType.float64);
      final svd = a.svd();
      check(svd.rank).equals(2);
      check(svd.conditionNumber).equals(double.infinity);

      // Bidiagonal matrix with zero interior diagonal entry (triggers kase = 2 QR step)
      final bidiagZero = Matrix<double>.fromRows([
        [2.0, 3.0, 0.0, 0.0],
        [0.0, 0.0, 4.0, 0.0],
        [0.0, 0.0, 5.0, 6.0],
        [0.0, 0.0, 0.0, 7.0],
      ], type: DataType.float64);
      final svdZero = bidiagZero.svd();
      check(svdZero.s.length).equals(4);
      check(svdZero.rank).equals(3);

      final svdZeroNoVectors = SingularValueDecomposition(
        bidiagZero,
        computeVectors: false,
      );
      check(svdZeroNoVectors.s.length).equals(4);
      check(svdZeroNoVectors.rank).equals(3);
    });

    test('NaN and Infinity inputs return NaNs without hanging', () {
      final aNan = Matrix<double>.fromRows([
        [1.0, double.nan],
        [3.0, 4.0],
      ], type: DataType.float64);
      final svdNan = aNan.svd();
      check(svdNan.s[0]).isNaN;
      check(svdNan.u.get(0, 0)).isNaN;
      check(svdNan.vt.get(0, 0)).isNaN;

      final aInf = Matrix<double>.fromRows([
        [double.infinity, 2.0],
        [3.0, 4.0],
      ], type: DataType.float64);
      final svdInf = aInf.svd();
      check(svdInf.s[0]).isNaN;
      check(svdInf.u.get(0, 0)).isNaN;
      check(svdInf.vt.get(0, 0)).isNaN;
    });

    test('scale invariance of solveVector', () {
      final aSmall = Matrix<double>.fromRows([
        [1e-12, 0.0],
        [0.0, 2e-12],
      ], type: DataType.float64);
      final bSmall = Vector<double>.fromList([2e-12, 6e-12]);
      final xSmall = aSmall.svd().solveVector(bSmall);
      check(xSmall[0]).isCloseTo(2.0, 1e-6);
      check(xSmall[1]).isCloseTo(3.0, 1e-6);

      final aLarge = Matrix<double>.fromRows([
        [1e12, 0.0],
        [0.0, 2e12],
      ], type: DataType.float64);
      final bLarge = Vector<double>.fromList([2e12, 6e12]);
      final xLarge = aLarge.svd().solveVector(bLarge);
      check(xLarge[0]).isCloseTo(2.0, 1e-6);
      check(xLarge[1]).isCloseTo(3.0, 1e-6);
    });

    test('svd.pseudoinverse computes Moore-Penrose pseudoinverse', () {
      final a = Matrix<double>.fromRows([
        [1.0, 0.0],
        [0.0, 2.0],
        [0.0, 0.0],
      ]);
      final svd = a.svd();
      final pinv = svd.pseudoinverse();
      check(pinv.rowCount).equals(2);
      check(pinv.columnCount).equals(3);
      check(pinv.get(0, 0)).isCloseTo(1.0, 1e-10);
      check(pinv.get(1, 1)).isCloseTo(0.5, 1e-10);
      check(pinv.get(0, 2)).isCloseTo(0.0, 1e-10);

      final noVectors = SingularValueDecomposition(a, computeVectors: false);
      check(noVectors.pseudoinverse).throws<StateError>();
    });

    test('handles zero-dimension matrices, defensive copies, NaN/Inf propagation, and arg validation', () {
      final m03 = Matrix<double>.filled(0, 3, 0.0);
      final svd03 = m03.svd();
      check(svd03.u.rowCount).equals(0);
      check(svd03.vt.isClose(Matrix<double>.identity(3))).isTrue;
      check(svd03.v.isClose(Matrix<double>.identity(3))).isTrue;

      final m30 = Matrix<double>.filled(3, 0, 0.0);
      final svd30 = m30.svd();
      check(svd30.u.isClose(Matrix<double>.identity(3))).isTrue;
      check(svd30.vt.rowCount).equals(0);

      // Mutating u/vt copies does not corrupt internal SVD factors
      final a = Matrix<double>.fromRows([
        [2.0, 0.0],
        [0.0, 1.0],
      ]);
      final svd = a.svd();
      final origU00 = svd.u.get(0, 0);
      final uCopy = svd.u;
      uCopy.set(0, 0, 999.0);
      check(origU00 == 999.0).isFalse;
      check(svd.u.get(0, 0)).equals(origU00);
      final origVt00 = svd.vt.get(0, 0);
      final vtCopy = svd.vt;
      vtCopy.set(0, 0, 999.0);
      check(origVt00 == 999.0).isFalse;
      check(svd.vt.get(0, 0)).equals(origVt00);

      // Invalid tolerance throws ArgumentError
      final bVec = Vector<double>.fromList([1.0, 1.0]);
      final bMat = Matrix<double>.filled(2, 1, 1.0);
      check(() => svd.solveVector(bVec, tolerance: -1.0))
          .throws<ArgumentError>();
      check(() => svd.solveVector(bVec, tolerance: double.nan))
          .throws<ArgumentError>();
      check(() => svd.solve(bMat, tolerance: -1.0)).throws<ArgumentError>();
      check(() => svd.solve(bMat, tolerance: double.nan))
          .throws<ArgumentError>();
      check(() => svd.pseudoinverse(tolerance: -1.0)).throws<ArgumentError>();
      check(() => svd.pseudoinverse(tolerance: double.nan))
          .throws<ArgumentError>();

      // NaN / Infinity inputs propagate NaN to solve, solveVector, and pseudoinverse
      final nanSvd = Matrix<double>.fromRows([
        [1.0, double.nan],
        [0.0, 1.0],
      ]).svd();
      check(nanSvd.solveVector(bVec)[0].isNaN).isTrue;
      check(nanSvd.solve(bMat).get(0, 0).isNaN).isTrue;
      check(nanSvd.pseudoinverse().get(0, 0).isNaN).isTrue;

      // Finite matrix whose singular values overflow inside dgesvd -> returns NaNs
      final overflowSvd = Matrix<double>.filled(2, 2, 1e308).svd();
      check(overflowSvd.s[0].isNaN).isTrue;
      check(overflowSvd.u.get(0, 0).isNaN).isTrue;
      check(overflowSvd.vt.get(0, 0).isNaN).isTrue;
    });
  });

  group('nullSpace', () {
    test('computes orthonormal kernel basis for rank-deficient square and wide matrices', () {
      // Rank-1 3x3 matrix: rows are multiples of [1, 2, 3].
      final a = Matrix<double>.fromRows([
        [1.0, 2.0, 3.0],
        [2.0, 4.0, 6.0],
        [-1.0, -2.0, -3.0],
      ]);
      final ns = a.svd().nullSpace();
      check(ns.rowCount).equals(3);
      check(ns.columnCount).equals(2);
      check((a * ns).normFrobenius).isLessThan(1e-12);
      check(
        (ns.transposed * ns).isClose(
          Matrix<double>.identity(2),
          epsilon: 1e-12,
        ),
      ).isTrue;

      // Wide 2x4 matrix of full row rank -> nullity 2.
      final wide = Matrix<double>.fromRows([
        [1.0, 1.0, 0.0, 0.0],
        [0.0, 0.0, 1.0, -1.0],
      ]);
      final wideNs = wide.svd().nullSpace();
      check(wideNs.rowCount).equals(4);
      check(wideNs.columnCount).equals(2);
      check((wide * wideNs).normFrobenius).isLessThan(1e-12);
      check(
        (wideNs.transposed * wideNs).isClose(
          Matrix<double>.identity(2),
          epsilon: 1e-12,
        ),
      ).isTrue;
    });

    test('handles full-rank, zero, empty, and custom-tolerance matrices', () {
      // Full-rank square/tall -> n x 0 null space.
      final tall = Matrix<double>.fromRows([
        [1.0, 0.0],
        [0.0, 1.0],
        [1.0, 1.0],
      ]);
      final tallNs = tall.svd().nullSpace();
      check(tallNs.rowCount).equals(2);
      check(tallNs.columnCount).equals(0);

      // Zero 2x3 matrix -> 3D orthonormal kernel basis.
      final z = Matrix<double>.filled(2, 3, 0.0);
      final zNs = z.svd().nullSpace();
      check(zNs.rowCount).equals(3);
      check(zNs.columnCount).equals(3);
      check(
        (zNs.transposed * zNs).isClose(
          Matrix<double>.identity(3),
          epsilon: 1e-12,
        ),
      ).isTrue;

      // Custom tolerance treats tiny singular values as zero.
      final nearSingular = Matrix<double>.fromRows([
        [1.0, 0.0],
        [0.0, 1e-5],
      ]);
      check(nearSingular.svd().nullSpace(tolerance: 1e-8).columnCount)
          .equals(0);
      final customNs = nearSingular.svd().nullSpace(tolerance: 1e-3);
      check(customNs.columnCount).equals(1);
      check(customNs.get(0, 0).abs()).isLessThan(1e-12);
      check(customNs.get(1, 0).abs()).isCloseTo(1.0, 1e-12);

      // Empty matrices.
      final m03 = Matrix<double>.filled(0, 3, 0.0);
      final ns03 = m03.svd().nullSpace();
      check(ns03.rowCount).equals(3);
      check(ns03.columnCount).equals(3);
      final m30 = Matrix<double>.filled(3, 0, 0.0);
      final ns30 = m30.svd().nullSpace();
      check(ns30.rowCount).equals(0);
      check(ns30.columnCount).equals(0);
    });

    test('validates computeVectors, tolerance, and propagates NaN', () {
      final a = Matrix<double>.identity(2);
      final noVec = SingularValueDecomposition(a, computeVectors: false);
      check(noVec.nullSpace).throws<StateError>();
      check(() => a.svd().nullSpace(tolerance: -1.0)).throws<ArgumentError>();
      check(() => a.svd().nullSpace(tolerance: double.nan))
          .throws<ArgumentError>();

      final nanSvd = Matrix<double>.fromRows([
        [1.0, double.nan],
        [0.0, 1.0],
      ]).svd();
      check(nanSvd.nullSpace().get(0, 0).isNaN).isTrue;
    });
  });

  group('economy (thin) SVD', () {
    test('tall matrix produces m x n U, n x n Sigma, n x n Vt', () {
      final a = Matrix<double>.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
        [5.0, 6.0],
        [7.0, 8.0],
      ]);
      final thin = SingularValueDecomposition(a, fullMatrices: false);
      check(thin.hasFullMatrices).isFalse;
      check(thin.u.rowCount).equals(4);
      check(thin.u.columnCount).equals(2);
      check(thin.sigma.rowCount).equals(2);
      check(thin.sigma.columnCount).equals(2);
      check(thin.vt.rowCount).equals(2);
      check(thin.vt.columnCount).equals(2);
      check(thin.v.rowCount).equals(2);
      check(thin.v.columnCount).equals(2);

      final reconstructed = thin.u * thin.sigma * thin.vt;
      check(reconstructed.isClose(a, epsilon: 1e-10)).isTrue;

      final b = Vector<double>.fromList([1.0, 2.0, 3.0, 4.0]);
      check(thin.solveVector(b).isClose(a.svd().solveVector(b), epsilon: 1e-10))
          .isTrue;
      check(
        thin.pseudoinverse().isClose(a.svd().pseudoinverse(), epsilon: 1e-10),
      ).isTrue;
      check(thin.nullSpace().columnCount).equals(0);
    });

    test('wide matrix produces m x m U, m x m Sigma, m x n Vt', () {
      final a = Matrix<double>.fromRows([
        [1.0, 2.0, 3.0, 4.0],
        [5.0, 6.0, 7.0, 8.0],
      ]);
      final thin = SingularValueDecomposition(a, fullMatrices: false);
      check(thin.u.rowCount).equals(2);
      check(thin.u.columnCount).equals(2);
      check(thin.sigma.rowCount).equals(2);
      check(thin.sigma.columnCount).equals(2);
      check(thin.vt.rowCount).equals(2);
      check(thin.vt.columnCount).equals(4);

      final reconstructed = thin.u * thin.sigma * thin.vt;
      check(reconstructed.isClose(a, epsilon: 1e-10)).isTrue;
      check(
        thin.pseudoinverse().isClose(a.svd().pseudoinverse(), epsilon: 1e-10),
      ).isTrue;
      check(thin.nullSpace).throws<StateError>();
    });

    test('handles empty matrices with fullMatrices: false', () {
      final m03 = Matrix<double>.filled(0, 3, 0.0);
      final thin03 = SingularValueDecomposition(m03, fullMatrices: false);
      check(thin03.u.rowCount).equals(0);
      check(thin03.u.columnCount).equals(0);
      check(thin03.vt.rowCount).equals(0);
      check(thin03.vt.columnCount).equals(3);

      final m30 = Matrix<double>.filled(3, 0, 0.0);
      final thin30 = SingularValueDecomposition(m30, fullMatrices: false);
      check(thin30.u.rowCount).equals(3);
      check(thin30.u.columnCount).equals(0);
      check(thin30.vt.rowCount).equals(0);
      check(thin30.vt.columnCount).equals(0);
    });

    test('Matrix.svd supports economy and values-only options directly', () {
      final tall = Matrix<double>.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
        [5.0, 6.0],
        [7.0, 8.0],
      ]);
      final economy = tall.svd(fullMatrices: false);
      check(economy.hasFullMatrices).isFalse;
      check(economy.hasVectors).isTrue;
      check(economy.u.rowCount).equals(4);
      check(economy.u.columnCount).equals(2);
      check(economy.vt.rowCount).equals(2);
      check(economy.vt.columnCount).equals(2);
      check(
        (economy.u * economy.sigma * economy.vt).isClose(tall, epsilon: 1e-10),
      ).isTrue;

      final valuesOnly = tall.svd(computeVectors: false);
      check(valuesOnly.hasVectors).isFalse;
      check(valuesOnly.s.length).equals(2);
      check(valuesOnly.s[0]).isCloseTo(economy.s[0], 1e-12);
    });
  });
}
