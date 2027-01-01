import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('SparseLuDecomposition', () {
    CscMatrix<double> bandedNonsymmetric(int n) {
      final entries = <(int, int, double)>[];
      for (var i = 0; i < n; i++) {
        // Deliberately zero on first diagonal to exercise partial pivoting when ordering=none
        entries.add((i, i, i % 10 == 0 ? 0.0 : 5.0));
        if (i + 1 < n) {
          entries.add((i, i + 1, -2.0));
          entries.add((i + 1, i, 3.0));
        }
        if (i + 7 < n) {
          entries.add((i, i + 7, 0.5));
          entries.add((i + 7, i, -0.25));
        }
      }
      return CscMatrix<double>.fromEntries(n, n, entries);
    }

    test(
      'factors nonsymmetric matrix needing row swaps: P * A * Q == L * U',
      () {
        final dense = Matrix<double>.fromRows([
          [0.0, 2.0, 1.0, 0.0],
          [3.0, 1.0, 0.0, 1.0],
          [0.0, 1.0, 4.0, -2.0],
          [1.0, 0.0, 2.0, 5.0],
        ]);
        final sparse = CscMatrix<double>.fromDense(dense);
        final b = Vector<double>.fromList([5.0, 7.0, 2.0, 11.0]);
        final expected = dense.solveVector(b);

        for (final ord in SparseOrdering.values) {
          final lu = sparse.sparseLu(ordering: ord);
          check(lu.determinant).isCloseTo(dense.determinant, 1e-10);

          final pAq = sparse.permute(
            rowPerm: lu.rowPermutation,
            colPerm: lu.columnPermutation,
          );
          final prod = lu.l * lu.u;
          for (var r = 0; r < 4; r++) {
            for (var c = 0; c < 4; c++) {
              check(prod.get(r, c)).isCloseTo(pAq.get(r, c), 1e-12);
            }
          }

          final x = lu.solveVector(b);
          for (var i = 0; i < 4; i++) {
            check(x[i]).isCloseTo(expected[i], 1e-12);
          }
        }
      },
    );

    test('solves banded nonsymmetric system (n = 400) via CsrMatrix and matrix RHS', () {
      final a = bandedNonsymmetric(400).toCsr();
      final lu = a.sparseLu(ordering: SparseOrdering.amd);
      final bMat = Matrix<double>.generate(
        400,
        2,
        (r, c) => (r % 17 + 1) * (c + 1) * 0.1,
      );
      final xMat = lu.solve(bMat);
      for (var c = 0; c < 2; c++) {
        final res = a.apply(xMat.column(c)) - bMat.column(c);
        check(res.norm()).isLessThan(1e-10);
      }
    });

    test(
      'validates arguments, emptiness, RHS shapes, and singular matrices',
      () {
        final rect = CscMatrix<double>.fromEntries(2, 3, const []);
        check(() => SparseLuDecomposition(rect)).throws<ArgumentError>();

        final sq = CscMatrix<double>.fromEntries(2, 2, const [
          (0, 0, 1.0),
          (1, 1, 2.0),
        ]);
        check(() => SparseLuDecomposition(sq, pivotTolerance: -0.1))
            .throws<ArgumentError>();
        check(() => SparseLuDecomposition(sq, pivotTolerance: 1.5))
            .throws<ArgumentError>();
        check(() => SparseLuDecomposition(sq, pivotTolerance: double.nan))
            .throws<ArgumentError>();

        final singular = CscMatrix<double>.fromEntries(2, 2, const [
          (0, 0, 1.0),
          (1, 0, 2.0),
        ]);
        check(() => SparseLuDecomposition(singular)).throws<StateError>();

        final emptyLu = SparseLuDecomposition(
          CscMatrix<double>.fromEntries(0, 0, const []),
        );
        check(emptyLu.solveVector(Vector<double>.fromList([])).length)
            .equals(0);

        final lu = sq.sparseLu();
        check(() => lu.solveVector(Vector<double>.fromList([1.0])))
            .throws<ArgumentError>();
        check(() => lu.solve(Matrix<double>.filled(3, 1, 1.0)))
            .throws<ArgumentError>();
      },
    );
  });
}
