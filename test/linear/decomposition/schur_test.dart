import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void _checkSchurInvariants(Matrix<double> a, SchurDecomposition s, double tol) {
  final n = a.rowCount;
  final q = s.q;
  final t = s.t;

  // Orthogonality: Q^T * Q == I.
  final qtq = q.transposed * q;
  for (var i = 0; i < n; i++) {
    for (var j = 0; j < n; j++) {
      check(qtq.getUnchecked(i, j)).isCloseTo(i == j ? 1.0 : 0.0, tol);
    }
  }

  // Reconstruction: Q * T * Q^T == A.
  final recon = q * t * q.transposed;
  for (var i = 0; i < n; i++) {
    for (var j = 0; j < n; j++) {
      check(recon.getUnchecked(i, j)).isCloseTo(a.getUnchecked(i, j), tol);
    }
  }

  // Quasi-upper-triangular structure: no two consecutive subdiagonals non-zero
  // and strict lower entries below subdiagonal are 0.
  for (var i = 2; i < n; i++) {
    for (var j = 0; j < i - 1; j++) {
      check(t.getUnchecked(i, j).abs()).isLessOrEqual(tol);
    }
  }
  for (var i = 1; i < n - 1; i++) {
    final sub1 = t.getUnchecked(i, i - 1).abs();
    final sub2 = t.getUnchecked(i + 1, i).abs();
    check(sub1 > tol && sub2 > tol).isFalse;
  }
}

void main() {
  group('SchurDecomposition', () {
    test('handles 0x0 and 1x1 matrices', () {
      final empty = Matrix<double>.filled(0, 0, 0.0, type: DataType.float64);
      final s0 = empty.schur;
      check(s0.q.rowCount).equals(0);
      check(s0.t.rowCount).equals(0);
      check(s0.eigenvalues).isEmpty;

      final one = Matrix<double>.fromRows([
        [7.5],
      ]);
      final s1 = one.schur;
      check(s1.q.getUnchecked(0, 0)).equals(1.0);
      check(s1.t.getUnchecked(0, 0)).equals(7.5);
      check(s1.realEigenvalues.getUnchecked(0)).equals(7.5);
      check(s1.imaginaryEigenvalues.getUnchecked(0)).equals(0.0);
    });

    test('factors symmetric matrix into diagonal Schur form', () {
      final a = Matrix<double>.fromRows([
        [4.0, 1.0, -2.0],
        [1.0, 2.0, 0.0],
        [-2.0, 0.0, 3.0],
      ]);
      final s = a.schur;
      _checkSchurInvariants(a, s, 1e-11);
      for (var i = 0; i < 3; i++) {
        check(s.imaginaryEigenvalues.getUnchecked(i)).isCloseTo(0.0, 1e-11);
      }
      final tr =
          s.realEigenvalues.getUnchecked(0) +
          s.realEigenvalues.getUnchecked(1) +
          s.realEigenvalues.getUnchecked(2);
      check(tr).isCloseTo(9.0, 1e-11);
    });

    test('factors 2x2 rotation and 4x4 mixed real/complex matrix', () {
      final rot = Matrix<double>.fromRows([
        [0.0, -1.0],
        [1.0, 0.0],
      ]);
      final sr = rot.schur;
      _checkSchurInvariants(rot, sr, 1e-12);
      check(sr.realEigenvalues.getUnchecked(0)).isCloseTo(0.0, 1e-12);
      check(sr.imaginaryEigenvalues.getUnchecked(0).abs())
          .isCloseTo(1.0, 1e-12);

      // 4x4 matrix with one real pair (1, 4) and one complex pair (2 ± 3i).
      final a = Matrix<double>.fromRows([
        [2.0, -3.0, 1.0, 0.5],
        [3.0, 2.0, -0.5, 2.0],
        [0.0, 0.0, 1.0, 1.5],
        [0.0, 0.0, 0.0, 4.0],
      ]);
      // Conjugate by an orthogonal Householder matrix to make it dense.
      final u = Matrix<double>.fromRows([
        [0.5, 0.5, 0.5, 0.5],
        [0.5, -0.5, 0.5, -0.5],
        [0.5, 0.5, -0.5, -0.5],
        [0.5, -0.5, -0.5, 0.5],
      ]);
      final dense = u * a * u.transposed;
      final s = dense.schur;
      _checkSchurInvariants(dense, s, 1e-11);

      final eigs = s.eigenvalues
        ..sort((x, y) {
          final cmp = x.a.compareTo(y.a);
          return cmp != 0 ? cmp : x.b.compareTo(y.b);
        });
      check(eigs[0].a).isCloseTo(1.0, 1e-10);
      check(eigs[0].b).isCloseTo(0.0, 1e-10);
      check(eigs[1].a).isCloseTo(2.0, 1e-10);
      check(eigs[1].b).isCloseTo(-3.0, 1e-10);
      check(eigs[2].a).isCloseTo(2.0, 1e-10);
      check(eigs[2].b).isCloseTo(3.0, 1e-10);
      check(eigs[3].a).isCloseTo(4.0, 1e-10);
      check(eigs[3].b).isCloseTo(0.0, 1e-10);
    });

    test('factors defective Jordan block cleanly', () {
      final jordan = Matrix<double>.fromRows([
        [3.0, 1.0, 0.0],
        [0.0, 3.0, 1.0],
        [0.0, 0.0, 3.0],
      ]);
      final q0 = Matrix<double>.fromRows([
        [math.cos(0.4), -math.sin(0.4), 0.0],
        [math.sin(0.4), math.cos(0.4), 0.0],
        [0.0, 0.0, 1.0],
      ]);
      final a = q0 * jordan * q0.transposed;
      final s = a.schur;
      _checkSchurInvariants(a, s, 1e-11);
      for (final e in s.eigenvalues) {
        check(e.a).isCloseTo(3.0, 1e-4);
        check(e.b).isCloseTo(0.0, 1e-4);
      }
    });

    test('throws on non-square matrix and propagates NaN on non-finite', () {
      final rect = Matrix<double>.fromRows([
        [1.0, 2.0, 3.0],
        [4.0, 5.0, 6.0],
      ]);
      check(() => rect.schur).throws<ArgumentError>();

      final bad = Matrix<double>.fromRows([
        [1.0, double.nan],
        [0.0, 2.0],
      ]);
      check(bad.schur.realEigenvalues.getUnchecked(0).isNaN).isTrue;
    });

    test(
      'factors cyclic permutation and 2x2 real-eigenvalue blocks cleanly',
      () {
        // 5x5 cyclic permutation matrix triggers Francis exceptional shifts
        const n = 5;
        final cyclic = Matrix<double>.filled(n, n, 0.0, type: DataType.float64);
        for (var i = 0; i < n - 1; i++) {
          cyclic.setUnchecked(i + 1, i, 1.0);
        }
        cyclic.setUnchecked(0, n - 1, 1.0);
        final sc = cyclic.schur;
        _checkSchurInvariants(cyclic, sc, 1e-11);
        for (final e in sc.eigenvalues) {
          check(e.abs()).isCloseTo(1.0, 1e-10);
        }

        // 2x2 matrices exercising equalized real-eigenvalue and b == 0 branches
        for (final m in [
          Matrix<double>.fromRows([
            [1.0, 2.0],
            [2.0, 1.0],
          ]),
          Matrix<double>.fromRows([
            [1.0, -2.0],
            [-2.0, 1.0],
          ]),
          Matrix<double>.fromRows([
            [2.0, 0.0],
            [3.0, 2.0],
          ]),
        ]) {
          final s = m.schur;
          _checkSchurInvariants(m, s, 1e-11);
        }
      },
    );
  });
}
