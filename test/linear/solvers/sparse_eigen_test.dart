import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

/// Matrix-free 1D discrete Laplacian operator `-u_{i-1} + 2 u_i - u_{i+1}`.
final class _LaplacianOperator implements LinearOperator<double> {
  const new(this.n);

  final int n;

  @override
  int get rowCount => n;

  @override
  int get columnCount => n;

  @override
  DataType<double> get type => DataType.float64;

  @override
  Vector<double> apply(Vector<double> x) => Vector<double>.generate(n, (i) {
    var val = 2.0 * x.getUnchecked(i);
    if (i > 0) val -= x.getUnchecked(i - 1);
    if (i + 1 < n) val -= x.getUnchecked(i + 1);
    return val;
  }, type: DataType.float64);

  @override
  Vector<double> applyTranspose(Vector<double> x) => apply(x);

  @override
  Vector<double> applyConjugateTranspose(Vector<double> x) => apply(x);

  @override
  LinearOperator<double> matrixMultiply(LinearOperator<double> other) =>
      throw UnsupportedError('Not needed');
}

void main() {
  group('eigs', () {
    test('computes largest and smallest eigenvalues of matrix-free symmetric Laplacian', () {
      const n = 30;
      const op = _LaplacianOperator(n);
      // Exact eigenvalues: 2 - 2*cos(j*pi/(n+1)) for j = 1..n.
      final exact = [
        for (var j = 1; j <= n; j++)
          2.0 - 2.0 * math.cos(j * math.pi / (n + 1)),
      ]..sort();

      final largest = eigs(
        op,
        k: 4,
        which: EigenTarget.largestMagnitude,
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

      final smallest = eigs(
        op,
        k: 3,
        which: EigenTarget.smallestReal,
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

      final res = eigs(
        csr,
        k: 4,
        which: EigenTarget.largestMagnitude,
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
      check(() => eigs(rect, k: 1)).throws<ArgumentError>();
      final sq = Matrix<double>.identity(4);
      check(() => eigs(sq, k: 0)).throws<ArgumentError>();
      check(() => eigs(sq, k: 5)).throws<ArgumentError>();
      check(() => eigs(sq, k: 1, tolerance: 0.0)).throws<ArgumentError>();
    });
  });

  group('svds', () {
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
      final res = svds(a, k: 4, subspaceSize: 10);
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
      final res = svds(csr, k: 3, subspaceSize: 9);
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
      final eigRes = eigs(a, k: 1, subspaceSize: 2);
      check(eigRes.converged).isTrue;
      check(eigRes.eigenvalues.first.a).isCloseTo(10.0, 1e-6);

      final sym = Matrix<double>.diagonal(
        Vector<double>.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]),
      );
      final symRes = eigs(sym, k: 1, symmetric: true, subspaceSize: 2);
      check(symRes.converged).isTrue;
      check(symRes.eigenvalues.first.a).isCloseTo(6.0, 1e-8);

      final svdRes = svds(a, k: 1, subspaceSize: 2);
      check(svdRes.converged).isTrue;
      check(svdRes.s[0]).isCloseTo(a.svd().s[0], 1e-6);
    });

    test('validates arguments', () {
      final a = Matrix<double>.filled(4, 6, 1.0, type: DataType.float64);
      check(() => svds(a, k: 0)).throws<ArgumentError>();
      check(() => svds(a, k: 5)).throws<ArgumentError>();
      check(() => svds(a, k: 2, tolerance: -1.0)).throws<ArgumentError>();
    });
  });
}
