import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/src/numeric/optimization/lbfgs_b.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Native L-BFGS-B (lbfgsB)', () {
    test(
      'hits active lower, upper, fixed, and one-sided box bounds exactly',
      () {
        // f(x) = (x0 + 2)^2 + (x1 - 5)^2 + (x2 - 1)^2 + (x3 - 4)^2
        // Bounds: x0 >= 1 (active lower), x1 <= 2 (active upper), x2 = 3 (fixed), x3 free
        double obj(Vector<double> v) {
          final d0 = v[0] + 2.0;
          final d1 = v[1] - 5.0;
          final d2 = v[2] - 1.0;
          final d3 = v[3] - 4.0;
          return d0 * d0 + d1 * d1 + d2 * d2 + d3 * d3;
        }

        Vector<double> grad(Vector<double> v) => Vector<double>.fromList([
          2.0 * (v[0] + 2.0),
          2.0 * (v[1] - 5.0),
          2.0 * (v[2] - 1.0),
          2.0 * (v[3] - 4.0),
        ]);

        final res = lbfgsB(
          obj,
          Vector<double>.fromList([-5.0, 10.0, 0.0, -3.0]), // starts infeasible
          gradient: grad,
          bounds: const [
            BoxBound(lower: 1.0),
            BoxBound(upper: 2.0),
            BoxBound(lower: 3.0, upper: 3.0),
            BoxBound(),
          ],
          tolerance: 1e-10,
        );

        check(res.converged).isTrue;
        check(res.point[0]).equals(1.0);
        check(res.point[1]).equals(2.0);
        check(res.point[2]).equals(3.0);
        check(res.point[3]).isCloseTo(4.0, 1e-9);
        check(res.value).isCloseTo(9.0 + 9.0 + 4.0, 1e-9);
      },
    );

    test('minimizes 20D box-constrained Rosenbrock and coupled quadratic', () {
      const dim = 20;
      double rosenbrock(Vector<double> x) {
        var sum = 0.0;
        for (var i = 0; i < dim - 1; i++) {
          final a = 1.0 - x[i];
          final b = x[i + 1] - x[i] * x[i];
          sum += a * a + 100.0 * b * b;
        }
        return sum;
      }

      Vector<double> rosenGrad(Vector<double> x) {
        final g = Vector<double>.filled(dim, 0.0);
        for (var i = 0; i < dim - 1; i++) {
          final xi = x[i];
          final diff = x[i + 1] - xi * xi;
          g[i] += -2.0 * (1.0 - xi) - 400.0 * xi * diff;
          g[i + 1] += 200.0 * diff;
        }
        return g;
      }

      // Upper-bounded box with active constraints on x_i <= 0.8 (solution < 1).
      final bounds = List<BoxBound>.filled(
        dim,
        const BoxBound(lower: -2.0, upper: 0.8),
      );
      final start = Vector<double>.generate(dim, (i) => i.isEven ? -0.5 : 0.5);

      final res = minimize(
        rosenbrock,
        initialPoint: start,
        gradient: rosenGrad,
        bounds: bounds,
        method: OptimizationMethod.lbfgs,
        memorySize: 8,
        tolerance: 1e-7,
        maxIterations: 400,
      );

      check(res.converged).isTrue;
      check(res.gradientNorm!).isLessThan(1e-7);
      for (var i = 0; i < dim; i++) {
        check(res.point[i]).isGreaterOrEqual(-2.0);
        check(res.point[i]).isLessOrEqual(0.8);
      }
      // On [-2, 0.8]^20, x_0 hits the upper bound 0.8 and chained valley terms
      // decay across coordinates toward x_{n-1}^2 (minimum ~ 15.90 < initial f).
      check(res.point[0]).isCloseTo(0.8, 1e-4);
      check(res.point[dim - 1]).isLessThan(0.7);
      check(res.value).isCloseTo(15.9, 0.2);

      // With [-2, 2]^20, reaches global minimum (1, ..., 1) with f ~ 0.
      final resInterior = minimize(
        rosenbrock,
        initialPoint: start,
        gradient: rosenGrad,
        bounds: List<BoxBound>.filled(
          dim,
          const BoxBound(lower: -2.0, upper: 2.0),
        ),
        method: OptimizationMethod.lbfgs,
        memorySize: 8,
        tolerance: 1e-6,
        maxIterations: 500,
      );
      check(resInterior.converged).isTrue;
      check(resInterior.value).isLessThan(1e-8);
    });

    test('works with numerical gradients and unconstrained lbfgsB calls', () {
      final res = lbfgsB(
        (v) => (v[0] - 2.0) * (v[0] - 2.0) + math.pow(v[1] + 1.5, 2).toDouble(),
        Vector<double>.fromList([0.0, 0.0]),
        bounds: const [BoxBound(lower: 0.0, upper: 1.5), BoxBound()],
      );
      check(res.converged).isTrue;
      check(res.point[0]).equals(1.5);
      check(res.point[1]).isCloseTo(-1.5, 1e-5);
    });

    test(
      'supports L-BFGS + BoxBounds inside Augmented Lagrangian constraints',
      () {
        // Minimize x0^2 + x1^2 subject to x0 + x1 >= 3 and x0 in [0, 1], x1 in [0, 5]
        // Optimum at (1, 2).
        final res = minimize(
          (v) => v[0] * v[0] + v[1] * v[1],
          initialPoint: Vector<double>.fromList([0.2, 2.8]),
          bounds: const [
            BoxBound(lower: 0.0, upper: 1.0),
            BoxBound(lower: 0.0, upper: 5.0),
          ],
          inequalities: [(v) => 3.0 - v[0] - v[1]],
          method: OptimizationMethod.lbfgs,
          tolerance: 1e-5,
        );
        check(res.point[0]).isCloseTo(1.0, 1e-2);
        check(res.point[1]).isCloseTo(2.0, 1e-2);
        check(res.value).isCloseTo(5.0, 1e-2);
      },
    );

    test('validates inputs and handles non-finite objectives/gradients', () {
      final x0 = Vector<double>.fromList([1.0]);
      check(() => lbfgsB((v) => 0.0, Vector<double>.filled(0, 0.0)))
          .throws<ArgumentError>();
      check(() => lbfgsB((v) => 0.0, x0, tolerance: 0.0))
          .throws<ArgumentError>();
      check(() => lbfgsB((v) => 0.0, x0, maxIterations: 0))
          .throws<ArgumentError>();
      check(() => lbfgsB((v) => 0.0, x0, memorySize: 0))
          .throws<ArgumentError>();
      check(
        () => lbfgsB((v) => 0.0, x0, bounds: const [BoxBound(), BoxBound()]),
      ).throws<ArgumentError>();
      check(
        () =>
            lbfgsB((v) => 0.0, x0, bounds: const [BoxBound(lower: double.nan)]),
      ).throws<ArgumentError>();
      check(
        () =>
            lbfgsB((v) => 0.0, x0, bounds: const [BoxBound(upper: double.nan)]),
      ).throws<ArgumentError>();
      check(
        () => lbfgsB(
          (v) => 0.0,
          x0,
          bounds: const [BoxBound(lower: 5.0, upper: 1.0)],
        ),
      ).throws<ArgumentError>();

      final nanRes = lbfgsB((v) => double.nan, x0);
      check(nanRes.converged).isFalse;

      final nanStepRes = lbfgsB(
        (v) => v[0] < 1.5 ? v[0] * v[0] : double.nan,
        Vector<double>.fromList([0.5]),
        gradient: (v) => Vector<double>.fromList([-100.0]),
        bounds: const [BoxBound(lower: 0.0, upper: 10.0)],
      );
      check(nanStepRes.converged).isFalse;
    });
  });
}
