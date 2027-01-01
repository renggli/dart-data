import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../test_utils.dart';

/// Matrix-free 1D discrete Laplacian operator `-u_{i-1} + 2 u_i - u_{i+1}`.
LinearOperator<double> _laplacianOperator(int n) => FunctionLinearOperator(
  rowCount: n,
  columnCount: n,
  apply: (x) => Vector<double>.generate(n, (i) {
    var val = 2.0 * x.getUnchecked(i);
    if (i > 0) val -= x.getUnchecked(i - 1);
    if (i + 1 < n) val -= x.getUnchecked(i + 1);
    return val;
  }, type: DataType.float64),
);

void main() {
  group('sparseEigen', () {
    test('computes largest and smallest eigenvalues of matrix-free symmetric Laplacian', () {
      const n = 30;
      final op = _laplacianOperator(n);
      // Exact eigenvalues: 2 - 2*cos(j*pi/(n+1)) for j = 1..n.
      final exact = [
        for (var j = 1; j <= n; j++)
          2.0 - 2.0 * math.cos(j * math.pi / (n + 1)),
      ]..sort();

      final largest = sparseEigen(
        op,
        count: 4,
        target: EigenTarget.largestMagnitude,
        symmetric: true,
        subspaceSize: 14,
      );
      check(largest.converged).isTrue;
      check(largest.eigenvalues.length).equals(4);
      for (var i = 0; i < 4; i++) {
        check(largest.eigenvalues[i].a).isCloseTo(exact[n - 1 - i], 1e-8);
        check(largest.eigenvalues[i].b).isCloseTo(0.0, 1e-12);
        // Residual ||A v - lambda v||.
        final v = Vector<double>.generate(
          n,
          (r) => largest.eigenvectors.getUnchecked(r, i).a.toDouble(),
          type: DataType.float64,
        );
        final av = op.apply(v);
        var errSq = 0.0;
        for (var r = 0; r < n; r++) {
          final d =
              av.getUnchecked(r) - largest.eigenvalues[i].a * v.getUnchecked(r);
          errSq += d * d;
        }
        check(math.sqrt(errSq)).isLessOrEqual(1e-8);
      }

      final smallest = sparseEigen(
        op,
        count: 3,
        target: EigenTarget.smallestReal,
        symmetric: true,
        subspaceSize: 16,
      );
      check(smallest.converged).isTrue;
      for (var i = 0; i < 3; i++) {
        check(smallest.eigenvalues[i].a).isCloseTo(exact[i], 1e-8);
      }
    });

    test('computes complex and real eigenvalues of non-symmetric sparse operator via IRA', () {
      // 24x24 nonsymmetric banded convection-diffusion matrix.
      const n = 24;
      final a = Matrix<double>.filled(n, n, 0.0, type: DataType.float64);
      for (var i = 0; i < n; i++) {
        a.setUnchecked(i, i, 2.5 + 0.1 * i);
        if (i + 1 < n) a.setUnchecked(i, i + 1, 1.4);
        if (i > 0) a.setUnchecked(i, i - 1, -0.8);
      }
      final csr = CsrMatrix<double>.fromDense(a);
      final ref = a.eigenvalue;
      final refEigs = [
        for (var i = 0; i < n; i++)
          Complex(
            ref.realEigenvalues.getUnchecked(i),
            ref.imaginaryEigenvalues.getUnchecked(i),
          ),
      ]..sort((x, y) => y.abs().compareTo(x.abs()));

      final res = sparseEigen(
        csr,
        count: 4,
        target: EigenTarget.largestMagnitude,
        subspaceSize: 12,
      );
      check(res.converged).isTrue;
      for (var i = 0; i < 4; i++) {
        check(res.eigenvalues[i].abs()).isCloseTo(refEigs[i].abs(), 1e-7);
        // Check complex residual ||A v - lambda v||.
        final lambda = res.eigenvalues[i];
        final vr = Vector<double>.generate(
          n,
          (r) => res.eigenvectors.getUnchecked(r, i).a.toDouble(),
          type: DataType.float64,
        );
        final vi = Vector<double>.generate(
          n,
          (r) => res.eigenvectors.getUnchecked(r, i).b.toDouble(),
          type: DataType.float64,
        );
        final avr = csr.apply(vr);
        final avi = csr.apply(vi);
        var errSq = 0.0;
        for (var r = 0; r < n; r++) {
          final lvr =
              lambda.a * vr.getUnchecked(r) - lambda.b * vi.getUnchecked(r);
          final lvi =
              lambda.a * vi.getUnchecked(r) + lambda.b * vr.getUnchecked(r);
          final dr = avr.getUnchecked(r) - lvr;
          final di = avi.getUnchecked(r) - lvi;
          errSq += dr * dr + di * di;
        }
        check(math.sqrt(errSq)).isLessOrEqual(1e-7);
      }
    });

    test('validates arguments', () {
      final rect = Matrix<double>.filled(3, 4, 1.0, type: DataType.float64);
      check(() => sparseEigen(rect, count: 1)).throws<ArgumentError>();
      final sq = Matrix<double>.identity(4);
      check(() => sparseEigen(sq, count: 0)).throws<ArgumentError>();
      check(() => sparseEigen(sq, count: 5)).throws<ArgumentError>();
      check(() => sparseEigen(sq, count: 1, tolerance: 0.0))
          .throws<ArgumentError>();
    });
  });

  group('truncatedSvd', () {
    test('computes top-k singular triplets of tall rectangular matrix', () {
      final rng = math.Random(7);
      const m = 36;
      const n = 16;
      final a = Matrix<double>.generate(
        m,
        n,
        (r, c) =>
            (rng.nextDouble() - 0.5) + (r == c ? (n - r).toDouble() : 0.0),
        type: DataType.float64,
      );
      final full = a.svd();
      final res = truncatedSvd(a, count: 4, subspaceSize: 10);
      check(res.converged).isTrue;
      check(res.u.rowCount).equals(m);
      check(res.u.columnCount).equals(4);
      check(res.vt.rowCount).equals(4);
      check(res.vt.columnCount).equals(n);

      for (var i = 0; i < 4; i++) {
        check(res.s.getUnchecked(i)).isCloseTo(full.s.getUnchecked(i), 1e-8);
      }

      // Verify orthonormality U^T * U == I and V^T * V == I.
      final utu = res.u.transposed * res.u;
      final vtv = res.vt * res.vt.transposed;
      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 4; j++) {
          check(utu.getUnchecked(i, j)).isCloseTo(i == j ? 1.0 : 0.0, 1e-9);
          check(vtv.getUnchecked(i, j)).isCloseTo(i == j ? 1.0 : 0.0, 1e-9);
        }
      }

      // Verify A * V == U * diag(s).
      final av = a * res.vt.transposed;
      for (var r = 0; r < m; r++) {
        for (var j = 0; j < 4; j++) {
          check(
            av.getUnchecked(r, j),
          ).isCloseTo(res.u.getUnchecked(r, j) * res.s.getUnchecked(j), 1e-8);
        }
      }
    });

    test('computes top-k singular triplets of sparse wide matrix', () {
      const m = 12;
      const n = 28;
      final a = Matrix<double>.filled(m, n, 0.0, type: DataType.float64);
      for (var i = 0; i < m; i++) {
        a.setUnchecked(i, i, (m - i) * 2.0);
        if (i + 3 < n) a.setUnchecked(i, i + 3, 0.7);
        if (i + 10 < n) a.setUnchecked(i, i + 10, -0.4);
      }
      final csr = CsrMatrix<double>.fromDense(a);
      final full = a.svd();
      final res = truncatedSvd(csr, count: 3, subspaceSize: 9);
      check(res.converged).isTrue;
      for (var i = 0; i < 3; i++) {
        check(res.s.getUnchecked(i)).isCloseTo(full.s.getUnchecked(i), 1e-8);
      }
    });

    test('handles minimal subspaceSize without index errors', () {
      final a = Matrix<double>.generate(
        10,
        10,
        (r, c) => r == c ? (r + 1.0) : (c == r + 1 ? 0.5 : 0.0),
        type: DataType.float64,
      );
      final eigRes = sparseEigen(a, count: 1, subspaceSize: 2);
      check(eigRes.converged).isTrue;
      check(eigRes.eigenvalues.first.a).isCloseTo(10.0, 1e-6);

      final sym = Matrix<double>.diagonal(
        Vector<double>.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]),
      );
      final symRes = sparseEigen(
        sym,
        count: 1,
        symmetric: true,
        subspaceSize: 2,
      );
      check(symRes.converged).isTrue;
      check(symRes.eigenvalues.first.a).isCloseTo(6.0, 1e-8);

      final svdRes = truncatedSvd(a, count: 1, subspaceSize: 2);
      check(svdRes.converged).isTrue;
      check(svdRes.s[0]).isCloseTo(a.svd().s[0], 1e-6);
    });

    test('validates arguments', () {
      final a = Matrix<double>.filled(4, 6, 1.0, type: DataType.float64);
      check(() => truncatedSvd(a, count: 0)).throws<ArgumentError>();
      check(() => truncatedSvd(a, count: 5)).throws<ArgumentError>();
      check(() => truncatedSvd(a, count: 2, tolerance: -1.0))
          .throws<ArgumentError>();
      check(() => truncatedSvd(a, count: 2, maxIterations: 0))
          .throws<ArgumentError>();
      check(
        () => truncatedSvd(
          a,
          count: 2,
          initialVector: Vector<double>.filled(3, 1.0),
        ),
      ).throws<ArgumentError>();

      final sq = Matrix<double>.identity(4);
      check(() => sparseEigen(sq, count: 1, maxIterations: 0))
          .throws<ArgumentError>();
      check(
        () => sparseEigen(
          sq,
          count: 1,
          initialVector: Vector<double>.filled(2, 1.0),
        ),
      ).throws<ArgumentError>();
    });

    test('handles invariant subspace breakdown, zero initialVector, and all EigenTarget modes', () {
      // Exact eigenvector initialVector triggers invariant breakdown in Lanczos & Arnoldi
      final diag = Matrix<double>.diagonal(
        Vector<double>.fromList([-3.0, -1.0, 0.5, 2.0, 5.0, 8.0]),
      );
      final e0 = Vector<double>.fromList([1.0, 0.0, 0.0, 0.0, 0.0, 0.0]);
      final zeroVec = Vector<double>.filled(6, 0.0);

      for (final target in EigenTarget.values) {
        final sym = sparseEigen(
          diag,
          count: 2,
          target: target,
          symmetric: true,
          initialVector: e0,
          subspaceSize: 4,
        );
        check(sym.eigenvalues.length).equals(2);

        final gen = sparseEigen(
          diag,
          count: 2,
          target: target,
          initialVector: zeroVec,
          subspaceSize: 4,
        );
        check(gen.eigenvalues.length).equals(2);
      }

      // Rank-1 matrix triggers alpha/rNorm breakdown & orthogonal restart in IRLBA
      final rank1 = Matrix<double>.generate(
        6,
        6,
        (r, c) => (r + 1.0) * (c + 1.0),
        type: DataType.float64,
      );
      final svdRank1 = truncatedSvd(
        rank1,
        count: 2,
        initialVector: e0,
        subspaceSize: 4,
      );
      check(svdRank1.s[0]).isCloseTo(rank1.svd().s[0], 1e-6);

      // Zero operator hits zero-norm breakdown immediately
      final zeroOp = Matrix<double>.filled(5, 5, 0.0, type: DataType.float64);
      final svdZero = truncatedSvd(zeroOp, count: 1, subspaceSize: 3);
      check(svdZero.s[0]).isCloseTo(0.0, 1e-12);
    });
  });
}
