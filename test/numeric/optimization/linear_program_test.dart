import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('solveLinearProgram', () {
    test('solves standard inequality-constrained production LP', () {
      // Maximize 3*x0 + 2*x1  <=> Minimize -3*x0 - 2*x1
      // s.t. x0 + x1 <= 4, 2*x0 + x1 <= 5, x0, x1 >= 0
      // Solution: x = (1, 3), min c^T x = -9.
      final res = solveLinearProgram(
        objective: Vector<double>.fromList([-3.0, -2.0]),
        inequalityMatrix: Matrix<double>.fromRows([
          [1.0, 1.0],
          [2.0, 1.0],
        ]),
        inequalityBounds: Vector<double>.fromList([4.0, 5.0]),
      );
      check(res.isOptimal).isTrue;
      check(res.status).equals(LinearProgramStatus.optimal);
      check(res.point![0]).isCloseTo(1.0, 1e-9);
      check(res.point![1]).isCloseTo(3.0, 1e-9);
      check(res.value!).isCloseTo(-9.0, 1e-9);
    });

    test('solves mixed equality, negative RHS, free, upper-only, two-sided, and fixed bounds', () {
      // Minimize 2*x0 + x1 - 3*x2 + 4*x3
      // s.t. x0 + x1 >= 3  (-x0 - x1 <= -3)
      //      x1 + x2 == 4
      // bounds: x0 in [-infinity, 5] (upper only), x1 in [1, 3] (two-sided),
      //         x2 free (-inf, +inf), x3 = 2 (fixed).
      // Since x2 is free, x2 = 4 - x1; minimize 2*x0 + x1 - 3*(4 - x1) + 8 = 2*x0 + 4*x1 - 4.
      // Best with x0 + x1 >= 3, x0 <= 5, x1 >= 1: x1 = 1, x0 = 2 => x = [2, 1, 3, 2], obj = 4+1-9+8 = 4.
      final res = solveLinearProgram(
        objective: Vector<double>.fromList([2.0, 1.0, -3.0, 4.0]),
        inequalityMatrix: Matrix<double>.fromRows([
          [-1.0, -1.0, 0.0, 0.0],
        ]),
        inequalityBounds: Vector<double>.fromList([-3.0]),
        equalityMatrix: Matrix<double>.fromRows([
          [0.0, 1.0, 1.0, 0.0],
        ]),
        equalityValues: Vector<double>.fromList([4.0]),
        bounds: const [
          BoxBound(upper: 5.0),
          BoxBound(lower: 1.0, upper: 3.0),
          BoxBound(),
          BoxBound(lower: 2.0, upper: 2.0),
        ],
      );
      check(res.isOptimal).isTrue;
      check(res.point![0]).isCloseTo(2.0, 1e-9);
      check(res.point![1]).isCloseTo(1.0, 1e-9);
      check(res.point![2]).isCloseTo(3.0, 1e-9);
      check(res.point![3]).isCloseTo(2.0, 1e-9);
      check(res.value!).isCloseTo(4.0, 1e-9);
    });

    test(
      'terminates cleanly on Beale cycling problem via Bland anti-cycling rule',
      () {
        // Beale (1955) classic simplex cycling example:
        // Minimize -0.75*x0 + 20*x1 - 0.5*x2 + 6*x3
        // s.t.  0.25*x0 - 8*x1 - x2 + 9*x3 <= 0
        //       0.5*x0  - 12*x1 - 0.5*x2 + 3*x3 <= 0
        //       x2 <= 1, x >= 0
        // Optimal solution is (1, 0, 1, 0) with objective -1.25.
        final res = solveLinearProgram(
          objective: Vector<double>.fromList([-0.75, 20.0, -0.5, 6.0]),
          inequalityMatrix: Matrix<double>.fromRows([
            [0.25, -8.0, -1.0, 9.0],
            [0.5, -12.0, -0.5, 3.0],
            [0.0, 0.0, 1.0, 0.0],
          ]),
          inequalityBounds: Vector<double>.fromList([0.0, 0.0, 1.0]),
        );
        check(res.isOptimal).isTrue;
        check(res.value!).isCloseTo(-1.25, 1e-9);
        check(res.point![0]).isCloseTo(1.0, 1e-9);
        check(res.point![2]).isCloseTo(1.0, 1e-9);
      },
    );

    test(
      'solves 4D Klee-Minty cube and drops redundant equality rows cleanly',
      () {
        // 4D Klee-Minty LP: maximize sum_{j=0..3} 2^(3-j) x_j
        // s.t. x_0 <= 5, 4*x_0 + x_1 <= 25, 8*x_0 + 4*x_1 + x_2 <= 125,
        //      16*x_0 + 8*x_1 + 4*x_2 + x_3 <= 625 => min -(8x0+4x1+2x2+x3) = -625 at (0,0,0,625)
        final resKm = solveLinearProgram(
          objective: Vector<double>.fromList([-8.0, -4.0, -2.0, -1.0]),
          inequalityMatrix: Matrix<double>.fromRows([
            [1.0, 0.0, 0.0, 0.0],
            [4.0, 1.0, 0.0, 0.0],
            [8.0, 4.0, 1.0, 0.0],
            [16.0, 8.0, 4.0, 1.0],
          ]),
          inequalityBounds: Vector<double>.fromList([5.0, 25.0, 125.0, 625.0]),
        );
        check(resKm.isOptimal).isTrue;
        check(resKm.value!).isCloseTo(-625.0, 1e-7);
        check(resKm.point![3]).isCloseTo(625.0, 1e-7);

        // Duplicate linearly dependent equality row x0 + x1 == 2:
        final redundant = solveLinearProgram(
          objective: Vector<double>.fromList([1.0, 3.0]),
          equalityMatrix: Matrix<double>.fromRows([
            [1.0, 1.0],
            [2.0, 2.0],
          ]),
          equalityValues: Vector<double>.fromList([2.0, 4.0]),
        );
        check(redundant.isOptimal).isTrue;
        check(redundant.point![0]).isCloseTo(2.0, 1e-9);
        check(redundant.point![1]).isCloseTo(0.0, 1e-9);
      },
    );

    test('handles box-only problems, infeasible, unbounded, iterationLimit, and value semantics', () {
      // Box-only feasible & optimal:
      final boxOpt = solveLinearProgram(
        objective: Vector<double>.fromList([2.0, -3.0, 1.0, 0.0]),
        bounds: const [
          BoxBound(lower: 1.0, upper: 4.0),
          BoxBound(lower: 0.0, upper: 5.0),
          BoxBound(lower: 2.0, upper: 2.0),
          BoxBound(),
        ],
      );
      check(boxOpt.isOptimal).isTrue;
      check(boxOpt.point!.toList()).deepEquals([1.0, 5.0, 2.0, 0.0]);
      check(boxOpt.value!).isCloseTo(2.0 - 15.0 + 2.0, 1e-9);

      // Unbounded (constraint-free and constrained):
      check(
        solveLinearProgram(objective: Vector<double>.fromList([-1.0])).status,
      ).equals(LinearProgramStatus.unbounded);
      check(
        solveLinearProgram(
          objective: Vector<double>.fromList([1.0]),
          bounds: const [BoxBound(upper: 3.0)],
        ).status,
      ).equals(LinearProgramStatus.unbounded);
      check(
        solveLinearProgram(
          objective: Vector<double>.fromList([1.0]),
          bounds: const [BoxBound()],
        ).status,
      ).equals(LinearProgramStatus.unbounded);
      check(
        solveLinearProgram(
          objective: Vector<double>.fromList([-1.0, -1.0]),
          inequalityMatrix: Matrix<double>.fromRows([
            [-1.0, 1.0],
          ]),
          inequalityBounds: Vector<double>.fromList([1.0]),
        ).status,
      ).equals(LinearProgramStatus.unbounded);

      // Infeasible: inconsistent bounds and inconsistent constraints:
      check(
        solveLinearProgram(
          objective: Vector<double>.fromList([1.0]),
          bounds: const [BoxBound(lower: 5.0, upper: 2.0)],
        ).status,
      ).equals(LinearProgramStatus.infeasible);
      check(
        solveLinearProgram(
          objective: Vector<double>.fromList([1.0, 1.0]),
          inequalityMatrix: Matrix<double>.fromRows([
            [1.0, 1.0],
            [-1.0, -1.0],
          ]),
          inequalityBounds: Vector<double>.fromList([1.0, -2.0]),
        ).status,
      ).equals(LinearProgramStatus.infeasible);

      // Iteration limit:
      final lim = solveLinearProgram(
        objective: Vector<double>.fromList([-8.0, -4.0, -2.0, -1.0]),
        inequalityMatrix: Matrix<double>.fromRows([
          [1.0, 0.0, 0.0, 0.0],
          [4.0, 1.0, 0.0, 0.0],
          [8.0, 4.0, 1.0, 0.0],
          [16.0, 8.0, 4.0, 1.0],
        ]),
        inequalityBounds: Vector<double>.fromList([5.0, 25.0, 125.0, 625.0]),
        maxIterations: 1,
      );
      check(lim.status).equals(LinearProgramStatus.iterationLimit);
      check(lim.isOptimal).isFalse;

      // Phase I iteration limit hit before Phase I finishes:
      final limPhase1 = solveLinearProgram(
        objective: Vector<double>.fromList([1.0, 1.0]),
        equalityMatrix: Matrix<double>.fromRows([
          [1.0, 2.0],
          [3.0, 1.0],
        ]),
        equalityValues: Vector<double>.fromList([4.0, 5.0]),
        maxIterations: 1,
      );
      check(limPhase1.status).equals(LinearProgramStatus.iterationLimit);

      // All-zero equality row drops all constraint rows cleanly -> zero-basic optimal:
      final zeroRow = solveLinearProgram(
        objective: Vector<double>.fromList([0.0, 2.0, -3.0, 4.0]),
        equalityMatrix: Matrix<double>.fromRows([
          [0.0, 0.0, 0.0, 0.0],
        ]),
        equalityValues: Vector<double>.fromList([0.0]),
        bounds: const [
          BoxBound(),
          BoxBound(lower: 1.0),
          BoxBound(upper: 5.0),
          BoxBound(lower: 2.0, upper: 2.0),
        ],
      );
      check(zeroRow.isOptimal).isTrue;
      check(zeroRow.point!.toList()).deepEquals([0.0, 1.0, 5.0, 2.0]);

      // Box-only optimal with fixed / upper-only / zero-cost free variable:
      final boxOnlyOpt = solveLinearProgram(
        objective: Vector<double>.fromList([0.0, 2.0, -3.0, 4.0]),
        bounds: const [
          BoxBound(),
          BoxBound(lower: 1.0),
          BoxBound(upper: 5.0),
          BoxBound(lower: 2.0, upper: 2.0),
        ],
      );
      check(boxOnlyOpt.isOptimal).isTrue;
      check(boxOnlyOpt.point!.toList()).deepEquals([0.0, 1.0, 5.0, 2.0]);

      final same = LinearProgramResult(
        status: boxOpt.status,
        iterations: boxOpt.iterations,
        point: boxOpt.point!.copy(),
        value: boxOpt.value,
      );
      check(boxOpt).equals(same);
      check(boxOpt.hashCode).equals(same.hashCode);
      check(boxOpt.toString()).contains('optimal');
    });

    test('validates arguments', () {
      final c = Vector<double>.fromList([1.0, 2.0]);
      check(() => solveLinearProgram(objective: Vector<double>.filled(0, 0.0)))
          .throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: Vector<double>.fromList([double.nan]),
        ),
      ).throws<ArgumentError>();
      check(() => solveLinearProgram(objective: c, tolerance: 0.0))
          .throws<ArgumentError>();
      check(() => solveLinearProgram(objective: c, maxIterations: 0))
          .throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          inequalityMatrix: Matrix<double>.identity(2),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          equalityMatrix: Matrix<double>.identity(2),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          inequalityMatrix: Matrix<double>.identity(3),
          inequalityBounds: Vector<double>.filled(3, 1.0),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          inequalityMatrix: Matrix<double>.identity(2),
          inequalityBounds: Vector<double>.filled(3, 1.0),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          equalityMatrix: Matrix<double>.identity(3),
          equalityValues: Vector<double>.filled(3, 1.0),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          equalityMatrix: Matrix<double>.identity(2),
          equalityValues: Vector<double>.filled(3, 1.0),
        ),
      ).throws<ArgumentError>();
      check(() => solveLinearProgram(objective: c, bounds: const [BoxBound()]))
          .throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          bounds: const [
            BoxBound(lower: double.nan),
            BoxBound(),
          ],
        ),
      ).throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          bounds: const [
            BoxBound(upper: double.negativeInfinity),
            BoxBound(),
          ],
        ),
      ).throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          inequalityMatrix: Matrix<double>.fromRows([
            [double.nan, 1.0],
          ]),
          inequalityBounds: Vector<double>.fromList([1.0]),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveLinearProgram(
          objective: c,
          inequalityMatrix: Matrix<double>.fromRows([
            [1.0, 1.0],
          ]),
          inequalityBounds: Vector<double>.fromList([double.infinity]),
        ),
      ).throws<ArgumentError>();
    });
  });
}
