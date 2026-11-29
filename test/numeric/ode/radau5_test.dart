import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Radau5 stiff ODE solver', () {
    test('solves highly stiff linear system accurately with few large steps', () {
      // dy/dt = -1000 * (y - cos(t)) - sin(t), y(0) = 1 -> exact y(t) = cos(t)
      Vector<double> f(double t, Vector<double> y) => Vector<double>.fromList([
        -1000.0 * (y[0] - math.cos(t)) - math.sin(t),
      ]);
      Matrix<double> jac(double t, Vector<double> y) =>
          Matrix<double>.fromRows([
            [-1000.0],
          ]);

      final sol = solveOde(
        f: f,
        t0: 0.0,
        tEnd: 2.0,
        y0: Vector<double>.fromList([1.0]),
        method: OdeMethod.radau5,
        jacobian: jac,
        stepSize: 0.05,
        relativeTolerance: 1e-7,
        absoluteTolerance: 1e-9,
      );
      check(sol.converged).isTrue;
      check(sol.stepCount).isLessThan(40);
      check(sol.last[0]).isCloseTo(math.cos(2.0), 1e-5);
    });

    test('solves Robertson stiff chemical kinetics system preserving mass conservation', () {
      // Classic Hairer-Wanner stiff chemical system on [0, 40]:
      // y0' = -0.04*y0 + 1e4*y1*y2
      // y1' =  0.04*y0 - 1e4*y1*y2 - 3e7*y1^2
      // y2' =  3e7*y1^2
      Vector<double> robertson(double t, Vector<double> y) {
        final y0 = y[0];
        final y1 = y[1];
        final y2 = y[2];
        return Vector<double>.fromList([
          -0.04 * y0 + 1e4 * y1 * y2,
          0.04 * y0 - 1e4 * y1 * y2 - 3e7 * y1 * y1,
          3e7 * y1 * y1,
        ]);
      }

      Matrix<double> robertsonJac(double t, Vector<double> y) {
        final y1 = y[1];
        final y2 = y[2];
        return Matrix<double>.fromRows([
          [-0.04, 1e4 * y2, 1e4 * y1],
          [0.04, -1e4 * y2 - 6e7 * y1, -1e4 * y1],
          [0.0, 6e7 * y1, 0.0],
        ]);
      }

      final sol = solveOde(
        f: robertson,
        jacobian: robertsonJac,
        t0: 0.0,
        tEnd: 40.0,
        y0: Vector<double>.fromList([1.0, 0.0, 0.0]),
        method: OdeMethod.radau5,
        stepSize: 1e-4,
        maxStep: 10.0,
        relativeTolerance: 1e-6,
        absoluteTolerance: 1e-8,
      );
      check(sol.converged).isTrue;
      final sum = sol.last[0] + sol.last[1] + sol.last[2];
      check(sum).isCloseTo(1.0, 1e-9);
      // At t = 40, known reference: y0 ~ 0.7158, y1 ~ 9.186e-6, y2 ~ 0.2842
      check(sol.last[0]).isCloseTo(0.7158, 1e-3);
      check(sol.last[2]).isCloseTo(0.2842, 1e-3);

      // Finite-difference Jacobian works on stiff ODEs too:
      final solFd = solveOde(
        f: robertson,
        t0: 0.0,
        tEnd: 4.0,
        y0: Vector<double>.fromList([1.0, 0.0, 0.0]),
        method: OdeMethod.radau5,
        stepSize: 1e-3,
        maxStep: 1.0,
        relativeTolerance: 1e-5,
        absoluteTolerance: 1e-8,
      );
      check(solFd.converged).isTrue;
      check(solFd.last[0] + solFd.last[1] + solFd.last[2]).isCloseTo(1.0, 1e-8);
    });

    test('solves stiff Van der Pol oscillator (mu = 50) and handles non-convergence limits', () {
      const mu = 50.0;
      Vector<double> vdp(double t, Vector<double> y) => Vector<double>.fromList(
        [y[1], mu * (1.0 - y[0] * y[0]) * y[1] - y[0]],
      );

      final sol = solveOde(
        f: vdp,
        t0: 0.0,
        tEnd: 10.0,
        y0: Vector<double>.fromList([2.0, 0.0]),
        method: OdeMethod.radau5,
        stepSize: 1e-3,
        maxStep: 1.0,
        relativeTolerance: 1e-5,
        absoluteTolerance: 1e-7,
      );
      check(sol.converged).isTrue;
      check(sol.last[0].abs()).isLessThan(3.0);

      // BDF2 with explicit analytical Jacobian also succeeds:
      final solBdf = solveOde(
        f: (t, y) => Vector<double>.fromList([y[1], -y[0]]),
        jacobian: (t, y) => Matrix<double>.fromRows([
          [0.0, 1.0],
          [-1.0, 0.0],
        ]),
        t0: 0.0,
        tEnd: math.pi,
        y0: Vector<double>.fromList([1.0, 0.0]),
        method: OdeMethod.bdf2,
        stepSize: 0.02,
      );
      check(solBdf.converged).isTrue;
      check(solBdf.last[0]).isCloseTo(-1.0, 1e-3);

      // Blowup returns converged: false cleanly when minStep exhausted:
      final blowup = solveOde(
        f: (t, y) => Vector<double>.fromList([y[0] * y[0]]),
        t0: 0.0,
        tEnd: 2.0,
        y0: Vector<double>.fromList([1.0]),
        method: OdeMethod.radau5,
        minStep: 1e-4,
        maxSteps: 100,
      );
      check(blowup.converged).isFalse;

      // Terminal event with denseOutput: true and degenerate t0 == tEnd on Radau5.
      final radTerm = solveOde(
        f: (t, y) => Vector<double>.fromList([-y[0]]),
        t0: 0.0,
        tEnd: 3.0,
        y0: Vector<double>.fromList([1.0]),
        method: OdeMethod.radau5,
        denseOutput: true,
        events: [OdeEvent(condition: (t, y) => y[0] - 0.5, terminal: true)],
      );
      check(radTerm.events.length).equals(1);
      check(radTerm.hasDenseOutput).isTrue;
      check(radTerm.at(0.3)[0]).isCloseTo(math.exp(-0.3), 1e-4);

      final radEmpty = solveOde(
        f: (t, y) => Vector<double>.fromList([-y[0]]),
        t0: 1.0,
        tEnd: 1.0,
        y0: Vector<double>.fromList([2.0]),
        method: OdeMethod.radau5,
        denseOutput: true,
      );
      check(radEmpty.at(1.0)[0]).equals(2.0);
    });
  });
}
