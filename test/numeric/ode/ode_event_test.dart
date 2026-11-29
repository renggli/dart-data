import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('OdeEvent and OdeEventOccurrence', () {
    test('occurrence value semantics and formatting', () {
      final y1 = Vector<double>.fromList([1.0, 2.0]);
      final occ1 = OdeEventOccurrence(t: 0.5, y: y1, eventIndex: 0);
      final occ2 = OdeEventOccurrence(
        t: 0.5,
        y: Vector<double>.fromList([1.0, 2.0]),
        eventIndex: 0,
      );
      final occ3 = OdeEventOccurrence(t: 0.6, y: y1, eventIndex: 1);

      check(occ1).equals(occ2);
      check(occ1.hashCode).equals(occ2.hashCode);
      check(occ1 == occ3).isFalse;
      check(occ1.toString()).contains('eventIndex: 0');
    });

    test(
      'locates terminal projectile impact cleanly across all four ODE solvers',
      () {
        // y = [height, vertical velocity]; y0 = [0, v0], dy/dt = [vy, -g]
        const v0 = 10.0;
        const g = 9.81;
        const tImpact = 2.0 * v0 / g;
        Vector<double> f(double t, Vector<double> y) =>
            Vector<double>.fromList([y[1], -g]);
        final y0 = Vector<double>.fromList([0.0, v0]);
        final hitGround = OdeEvent(
          condition: (t, y) => y[0],
          terminal: true,
          direction: -1,
        );

        for (final method in OdeMethod.values) {
          final sol = solveOde(
            f: f,
            t0: 0.0,
            tEnd: 5.0,
            y0: y0,
            method: method,
            stepSize: method == OdeMethod.rk4 ? 0.05 : 0.1,
            relativeTolerance: 1e-8,
            absoluteTolerance: 1e-10,
            events: [hitGround],
          );
          check(sol.converged).isTrue;
          check(sol.events.length).equals(1);
          final ev = sol.events.first;
          check(ev.eventIndex).equals(0);
          check(ev.t).isCloseTo(tImpact, 1e-5);
          check(ev.y[0]).isCloseTo(0.0, 1e-5);
          check(ev.y[1]).isCloseTo(-v0, 1e-5);
          check(sol.t.last).equals(ev.t);
          check(sol.last[0]).isCloseTo(0.0, 1e-5);
        }
      },
    );

    test('filters upward, downward, and bidirectional crossings and orders multiple events', () {
      // Simple harmonic oscillator: x(t) = cos(t), x'(t) = -sin(t)
      Vector<double> f(double t, Vector<double> y) =>
          Vector<double>.fromList([y[1], -y[0]]);
      final y0 = Vector<double>.fromList([1.0, 0.0]);

      final evAny = OdeEvent(condition: (t, y) => y[0]);
      final evRising = OdeEvent(condition: (t, y) => y[0], direction: 1);
      final evFalling = OdeEvent(condition: (t, y) => y[0], direction: -1);

      final sol = solveOde(
        f: f,
        t0: 0.0,
        tEnd: 2.0 * math.pi,
        y0: y0,
        relativeTolerance: 1e-8,
        absoluteTolerance: 1e-10,
        events: [evAny, evRising, evFalling],
      );

      // Expect: (falling at pi/2: evAny & evFalling), (rising at 3pi/2: evAny & evRising)
      check(sol.events.length).equals(4);
      check(sol.events[0].t).isCloseTo(0.5 * math.pi, 1e-6);
      check(sol.events[1].t).isCloseTo(0.5 * math.pi, 1e-6);
      check(sol.events[2].t).isCloseTo(1.5 * math.pi, 1e-6);
      check(sol.events[3].t).isCloseTo(1.5 * math.pi, 1e-6);
      check([sol.events[0].eventIndex, sol.events[1].eventIndex])
          .deepEquals([0, 2]);
      check([sol.events[2].eventIndex, sol.events[3].eventIndex])
          .deepEquals([0, 1]);
    });

    test('supports multiple chronological events in one step and backward integration', () {
      // Exponential decay crossing 0.8 and 0.4 in a single large RK4 step, plus backward crossing.
      Vector<double> f(double t, Vector<double> y) =>
          Vector<double>.fromList([-y[0]]);
      final sol = solveOde(
        f: f,
        t0: 0.0,
        tEnd: 1.5,
        y0: Vector<double>.fromList([1.0]),
        method: OdeMethod.rk4,
        stepSize: 1.5,
        events: [
          OdeEvent(condition: (t, y) => y[0] - 0.4),
          OdeEvent(condition: (t, y) => y[0] - 0.8),
        ],
      );
      check(sol.events.length).equals(2);
      // 0.8 crossing (-ln(0.8) ~ 0.2231) arrives before 0.4 crossing (-ln(0.4) ~ 0.9163).
      check(sol.events[0].eventIndex).equals(1);
      check(sol.events[0].t).isLessThan(sol.events[1].t);
      check(sol.events[1].eventIndex).equals(0);

      // Backward integration stopping at y = 2.0 for dy/dt = -y starting at y(0) = 1.
      final back = solveOde(
        f: f,
        t0: 0.0,
        tEnd: -2.0,
        y0: Vector<double>.fromList([1.0]),
        relativeTolerance: 1e-8,
        absoluteTolerance: 1e-10,
        denseOutput: true,
        events: [
          OdeEvent(
            condition: (t, y) => y[0] - 2.0,
            terminal: true,
            direction: 1,
          ),
        ],
      );
      check(back.events.length).equals(1);
      check(back.events.first.t).isCloseTo(-math.ln2, 1e-6);
      check(back.hasDenseOutput).isTrue;
      check(back.at(-0.5)[0]).isCloseTo(math.exp(0.5), 1e-6);
    });
  });
}
