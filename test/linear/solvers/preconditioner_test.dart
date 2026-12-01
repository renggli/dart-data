import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

class _DiagOperator implements LinearOperator<double> {
  const new(this.diag);

  final List<double> diag;

  @override
  int get rowCount => diag.length;

  @override
  int get columnCount => diag.length;

  @override
  DataType<double> get type => DataType.float64;

  @override
  Vector<double> apply(Vector<double> x) =>
      Vector<double>.generate(diag.length, (i) => diag[i] * x[i]);

  @override
  Vector<double> applyTranspose(Vector<double> x) => apply(x);

  @override
  Vector<double> applyConjugateTranspose(Vector<double> x) => apply(x);

  @override
  LinearOperator<double> matrixMultiply(LinearOperator<double> other) => other;
}

void main() {
  group('JacobiPreconditioner', () {
    test('constructs from Matrix, CsrMatrix, CscMatrix, CooMatrix, custom operator, and Vector', () {
      final dense = Matrix<double>.fromRows([
        [4.0, 1.0],
        [2.0, 5.0],
      ]);
      final x = Vector<double>.fromList([8.0, 10.0]);
      final expected = [2.0, 2.0];

      for (final op in <LinearOperator<double>>[
        dense,
        CsrMatrix<double>.fromDense(dense),
        CscMatrix<double>.fromDense(dense),
        CooMatrix<double>.fromDense(dense),
        const _DiagOperator([4.0, 5.0]),
      ]) {
        final pre = JacobiPreconditioner(op);
        check(pre.apply(x).toList()).deepEquals(expected);
      }

      final fromDiag = JacobiPreconditioner<double>.fromDiagonal(
        Vector<double>.fromList([4.0, 5.0]),
      );
      check(fromDiag.apply(x).toList()).deepEquals(expected);
    });

    test('validates squareness, vector length, and non-zero diagonals', () {
      final rect = Matrix<double>.filled(2, 3, 1.0);
      check(() => JacobiPreconditioner(rect)).throws<ArgumentError>();

      final zeroDiag = Matrix<double>.fromRows([
        [2.0, 0.0],
        [0.0, 0.0],
      ]);
      check(() => JacobiPreconditioner(zeroDiag)).throws<StateError>();

      final pre = JacobiPreconditioner(Matrix<double>.identity(2));
      check(() => pre.apply(Vector<double>.fromList([1.0])))
          .throws<ArgumentError>();
    });
  });

  group('SsorPreconditioner', () {
    test(
      'reduces identity/diagonal cleanly and validates omega and matrix',
      () {
        final csr = CsrMatrix<double>.fromDense(
          Matrix<double>.fromRows([
            [4.0, 1.0, 0.0],
            [1.0, 4.0, 1.0],
            [0.0, 1.0, 4.0],
          ]),
        );
        final ssor = SsorPreconditioner.fromOperator(csr, omega: 1.2);
        check(ssor.omega).equals(1.2);
        final b = Vector<double>.fromList([5.0, 6.0, 5.0]);
        final y = ssor.apply(b);
        check(y.length).equals(3);
        check(y.norm()).isGreaterThan(0.0);

        // Diagonal matrix with omega = 1.0 gives exact D^-1.
        final diag = CsrMatrix<double>.fromDense(
          Matrix<double>.fromRows([
            [2.0, 0.0],
            [0.0, 4.0],
          ]),
        );
        final ssorDiag = SsorPreconditioner(diag, omega: 1.0);
        check(ssorDiag.apply(Vector<double>.fromList([4.0, 8.0])).toList())
            .deepEquals([2.0, 2.0]);

        check(() => SsorPreconditioner(csr, omega: 0.0))
            .throws<ArgumentError>();
        check(() => SsorPreconditioner(csr, omega: 2.0))
            .throws<ArgumentError>();
        check(() => SsorPreconditioner(csr, omega: double.nan))
            .throws<ArgumentError>();
        check(
          () =>
              SsorPreconditioner(CsrMatrix<double>.fromEntries(2, 3, const [])),
        ).throws<ArgumentError>();
        check(
          () => SsorPreconditioner(
            CsrMatrix<double>.fromEntries(2, 2, const [(0, 0, 1.0)]),
          ),
        ).throws<StateError>();
        check(() => ssor.apply(Vector<double>.fromList([1.0])))
            .throws<ArgumentError>();
      },
    );
  });

  group('IncompleteLuPreconditioner', () {
    test('factors tridiagonal matrix exactly (0 fill outside pattern) and solves A*x = b in 1 apply', () {
      final tri = CsrMatrix<double>.fromDense(
        Matrix<double>.fromRows([
          [4.0, -1.0, 0.0],
          [-1.0, 4.0, -1.0],
          [0.0, -1.0, 4.0],
        ]),
      );
      final ilu = IncompleteLuPreconditioner.fromOperator(tri);
      final b = Vector<double>.fromList([3.0, 2.0, 3.0]);
      // Tridiagonal matrices suffer zero fill-in in ILU(0), so M^-1 == A^-1.
      final x = ilu.apply(b);
      for (var i = 0; i < 3; i++) {
        check(x[i]).isCloseTo(1.0, 1e-12);
      }
    });

    test('validates squareness and non-zero diagonal/pivots', () {
      check(
        () => IncompleteLuPreconditioner(
          CsrMatrix<double>.fromEntries(2, 3, const []),
        ),
      ).throws<ArgumentError>();

      check(
        () => IncompleteLuPreconditioner(
          CsrMatrix<double>.fromEntries(2, 2, const [(0, 0, 1.0)]),
        ),
      ).throws<StateError>();

      final zeroPivot = CsrMatrix<double>.fromDense(
        Matrix<double>.fromRows([
          [1.0, 1.0],
          [2.0, 2.0],
        ]),
      );
      check(() => IncompleteLuPreconditioner(zeroPivot)).throws<StateError>();
    });
  });

  group('IncompleteCholeskyPreconditioner', () {
    test(
      'factors tridiagonal SPD matrix exactly and validates SPD/squareness',
      () {
        final tri = CscMatrix<double>.fromDense(
          Matrix<double>.fromRows([
            [4.0, -1.0, 0.0],
            [-1.0, 4.0, -1.0],
            [0.0, -1.0, 4.0],
          ]),
        );
        final ic = IncompleteCholeskyPreconditioner.fromOperator(tri);
        final b = Vector<double>.fromList([3.0, 2.0, 3.0]);
        final x = ic.apply(b);
        for (var i = 0; i < 3; i++) {
          check(x[i]).isCloseTo(1.0, 1e-12);
        }

        check(
          () => IncompleteCholeskyPreconditioner(
            CsrMatrix<double>.fromEntries(2, 3, const []),
          ),
        ).throws<ArgumentError>();
        check(
          () => IncompleteCholeskyPreconditioner(
            CsrMatrix<double>.fromEntries(2, 2, const [(0, 0, 1.0)]),
          ),
        ).throws<StateError>();

        final notSpd = CsrMatrix<double>.fromDense(
          Matrix<double>.fromRows([
            [1.0, 2.0],
            [2.0, 1.0],
          ]),
        );
        check(() => IncompleteCholeskyPreconditioner(notSpd))
            .throws<StateError>();

        // 4x4 overlapping lower pattern exercises IC(0) common-column dot loop
        // as well as CooMatrix / Matrix / unsupported LinearOperator paths.
        final spdDense = Matrix<double>.fromRows([
          [6.0, 1.0, 1.0, 0.0],
          [1.0, 6.0, 1.0, 1.0],
          [1.0, 1.0, 6.0, 1.0],
          [0.0, 1.0, 1.0, 6.0],
        ]);
        final icDense = IncompleteCholeskyPreconditioner.fromOperator(spdDense);
        final icCoo = IncompleteCholeskyPreconditioner.fromOperator(
          CooMatrix<double>.fromDense(spdDense),
        );
        final rhs = Vector<double>.fromList([1.0, 2.0, 3.0, 4.0]);
        check(icDense.apply(rhs).toList())
            .deepEquals(icCoo.apply(rhs).toList());
        check(
          () => IncompleteCholeskyPreconditioner.fromOperator(
            const _DiagOperator([1.0, 2.0]),
          ),
        ).throws<UnsupportedError>();
      },
    );
  });
}
