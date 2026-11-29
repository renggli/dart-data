import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Conjugate Gradient', () {
    test('symmetric positive-definite system', () {
      // 3x3 SPD matrix:
      // [4, 1, 0]
      // [1, 3, 1]
      // [0, 1, 2]
      final a = Matrix<double>.fromRows([
        [4.0, 1.0, 0.0],
        [1.0, 3.0, 1.0],
        [0.0, 1.0, 2.0],
      ]);
      // True solution x = [1, 2, 3]
      // b = A * x = [4*1 + 1*2, 1*1 + 3*2 + 1*3, 1*2 + 2*3] = [6, 10, 8]
      final b = Vector<double>.fromList([6.0, 10.0, 8.0]);

      final x = solveIterative(a, b, method: IterativeMethod.conjugateGradient);
      check(x[0]).isCloseTo(1.0, 1e-6);
      check(x[1]).isCloseTo(2.0, 1e-6);
      check(x[2]).isCloseTo(3.0, 1e-6);

      // Test with CSR sparse representation
      final csr = CooMatrix.fromDense(a).toCsr();
      final xSparse = solveIterative(
        csr,
        b,
        method: IterativeMethod.conjugateGradient,
      );
      check(xSparse[0]).isCloseTo(1.0, 1e-6);
      check(xSparse[1]).isCloseTo(2.0, 1e-6);
      check(xSparse[2]).isCloseTo(3.0, 1e-6);
    });

    test('fast return when initial residual is zero', () {
      final square2 = Matrix<double>.identity(2);
      final xExact = Vector<double>.fromList([1.0, 2.0]);
      final bExact = square2.apply(xExact);
      final xSolved = solveIterative(
        square2,
        bExact,
        x0: xExact,
        method: IterativeMethod.conjugateGradient,
      );
      check(xSolved.toList()).deepEquals(xExact.toList());
    });
  });

  group('GMRES', () {
    test('non-symmetric system', () {
      // Non-symmetric 3x3 matrix:
      // [2, 1, 0]
      // [0, 3, 2]
      // [1, 0, 4]
      final a = Matrix<double>.fromRows([
        [2.0, 1.0, 0.0],
        [0.0, 3.0, 2.0],
        [1.0, 0.0, 4.0],
      ]);
      // True solution x = [1, 2, 3]
      // b = [2*1 + 1*2, 3*2 + 2*3, 1*1 + 4*3] = [4, 12, 13]
      final b = Vector<double>.fromList([4.0, 12.0, 13.0]);

      final x = solveIterative(a, b);
      check(x[0]).isCloseTo(1.0, 1e-6);
      check(x[1]).isCloseTo(2.0, 1e-6);
      check(x[2]).isCloseTo(3.0, 1e-6);
    });

    test('non-symmetric system with negative entries', () {
      final a = Matrix<double>.fromRows([
        [-2.0, 1.0, 0.0],
        [1.0, -3.0, 2.0],
        [0.0, 1.0, -4.0],
      ]);
      // True solution x = [1, 2, 3]
      // b = [-2*1 + 1*2 = 0, 1*1 - 3*2 + 2*3 = 1, 1*2 - 4*3 = -10]
      final b = Vector<double>.fromList([0.0, 1.0, -10.0]);

      final x = solveIterative(a, b);
      check(x[0]).isCloseTo(1.0, 1e-5);
      check(x[1]).isCloseTo(2.0, 1e-5);
      check(x[2]).isCloseTo(3.0, 1e-5);
    });

    test('fast return when initial residual is zero', () {
      final square2 = Matrix<double>.identity(2);
      final xExact = Vector<double>.fromList([1.0, 2.0]);
      final bExact = square2.apply(xExact);
      final xSolved = solveIterative(
        square2,
        bExact,
        x0: xExact,
        method: IterativeMethod.gmres,
      );
      check(xSolved.toList()).deepEquals(xExact.toList());
    });

    test('small restart parameter', () {
      final a = Matrix<double>.fromRows([
        [4.0, 1.0],
        [1.0, 3.0],
      ]);
      final b = Vector<double>.fromList([5.0, 4.0]);
      final xRestart = solveIterative(
        a,
        b,
        restart: 1,
        method: IterativeMethod.gmres,
      );
      check(xRestart[0]).isCloseTo(1.0, 1e-5);
      check(xRestart[1]).isCloseTo(1.0, 1e-5);
    });
  });

  group('Iterative solver error validation', () {
    test('dimension mismatches and non-square operators', () {
      final nonSquare = Matrix<double>.filled(2, 3, 1.0);
      final b2 = Vector<double>.fromList([1.0, 2.0]);
      final b3 = Vector<double>.fromList([1.0, 2.0, 3.0]);

      // Conjugate gradient errors
      check(
        () => solveIterative(
          nonSquare,
          b2,
          method: IterativeMethod.conjugateGradient,
        ),
      ).throws<ArgumentError>();
      final square2 = Matrix<double>.identity(2);
      check(
        () => solveIterative(
          square2,
          b3,
          method: IterativeMethod.conjugateGradient,
        ),
      ).throws<ArgumentError>();

      // GMRES errors
      check(() => solveIterative(nonSquare, b2, method: IterativeMethod.gmres))
          .throws<ArgumentError>();
      check(() => solveIterative(square2, b3, method: IterativeMethod.gmres))
          .throws<ArgumentError>();
      check(
        () => solveIterative(
          square2,
          b2,
          x0: b3,
          method: IterativeMethod.conjugateGradient,
        ),
      ).throws<ArgumentError>();
      check(
        () =>
            solveIterative(square2, b2, x0: b3, method: IterativeMethod.gmres),
      ).throws<ArgumentError>();
      check(
        () => solveIterative(
          square2,
          b2,
          restart: 0,
          method: IterativeMethod.gmres,
        ),
      ).throws<ArgumentError>();

      // Non-real type rejected
      final complexMat = Matrix<Complex>.fromRows([
        [const Complex(1, 0), const Complex(0, 0)],
        [const Complex(0, 0), const Complex(1, 0)],
      ], type: DataType.complex);
      final complexVec = Vector<Complex>.fromList([
        const Complex(1, 0),
        const Complex(2, 0),
      ], type: DataType.complex);
      check(() => solveIterative(complexMat, complexVec))
          .throws<ArgumentError>();
    });

    test(
      'CG and GMRES throw StateError when non-converged after maxIterations',
      () {
        final a = Matrix<double>.fromRows([
          [4.0, 1.0],
          [1.0, 3.0],
        ]);
        final b = Vector<double>.fromList([1.0, 2.0]);
        check(
          () => solveIterative(
            a,
            b,
            method: IterativeMethod.conjugateGradient,
            maxIterations: 0,
          ),
        ).throws<StateError>();
        check(
          () => solveIterative(
            a,
            b,
            method: IterativeMethod.gmres,
            maxIterations: 0,
          ),
        ).throws<StateError>();
      },
    );

    test('GMRES handles early breakdown without RangeError', () {
      // Matrix where vector is an eigenvector:
      // A = [2, 1; 0, 3], v = [1, 1] => A*v = [3, 3] = 3*v
      // b = [3, 3], x0 = [0, 0] => initial residual is eigenvector of A
      final a = Matrix<double>.fromRows([
        [2.0, 1.0],
        [0.0, 3.0],
      ]);
      final b = Vector<double>.fromList([3.0, 3.0]);
      final x = solveIterative(a, b);
      check(x[0]).isCloseTo(1.0, 1e-6);
      check(x[1]).isCloseTo(1.0, 1e-6);

      // GMRES breakdown at k = 2 (degree-2 invariant subspace in 3x3 diagonal matrix)
      final a3 = Matrix<double>.fromRows([
        [1.0, 0.0, 0.0],
        [0.0, 2.0, 0.0],
        [0.0, 0.0, 2.0],
      ]);
      final b3 = Vector<double>.fromList([1.0, 2.0, 2.0]);
      final x3 = solveIterative(a3, b3, method: IterativeMethod.gmres);
      check(x3[0]).isCloseTo(1.0, 1e-6);
      check(x3[1]).isCloseTo(1.0, 1e-6);
      check(x3[2]).isCloseTo(1.0, 1e-6);
    });

    test('CG and GMRES throw StateError on NaN residual', () {
      final nanA = Matrix<double>.fromRows([
        [double.nan, 0.0],
        [0.0, 1.0],
      ]);
      final b = Vector<double>.fromList([1.0, 1.0]);
      check(
        () => solveIterative(
          nanA,
          b,
          method: IterativeMethod.conjugateGradient,
          maxIterations: 2,
        ),
      ).throws<StateError>();
      check(
        () => solveIterative(
          nanA,
          b,
          method: IterativeMethod.gmres,
          maxIterations: 2,
        ),
      ).throws<StateError>();

      // Parameter validation
      final eye = Matrix<double>.identity(2);
      check(() => solveIterative(eye, b, tolerance: -1.0))
          .throws<ArgumentError>();
      check(() => solveIterative(eye, b, tolerance: double.nan))
          .throws<ArgumentError>();
      check(() => solveIterative(eye, b, maxIterations: -1))
          .throws<ArgumentError>();
      check(() => solveIterative(eye, b, restart: 0)).throws<ArgumentError>();
      check(() => solveIterative(eye, b, restart: -5)).throws<ArgumentError>();
    });

    test('CG and GMRES are scale-invariant on tiny and huge systems and handle 0x0', () {
      final emptyA = Matrix<double>.filled(0, 0, 0.0);
      final emptyB = Vector<double>.filled(0, 0.0);
      check(
        solveIterative(
          emptyA,
          emptyB,
          method: IterativeMethod.conjugateGradient,
        ).length,
      ).equals(0);
      check(
        solveIterative(emptyA, emptyB, method: IterativeMethod.gmres).length,
      ).equals(0);

      final tinyA = Matrix<double>.fromRows([
        [4e-18, 1e-18],
        [1e-18, 3e-18],
      ]);
      final tinyB = Vector<double>.fromList([5e-18, 4e-18]);
      final tinyCg = solveIterative(
        tinyA,
        tinyB,
        method: IterativeMethod.conjugateGradient,
      );
      check(tinyCg[0]).isCloseTo(1.0, 1e-8);
      check(tinyCg[1]).isCloseTo(1.0, 1e-8);
      final tinyGmres = solveIterative(
        tinyA,
        tinyB,
        method: IterativeMethod.gmres,
      );
      check(tinyGmres[0]).isCloseTo(1.0, 1e-8);
      check(tinyGmres[1]).isCloseTo(1.0, 1e-8);

      final hugeCgA = Matrix<double>.fromRows([
        [4e80, 1e80],
        [1e80, 3e80],
      ]);
      final hugeCgB = Vector<double>.fromList([5e80, 4e80]);
      final hugeCg = solveIterative(
        hugeCgA,
        hugeCgB,
        method: IterativeMethod.conjugateGradient,
      );
      check(hugeCg[0]).isCloseTo(1.0, 1e-8);
      check(hugeCg[1]).isCloseTo(1.0, 1e-8);

      final hugeGmresA = Matrix<double>.fromRows([
        [4e150, 1e150],
        [1e150, 3e150],
      ]);
      final hugeGmresB = Vector<double>.fromList([5e150, 4e150]);
      final hugeGmres = solveIterative(
        hugeGmresA,
        hugeGmresB,
        method: IterativeMethod.gmres,
      );
      check(hugeGmres[0]).isCloseTo(1.0, 1e-8);
      check(hugeGmres[1]).isCloseTo(1.0, 1e-8);
    });

    test(
      'CG and GMRES throw StateError on overflow to non-finite residual',
      () {
        final a = Matrix<double>.fromRows([
          [1e308, 0.0],
          [0.0, 1e308],
        ]);
        final b = Vector<double>.fromList([1.0, 1.0]);
        check(
          () => solveIterative(
            a,
            b,
            method: IterativeMethod.conjugateGradient,
            x0: Vector<double>.fromList([1.0, 1.0]),
          ),
        ).throws<StateError>();
        final aGmresOverflow = Matrix<double>.fromRows([
          [1.5e308, 1.5e308],
          [1.5e308, 0.0],
        ]);
        check(
          () => solveIterative(
            aGmresOverflow,
            b,
            method: IterativeMethod.gmres,
            x0: Vector<double>.fromList([0.0, 0.0]),
          ),
        ).throws<StateError>();

        final aCgOverflow = Matrix<double>.fromRows([
          [1.0, 0.0, 0.0],
          [1.5e308, 1.0, 0.0],
          [1.5e308, 0.0, 1.0],
        ]);
        final b3 = Vector<double>.fromList([1.0, 0.0, 0.0]);
        check(
          () => solveIterative(
            aCgOverflow,
            b3,
            method: IterativeMethod.conjugateGradient,
            x0: Vector<double>.fromList([0.0, 0.0, 0.0]),
          ),
        ).throws<StateError>();
      },
    );
  });

  group('Preconditioned CG & GMRES', () {
    CsrMatrix<double> poisson2d(int grid) {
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
      return CsrMatrix<double>.fromEntries(n, n, entries);
    }

    test(
      'IC(0) and SSOR preconditioners accelerate CG on 2D Poisson system',
      () {
        final a = poisson2d(16); // n = 256
        final b = Vector<double>.filled(256, 1.0);
        final ic = IncompleteCholeskyPreconditioner(a);

        // Unpreconditioned CG cannot reach 1e-10 in 25 steps on 16x16 grid;
        // IC(0)-preconditioned CG converges cleanly.
        check(
          () => solveIterative(
            a,
            b,
            method: IterativeMethod.conjugateGradient,
            maxIterations: 25,
            tolerance: 1e-10,
          ),
        ).throws<StateError>();

        final xIc = solveIterative(
          a,
          b,
          method: IterativeMethod.conjugateGradient,
          preconditioner: ic,
          maxIterations: 25,
          tolerance: 1e-10,
        );
        check((b - a.apply(xIc)).norm() / b.norm()).isLessThan(1e-9);

        final ssor = SsorPreconditioner(a, omega: 1.4);
        final xSsor = solveIterative(
          a,
          b,
          method: IterativeMethod.conjugateGradient,
          preconditioner: ssor,
          maxIterations: 60,
          tolerance: 1e-10,
        );
        check((b - a.apply(xSsor)).norm() / b.norm()).isLessThan(1e-9);
      },
    );

    test(
      'ILU(0) preconditioner accelerates GMRES on nonsymmetric operator',
      () {
        const n = 64;
        final a = CsrMatrix<double>.fromEntries(n, n, [
          for (var i = 0; i < n; i++) ...[
            (i, i, 5.0),
            if (i + 1 < n) (i, i + 1, -2.5),
            if (i > 0) (i, i - 1, 0.5),
            if (i + 8 < n) (i, i + 8, -1.0),
          ],
        ]);
        final b = Vector<double>.generate(n, (i) => (i % 5 + 1).toDouble());
        final ilu = IncompleteLuPreconditioner(a);
        final x = solveIterative(
          a,
          b,
          method: IterativeMethod.gmres,
          preconditioner: ilu,
          restart: 15,
          maxIterations: 30,
          tolerance: 1e-10,
        );
        check((b - a.apply(x)).norm() / b.norm()).isLessThan(1e-9);
      },
    );
  });

  group('BiCGSTAB', () {
    test(
      'solves nonsymmetric systems with ILU(0) and Jacobi preconditioning',
      () {
        const n = 64;
        final a = CsrMatrix<double>.fromEntries(n, n, [
          for (var i = 0; i < n; i++) ...[
            (i, i, 5.0),
            if (i + 1 < n) (i, i + 1, -2.0),
            if (i > 0) (i, i - 1, 1.0),
            if (i + 8 < n) (i, i + 8, -0.5),
          ],
        ]);
        final xTrue = Vector<double>.generate(n, (i) => 1.0 + i * 0.1);
        final b = a.apply(xTrue);

        final xPlain = solveIterative(
          a,
          b,
          method: IterativeMethod.biCgStab,
          tolerance: 1e-10,
        );
        check((xPlain - xTrue).norm()).isLessThan(1e-8);

        final xIlu = solveIterative(
          a,
          b,
          method: IterativeMethod.biCgStab,
          preconditioner: IncompleteLuPreconditioner(a),
          maxIterations: 30,
          tolerance: 1e-10,
        );
        check((xIlu - xTrue).norm()).isLessThan(1e-8);
      },
    );

    test('fast returns when residual is already zero and throws on non-convergence', () {
      final id = Matrix<double>.identity(3);
      final xExact = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(
        solveIterative(
          id,
          xExact,
          method: IterativeMethod.biCgStab,
          x0: xExact,
        ).toList(),
      ).deepEquals(xExact.toList());

      final singular = Matrix<double>.fromRows([
        [1.0, 1.0],
        [1.0, 1.0],
      ]);
      check(
        () => solveIterative(
          singular,
          Vector<double>.fromList([1.0, 2.0]),
          method: IterativeMethod.biCgStab,
          maxIterations: 5,
        ),
      ).throws<StateError>();
    });
  });

  group('MINRES', () {
    test('solves symmetric indefinite systems without and with Jacobi preconditioner', () {
      final a = Matrix<double>.fromRows([
        [2.0, 1.0, 0.0, 0.5],
        [1.0, -3.0, 1.0, 0.0],
        [0.0, 1.0, 4.0, -1.0],
        [0.5, 0.0, -1.0, -2.0],
      ]);
      final xTrue = Vector<double>.fromList([1.0, -2.0, 3.0, 0.5]);
      final b = a.apply(xTrue);

      final xPlain = solveIterative(
        a,
        b,
        method: IterativeMethod.minres,
        tolerance: 1e-10,
      );
      check((xPlain - xTrue).norm()).isLessThan(1e-8);

      // SPD Jacobi preconditioner (abs diagonal):
      final absJacobi = JacobiPreconditioner<double>.fromDiagonal(
        Vector<double>.fromList([2.0, 3.0, 4.0, 2.0]),
      );
      final xPre = solveIterative(
        a,
        b,
        method: IterativeMethod.minres,
        preconditioner: absJacobi,
        tolerance: 1e-10,
      );
      check((xPre - xTrue).norm()).isLessThan(1e-8);
    });

    test('rejects non-SPD preconditioner and throws on non-convergence', () {
      final a = Matrix<double>.fromRows([
        [2.0, 1.0],
        [1.0, -3.0],
      ]);
      final badPre = JacobiPreconditioner<double>.fromDiagonal(
        Vector<double>.fromList([2.0, -3.0]),
      );
      check(
        () => solveIterative(
          a,
          Vector<double>.fromList([1.0, 2.0]),
          method: IterativeMethod.minres,
          preconditioner: badPre,
        ),
      ).throws<StateError>();
    });
  });

  group('LSQR', () {
    test(
      'solves overdetermined and underdetermined rectangular least squares',
      () {
        // Overdetermined 4 x 2 system matching dense least-squares solveVector.
        final aOver = Matrix<double>.fromRows([
          [1.0, 1.0],
          [1.0, 2.0],
          [1.0, 3.0],
          [1.0, 4.0],
        ]);
        final bOver = Vector<double>.fromList([6.0, 5.0, 7.0, 10.0]);
        final expected = aOver.solveVector(bOver);
        final xLsqr = solveIterative(
          aOver,
          bOver,
          method: IterativeMethod.lsqr,
          tolerance: 1e-12,
        );
        for (var i = 0; i < 2; i++) {
          check(xLsqr[i]).isCloseTo(expected[i], 1e-8);
        }

        // Underdetermined 1 x 3 system: minimum-norm solution to [1, 2, 2] . x = 9 is [1, 2, 2].
        final aUnder = Matrix<double>.fromRows([
          [1.0, 2.0, 2.0],
        ]);
        final bUnder = Vector<double>.fromList([9.0]);
        final xMinNorm = solveIterative(
          aUnder,
          bUnder,
          method: IterativeMethod.lsqr,
          tolerance: 1e-12,
        );
        check(xMinNorm[0]).isCloseTo(1.0, 1e-9);
        check(xMinNorm[1]).isCloseTo(2.0, 1e-9);
        check(xMinNorm[2]).isCloseTo(2.0, 1e-9);
      },
    );

    test('supports Tikhonov damping and validates parameters', () {
      // Collinear matrix: regularized via damping.
      final a = Matrix<double>.fromRows([
        [1.0, 1.0],
        [2.0, 2.0],
        [3.0, 3.0],
      ]);
      final b = Vector<double>.fromList([2.0, 4.0, 6.0]);
      final xDamped = solveIterative(
        a,
        b,
        method: IterativeMethod.lsqr,
        damping: 0.5,
        tolerance: 1e-12,
      );
      // Normal equations: (A^T A + d^2 I) x = A^T b
      final grad = a.applyTranspose(b - a.apply(xDamped)) - xDamped.scale(0.25);
      check(grad.norm()).isLessThan(1e-8);

      check(
        () => solveIterative(a, b, method: IterativeMethod.lsqr, damping: -1.0),
      ).throws<ArgumentError>();
      check(
        () => solveIterative(
          a,
          b,
          method: IterativeMethod.lsqr,
          damping: double.nan,
        ),
      ).throws<ArgumentError>();

      // Right-preconditioned LSQR on full-rank overdetermined system.
      final aOver = Matrix<double>.fromRows([
        [4.0, 1.0],
        [1.0, 9.0],
        [0.0, 2.0],
      ]);
      final bOver = Vector<double>.fromList([6.0, 20.0, 4.0]);
      final preLsqr = JacobiPreconditioner<double>.fromDiagonal(
        Vector<double>.fromList([4.0, 9.0]),
      );
      final xPre = solveIterative(
        aOver,
        bOver,
        method: IterativeMethod.lsqr,
        preconditioner: preLsqr,
        tolerance: 1e-12,
      );
      final expectedPre = aOver.solveVector(bOver);
      check(xPre[0]).isCloseTo(expectedPre[0], 1e-8);
      check(xPre[1]).isCloseTo(expectedPre[1], 1e-8);

      // Edge cases: empty rows, orthogonal b (alpha == 0), zero residual, and non-convergence.
      final emptyMat = Matrix<double>.filled(0, 2, 0.0);
      check(
        solveIterative(
          emptyMat,
          Vector<double>.filled(0, 0.0),
          method: IterativeMethod.lsqr,
        ).toList(),
      ).deepEquals([0.0, 0.0]);
      final rank1 = Matrix<double>.fromRows([
        [1.0, 0.0],
        [0.0, 0.0],
      ]);
      check(
        solveIterative(
          rank1,
          Vector<double>.fromList([0.0, 1.0]),
          method: IterativeMethod.lsqr,
        ).toList(),
      ).deepEquals([0.0, 0.0]);
      check(
        solveIterative(
          Matrix<double>.identity(2),
          Vector<double>.fromList([0.0, 0.0]),
          method: IterativeMethod.minres,
        ).toList(),
      ).deepEquals([0.0, 0.0]);

      final illRect = Matrix<double>.fromRows([
        [100.0, 1.0, 0.5],
        [0.0, 10.0, 2.0],
        [1.0, 0.0, 0.01],
        [0.5, 2.0, 3.0],
      ]);
      check(
        () => solveIterative(
          illRect,
          Vector<double>.fromList([1.0, 2.0, 3.0, 4.0]),
          method: IterativeMethod.lsqr,
          maxIterations: 1,
          tolerance: 1e-14,
        ),
      ).throws<StateError>();
      check(
        () => solveIterative(
          illRect,
          Vector<double>.fromList([1.0, 2.0, 3.0, 4.0]),
          method: IterativeMethod.lsqr,
          damping: 0.1,
          maxIterations: 1,
          tolerance: 1e-14,
        ),
      ).throws<StateError>();
    });

    test('throws StateError on non-finite residual norms across solvers', () {
      final nanOp = Matrix<double>.fromRows([
        [1.0, double.nan],
        [0.0, 1.0],
      ]);
      final rhs = Vector<double>.fromList([1.0, 1.0]);
      for (final method in [
        IterativeMethod.biCgStab,
        IterativeMethod.minres,
        IterativeMethod.lsqr,
      ]) {
        check(() => solveIterative(nanOp, rhs, method: method))
            .throws<StateError>();
      }
    });
  });
}
