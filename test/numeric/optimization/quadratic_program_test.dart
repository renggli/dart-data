import 'dart:math' as math;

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
      final res = solveQuadraticProgram(q: q, c: c);
      check(res.isOptimal).isTrue;
      // Q * x = -c => 4x + y = 5, x + 2y = 3 => x = 1, y = 1.
      check(res.x![0]).isCloseTo(1.0, 1e-10);
      check(res.x![1]).isCloseTo(1.0, 1e-10);
      check(res.objectiveValue!).isCloseTo(-4.0, 1e-10);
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
        q: q,
        c: c,
        aUb: Matrix<double>.fromRows([
          [1.0, 1.0],
        ]),
        bUb: Vector<double>.fromList([2.0], type: DataType.float64),
        bounds: const [BoxBound(lower: 0.0), BoxBound(lower: 0.0)],
      );
      check(res.isOptimal).isTrue;
      check(res.x![0]).isCloseTo(1.0, 1e-9);
      check(res.x![1]).isCloseTo(1.0, 1e-9);
      check(res.objectiveValue!).isCloseTo(-6.0, 1e-9);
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
          q: sigma,
          c: Vector<double>.filled(3, 0.0, type: DataType.float64),
          aEq: Matrix<double>.fromRows([
            [1.0, 1.0, 1.0],
          ]),
          bEq: Vector<double>.fromList([1.0], type: DataType.float64),
          bounds: const [
            BoxBound(lower: 0.0),
            BoxBound(lower: 0.0),
            BoxBound(lower: 0.0),
          ],
        );
        check(res.isOptimal).isTrue;
        final w = res.x!;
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
        q: q,
        c: c,
        aUb: Matrix<double>.fromRows([
          [1.0, 1.0],
          [-1.0, -1.0],
        ]),
        bUb: Vector<double>.fromList([1.0, -3.0], type: DataType.float64),
      );
      check(infeas.status).equals(QuadraticProgramStatus.infeasible);
      check(infeas.x).isNull;

      check(() => solveQuadraticProgram(q: Matrix<double>.identity(3), c: c))
          .throws<ArgumentError>();
    });
  });

  group('minimize with OptimizationMethod.differentialEvolution', () {
    test('finds global minimum of multimodal Rastrigin function', () {
      double rastrigin(Vector<double> v) {
        var sum = 10.0 * v.length;
        for (var i = 0; i < v.length; i++) {
          final x = v[i];
          sum += x * x - 10.0 * math.cos(2.0 * math.pi * x);
        }
        return sum;
      }

      final res = minimize(
        rastrigin,
        method: OptimizationMethod.differentialEvolution,
        bounds: const [
          BoxBound(lower: -5.12, upper: 5.12),
          BoxBound(lower: -5.12, upper: 5.12),
        ],
        tolerance: 1e-8,
        maxIterations: 300,
        seed: 7,
      );
      check(res.value).isCloseTo(0.0, 1e-6);
      check(res.point[0]).isCloseTo(0.0, 1e-4);
      check(res.point[1]).isCloseTo(0.0, 1e-4);
    });

    test('finds global minimum of 1D multimodal function via [a, b]', () {
      // Global min near x = -0.35 on [-4, 4] despite multiple local minima.
      double multimodal(Vector<double> v) {
        final x = v[0];
        return 0.1 * x * x + math.sin(3.0 * x) + 0.5 * math.cos(5.0 * x);
      }

      final res = minimize(
        multimodal,
        a: -4.0,
        b: 4.0,
        method: OptimizationMethod.differentialEvolution,
        seed: 13,
      );
      // Grid reference over [-4, 4].
      var refMin = double.infinity;
      for (var i = 0; i <= 2000; i++) {
        final x = -4.0 + 8.0 * i / 2000.0;
        final val = multimodal(
          Vector<double>.fromList([x], type: DataType.float64),
        );
        if (val < refMin) refMin = val;
      }
      check(res.value).isLessOrEqual(refMin + 1e-8);
      final grad =
          0.2 * res.point[0] +
          3.0 * math.cos(3.0 * res.point[0]) -
          2.5 * math.sin(5.0 * res.point[0]);
      check(grad).isCloseTo(0.0, 1e-6);
    });

    test('throws when bounds are missing or non-finite', () {
      check(
        () => minimize(
          (v) => v[0] * v[0],
          initialPoint: Vector<double>.fromList([1.0], type: DataType.float64),
          method: OptimizationMethod.differentialEvolution,
        ),
      ).throws<ArgumentError>();
      check(
        () => minimize(
          (v) => v[0] * v[0],
          bounds: const [BoxBound(lower: 0.0)],
          method: OptimizationMethod.differentialEvolution,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('solveQuadraticProgram positive-semidefinite edge cases', () {
    test('solves unconstrained PSD QP when c lies in range(Q)', () {
      final res = solveQuadraticProgram(
        q: Matrix<double>.fromRows([
          [2.0, 0.0],
          [0.0, 0.0],
        ]),
        c: Vector<double>.fromList([-4.0, 0.0]),
      );
      check(res.status).equals(QuadraticProgramStatus.optimal);
      check(res.x![0]).isCloseTo(2.0, 1e-9);
      check(res.x![1]).isCloseTo(0.0, 1e-9);
      check(res.objectiveValue!).isCloseTo(-4.0, 1e-9);
    });

    test(
      'detects unbounded unconstrained PSD QP when c is outside range(Q)',
      () {
        final res = solveQuadraticProgram(
          q: Matrix<double>.fromRows([
            [2.0, 0.0],
            [0.0, 0.0],
          ]),
          c: Vector<double>.fromList([-4.0, -1.0]),
        );
        check(res.status).equals(QuadraticProgramStatus.unbounded);
      },
    );

    test('solves constrained QP with upper bounds, fixed bounds, and redundant rows', () {
      // Minimize (x - 5)^2 + (y - 5)^2 with x == 2 (pinned bound), 0 <= y <= 3,
      // plus a zero equality row and redundant active inequalities at corner.
      final res = solveQuadraticProgram(
        q: Matrix<double>.fromRows([
          [2.0, 0.0],
          [0.0, 2.0],
        ]),
        c: Vector<double>.fromList([-10.0, -10.0], type: DataType.float64),
        aEq: Matrix<double>.fromRows([
          [0.0, 0.0],
        ]),
        bEq: Vector<double>.fromList([0.0], type: DataType.float64),
        aUb: Matrix<double>.fromRows([
          [1.0, 1.0],
          [0.0, 1.0],
        ]),
        bUb: Vector<double>.fromList([5.0, 3.0], type: DataType.float64),
        bounds: const [
          BoxBound(lower: 2.0, upper: 2.0),
          BoxBound(lower: 0.0, upper: 3.0),
        ],
      );
      check(res.isOptimal).isTrue;
      check(res.x![0]).isCloseTo(2.0, 1e-8);
      check(res.x![1]).isCloseTo(3.0, 1e-8);
    });

    test('detects infeasible inverted bounds and iterationLimit', () {
      final q = Matrix<double>.identity(2);
      final c = Vector<double>.fromList([-5.0, -5.0], type: DataType.float64);

      final inverted = solveQuadraticProgram(
        q: q,
        c: c,
        bounds: const [
          BoxBound(lower: 3.0, upper: 1.0),
          BoxBound(lower: 0.0, upper: 2.0),
        ],
      );
      check(inverted.status).equals(QuadraticProgramStatus.infeasible);

      final limited = solveQuadraticProgram(
        q: Matrix<double>.fromRows([
          [2.0, 0.0],
          [0.0, 2.0],
        ]),
        c: Vector<double>.fromList([-4.0, -4.0], type: DataType.float64),
        aUb: Matrix<double>.fromRows([
          [1.0, 1.0],
        ]),
        bUb: Vector<double>.fromList([2.0], type: DataType.float64),
        bounds: const [BoxBound(lower: 0.0), BoxBound(lower: 0.0)],
        maxIterations: 1,
      );
      check(limited.status).equals(QuadraticProgramStatus.iterationLimit);
    });

    test('detects constrained unbounded semidefinite QP', () {
      final res = solveQuadraticProgram(
        q: Matrix<double>.filled(2, 2, 0.0, type: DataType.float64),
        c: Vector<double>.fromList([-1.0, -1.0], type: DataType.float64),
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
          q: Matrix<double>.filled(0, 0, 0.0, type: DataType.float64),
          c: Vector<double>.filled(0, 0.0, type: DataType.float64),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          q: q2,
          c: Vector<double>.fromList([double.nan, 0.0], type: DataType.float64),
        ),
      ).throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          q: Matrix<double>.fromRows([
            [double.infinity, 0.0],
            [0.0, 1.0],
          ]),
          c: c2,
        ),
      ).throws<ArgumentError>();
      check(() => solveQuadraticProgram(q: q2, c: c2, aUb: m12))
          .throws<ArgumentError>();
      check(() => solveQuadraticProgram(q: q2, c: c2, aEq: m12))
          .throws<ArgumentError>();
      check(() => solveQuadraticProgram(q: q2, c: c2, aUb: m12, bUb: v2))
          .throws<ArgumentError>();
      check(() => solveQuadraticProgram(q: q2, c: c2, aEq: m12, bEq: v2))
          .throws<ArgumentError>();
      check(
        () => solveQuadraticProgram(
          q: q2,
          c: c2,
          bounds: const [BoxBound(lower: 0.0)],
        ),
      ).throws<ArgumentError>();
      check(() => solveQuadraticProgram(q: q2, c: c2, tolerance: 0.0))
          .throws<ArgumentError>();
      check(() => solveQuadraticProgram(q: q2, c: c2, maxIterations: 0))
          .throws<ArgumentError>();
      check(() => solveQuadraticProgram(q: q2, c: c2, aUb: m12, bUb: v1))
          .returnsNormally();
    });

    test('QuadraticProgramResult equality, hashCode, and toString', () {
      final a = QuadraticProgramResult(
        status: QuadraticProgramStatus.optimal,
        x: Vector<double>.fromList([1.0], type: DataType.float64),
        objectiveValue: 2.0,
        iterations: 3,
      );
      final b = QuadraticProgramResult(
        status: QuadraticProgramStatus.optimal,
        x: Vector<double>.fromList([1.0], type: DataType.float64),
        objectiveValue: 2.0,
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

  group('minimizeDifferentialEvolution constraints and edge cases', () {
    test(
      'handles initialPoint, inequalities, equalities, and non-finite values',
      () {
        // Minimize (x - 1)^2 + (y - 1)^2 subject to x + y == 1 and x <= 0.6.
        final res = minimize(
          (v) => (v[0] - 1.0) * (v[0] - 1.0) + (v[1] - 1.0) * (v[1] - 1.0),
          initialPoint: Vector<double>.fromList([
            0.5,
            0.5,
          ], type: DataType.float64),
          bounds: const [
            BoxBound(lower: 0.0, upper: 2.0),
            BoxBound(lower: 0.0, upper: 2.0),
          ],
          inequalities: [(v) => v[0] > 1.9 ? double.nan : v[0] - 0.6],
          equalities: [(v) => v[1] > 1.9 ? double.infinity : v[0] + v[1] - 1.0],
          method: OptimizationMethod.differentialEvolution,
          maxIterations: 80,
          seed: 19,
        );
        check(res.point[0]).isCloseTo(0.5, 1e-2);
        check(res.point[1]).isCloseTo(0.5, 1e-2);
      },
    );

    test('throws ArgumentError on empty bounds', () {
      check(
        () => minimize(
          (v) => 0.0,
          bounds: const [],
          method: OptimizationMethod.differentialEvolution,
        ),
      ).throws<ArgumentError>();
    });
  });
}
