import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void _checkGeneralizedResiduals(
  Matrix<double> a,
  Matrix<double> b,
  GeneralizedEigenvalueDecomposition g,
  double tol,
) {
  final n = a.rowCount;
  final v = g.eigenvectors;
  for (var col = 0; col < n; col++) {
    final alpha = g.alphas[col];
    final beta = g.betas.getUnchecked(col);
    var vNormSq = 0.0;
    var errSq = 0.0;
    for (var i = 0; i < n; i++) {
      final vi = v.getUnchecked(i, col);
      vNormSq += vi.a * vi.a + vi.b * vi.b;

      var avRe = 0.0;
      var avIm = 0.0;
      var bvRe = 0.0;
      var bvIm = 0.0;
      for (var k = 0; k < n; k++) {
        final vk = v.getUnchecked(k, col);
        final aik = a.getUnchecked(i, k);
        final bik = b.getUnchecked(i, k);
        avRe += aik * vk.a;
        avIm += aik * vk.b;
        bvRe += bik * vk.a;
        bvIm += bik * vk.b;
      }
      final lhsRe = beta * avRe;
      final lhsIm = beta * avIm;
      final rhsRe = alpha.a * bvRe - alpha.b * bvIm;
      final rhsIm = alpha.a * bvIm + alpha.b * bvRe;
      final dr = lhsRe - rhsRe;
      final di = lhsIm - rhsIm;
      errSq += dr * dr + di * di;
    }
    check(math.sqrt(vNormSq)).isGreaterThan(0.1);
    check(math.sqrt(errSq)).isLessOrEqual(tol);
  }
}

void main() {
  group('GeneralizedEigenvalueDecomposition', () {
    test(
      'solves symmetric positive-definite pencil with B-orthonormal vectors',
      () {
        final a = Matrix<double>.fromRows([
          [6.0, 2.0, 1.0],
          [2.0, 3.0, 1.0],
          [1.0, 1.0, 1.0],
        ]);
        final b = Matrix<double>.fromRows([
          [2.0, 0.5, 0.0],
          [0.5, 1.5, 0.25],
          [0.0, 0.25, 1.0],
        ]);
        final g = a.generalizedEigenvalue(b);
        check(g.isSymmetricDefinite).isTrue;
        _checkGeneralizedResiduals(a, b, g, 1e-10);

        // Verify V^T * B * V == I.
        final v = g.eigenvectors;
        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 3; j++) {
            var sum = 0.0;
            for (var r = 0; r < 3; r++) {
              for (var c = 0; c < 3; c++) {
                sum +=
                    v.getUnchecked(r, i).a *
                    b.getUnchecked(r, c) *
                    v.getUnchecked(c, j).a;
              }
            }
            check(sum).isCloseTo(i == j ? 1.0 : 0.0, 1e-10);
          }
        }
      },
    );

    test(
      'solves non-symmetric pencil with real and complex eigenvalues via QZ',
      () {
        final a = Matrix<double>.fromRows([
          [1.0, 2.0, -1.0, 0.5],
          [-2.0, 1.0, 0.0, 1.0],
          [0.5, 1.5, 4.0, -1.0],
          [0.0, -0.5, 1.0, 3.0],
        ]);
        final b = Matrix<double>.fromRows([
          [2.0, 0.5, 0.0, 0.1],
          [0.0, 1.5, -0.3, 0.2],
          [0.2, 0.1, 1.0, 0.0],
          [-0.1, 0.0, 0.4, 2.0],
        ]);
        final g = a.generalizedEigenvalue(b);
        check(g.isSymmetricDefinite).isFalse;
        _checkGeneralizedResiduals(a, b, g, 1e-9);

        // Compare eigenvalues against B^-1 * A standard eigenproblem.
        final ref = (b.lu.inverse * a).eigenvalue;
        final refEigs = [
          for (var i = 0; i < 4; i++)
            Complex(
              ref.realEigenvalues.getUnchecked(i),
              ref.imaginaryEigenvalues.getUnchecked(i),
            ),
        ];
        final gotEigs = List<Complex>.of(g.eigenvalues);
        int cmp(Complex x, Complex y) {
          final c = x.a.compareTo(y.a);
          return c != 0 ? c : x.b.compareTo(y.b);
        }

        refEigs.sort(cmp);
        gotEigs.sort(cmp);
        for (var i = 0; i < 4; i++) {
          check(gotEigs[i].a).isCloseTo(refEigs[i].a, 1e-9);
          check(gotEigs[i].b).isCloseTo(refEigs[i].b, 1e-9);
        }
      },
    );

    test('handles singular B producing infinite eigenvalues', () {
      final a = Matrix<double>.fromRows([
        [2.0, 1.0, 0.0],
        [0.0, 3.0, 1.0],
        [0.0, 0.0, 5.0],
      ]);
      final b = Matrix<double>.fromRows([
        [1.0, 0.0, 0.0],
        [0.0, 1.0, 0.0],
        [0.0, 0.0, 0.0],
      ]);
      final g = a.generalizedEigenvalue(b);
      check(g.isSymmetricDefinite).isFalse;
      _checkGeneralizedResiduals(a, b, g, 1e-10);

      final finite = g.eigenvalues.where((e) => e.a.isFinite).toList()
        ..sort((x, y) => x.a.compareTo(y.a));
      final infinite = g.eigenvalues.where((e) => e.a.isInfinite).toList();
      check(finite.length).equals(2);
      check(finite[0].a).isCloseTo(2.0, 1e-10);
      check(finite[1].a).isCloseTo(3.0, 1e-10);
      check(infinite.length).equals(1);
    });

    test('handles 0x0, 1x1, and validates incompatible dimensions', () {
      final empty = Matrix<double>.filled(0, 0, 0.0, type: DataType.float64);
      final g0 = empty.generalizedEigenvalue(empty);
      check(g0.eigenvalues).isEmpty;

      final a1 = Matrix<double>.fromRows([
        [6.0],
      ]);
      final b1 = Matrix<double>.fromRows([
        [-2.0],
      ]);
      final g1 = a1.generalizedEigenvalue(b1);
      check(g1.eigenvalues.first.a).isCloseTo(-3.0, 1e-12);
      check(g1.betas.getUnchecked(0)).isGreaterThan(0.0);

      final a2 = Matrix<double>.identity(2);
      final b3 = Matrix<double>.identity(3);
      check(() => a2.generalizedEigenvalue(b3)).throws<ArgumentError>();
      final rect = Matrix<double>.fromRows([
        [1.0, 2.0],
      ]);
      check(() => rect.generalizedEigenvalue(a2)).throws<ArgumentError>();
      check(() => a2.generalizedEigenvalue(rect)).throws<ArgumentError>();

      final nanMat = Matrix<double>.fromRows([
        [double.nan, 0.0],
        [0.0, 1.0],
      ]);
      final gNan = nanMat.generalizedEigenvalue(a2);
      check(gNan.isSymmetricDefinite).isFalse;
      check(gNan.betas.getUnchecked(0).isNaN).isTrue;
    });

    test('handles interior singular B diagonal chasing, cyclic shift, and singular pencil', () {
      // Interior zero diagonal in B after Hessenberg-triangular reduction
      final a = Matrix<double>.fromRows([
        [1.0, 2.0, 0.5, 0.0],
        [0.5, 3.0, 1.0, 0.2],
        [0.0, 1.0, 2.0, 0.4],
        [0.2, 0.0, 0.5, 4.0],
      ]);
      final b = Matrix<double>.fromRows([
        [1.0, 0.0, 0.0, 0.0],
        [0.0, 0.0, 0.0, 0.0],
        [0.0, 0.0, 2.0, 0.0],
        [0.0, 0.0, 0.0, 1.0],
      ]);
      final g = a.generalizedEigenvalue(b);
      _checkGeneralizedResiduals(a, b, g, 1e-9);
      check(g.eigenvalues.any((e) => e.a.isInfinite)).isTrue;

      // Singular pencil (0*v = lambda*0*v) yields NaN eigenvalue
      final zeroA = Matrix<double>.fromRows([
        [0.0, 0.0],
        [0.0, 2.0],
      ]);
      final zeroB = Matrix<double>.fromRows([
        [0.0, 0.0],
        [0.0, 1.0],
      ]);
      final gSing = zeroA.generalizedEigenvalue(zeroB);
      check(gSing.eigenvalues.any((e) => e.a.isNaN)).isTrue;

      // Cyclic permutation A with B = I exercises exceptional QZ shift
      const n = 5;
      final cyc = Matrix<double>.filled(n, n, 0.0, type: DataType.float64);
      for (var i = 0; i < n - 1; i++) {
        cyc.setUnchecked(i + 1, i, 1.0);
      }
      cyc.setUnchecked(0, n - 1, 1.0);
      final eye = Matrix<double>.identity(n, type: DataType.float64);
      final gCyc = cyc.generalizedEigenvalue(eye);
      _checkGeneralizedResiduals(cyc, eye, gCyc, 1e-9);
    });
  });
}
