import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../../test_utils.dart';

void main() {
  group('Eigenvalue Decomposition', () {
    test('symmetric matrix eigenvalues and eigenvectors', () {
      final a = Matrix<double>.fromRows([
        [4.0, 1.0, -2.0],
        [1.0, 2.0, 0.0],
        [-2.0, 0.0, 3.0],
      ], type: DataType.float64);

      final eig = a.eigenvalue;
      final vals = eig.realEigenvalues;
      final vMat = eig.v;

      // For symmetric matrix, imaginary parts are 0
      for (final im in eig.imaginaryEigenvalues.values) {
        check(im).isCloseTo(0.0, 1e-9);
      }

      // V * D * V^T == A
      final dMat = eig.d;
      final reconstructed = vMat * dMat * vMat.transposed;
      for (var i = 0; i < 3; i++) {
        for (var j = 0; j < 3; j++) {
          check(reconstructed.get(i, j)).isCloseTo(a.get(i, j), 1e-6);
        }
      }

      // A * v_i == lambda_i * v_i
      for (var i = 0; i < 3; i++) {
        final colI = vMat.column(i);
        final aCol = a.apply(colI);
        final lambdaCol = colI.scale(vals[i]);
        for (var k = 0; k < 3; k++) {
          check(aCol[k]).isCloseTo(lambdaCol[k], 1e-6);
        }
      }
    });

    test('non-symmetric matrix eigenvalues', () {
      // Rotation-like matrix with complex eigenvalues
      final a = Matrix<double>.fromRows([
        [0.0, -1.0],
        [1.0, 0.0],
      ], type: DataType.float64);

      final eig = a.eigenvalue;
      final complexEigs = eig.eigenvalues;

      check(complexEigs.length).equals(2);
      check(complexEigs[0].a).isCloseTo(0.0, 1e-9); // real
      check(complexEigs[0].b.abs()).isCloseTo(1.0, 1e-9); // imag
      check(complexEigs[1].a).isCloseTo(0.0, 1e-9);
      check(complexEigs[1].b.abs()).isCloseTo(1.0, 1e-9);

      // Accessing V and D on non-symmetric matrix
      final vMat = eig.v;
      final dMat = eig.d;
      check(vMat.rowCount).equals(2);
      check(dMat.rowCount).equals(2);

      // 3x3 and 4x4 non-symmetric matrices with real and complex eigenvalues
      final m3 = Matrix<double>.fromRows([
        [1.0, -2.0, 0.0],
        [2.0, 1.0, 0.0],
        [0.0, 0.0, 3.0],
      ], type: DataType.float64);
      final eig3 = m3.eigenvalue;
      check(eig3.v.rowCount).equals(3);
      check(eig3.d.rowCount).equals(3);

      final m4 = Matrix<double>.fromRows([
        [0.0, 1.0, 0.0, 0.0],
        [-1.0, 0.0, 0.0, 0.0],
        [0.0, 0.0, 2.0, -3.0],
        [0.0, 0.0, 3.0, 2.0],
      ], type: DataType.float64);
      final eig4 = m4.eigenvalue;
      check(eig4.v.rowCount).equals(4);
      check(eig4.d.rowCount).equals(4);
    });

    test('non-square matrix throws', () {
      final a = Matrix<double>.fromRows([
        [1.0, 2.0, 3.0],
        [4.0, 5.0, 6.0],
      ], type: DataType.float64);
      check(() => a.eigenvalue).throws<ArgumentError>();
    });

    test('symmetric diagonal matrix (scale == 0 branch)', () {
      final diag = Matrix<double>.fromRows([
        [2.0, 0.0, 0.0],
        [0.0, 5.0, 0.0],
        [0.0, 0.0, 7.0],
      ], type: DataType.float64);
      final eig = diag.eigenvalue;
      check(eig.realEigenvalues.length).equals(3);
      check(eig.v.rowCount).equals(3);
    });

    test('small-magnitude skew-symmetric matrix has imaginary eigenvalues', () {
      final a = Matrix<double>.fromRows([
        [0.0, -1e-13],
        [1e-13, 0.0],
      ], type: DataType.float64);

      final eig = a.eigenvalue;
      final complexEigs = eig.eigenvalues;
      check(complexEigs.length).equals(2);
      check(complexEigs[0].a).isCloseTo(0.0, 1e-20);
      check(complexEigs[0].b.abs()).isCloseTo(1e-13, 1e-20);
      check(complexEigs[1].a).isCloseTo(0.0, 1e-20);
      check(complexEigs[1].b.abs()).isCloseTo(1e-13, 1e-20);
    });

    accelerationTest('symmetric matrix decomposition', () {
      final a = Matrix<double>.fromRows([
        [5.0, 2.0, -1.0, 0.0],
        [2.0, 4.0, 1.0, -2.0],
        [-1.0, 1.0, 6.0, 3.0],
        [0.0, -2.0, 3.0, 7.0],
      ], type: DataType.float64);

      final eig = a.eigenvalue;
      final d = eig.d;
      final v = eig.v;
      final vals = eig.realEigenvalues;

      // 1. Check eigenvalue ordering: ascending
      for (var i = 0; i < vals.length - 1; i++) {
        check(vals[i] <= vals[i + 1]).isTrue;
      }

      // 2. Check orthonormality: V^T * V = I
      final vTv = v.transposed * v;
      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 4; j++) {
          check(vTv.get(i, j)).isCloseTo(i == j ? 1.0 : 0.0, 1e-8);
        }
      }

      // 3. Check reconstruction: A * V = V * D
      final av = a * v;
      final vd = v * d;
      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 4; j++) {
          check(av.get(i, j)).isCloseTo(vd.get(i, j), 1e-7);
        }
      }
    }, isSupported: Lapack.isAvailable && Blas.isAvailable);

    test('non-float64 symmetric matrices use pure Dart fallback', () {
      final aInt = Matrix<int>.fromRows([
        [2, 1],
        [1, 2],
      ], type: DataType.int32);
      final eig = aInt.eigenvalue;
      check(eig.realEigenvalues.length).equals(2);
      check(eig.realEigenvalues[0]).isCloseTo(1.0, 1e-9);
      check(eig.realEigenvalues[1]).isCloseTo(3.0, 1e-9);
    });

    test('non-square matrix with rowCount > columnCount throws', () {
      final a = Matrix<double>.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
        [5.0, 6.0],
      ], type: DataType.float64);
      check(() => a.eigenvalue).throws<ArgumentError>();
    });

    test('float32 symmetric matrix uses pure Dart fallback', () {
      final a32 = Matrix<double>.fromRows([
        [2.0, 1.0],
        [1.0, 2.0],
      ], type: DataType.float32);
      final eig = a32.eigenvalue;
      check(eig.realEigenvalues.length).equals(2);
      check(eig.realEigenvalues[0]).isCloseTo(1.0, 1e-6);
      check(eig.realEigenvalues[1]).isCloseTo(3.0, 1e-6);
    });

    test('0x0 and 1x1 matrix eigenvalue decompositions', () {
      final empty = Matrix<double>.fromRows([], type: DataType.float64);
      final emptyEig = empty.eigenvalue;
      check(emptyEig.realEigenvalues.length).equals(0);
      check(emptyEig.v.rowCount).equals(0);

      final single = Matrix<double>.fromRows([
        [42.0],
      ], type: DataType.float64);
      final singleEig = single.eigenvalue;
      check(singleEig.realEigenvalues[0]).equals(42.0);
      check(singleEig.v.get(0, 0)).equals(1.0);

      for (final val in [double.nan, double.infinity]) {
        final nonFinite1 = Matrix<double>.fromRows([
          [val],
        ], type: DataType.float64);
        check(nonFinite1.eigenvalue.realEigenvalues[0].isNaN).isTrue;

        final nonFinite2 = Matrix<double>.fromRows([
          [val, 1.0],
          [1.0, 2.0],
        ], type: DataType.float64);
        check(nonFinite2.eigenvalue.realEigenvalues.values.any((x) => x.isNaN))
            .isTrue;
      }
    });

    accelerationTest('symmetric diagonal matrix scale == 0', () {
      final diag = Matrix<double>.fromRows([
        [2.0, 0.0, 0.0],
        [0.0, 5.0, 0.0],
        [0.0, 0.0, 7.0],
      ], type: DataType.float64);
      final eig = diag.eigenvalue;
      check(eig.realEigenvalues.length).equals(3);
      check(eig.v.rowCount).equals(3);
    }, isSupported: Lapack.isAvailable);

    test('non-symmetric block matrix with complex conjugate pairs and backsubstitution', () {
      final mBlock = Matrix<double>.fromRows([
        [1.0, 5.0, 2.0, 0.0],
        [-2.0, 1.0, 0.0, 3.0],
        [0.0, 0.0, 2.0, 4.0],
        [0.0, 0.0, -3.0, 2.0],
      ], type: DataType.float64);

      final eig = mBlock.eigenvalue;
      check(eig.eigenvalues.length).equals(4);
      final v = eig.v;
      final d = eig.d;
      check(v.rowCount).equals(4);
      check(d.rowCount).equals(4);

      final mComp = Matrix<double>.fromRows([
        [0.0, 1.0, 0.0],
        [0.0, 0.0, 1.0],
        [-8.0, -14.0, -7.0],
      ], type: DataType.float64);
      final eigComp = mComp.eigenvalue;
      check(eigComp.eigenvalues.length).equals(3);
      check(eigComp.v.rowCount).equals(3);

      // Non-Float64 matrix copy path and non-square error
      final f32Sym = Matrix<double>.fromRows([
        [1.0, 2.0, 0.0, 0.0],
        [2.0, 3.0, 4.0, 0.0],
        [0.0, 4.0, 5.0, 0.0],
        [0.0, 0.0, 0.0, 6.0],
      ], type: DataType.float32);
      check(f32Sym.eigenvalue.realEigenvalues.length).equals(4);
      check(() => Matrix<double>.filled(2, 3, 1.0).eigenvalue)
          .throws<ArgumentError>();

      // Permutation matrix (x^5 - 1 = 0) triggers exceptional shift at iter == 10
      final perm5 = Matrix<double>.fromRows([
        [0.0, 0.0, 0.0, 0.0, 1.0],
        [1.0, 0.0, 0.0, 0.0, 0.0],
        [0.0, 1.0, 0.0, 0.0, 0.0],
        [0.0, 0.0, 1.0, 0.0, 0.0],
        [0.0, 0.0, 0.0, 1.0, 0.0],
      ], type: DataType.float64);
      final eigPerm = perm5.eigenvalue;
      check(eigPerm.eigenvalues.length).equals(5);
      check(eigPerm.v.rowCount).equals(5);
    });

    test('exposes isSymmetric, copies v safely, and returns NaN on non-symmetric non-finite input', () {
      final sym = Matrix<double>.fromRows([
        [2.0, 1.0],
        [1.0, 2.0],
      ]);
      final eigSym = sym.eigenvalue;
      check(eigSym.isSymmetric).isTrue;
      final vCopy = eigSym.v;
      vCopy.set(0, 0, 999.0);
      check(eigSym.v.get(0, 0) == 999.0).isFalse;

      final nonSym = Matrix<double>.fromRows([
        [1.0, 2.0],
        [0.0, 3.0],
      ]);
      check(nonSym.eigenvalue.isSymmetric).isFalse;

      for (final bad in [double.nan, double.infinity]) {
        final badNonSym = Matrix<double>.fromRows([
          [1.0, bad],
          [0.0, 2.0],
        ]);
        final eigBad = badNonSym.eigenvalue;
        check(eigBad.isSymmetric).isFalse;
        check(eigBad.realEigenvalues[0].isNaN).isTrue;
        check(eigBad.v.get(0, 0).isNaN).isTrue;
      }
    });

    test('repeated real/complex eigenvalues and eigenvector overflow scaling', () {
      // Repeated real eigenvalue (wVal == 0 in real backsubstitution)
      final jordanReal = Matrix<double>.fromRows([
        [2.0, 1.0, 0.0],
        [0.0, 2.0, 1.0],
        [0.0, 0.0, 2.0],
      ]);
      final eigJordan = jordanReal.eigenvalue;
      check(eigJordan.realEigenvalues.values).deepEquals([2.0, 2.0, 2.0]);

      // Near-degenerate real eigenvalue with large coupling triggers normalization (eps * tVal^2 > 1)
      final scaleReal = Matrix<double>.fromRows([
        [1.0, 1e10, 0.0],
        [0.0, 1.0 + 1e-12, 1e10],
        [0.0, 0.0, 2.0],
      ]);
      final eigScaleReal = scaleReal.eigenvalue;
      check(eigScaleReal.v.rowCount).equals(3);

      // Repeated complex conjugate eigenvalue pair (vr == 0 && vi == 0 in complex backsubstitution)
      final jordanComplex = Matrix<double>.fromRows([
        [0.0, -1.0, 1.0, 0.0],
        [1.0, 0.0, 0.0, 1.0],
        [0.0, 0.0, 0.0, -1.0],
        [0.0, 0.0, 1.0, 0.0],
      ]);
      final eigJordanComplex = jordanComplex.eigenvalue;
      check(eigJordanComplex.eigenvalues.length).equals(4);

      // Near-degenerate complex block with large coupling triggers complex normalization
      final scaleComplex = Matrix<double>.fromRows([
        [0.0, -1.0, 1e10, 0.0],
        [1.0, 0.0, 0.0, 1e10],
        [0.0, 0.0, 0.0, -1.0],
        [0.0, 0.0, 1.0, 0.0],
      ]);
      final eigScaleComplex = scaleComplex.eigenvalue;
      check(eigScaleComplex.v.rowCount).equals(4);

      // 6x6 companion / Hessenberg-dense matrix exercises multi-step QR sub-block shifts
      final comp6 = Matrix<double>.generate(
        6,
        6,
        (r, c) => c == r - 1 ? 1.0 : (r == 0 ? (c + 1).toDouble() : 0.0),
      );
      check(comp6.eigenvalue.eigenvalues.length).equals(6);

      // Overflowing / non-convergent scale triggers pure-Dart !converged -> NaN
      final overflowNonSym = Matrix<double>.fromRows([
        [1e300, 1.0, 0.0, 0.0],
        [1e300, 0.0, 1.0, 0.0],
        [1e300, 0.0, 0.0, 1.0],
        [-1e300, 0.0, 0.0, 0.0],
      ]);
      final prevMode = AccelerationManager.mode;
      try {
        AccelerationManager.mode = AccelerationMode.dart;
        check(
          overflowNonSym.eigenvalue.realEigenvalues.values.every(
            (x) => x.isNaN,
          ),
        ).isTrue;
      } finally {
        AccelerationManager.mode = prevMode;
      }

      // Larger cyclic / perturbed Toeplitz matrices for multi-shift QR convergence
      for (final n in [16, 24, 32]) {
        final cyc = Matrix<double>.generate(
          n,
          n,
          (r, c) => (r == c + 1 || (r == 0 && c == n - 1)) ? 1.0 : 0.0,
        );
        check(cyc.eigenvalue.eigenvalues.length).equals(n);
      }
      final toeplitz20 = Matrix<double>.generate(20, 20, (r, c) {
        if (c == r + 1) return 1.0;
        if (r == c + 1) return -1.0;
        if (r == 0 && c == 19) return 1.0;
        return 0.0;
      });
      check(toeplitz20.eigenvalue.eigenvalues.length).equals(20);

      // Multi-scale 4x4 matrix exercising _hqr2 iter == 30 real-shift fallback
      final iter30Mat = Matrix<double>.fromRows([
        [0.0, -1e115, -1e121, 1e55],
        [1e-70, 0.0, -1e-22, -1e117],
        [1e-9, -1e-102, 0.0, 1e106],
        [1e124, -1e97, 1e24, 0.0],
      ]);
      check(iter30Mat.eigenvalue.eigenvalues.length).equals(4);
    });
  });

  group('Complex Eigenvalue Decomposition', () {
    accelerationTest(
      'non-Hermitian complex matrix satisfies A * V = V * D',
      () {
        final a = Matrix<Complex>.fromRows([
          [const Complex(2, 1), const Complex(1, -1), const Complex(0.5, 0.2)],
          [const Complex(0, 2), const Complex(3, -2), const Complex(1, 0)],
          [const Complex(1, 0.5), const Complex(0, -1), const Complex(-1, 4)],
        ], type: DataType.complex);

        final eig = a.eigenvalue;
        check(eig.isHermitian).isFalse;
        check(eig.eigenvalues.length).equals(3);
        check(eig.realEigenvalues.length).equals(3);
        check(eig.imaginaryEigenvalues.length).equals(3);

        final av = a * eig.v;
        final vd = eig.v * eig.d;
        for (var i = 0; i < 3; i++) {
          check(eig.realEigenvalues[i]).isCloseTo(eig.eigenvalues[i].a, 1e-12);
          check(eig.imaginaryEigenvalues[i])
              .isCloseTo(eig.eigenvalues[i].b, 1e-12);
          for (var j = 0; j < 3; j++) {
            final diff = av.get(i, j) - vd.get(i, j);
            check(diff.a.abs()).isLessThan(1e-9);
            check(diff.b.abs()).isLessThan(1e-9);
          }
        }
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest('Hermitian complex matrix detects Hermitian symmetry and real eigenvalues', () {
      final a = Matrix<Complex>.fromRows([
        [const Complex(2, 0), const Complex(0, -1)],
        [const Complex(0, 1), const Complex(2, 0)],
      ], type: DataType.complex);

      final eig = a.eigenvalue;
      check(eig.isHermitian).isTrue;

      final reals = eig.realEigenvalues.toList()..sort();
      check(reals[0]).isCloseTo(1.0, 1e-9);
      check(reals[1]).isCloseTo(3.0, 1e-9);
      for (final im in eig.imaginaryEigenvalues.values) {
        check(im.abs()).isLessThan(1e-9);
      }

      final av = a * eig.v;
      final vd = eig.v * eig.d;
      for (var i = 0; i < 2; i++) {
        for (var j = 0; j < 2; j++) {
          final diff = av.get(i, j) - vd.get(i, j);
          check(diff.a.abs()).isLessThan(1e-9);
          check(diff.b.abs()).isLessThan(1e-9);
        }
      }
    }, isSupported: Lapack.isAvailable);

    test('diagonal and 1x1 complex matrices return exact eigenvalues', () {
      final single = Matrix<Complex>.fromRows([
        [const Complex(3.5, -2.25)],
      ], type: DataType.complex);
      final singleEig = single.eigenvalue;
      check(singleEig.isHermitian).isFalse;
      check(singleEig.eigenvalues.single.a).isCloseTo(3.5, 1e-12);
      check(singleEig.eigenvalues.single.b).isCloseTo(-2.25, 1e-12);
      check(singleEig.v.get(0, 0).a).isCloseTo(1.0, 1e-12);
      check(singleEig.v.get(0, 0).b).isCloseTo(0.0, 1e-12);

      final diag = Matrix<Complex>.fromRows([
        [const Complex(4, 0), Complex.zero],
        [Complex.zero, const Complex(-1, 0)],
      ], type: DataType.complex);
      final diagEig = diag.eigenvalue;
      check(diagEig.isHermitian).isTrue;
      final diagReals = diagEig.realEigenvalues.values.toList()..sort();
      check(diagReals[0]).isCloseTo(-1.0, 1e-12);
      check(diagReals[1]).isCloseTo(4.0, 1e-12);
    });

    test('empty 0x0 complex matrix returns empty factors', () {
      final empty = Matrix<Complex>.filled(
        0,
        0,
        Complex.zero,
        type: DataType.complex,
      );
      final eig = empty.eigenvalue;
      check(eig.isHermitian).isTrue;
      check(eig.eigenvalues).isEmpty;
      check(eig.realEigenvalues.length).equals(0);
      check(eig.imaginaryEigenvalues.length).equals(0);
      check(eig.v.rowCount).equals(0);
      check(eig.v.columnCount).equals(0);
      check(eig.d.rowCount).equals(0);
      check(eig.d.columnCount).equals(0);
    });

    test('non-square complex matrix throws ArgumentError', () {
      final rect = Matrix<Complex>.fromRows([
        [const Complex(1, 0), const Complex(2, 1), const Complex(3, -1)],
        [const Complex(4, 0), const Complex(5, 2), const Complex(6, 0)],
      ], type: DataType.complex);
      check(() => rect.eigenvalue).throws<ArgumentError>();
    });

    test('non-finite complex matrix entries yield NaN eigenvalues', () {
      for (final bad in [double.nan, double.infinity]) {
        final nonFinite = Matrix<Complex>.fromRows([
          [const Complex(1, 0), Complex(bad, 0)],
          [Complex.zero, const Complex(2, 1)],
        ], type: DataType.complex);
        final eig = nonFinite.eigenvalue;
        check(eig.isHermitian).isFalse;
        check(eig.realEigenvalues[0].isNaN).isTrue;
        check(eig.imaginaryEigenvalues[0].isNaN).isTrue;
        check(eig.v.get(0, 0).a.isNaN).isTrue;
      }
    });

    test('returned eigenvector matrix V is a defensive copy', () {
      final a = Matrix<Complex>.fromRows([
        [const Complex(1, 0), const Complex(0, 1)],
        [const Complex(0, -1), const Complex(2, 0)],
      ], type: DataType.complex);
      final eig = a.eigenvalue;
      final vCopy = eig.v;
      vCopy.set(0, 0, const Complex(999, 999));
      check(eig.v.get(0, 0).a == 999.0).isFalse;
    });
  });
}
