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
  });
}
