import 'dart:math' as math;

import '../../linear/vector.dart';
import '../../type/data_type.dart';
import '../interpolation/search.dart';
import '../root_finding/root_method.dart';
import '../root_finding/solve.dart';
import 'ode_event.dart';

/// Internal dense-output segment over `[t0, t1]` (or `[t1, t0]`).
abstract interface class DenseSegment {
  double get t0;
  double get t1;
  Vector<double> evaluate(double t);
}

/// 4th-order C1 cubic Hermite interpolant between endpoints `(t0, y0, f0)` and
/// `(t1, y1, f1)`.
class CubicHermiteSegment implements DenseSegment {
  const new(this.t0, this.t1, this.y0, this.y1, this.f0, this.f1);

  @override
  final double t0;
  @override
  final double t1;
  final Vector<double> y0;
  final Vector<double> y1;
  final Vector<double> f0;
  final Vector<double> f1;

  @override
  Vector<double> evaluate(double t) {
    final h = t1 - t0;
    if (h.abs() < 1e-15) return y0.copy();
    final theta = (t - t0) / h;
    final theta2 = theta * theta;
    final theta3 = theta2 * theta;
    final h00 = 2.0 * theta3 - 3.0 * theta2 + 1.0;
    final h10 = (theta3 - 2.0 * theta2 + theta) * h;
    final h01 = -2.0 * theta3 + 3.0 * theta2;
    final h11 = (theta3 - theta2) * h;
    final dim = y0.length;
    return Vector<double>.generate(
      dim,
      (i) =>
          h00 * y0.getUnchecked(i) +
          h10 * f0.getUnchecked(i) +
          h01 * y1.getUnchecked(i) +
          h11 * f1.getUnchecked(i),
      type: DataType.float64,
    );
  }
}

/// Exact Shampine 4th-order continuous interpolant for Dormand-Prince 5(4).
class DormandPrinceSegment implements DenseSegment {
  new(
    this.t0,
    this.t1,
    this.y0,
    this.y1,
    Vector<double> k1,
    Vector<double> k3,
    Vector<double> k4,
    Vector<double> k5,
    Vector<double> k6,
    Vector<double> k7,
  ) : _r1 = y1 - y0,
      _r2 = k1.scale(t1 - t0) - (y1 - y0),
      _r3 = (y1 - y0) - k7.scale(t1 - t0) - (k1.scale(t1 - t0) - (y1 - y0)),
      _r4 =
          (k1.scale(-12715105075.0 / 11282082432.0)
                ..addScaled(k3, 87487479700.0 / 32700410799.0)
                ..addScaled(k4, -10690763975.0 / 1880347072.0)
                ..addScaled(k5, 701980252875.0 / 199316789632.0)
                ..addScaled(k6, -1453857185.0 / 822651844.0)
                ..addScaled(k7, 69997945.0 / 29380423.0))
              .scale(t1 - t0);

  @override
  final double t0;
  @override
  final double t1;
  final Vector<double> y0;
  final Vector<double> y1;
  final Vector<double> _r1;
  final Vector<double> _r2;
  final Vector<double> _r3;
  final Vector<double> _r4;

  @override
  Vector<double> evaluate(double t) {
    final h = t1 - t0;
    if (h.abs() < 1e-15) return y0.copy();
    final theta = (t - t0) / h;
    final oneMinus = 1.0 - theta;
    return Vector<double>.generate(
      y0.length,
      (i) =>
          y0.getUnchecked(i) +
          theta *
              (_r1.getUnchecked(i) +
                  oneMinus *
                      (_r2.getUnchecked(i) +
                          theta *
                              (_r3.getUnchecked(i) +
                                  oneMinus * _r4.getUnchecked(i)))),
      type: DataType.float64,
    );
  }
}

/// Degree-3 collocation Lagrange interpolant for 3-stage Radau IIA (`radau5`).
class Radau5Segment implements DenseSegment {
  const new(this.t0, this.t1, this.y0, this.z1, this.z2, this.z3);

  static final double _c1 = (4.0 - math.sqrt(6.0)) / 10.0;
  static final double _c2 = (4.0 + math.sqrt(6.0)) / 10.0;

  @override
  final double t0;
  @override
  final double t1;
  final Vector<double> y0;
  final Vector<double> z1;
  final Vector<double> z2;
  final Vector<double> z3;

  @override
  Vector<double> evaluate(double t) {
    final h = t1 - t0;
    if (h.abs() < 1e-15) return y0.copy();
    final th = (t - t0) / h;
    final c1 = _c1;
    final c2 = _c2;
    // Cubic Lagrange basis at nodes {c1, c2, 1} for z(th) with z(0) = 0:
    // Because l_0(th) corresponds to node 0 where z(0) = 0, only l_1, l_2, l_3 remain.
    final l1 = (th * (th - c2) * (th - 1.0)) / (c1 * (c1 - c2) * (c1 - 1.0));
    final l2 = (th * (th - c1) * (th - 1.0)) / (c2 * (c2 - c1) * (c2 - 1.0));
    final l3 = (th * (th - c1) * (th - c2)) / ((1.0 - c1) * (1.0 - c2));

    return Vector<double>.generate(
      y0.length,
      (i) =>
          y0.getUnchecked(i) +
          l1 * z1.getUnchecked(i) +
          l2 * z2.getUnchecked(i) +
          l3 * z3.getUnchecked(i),
      type: DataType.float64,
    );
  }
}

/// Piecewise continuous dense interpolant backing `OdeSolution.at(t)`.
class OdeDenseOutput {
  const new(this.segments);

  final List<DenseSegment> segments;

  Vector<double> evaluate(double t) {
    if (t.isNaN || !t.isFinite) {
      throw ArgumentError.value(t, 't', 'Evaluation time must be finite.');
    }
    final tStart = segments.first.t0;
    final tFinish = segments.last.t1;
    final lo = math.min(tStart, tFinish);
    final hi = math.max(tStart, tFinish);
    if (t < lo - 1e-12 * math.max(1.0, lo.abs()) ||
        t > hi + 1e-12 * math.max(1.0, hi.abs())) {
      throw RangeError('Time $t is outside integrated interval [$lo, $hi].');
    }

    if (segments.length == 1) {
      return segments.first.evaluate(t);
    }

    final isAscending = tFinish >= tStart;
    if (isAscending) {
      if (t <= tStart) return segments.first.evaluate(tStart);
      if (t >= tFinish) return segments.last.evaluate(tFinish);
      final times = [segments.first.t0, for (final s in segments) s.t1];
      final idx = binarySearchInterval(times, t);
      return segments[idx].evaluate(t);
    } else {
      if (t >= tStart) return segments.first.evaluate(tStart);
      if (t <= tFinish) return segments.last.evaluate(tFinish);
      var low = 0;
      var high = segments.length - 1;
      var idx = 0;
      while (low <= high) {
        final mid = (low + high) >>> 1;
        final seg = segments[mid];
        if (seg.t0 >= t && t >= seg.t1) {
          idx = mid;
          break;
        } else if (t > seg.t0) {
          high = mid - 1;
        } else {
          low = mid + 1;
        }
      }
      return segments[idx].evaluate(t);
    }
  }
}

/// Result of scanning an accepted step segment against all registered
/// [OdeEvent] callbacks.
typedef StepEventScanResult = ({
  bool terminated,
  double? terminalTime,
  Vector<double>? terminalState,
  List<double> nextValues,
});

/// Scans an accepted ODE step [segment] for zero crossings in [events].
StepEventScanResult detectStepEvents({
  required DenseSegment segment,
  required List<OdeEvent> events,
  required List<double> prevValues,
  required double direction,
  required List<OdeEventOccurrence> occurrences,
}) {
  final yEnd = segment.evaluate(segment.t1);
  final nextValues = [
    for (var i = 0; i < events.length; i++)
      events[i].condition(segment.t1, yEnd),
  ];

  final candidates =
      <({double t, Vector<double> y, int index, bool terminal})>[];
  final lo = math.min(segment.t0, segment.t1);
  final hi = math.max(segment.t0, segment.t1);

  for (var i = 0; i < events.length; i++) {
    final g0 = prevValues[i];
    final g1 = nextValues[i];
    final ev = events[i];
    if (g0 == 0.0) continue;

    final upward = g0 < 0.0 && g1 >= 0.0;
    final downward = g0 > 0.0 && g1 <= 0.0;
    final matches = switch (ev.direction) {
      > 0 => upward,
      < 0 => downward,
      _ => upward || downward,
    };
    if (!matches) continue;

    final double tRoot;
    if (g1 == 0.0) {
      tRoot = segment.t1;
    } else {
      tRoot = solve(
        (tau) => ev.condition(tau, segment.evaluate(tau)),
        lo,
        b: hi,
        method: RootMethod.brent,
        tolerance: 1e-12,
      );
    }
    final yRoot = segment.evaluate(tRoot);
    candidates.add((t: tRoot, y: yRoot, index: i, terminal: ev.terminal));
  }

  candidates.sort((a, b) => direction.compareTo(0.0) * a.t.compareTo(b.t));

  for (final c in candidates) {
    occurrences.add(
      OdeEventOccurrence(t: c.t, y: c.y.copy(), eventIndex: c.index),
    );
    if (c.terminal) {
      return (
        terminated: true,
        terminalTime: c.t,
        terminalState: c.y,
        nextValues: nextValues,
      );
    }
  }

  return (
    terminated: false,
    terminalTime: null,
    terminalState: null,
    nextValues: nextValues,
  );
}

/// Scans an accepted ODE step [segment] for [events], records either the
/// truncated terminal segment (and terminal output point) or the full
/// [segment] into [segments], and returns the scan result.
StepEventScanResult recordStepEvents({
  required DenseSegment segment,
  required List<OdeEvent> events,
  required List<double> prevValues,
  required double direction,
  required List<OdeEventOccurrence> occurrences,
  required List<DenseSegment>? segments,
  required List<double> tList,
  required List<Vector<double>> yList,
  required DenseSegment Function(double tTerm, Vector<double> yTerm)
  buildTerminalSegment,
}) {
  if (events.isEmpty) {
    segments?.add(segment);
    return (
      terminated: false,
      terminalTime: null,
      terminalState: null,
      nextValues: prevValues,
    );
  }
  final scan = detectStepEvents(
    segment: segment,
    events: events,
    prevValues: prevValues,
    direction: direction,
    occurrences: occurrences,
  );
  if (scan.terminated) {
    final tTerm = scan.terminalTime!;
    final yTerm = scan.terminalState!;
    segments?.add(buildTerminalSegment(tTerm, yTerm));
    tList.add(tTerm);
    yList.add(yTerm.copy());
    return scan;
  }
  segments?.add(segment);
  return scan;
}
