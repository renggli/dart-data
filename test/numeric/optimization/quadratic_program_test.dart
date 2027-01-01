import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('solveQuadraticProgram', () {
    test('solves unconstrained strictly convex QP', () {
      final q = Matrix<double>.fromRows([
        [4.0, 1.0],
        [1.0, 2.0],
      ]);
      final c = Vector<double>.fromList([-5.0, -3.0], type: DataType.float64);
      final res = solveQuadraticProgram(hessian: q, linear: c);
      check(res.isOptimal).isTrue;
      // Q * x = -c => 4x + y = 5, x + 2y = 3 => x = 1, y = 1.
      check(res.point![0]).isCloseTo(1.0, 1e-10);
      check(res.point![1]).isCloseTo(1.0, 1e-10);
      check(res.value!).isCloseTo(-4.0, 1e-10);
    });

    test('solves inequality and box-constrained QP', () {
      // Minimize (x - 2)^2 + (y - 2)^2 = 0.5 * (2x^2 + 2y^2) - 4x - 4y + 8
      // subject to x + y <= 2, x >= 0, y >= 0 => optimal at (1, 1).
      final q = Matrix<double>.fromRows([
        [2.0, 0.0],
        [0.0, 2.0],
      ]);
      final c = Vector<double>.fromList([-4.0, -4.0], type: DataType.float64);
      final res = solveQuadraticProgram(
        hessian: q,
        linear: c,
        inequalityMatrix: Matrix<double>.fromRows([
          [1.0, 1.0],
        ]),
        inequalityBounds: Vector<double>.fromList([
          2.0,
        ], type: DataType.float64),
        bounds: const [BoxBound(lower: 0.0), BoxBound(lower: 0.0)],
      );
      check(res.isOptimal).isTrue;
      check(res.point![0]).isCloseTo(1.0, 1e-9);
      check(res.point![1]).isCloseTo(1.0, 1e-9);
      check(res.value!).isCloseTo(-6.0, 1e-9);
    });

    test(
      'solves minimum-variance portfolio QP with equality and nonnegativity',
      () {
        // Minimize 0.5 * w^T * Sigma * w subject to sum(w) = 1, w >= 0.
        final sigma = Matrix<double>.fromRows([
          [0.04, 0.01, 0.00],
          [0.01, 0.09, 0.02],
          [0.00, 0.02, 0.16],
        ]);
        final res = solveQuadraticProgram(
          hessian: sigma,
          linear: Vector<double>.filled(3, 0.0, type: DataType.float64),
          equalityMatrix: Matrix<double>.fromRows([
            [1.0, 1.0, 1.0],
          ]),
          equalityValues: Vector<double>.fromList([
            1.0,
          ], type: DataType.float64),
          bounds: const [
            BoxBound(lower: 0.0),
            BoxBound(lower: 0.0),
            BoxBound(lower: 0.0),
          ],
        );
        check(res.isOptimal).isTrue;
        final w = res.point!;
        check(w[0] + w[1] + w[2]).isCloseTo(1.0, 1e-9);
        for (var i = 0; i < 3; i++) {
          check(w[i]).isGreaterOrEqual(-1e-9);
        }
        // Compare with exact analytical unconstrained equality solution
        // w* = Sigma^-1 * 1 / (1^T * Sigma^-1 * 1) (all positive here).
        final ones = Vector<double>.filled(3, 1.0, type: DataType.float64);
        final invOnes = sigma.lu.solveVector(ones);
        final denom = invOnes[0] + invOnes[1] + invOnes[2];
        for (var i = 0; i < 3; i++) {
          check(w[i]).isCloseTo(invOnes[i] / denom, 1e-8);
        }
      },
    );

    test('detects infeasible QP and validates dimensions', () {
      final q = Matrix<double>.identity(2);
      final c = Vector<double>.fromList([0.0, 0.0], type: DataType.float64);
      final infeas = solveQuadraticProgram(
        hessian: q,
        linear: c,
        inequalityMatrix: Matrix<double>.fromRows([
          [1.0, 1.0],
          [-1.0, -1.0],
        ]),
        inequalityBounds: Vector<double>.fromList([
          1.0,
          -3.0,
        ], type: DataType.float64),
      );
      check(infeas.status).equals(QuadraticProgramStatus.infeasible);
      check(infeas.point).isNull;

      check(
        () => solveQuadraticProgram(
          hessian: Matrix<double>.identity(3),
          linear: c,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('solveQuadraticProgram positive-semidefinite edge cases', () {
    test('solves unconstrained PSD QP when c lies in range(Q)', () {
      final res = solveQuadraticProgram(
        hessian: Matrix<double>.fromRows([
          [2.0, 0.0],
          [0.0, 0.0],
        ]),
        linear: Vector<double>.fromList([-4.0, 0.0]),
      );
      check(res.status).equals(QuadraticProgramStatus.optimal);
      check(res.point![0]).isCloseTo(2.0, 1e-9);
      check(res.point![1]).isCloseTo(0.0, 1e-9);
      check(res.value!).isCloseTo(-4.0, 1e-9);
    });

    test(
      'detects unbounded unconstrained PSD QP when c is outside range(Q)',
      () {
        final res = solveQuadraticProgram(
          hessian: Matrix<double>.fromRows([
            [2.0, 0.0],
            [0.0, 0.0],
          ]),
          linear: Vector<double>.fromList([-4.0, -1.0]),
        );
        check(res.status).equals(QuadraticProgramStatus.unbounded);
      },
    );

    test('solves constrained QP with upper bounds, fixed bounds, and redundant rows', () {
      // Minimize (x - 5)^2 + (y - 5)^2 with x == 2 (pinned bound), 0 <= y <= 3,
      // plus a zero equality row and redundant active inequalities at corner.
      final res = solveQuadraticProgram(
        hessian: Matrix<double>.fromRows([
          [2.0, 0.0],
          [0.0, 2.0],
        ]),
        linear: Vector<double>.fromList([-10.0, -10.0], type: DataType.float64),
        equalityMatrix: Matrix<double>.fromRows([
          [0.0, 0.0],
        ]),
        equalityValues: Vector<double>.fromList([0.0], type: DataType.float64),
        inequalityMatrix: Matrix<double>.fromRows([
          [1.0, 1.0],
          [0.0, 1.0],
        ]),
        inequalityBounds: Vector<double>.fromList([
          5.0,
          3.0,
        ], type: DataType.float64),
        bounds: const [
          BoxBound(lower: 2.0, upper: 2.0),
          BoxBound(lower: 0.0, upper: 3.0),
        ],
      );
      check(res.isOptimal).isTrue;
      check(res.point![0]).isCloseTo(2.0, 1e-8);
      check(res.point![1]).isCloseTo(3.0, 1e-8);
    });

    test('detects infeasible inverted bounds and iterationLimit', () {
      final q = Matrix<double>.identity(2);
      final c = Vector<double>.fromList([-5.0, -5.0], type: DataType.float64);

      final inverted = solveQuadraticProgram(
        hessian: q,
        linear: c,
        bounds: const [
          BoxBound(lower: 3.0, upper: 1.0),
          BoxBound(lower: 0.0, upper: 2.0),
        ],
      );
      check(inverted.status).equals(QuadraticProgramStatus.infeasible);

      final limited = solveQuadraticProgram(
        hessian: Matrix<double>.fromRows([
          [2.0, 0.0],
          [0.0, 2.0],
        ]),
        linear: Vector<double>.fromList([-4.0, -4.0], type: DataType.float64),
        inequalityMatrix: Matrix<double>.fromRows([
          [1.0, 1.0],
        ]),
        inequalityBounds: Vector<double>.fromList([
          2.0,
        ], type: DataType.float64),
        bounds: const [BoxBound(lower: 0.0), BoxBound(lower: 0.0)],
        maxIterations: 1,
      );
      check(limited.status).equals(QuadraticProgramStatus.iterationLimit);
    });

    test('detects constrained unbounded semidefinite QP', () {
      final res = solveQuadraticProgram(
        hessian: Matrix<double>.filled(2, 2, 0.0, type: DataType.float64),
        linear: Vector<double>.fromList([-1.0, -1.0], type: DataType.float64),
        bounds: const [BoxBound(lower: 0.0), BoxBound(lower: 0.0)],
      );
      check(res.status).equals(QuadraticProgramStatus.unbounded);
    });

    test('validates all invalid inputs to solveQuadraticProgram', () {
      final q2 = Matrix<double>.identity(2);
      final c2 = Vector<double>.fromList([1.0, 2.0], type: DataType.float64);
      final m12 = Matrix<double>.fromRows([
        [1.0, 1.0],
      ]);
      final v1 = Vector<double>.fromList([1.0], type: DataType.float64);
      final v2 = Vector<double>.fromList([1.0, 2.0], type: DataType.float64);

      check(
        () => solveQuadraticProgram(
          hessian: Matrix<double>.filled(0, 0, 0.0, type: DataType.float64),
          linear: Vector<double>.filled(0, 0.0, type: DataType.float64),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          hessian: q2,
          linear: Vector<double>.fromList([
            double.nan,
            0.0,
          ], type: DataType.float64),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          hessian: Matrix<double>.fromRows([
            [double.infinity, 0.0],
            [0.0, 1.0],
          ]),
          linear: c2,
        ),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          hessian: q2,
          linear: c2,
          inequalityMatrix: m12,
        ),
      ).throws<ArgumentError>();
      check(
        () =>
            solveQuadraticProgram(hessian: q2, linear: c2, equalityMatrix: m12),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          hessian: q2,
          linear: c2,
          inequalityMatrix: m12,
          inequalityBounds: v2,
        ),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          hessian: q2,
          linear: c2,
          equalityMatrix: m12,
          equalityValues: v2,
        ),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          hessian: q2,
          linear: c2,
          bounds: const [BoxBound(lower: 0.0)],
        ),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(hessian: q2, linear: c2, tolerance: 0.0),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(hessian: q2, linear: c2, maxIterations: 0),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          hessian: q2,
          linear: c2,
          inequalityMatrix: m12,
          inequalityBounds: v1,
        ),
      ).returnsNormally();
    });

    test('QuadraticProgramResult equality, hashCode, and toString', () {
      final a = QuadraticProgramResult(
        status: QuadraticProgramStatus.optimal,
        point: Vector<double>.fromList([1.0], type: DataType.float64),
        value: 2.0,
        iterations: 3,
      );
      final b = QuadraticProgramResult(
        status: QuadraticProgramStatus.optimal,
        point: Vector<double>.fromList([1.0], type: DataType.float64),
        value: 2.0,
        iterations: 3,
      );
      const c = QuadraticProgramResult(
        status: QuadraticProgramStatus.infeasible,
        iterations: 0,
      );
      check(a).equals(b);
      check(a.hashCode).equals(b.hashCode);
      check(a == c).isFalse;
      check(a.toString()).contains('optimal');
    });
  });
}
