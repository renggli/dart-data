import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('ODE dense output (OdeSolution.at)', () {
    test('interpolates accurate intermediate states across all four solvers', () {
      // Exponential decay y'(t) = -0.5 * y(t), y(0) = 2.0 -> 2 * exp(-0.5 * t)
      Vector<double> f(double t, Vector<double> y) =>
          Vector<double>.fromList([-0.5 * y[0]]);
      final y0 = Vector<double>.fromList([2.0]);

      for (final method in OdeMethod.values) {
        final sol = solveOde(
          f: f,
          t0: 0.0,
          tEnd: 4.0,
          y0: y0,
          method: method,
          stepSize: 0.25,
          relativeTolerance: 1e-7,
          absoluteTolerance: 1e-9,
          denseOutput: true,
        );
        check(sol.hasDenseOutput).isTrue;
        for (final t in [0.0, 0.13, 0.77, 1.5, 2.83, 4.0]) {
          final exact = 2.0 * math.exp(-0.5 * t);
          check(sol.at(t)[0]).isCloseTo(exact, 1e-4);
        }
      }
    });

    test(
      'evaluates Lotka-Volterra Hamiltonian invariant smoothly between steps',
      () {
        // Predator-prey: dx/dt = 1.5x - x*y, dy/dt = -3y + x*y
        // First integral H(x, y) = x + y - 3*ln(x) - 1.5*ln(y) is constant!
        Vector<double> lv(double t, Vector<double> z) {
          final x = z[0];
          final y = z[1];
          return Vector<double>.fromList([1.5 * x - x * y, -3.0 * y + x * y]);
        }

        double invariant(Vector<double> z) =>
            z[0] + z[1] - 3.0 * math.log(z[0]) - 1.5 * math.log(z[1]);

        final z0 = Vector<double>.fromList([4.0, 1.0]);
        final h0 = invariant(z0);
        final sol = solveOde(
          f: lv,
          t0: 0.0,
          tEnd: 5.0,
          y0: z0,
          relativeTolerance: 1e-8,
          absoluteTolerance: 1e-10,
          denseOutput: true,
        );

        for (var i = 0; i <= 50; i++) {
          final t = i * 0.1;
          check(invariant(sol.at(t))).isCloseTo(h0, 1e-5);
        }
      },
    );

    test(
      'handles backward integration, degenerate t0 == tEnd, tEval, and errors',
      () {
        Vector<double> f(double t, Vector<double> y) => y;
        final y0 = Vector<double>.fromList([1.0]);

        final back = solveOde(
          f: f,
          t0: 2.0,
          tEnd: 0.0,
          y0: y0,
          method: OdeMethod.dormandPrince45,
          stepSize: 0.25,
          denseOutput: true,
        );
        for (final t in [0.0, 0.3, 1.1, 1.9, 2.0]) {
          check(back.at(t)[0]).isCloseTo(math.exp(t - 2.0), 1e-4);
        }
        check(() => back.at(-0.5)).throws<RangeError>();
        check(() => back.at(2.5)).throws<RangeError>();

        final single = solveOde(
          f: f,
          t0: 1.0,
          tEnd: 1.0,
          y0: y0,
          denseOutput: true,
        );
        check(single.hasDenseOutput).isTrue;
        check(single.at(1.0)[0]).equals(1.0);

        final withTEval = solveOde(
          f: f,
          t0: 0.0,
          tEnd: 1.0,
          y0: y0,
          tEval: [-0.1, 0.5, 1.1, double.nan],
          denseOutput: true,
        );
        check(withTEval.t.length).equals(4);
        check(withTEval.y[0][0]).equals(1.0);
        check(withTEval.y[1][0]).isCloseTo(math.exp(0.5), 1e-4);
        check(withTEval.y[2][0]).isCloseTo(math.e, 1e-4);
        check(withTEval.y[3][0].isNaN).isTrue;
        check(() => withTEval.at(double.nan)).throws<ArgumentError>();
        check(() => withTEval.at(double.infinity)).throws<ArgumentError>();
        check(() => withTEval.at(-0.1)).throws<RangeError>();
        check(() => withTEval.at(1.5)).throws<RangeError>();
      },
    );
  });
}
