import 'dart:math' as math;

import '../../linear/decomposition/lu.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import '../calculus/jacobian.dart' as calculus;
import 'dense_output.dart';
import 'ode_event.dart';
import 'ode_method.dart';
import 'ode_solution.dart';
import 'radau5.dart';

/// Solves an initial value problem `dy/dt = f(t, y)` from [t0] to [tEnd]
/// starting at state [y0] using the specified [method].
///
/// Conceptually, this simulates how a dynamic system evolves over time (such as
/// an orbital trajectory or harmonic oscillator). Formally, it executes the
/// chosen [method]: [OdeMethod.dormandPrince45] (default) for adaptive
/// non-stiff systems, [OdeMethod.rk4] for fixed-step integration,
/// [OdeMethod.bdf2] for stiff systems, or [OdeMethod.radau5] for high-order
/// L-stable stiff integration.
///
/// Options:
/// - Pass `denseOutput: true` to enable continuous O(h^4) / O(h^3) evaluation
///   via `OdeSolution.at(t)`.
/// - Pass [events] (`List<OdeEvent>`) to locate exact root crossings and
///   optionally halt integration at terminal events.
/// - Pass [jacobian] to supply analytical Jacobians for implicit solvers
///   ([OdeMethod.bdf2], [OdeMethod.radau5]).
/// - Pass [massMatrix] `M` to solve mass-matrix ODEs and index-1 DAEs
///   `M * dy/dt = f(t, y)`. Singular mass matrices (algebraic constraints) are
///   supported directly by implicit methods ([OdeMethod.radau5] and
///   [OdeMethod.bdf2]).
/// - Pass [tEval] to sample the solution at requested time coordinates.
OdeSolution solveOde({
  required Vector<double> Function(double t, Vector<double> y) f,
  required double t0,
  required double tEnd,
  required Vector<double> y0,
  OdeMethod method = OdeMethod.dormandPrince45,
  double stepSize = 0.01,
  double relativeTolerance = 1e-6,
  double absoluteTolerance = 1e-8,
  double minStep = 1e-12,
  double maxStep = 1.0,
  int maxSteps = 100000,
  Iterable<double>? tEval,
  bool denseOutput = false,
  List<OdeEvent> events = const [],
  Matrix<double> Function(double t, Vector<double> y)? jacobian,
  Matrix<double>? massMatrix,
}) {
  if (!t0.isFinite) {
    throw ArgumentError.value(t0, 't0', 'Must be finite');
  }
  if (!tEnd.isFinite) {
    throw ArgumentError.value(tEnd, 'tEnd', 'Must be finite');
  }
  if (y0.length == 0) {
    throw ArgumentError.value(
      y0.length,
      'y0.length',
      'Initial state vector cannot be empty',
    );
  }
  if (stepSize <= 0 || !stepSize.isFinite) {
    throw ArgumentError.value(
      stepSize,
      'stepSize',
      'Step size must be positive and finite',
    );
  }
  if (relativeTolerance <= 0 || !relativeTolerance.isFinite) {
    throw ArgumentError.value(
      relativeTolerance,
      'relativeTolerance',
      'Relative tolerance must be positive and finite',
    );
  }
  if (absoluteTolerance <= 0 || !absoluteTolerance.isFinite) {
    throw ArgumentError.value(
      absoluteTolerance,
      'absoluteTolerance',
      'Absolute tolerance must be positive and finite',
    );
  }
  if (minStep <= 0 || !minStep.isFinite) {
    throw ArgumentError.value(
      minStep,
      'minStep',
      'Min step must be positive and finite',
    );
  }
  if (maxStep < minStep || !maxStep.isFinite) {
    throw ArgumentError.value(
      maxStep,
      'maxStep',
      'Max step must be finite and >= minStep',
    );
  }
  if (maxSteps <= 0) {
    throw ArgumentError.value(
      maxSteps,
      'maxSteps',
      'Max steps must be positive',
    );
  }

  if (massMatrix != null) {
    final dim = y0.length;
    if (massMatrix.rowCount != dim || massMatrix.columnCount != dim) {
      throw ArgumentError(
        'massMatrix must be $dim x $dim, got ${massMatrix.rowCount} x ${massMatrix.columnCount}.',
      );
    }
    for (var r = 0; r < dim; r++) {
      for (var c = 0; c < dim; c++) {
        if (!massMatrix.getUnchecked(r, c).isFinite) {
          throw ArgumentError('massMatrix entries must be finite.');
        }
      }
    }
  }

  final timeSpan = (tEnd - t0).abs();
  final timeTol = timeSpan == 0.0
      ? 0.0
      : math.max(
          1e-12 * timeSpan,
          4.0 * 2.220446049250313e-16 * math.max(t0.abs(), tEnd.abs()),
        );
  final needSegments = denseOutput || tEval != null;

  var effF = f;
  if (massMatrix != null &&
      (method == OdeMethod.rk4 || method == OdeMethod.dormandPrince45)) {
    final lu = LuDecomposition<double>(massMatrix);
    if (!lu.isNonsingular) {
      throw ArgumentError(
        'Singular massMatrix (DAE) requires an implicit OdeMethod (radau5 or bdf2).',
      );
    }
    effF = (t, y) => lu.solveVector(f(t, y));
  }

  final raw = switch (method) {
    OdeMethod.rk4 => _rk4(
      f: effF,
      t0: t0,
      tEnd: tEnd,
      y0: y0,
      stepSize: stepSize,
      maxSteps: maxSteps,
      timeTol: timeTol,
      recordDense: needSegments,
      events: events,
    ),
    OdeMethod.dormandPrince45 => _rk45(
      f: effF,
      t0: t0,
      tEnd: tEnd,
      y0: y0,
      initialStep: stepSize,
      relativeTolerance: relativeTolerance,
      absoluteTolerance: absoluteTolerance,
      minStep: minStep,
      maxStep: maxStep,
      maxSteps: maxSteps,
      timeTol: timeTol,
      recordDense: needSegments,
      events: events,
    ),
    OdeMethod.bdf2 => _bdf2(
      f: f,
      t0: t0,
      tEnd: tEnd,
      y0: y0,
      initialStep: stepSize,
      relativeTolerance: relativeTolerance,
      absoluteTolerance: absoluteTolerance,
      minStep: minStep,
      maxStep: maxStep,
      maxSteps: maxSteps,
      timeTol: timeTol,
      recordDense: needSegments,
      jacobian: jacobian,
      massMatrix: massMatrix,
      events: events,
    ),
    OdeMethod.radau5 => solveRadau5(
      f: f,
      t0: t0,
      tEnd: tEnd,
      y0: y0,
      initialStep: stepSize,
      relativeTolerance: relativeTolerance,
      absoluteTolerance: absoluteTolerance,
      minStep: minStep,
      maxStep: maxStep,
      maxSteps: maxSteps,
      timeTol: timeTol,
      recordDense: needSegments,
      jacobian: jacobian,
      massMatrix: massMatrix,
      events: events,
    ),
  };

  if (tEval != null) {
    final dim = y0.length;
    final evalT = <double>[];
    final evalY = <Vector<double>>[];
    final dense = raw.denseOutput;
    final singleY = raw.solution.y.first;

    for (final t in tEval) {
      evalT.add(t);
      if (t.isNaN) {
        evalY.add(
          Vector<double>.filled(dim, double.nan, type: DataType.float64),
        );
      } else if (dense == null) {
        evalY.add(singleY.copy());
      } else {
        final lo = math.min(raw.solution.t.first, raw.solution.t.last);
        final hi = math.max(raw.solution.t.first, raw.solution.t.last);
        if (t <= lo) {
          evalY.add(dense.evaluate(lo));
        } else if (t >= hi) {
          evalY.add(dense.evaluate(hi));
        } else {
          evalY.add(dense.evaluate(t));
        }
      }
    }

    return OdeSolution.dense(
      evalT,
      evalY,
      denseOutput ? dense?.evaluate : null,
      events: raw.solution.events,
      converged: raw.solution.converged,
    );
  }

  return raw.solution;
}

typedef _SolverResult = ({OdeSolution solution, OdeDenseOutput? denseOutput});

_SolverResult _rk4({
  required Vector<double> Function(double t, Vector<double> y) f,
  required double t0,
  required double tEnd,
  required Vector<double> y0,
  required double stepSize,
  required int maxSteps,
  required double timeTol,
  required bool recordDense,
  required List<OdeEvent> events,
}) {
  final tList = <double>[t0];
  final yList = <Vector<double>>[y0.copy()];
  final segments = recordDense ? <DenseSegment>[] : null;
  final occurrences = <OdeEventOccurrence>[];

  var currentTime = t0;
  var y = y0.copy();
  final direction = tEnd >= t0 ? 1.0 : -1.0;
  var step = direction * stepSize.abs();
  var eventValues = [for (final ev in events) ev.condition(currentTime, y)];

  var stepCount = 0;
  var terminated = false;
  while ((tEnd - currentTime) * direction > timeTol &&
      stepCount < maxSteps &&
      !terminated) {
    stepCount++;
    var truncated = false;
    if ((currentTime + step - tEnd) * direction > 0.0) {
      step = tEnd - currentTime;
      truncated = true;
    }

    final k1 = f(currentTime, y);
    final k2 = f(
      currentTime + 0.5 * step,
      (y.copy())..addScaled(k1, 0.5 * step),
    );
    final k3 = f(
      currentTime + 0.5 * step,
      (y.copy())..addScaled(k2, 0.5 * step),
    );
    final k4 = f(currentTime + step, (y.copy())..addScaled(k3, step));

    final dy = (k1.copy())
      ..addScaled(k2, 2.0)
      ..addScaled(k3, 2.0)
      ..addScaled(k4, 1.0)
      ..scaleInPlace(step / 6.0);
    final yNext = y + dy;
    if (!_isFiniteVector(yNext)) {
      final dense = recordDense && segments != null && segments.isNotEmpty
          ? OdeDenseOutput(segments)
          : null;
      return (
        solution: OdeSolution.dense(
          tList,
          yList,
          dense?.evaluate,
          events: occurrences,
          converged: false,
        ),
        denseOutput: dense,
      );
    }

    final nextTime = truncated ? tEnd : currentTime + step;
    if (events.isNotEmpty || recordDense) {
      final f1 = f(nextTime, yNext);
      final seg = CubicHermiteSegment(
        currentTime,
        nextTime,
        y.copy(),
        yNext.copy(),
        k1,
        f1,
      );
      if (events.isNotEmpty) {
        final scan = detectStepEvents(
          segment: seg,
          events: events,
          prevValues: eventValues,
          direction: direction,
          occurrences: occurrences,
        );
        eventValues = scan.nextValues;
        if (scan.terminated) {
          final tTerm = scan.terminalTime!;
          final yTerm = scan.terminalState!;
          if (recordDense) {
            segments!.add(
              CubicHermiteSegment(
                currentTime,
                tTerm,
                y.copy(),
                yTerm.copy(),
                k1,
                f(tTerm, yTerm),
              ),
            );
          }
          currentTime = tTerm;
          y = yTerm;
          tList.add(currentTime);
          yList.add(y.copy());
          terminated = true;
          break;
        }
      }
      if (recordDense) {
        segments!.add(seg);
      }
    }

    currentTime = nextTime;
    y = yNext;
    tList.add(currentTime);
    yList.add(y.copy());
  }

  final dense = recordDense
      ? OdeDenseOutput(
          segments!.isNotEmpty
              ? segments
              : [
                  CubicHermiteSegment(
                    t0,
                    t0,
                    y0.copy(),
                    y0.copy(),
                    y0.scale(0.0),
                    y0.scale(0.0),
                  ),
                ],
        )
      : null;
  final converged = terminated || (tEnd - currentTime).abs() <= timeTol;
  return (
    solution: OdeSolution.dense(
      tList,
      yList,
      dense?.evaluate,
      events: occurrences,
      converged: converged,
    ),
    denseOutput: dense,
  );
}

_SolverResult _rk45({
  required Vector<double> Function(double t, Vector<double> y) f,
  required double t0,
  required double tEnd,
  required Vector<double> y0,
  required double initialStep,
  required double relativeTolerance,
  required double absoluteTolerance,
  required double minStep,
  required double maxStep,
  required int maxSteps,
  required double timeTol,
  required bool recordDense,
  required List<OdeEvent> events,
}) {
  final tList = <double>[t0];
  final yList = <Vector<double>>[y0.copy()];
  final segments = recordDense ? <DenseSegment>[] : null;
  final occurrences = <OdeEventOccurrence>[];

  var currentTime = t0;
  var y = y0.copy();
  final direction = tEnd >= t0 ? 1.0 : -1.0;
  var step =
      direction * math.min(maxStep, math.max(minStep, initialStep.abs()));

  var k1 = f(currentTime, y);
  var eventValues = [for (final ev in events) ev.condition(currentTime, y)];

  var stepCount = 0;
  var terminated = false;
  while ((tEnd - currentTime) * direction > timeTol &&
      stepCount < maxSteps &&
      !terminated) {
    stepCount++;
    var truncated = false;
    if ((currentTime + step - tEnd) * direction > 0.0) {
      step = tEnd - currentTime;
      truncated = true;
    }

    final k2 = f(
      currentTime + step * (1.0 / 5.0),
      (y.copy())..addScaled(k1, step * (1.0 / 5.0)),
    );
    final k3 = f(
      currentTime + step * (3.0 / 10.0),
      (y.copy())
        ..addScaled(k1, step * (3.0 / 40.0))
        ..addScaled(k2, step * (9.0 / 40.0)),
    );
    final k4 = f(
      currentTime + step * (4.0 / 5.0),
      (y.copy())
        ..addScaled(k1, step * (44.0 / 45.0))
        ..addScaled(k2, -step * (56.0 / 15.0))
        ..addScaled(k3, step * (32.0 / 9.0)),
    );
    final k5 = f(
      currentTime + step * (8.0 / 9.0),
      (y.copy())
        ..addScaled(k1, step * (19372.0 / 6561.0))
        ..addScaled(k2, -step * (25360.0 / 2187.0))
        ..addScaled(k3, step * (64448.0 / 6561.0))
        ..addScaled(k4, -step * (212.0 / 729.0)),
    );
    final k6 = f(
      currentTime + step,
      (y.copy())
        ..addScaled(k1, step * (9017.0 / 3168.0))
        ..addScaled(k2, -step * (355.0 / 33.0))
        ..addScaled(k3, step * (46732.0 / 5247.0))
        ..addScaled(k4, step * (49.0 / 176.0))
        ..addScaled(k5, -step * (5103.0 / 18656.0)),
    );

    final y5 = (y.copy())
      ..addScaled(k1, step * (35.0 / 384.0))
      ..addScaled(k3, step * (500.0 / 1113.0))
      ..addScaled(k4, step * (125.0 / 192.0))
      ..addScaled(k5, -step * (2187.0 / 6784.0))
      ..addScaled(k6, step * (11.0 / 84.0));

    final k7 = f(currentTime + step, y5);

    final errorVec = (k1.scale(71.0 / 57600.0))
      ..addScaled(k3, -71.0 / 16695.0)
      ..addScaled(k4, 71.0 / 1920.0)
      ..addScaled(k5, -17253.0 / 339200.0)
      ..addScaled(k6, 22.0 / 525.0)
      ..addScaled(k7, -1.0 / 40.0)
      ..scaleInPlace(step);

    var maxErrorRatio = 0.0;
    for (var i = 0; i < y.length; i++) {
      final y5i = y5.getUnchecked(i);
      if (!y5i.isFinite) {
        maxErrorRatio = double.infinity;
        break;
      }
      final sc =
          absoluteTolerance +
          relativeTolerance * math.max(y.getUnchecked(i).abs(), y5i.abs());
      final ratio = errorVec.getUnchecked(i).abs() / sc;
      if (ratio.isNaN) {
        maxErrorRatio = double.infinity;
        break;
      }
      if (ratio > maxErrorRatio) maxErrorRatio = ratio;
    }

    if (maxErrorRatio <= 1.0) {
      final nextTime = truncated ? tEnd : currentTime + step;
      DormandPrinceSegment? seg;
      if (events.isNotEmpty || recordDense) {
        seg = DormandPrinceSegment(
          currentTime,
          nextTime,
          y.copy(),
          y5.copy(),
          k1,
          k3,
          k4,
          k5,
          k6,
          k7,
        );
      }

      if (events.isNotEmpty) {
        final scan = detectStepEvents(
          segment: seg!,
          events: events,
          prevValues: eventValues,
          direction: direction,
          occurrences: occurrences,
        );
        eventValues = scan.nextValues;
        if (scan.terminated) {
          final tTerm = scan.terminalTime!;
          final yTerm = scan.terminalState!;
          if (recordDense) {
            segments!.add(
              CubicHermiteSegment(
                currentTime,
                tTerm,
                y.copy(),
                yTerm.copy(),
                k1,
                f(tTerm, yTerm),
              ),
            );
          }
          currentTime = tTerm;
          y = yTerm;
          tList.add(currentTime);
          yList.add(y.copy());
          terminated = true;
          break;
        }
      }

      if (recordDense) {
        segments!.add(seg!);
      }
      currentTime = nextTime;
      y = y5;
      k1 = k7;
      tList.add(currentTime);
      yList.add(y.copy());
    } else if (!truncated && step.abs() <= minStep * (1.0 + 1e-12)) {
      break;
    } else if (truncated && step.abs() <= 1e-15) {
      break;
    }

    var factor =
        0.9 * math.pow(maxErrorRatio > 0.0 ? 1.0 / maxErrorRatio : 10.0, 0.2);
    factor = math.max(0.2, math.min(5.0, factor));
    final lowerStepBound = truncated ? math.min(minStep, 1e-15) : minStep;
    step =
        direction *
        math.min(maxStep, math.max(lowerStepBound, (step * factor).abs()));
  }

  final dense = recordDense
      ? OdeDenseOutput(
          segments!.isNotEmpty
              ? segments
              : [
                  CubicHermiteSegment(
                    t0,
                    t0,
                    y0.copy(),
                    y0.copy(),
                    y0.scale(0.0),
                    y0.scale(0.0),
                  ),
                ],
        )
      : null;
  final converged = terminated || (tEnd - currentTime).abs() <= timeTol;
  return (
    solution: OdeSolution.dense(
      tList,
      yList,
      dense?.evaluate,
      events: occurrences,
      converged: converged,
    ),
    denseOutput: dense,
  );
}

_SolverResult _bdf2({
  required Vector<double> Function(double t, Vector<double> y) f,
  required double t0,
  required double tEnd,
  required Vector<double> y0,
  required double initialStep,
  required double relativeTolerance,
  required double absoluteTolerance,
  required double minStep,
  required double maxStep,
  required int maxSteps,
  required double timeTol,
  required bool recordDense,
  required List<OdeEvent> events,
  Matrix<double> Function(double t, Vector<double> y)? jacobian,
  Matrix<double>? massMatrix,
  int maxNewtonIters = 20,
}) {
  final tList = <double>[t0];
  final yList = <Vector<double>>[y0.copy()];
  final segments = recordDense ? <DenseSegment>[] : null;
  final occurrences = <OdeEventOccurrence>[];

  final direction = tEnd >= t0 ? 1.0 : -1.0;
  var step =
      direction * math.min(maxStep, math.max(minStep, initialStep.abs()));
  final dim = y0.length;

  var currentTime = t0;
  var stepCount = 0;
  var allStepsConverged = true;
  var terminated = false;
  var eventValues = [for (final ev in events) ev.condition(currentTime, y0)];

  Vector<double>? cachedFN;
  Vector<double>? cachedFPrev;

  // Step 1: implicit trapezoidal rule
  while ((tEnd - currentTime) * direction > timeTol &&
      stepCount < maxSteps &&
      tList.length < 2 &&
      !terminated) {
    stepCount++;
    var truncated = false;
    if ((currentTime + step - tEnd) * direction > 0.0) {
      step = tEnd - currentTime;
      truncated = true;
    }
    final t1 = truncated ? tEnd : currentTime + step;
    final f0 = f(currentTime, y0);
    var y1 = massMatrix != null ? y0.copy() : y0 + f0.scale(step);
    final gamma = massMatrix != null ? step : step * 0.5;

    var stepConverged = false;
    Matrix<double>? mat;
    for (var iter = 0; iter < maxNewtonIters; iter++) {
      final f1 = f(t1, y1);
      final residual = massMatrix != null
          ? massMatrix.apply(y1 - y0) - f1.scale(gamma)
          : y1 - y0 - (f0 + f1).scale(gamma);
      final resNorm = residual.norm();
      if (!resNorm.isFinite) break;
      final newtonTol =
          0.1 * (absoluteTolerance + relativeTolerance * y1.norm());
      if (massMatrix == null && resNorm < newtonTol) {
        stepConverged = true;
        break;
      }

      if (mat == null || iter >= 5) {
        final jac =
            jacobian?.call(t1, y1) ??
            calculus.jacobian((v) => f(t1, v), y1, step: 1e-6);
        mat = Matrix<double>.generate(dim, dim, (r, c) {
          final mEntry = massMatrix != null
              ? massMatrix.getUnchecked(r, c)
              : (r == c ? 1.0 : 0.0);
          return mEntry - gamma * jac.getUnchecked(r, c);
        }, type: DataType.float64);
      }

      final Vector<double> delta;
      try {
        delta = mat.solveVector(-residual);
      } on StateError {
        break;
      }
      if (!_isFiniteVector(delta)) break;
      y1 += delta;
      if (delta.norm() < newtonTol) {
        stepConverged = true;
        break;
      }
    }

    if (!stepConverged) {
      if (step.abs() <= minStep * (1.0 + 1e-12)) {
        allStepsConverged = false;
        break;
      }
      step = direction * math.max(minStep, step.abs() * 0.5);
      continue;
    }

    final f1Final = f(t1, y1);
    var errorVec = (f1Final - f0)..scaleInPlace(0.5 * step.abs());
    if (massMatrix != null && mat != null) {
      try {
        errorVec = mat.solveVector(errorVec);
      } on StateError {
        // Keep raw residual estimate if factorization is singular.
      }
    }
    var maxErrorRatio = 0.0;
    for (var i = 0; i < dim; i++) {
      final y1i = y1.getUnchecked(i);
      if (!y1i.isFinite) {
        maxErrorRatio = double.infinity;
        break;
      }
      final sc =
          absoluteTolerance +
          relativeTolerance * math.max(y0.getUnchecked(i).abs(), y1i.abs());
      final ratio = errorVec.getUnchecked(i).abs() / sc;
      if (ratio.isNaN) {
        maxErrorRatio = double.infinity;
        break;
      }
      if (ratio > maxErrorRatio) maxErrorRatio = ratio;
    }

    if (maxErrorRatio <= 1.0) {
      if (events.isNotEmpty || recordDense) {
        final slope0 = massMatrix != null
            ? (y1 - y0).scale(1.0 / (t1 - currentTime))
            : f0;
        final slope1 = massMatrix != null ? slope0 : f1Final;
        final seg = CubicHermiteSegment(
          currentTime,
          t1,
          y0.copy(),
          y1.copy(),
          slope0,
          slope1,
        );
        if (events.isNotEmpty) {
          final scan = detectStepEvents(
            segment: seg,
            events: events,
            prevValues: eventValues,
            direction: direction,
            occurrences: occurrences,
          );
          eventValues = scan.nextValues;
          if (scan.terminated) {
            final tTerm = scan.terminalTime!;
            final yTerm = scan.terminalState!;
            if (recordDense) {
              segments!.add(
                CubicHermiteSegment(
                  currentTime,
                  tTerm,
                  y0.copy(),
                  yTerm.copy(),
                  f0,
                  f(tTerm, yTerm),
                ),
              );
            }
            currentTime = tTerm;
            tList.add(currentTime);
            yList.add(yTerm.copy());
            terminated = true;
            break;
          }
        }
        if (recordDense) {
          segments!.add(seg);
        }
      }
      currentTime = t1;
      tList.add(currentTime);
      yList.add(y1.copy());
      cachedFPrev = f0;
      cachedFN = f1Final;
      var factor =
          0.9 *
          math.pow(maxErrorRatio > 0.0 ? 1.0 / maxErrorRatio : 10.0, 1.0 / 2.0);
      factor = math.max(0.2, math.min(5.0, factor));
      step =
          direction * math.min(maxStep, math.max(minStep, step.abs() * factor));
    } else {
      if (step.abs() <= minStep * (1.0 + 1e-12)) {
        allStepsConverged = false;
        break;
      }
      step = direction * math.max(minStep, step.abs() * 0.5);
    }
  }

  if (tList.length < 2 || terminated) {
    final dense = recordDense && segments != null && segments.isNotEmpty
        ? OdeDenseOutput(segments)
        : null;
    final reachedEnd = terminated || (tEnd - currentTime).abs() <= timeTol;
    return (
      solution: OdeSolution.dense(
        tList,
        yList,
        dense?.evaluate,
        events: occurrences,
        converged: reachedEnd && allStepsConverged,
      ),
      denseOutput: dense,
    );
  }

  // Subsequent steps: adaptive BDF2
  double? cachedGamma;
  Matrix<double>? cachedMat;
  var fPrev = cachedFPrev!;
  var fN = cachedFN!;

  while ((tEnd - currentTime) * direction > timeTol &&
      stepCount < maxSteps &&
      !terminated) {
    stepCount++;
    var truncated = false;
    if ((currentTime + step - tEnd) * direction > 0.0) {
      step = tEnd - currentTime;
      truncated = true;
    }
    final tNext = truncated ? tEnd : currentTime + step;
    final yN = yList[yList.length - 1];
    final yPrev = yList[yList.length - 2];

    final hPrev = tList[tList.length - 1] - tList[tList.length - 2];
    final omega = step / hPrev;
    final alpha = (1.0 + omega) * (1.0 + omega) / (1.0 + 2.0 * omega);
    final beta = (omega * omega) / (1.0 + 2.0 * omega);
    final gamma = ((1.0 + omega) / (1.0 + 2.0 * omega)) * step;

    final yPredictor = yN.scale(1.0 + omega) - yPrev.scale(omega);
    var yNext = yPredictor.copy();

    final needJacobian =
        cachedMat == null ||
        cachedGamma == null ||
        (cachedGamma - gamma).abs() > 0.2 * gamma.abs();
    if (needJacobian) {
      final jac =
          jacobian?.call(tNext, yPredictor) ??
          calculus.jacobian((v) => f(tNext, v), yPredictor, step: 1e-6);
      cachedGamma = gamma;
      cachedMat = Matrix<double>.generate(dim, dim, (r, c) {
        final mEntry = massMatrix != null
            ? massMatrix.getUnchecked(r, c)
            : (r == c ? 1.0 : 0.0);
        return mEntry - gamma * jac.getUnchecked(r, c);
      }, type: DataType.float64);
    }

    var stepConverged = false;
    for (var iter = 0; iter < maxNewtonIters; iter++) {
      final fNext = f(tNext, yNext);
      final stateDiff = yNext - yN.scale(alpha) + yPrev.scale(beta);
      final residual =
          (massMatrix != null ? massMatrix.apply(stateDiff) : stateDiff) -
          fNext.scale(gamma);
      final resNorm = residual.norm();
      if (!resNorm.isFinite) break;
      final newtonTol =
          0.1 * (absoluteTolerance + relativeTolerance * yNext.norm());
      if (massMatrix == null && resNorm < newtonTol) {
        stepConverged = true;
        break;
      }

      if (iter >= 3) {
        final jac =
            jacobian?.call(tNext, yNext) ??
            calculus.jacobian((v) => f(tNext, v), yNext, step: 1e-6);
        cachedMat = Matrix<double>.generate(dim, dim, (r, c) {
          final mEntry = massMatrix != null
              ? massMatrix.getUnchecked(r, c)
              : (r == c ? 1.0 : 0.0);
          return mEntry - gamma * jac.getUnchecked(r, c);
        }, type: DataType.float64);
      }

      final Vector<double> delta;
      try {
        delta = cachedMat!.solveVector(-residual);
      } on StateError {
        break;
      }
      if (!_isFiniteVector(delta)) break;
      yNext += delta;
      if (delta.norm() < newtonTol) {
        stepConverged = true;
        break;
      }
    }

    if (!stepConverged) {
      if (step.abs() <= minStep * (1.0 + 1e-12)) {
        allStepsConverged = false;
        break;
      }
      step = direction * math.max(minStep, step.abs() * 0.5);
      cachedMat = null;
      continue;
    }

    final fNextFinal = f(tNext, yNext);
    final d2f = fNextFinal - fN.scale(1.0 + omega) + fPrev.scale(omega);
    var errorVec = d2f..scaleInPlace((2.0 / 9.0) * step.abs());
    if (massMatrix != null && cachedMat != null) {
      try {
        errorVec = cachedMat.solveVector(errorVec);
      } on StateError {
        // Keep raw estimate if factorization is singular.
      }
    }

    var maxErrorRatio = 0.0;
    for (var i = 0; i < dim; i++) {
      final yNextI = yNext.getUnchecked(i);
      if (!yNextI.isFinite) {
        maxErrorRatio = double.infinity;
        break;
      }
      final sc =
          absoluteTolerance +
          relativeTolerance * math.max(yN.getUnchecked(i).abs(), yNextI.abs());
      final ratio = errorVec.getUnchecked(i).abs() / sc;
      if (ratio.isNaN) {
        maxErrorRatio = double.infinity;
        break;
      }
      if (ratio > maxErrorRatio) maxErrorRatio = ratio;
    }

    if (maxErrorRatio <= 1.0) {
      if (events.isNotEmpty || recordDense) {
        final slopeN = massMatrix != null
            ? (yNext - yN).scale(1.0 / (tNext - currentTime))
            : fN;
        final slopeNext = massMatrix != null ? slopeN : fNextFinal;
        final seg = CubicHermiteSegment(
          currentTime,
          tNext,
          yN.copy(),
          yNext.copy(),
          slopeN,
          slopeNext,
        );
        if (events.isNotEmpty) {
          final scan = detectStepEvents(
            segment: seg,
            events: events,
            prevValues: eventValues,
            direction: direction,
            occurrences: occurrences,
          );
          eventValues = scan.nextValues;
          if (scan.terminated) {
            final tTerm = scan.terminalTime!;
            final yTerm = scan.terminalState!;
            if (recordDense) {
              segments!.add(
                CubicHermiteSegment(
                  currentTime,
                  tTerm,
                  yN.copy(),
                  yTerm.copy(),
                  fN,
                  f(tTerm, yTerm),
                ),
              );
            }
            currentTime = tTerm;
            tList.add(currentTime);
            yList.add(yTerm.copy());
            terminated = true;
            break;
          }
        }
        if (recordDense) {
          segments!.add(seg);
        }
      }
      currentTime = tNext;
      tList.add(currentTime);
      yList.add(yNext.copy());
      fPrev = fN;
      fN = fNextFinal;
    } else if (!truncated && step.abs() <= minStep * (1.0 + 1e-12)) {
      allStepsConverged = false;
      break;
    } else if (truncated && step.abs() <= 1e-15) {
      break;
    }

    var factor =
        0.9 *
        math.pow(maxErrorRatio > 0.0 ? 1.0 / maxErrorRatio : 10.0, 1.0 / 3.0);
    factor = math.max(0.2, math.min(5.0, factor));
    final lowerStepBound = truncated ? math.min(minStep, 1e-15) : minStep;
    step =
        direction *
        math.min(maxStep, math.max(lowerStepBound, step.abs() * factor));
  }

  final dense = recordDense
      ? OdeDenseOutput(
          segments!.isNotEmpty
              ? segments
              : [
                  CubicHermiteSegment(
                    t0,
                    t0,
                    y0.copy(),
                    y0.copy(),
                    y0.scale(0.0),
                    y0.scale(0.0),
                  ),
                ],
        )
      : null;
  final reachedEnd = terminated || (tEnd - currentTime).abs() <= timeTol;
  return (
    solution: OdeSolution.dense(
      tList,
      yList,
      dense?.evaluate,
      events: occurrences,
      converged: reachedEnd && allStepsConverged,
    ),
    denseOutput: dense,
  );
}

bool _isFiniteVector(Vector<double> v) {
  for (var i = 0; i < v.length; i++) {
    if (!v.getUnchecked(i).isFinite) return false;
  }
  return true;
}
