import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('SparseCholesky', () {
    CscMatrix<double> poisson2d(int grid) {
      final n = grid * grid;
      final entries = <(int, int, double)>[];
      for (var r = 0; r < grid; r++) {
        for (var c = 0; c < grid; c++) {
          final id = r * grid + c;
          entries.add((id, id, 4.0));
          if (r > 0) entries.add((id, (r - 1) * grid + c, -1.0));
          if (r + 1 < grid) entries.add((id, (r + 1) * grid + c, -1.0));
          if (c > 0) entries.add((id, r * grid + (c - 1), -1.0));
          if (c + 1 < grid) entries.add((id, r * grid + (c + 1), -1.0));
        }
      }
      return CscMatrix<double>.fromEntries(n, n, entries);
    }

    test(
      'factors SPD matrix with L * D * L^T == P * A * P^T across all orderings',
      () {
        final dense = Matrix<double>.fromRows([
          [4.0, 1.0, 0.0, 2.0],
          [1.0, 5.0, 1.0, 0.0],
          [0.0, 1.0, 6.0, 1.0],
          [2.0, 0.0, 1.0, 7.0],
        ]);
        final sparse = CscMatrix<double>.fromDense(dense);
        final b = Vector<double>.fromList([1.0, 2.0, 3.0, 4.0]);
        final expected = dense.solveVector(b);

        for (final ord in SparseOrdering.values) {
          final chol = sparse.sparseCholesky(ordering: ord);
          check(chol.isPositiveDefinite).isTrue;
          check(chol.determinant).isCloseTo(dense.determinant, 1e-10);

          final pAp = sparse.permute(
            rowPerm: chol.permutation,
            colPerm: chol.permutation,
          );
          final dMat = CscMatrix<double>.fromEntries(4, 4, [
            for (var i = 0; i < 4; i++) (i, i, chol.d[i]),
          ]);
          final reconstructed = (chol.l * dMat) * chol.l.transposed;
          for (var r = 0; r < 4; r++) {
            for (var c = 0; c < 4; c++) {
              check(reconstructed.get(r, c)).isCloseTo(pAp.get(r, c), 1e-12);
            }
          }

          final x = chol.solveVector(b);
          for (var i = 0; i < 4; i++) {
            check(x[i]).isCloseTo(expected[i], 1e-12);
          }
        }
      },
    );

    test(
      'solves 2D Poisson Laplacian (n = 400) via CsrMatrix and matrix RHS',
      () {
        final a = poisson2d(20).toCsr();
        final chol = a.sparseCholesky(ordering: SparseOrdering.amd);
        final bMat = Matrix<double>.generate(
          400,
          2,
          (r, c) => (r + 1) * (c + 1) * 0.01,
        );
        final xMat = chol.solve(bMat);
        for (var c = 0; c < 2; c++) {
          final res = a.apply(xMat.column(c)) - bMat.column(c);
          check(res.norm()).isLessThan(1e-10);
        }
      },
    );

    test('handles symmetric indefinite matrices with negative D pivots', () {
      final symIndef = CscMatrix<double>.fromDense(
        Matrix<double>.fromRows([
          [2.0, 3.0],
          [3.0, 2.0],
        ]),
      );
      final chol = symIndef.sparseCholesky(ordering: SparseOrdering.none);
      check(chol.isPositiveDefinite).isFalse;
      check(chol.determinant).isCloseTo(-5.0, 1e-12);
      final b = Vector<double>.fromList([8.0, 7.0]);
      final x = chol.solveVector(b);
      check(x[0]).isCloseTo(1.0, 1e-12);
      check(x[1]).isCloseTo(2.0, 1e-12);
    });

    test('validates squareness, emptiness, RHS size, and singular pivots', () {
      final rect = CscMatrix<double>.fromEntries(2, 3, const []);
      check(() => SparseCholesky(rect)).throws<ArgumentError>();

      final singular = CscMatrix<double>.fromEntries(2, 2, const [(0, 0, 1.0)]);
      check(() => SparseCholesky(singular)).throws<StateError>();

      final emptyChol = SparseCholesky(
        CscMatrix<double>.fromEntries(0, 0, const []),
      );
      check(emptyChol.solveVector(Vector<double>.fromList([])).length)
          .equals(0);

      final a = CscMatrix<double>.fromEntries(2, 2, const [
        (0, 0, 2.0),
        (1, 1, 3.0),
      ]);
      final chol = a.sparseCholesky();
      check(() => chol.solveVector(Vector<double>.fromList([1.0])))
          .throws<ArgumentError>();
      check(() => chol.solve(Matrix<double>.filled(3, 1, 1.0)))
          .throws<ArgumentError>();
    });
  });
}
