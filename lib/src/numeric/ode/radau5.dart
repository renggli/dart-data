import 'dart:math' as math;

import '../../linear/decomposition/lu.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import '../calculus/jacobian.dart' as calculus;
import 'dense_output.dart';
import 'ode_event.dart';
import 'ode_solution.dart';

/// Result of running [solveRadau5] before optional `tEval` sampling.
typedef Radau5RawResult = ({OdeSolution solution, OdeDenseOutput? denseOutput});

/// 3-stage 5th-order implicit Radau IIA stiff ODE solver (Hairer & Wanner).
Radau5RawResult solveRadau5({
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
  Matrix<double> Function(double t, Vector<double> y)? jacobian,
  Matrix<double>? massMatrix,
  List<OdeEvent> events = const [],
}) {
  final tList = <double>[t0];
  final yList = <Vector<double>>[y0.copy()];
  final segments = recordDense ? <DenseSegment>[] : null;
  final occurrences = <OdeEventOccurrence>[];

  final dim = y0.length;
  final direction = tEnd >= t0 ? 1.0 : -1.0;
  var step =
      direction * math.min(maxStep, math.max(minStep, initialStep.abs()));

  final sqrt6 = math.sqrt(6.0);
  final c1 = (4.0 - sqrt6) / 10.0;
  final c2 = (4.0 + sqrt6) / 10.0;
  final c = [c1, c2, 1.0];

  final a = [
    [
      (88.0 - 7.0 * sqrt6) / 360.0,
      (296.0 - 169.0 * sqrt6) / 1800.0,
      (-2.0 + 3.0 * sqrt6) / 225.0,
    ],
    [
      (296.0 + 169.0 * sqrt6) / 1800.0,
      (88.0 + 7.0 * sqrt6) / 360.0,
      (-2.0 - 3.0 * sqrt6) / 225.0,
    ],
    [(16.0 - sqrt6) / 36.0, (16.0 + sqrt6) / 36.0, 1.0 / 9.0],
  ];

  // Real eigenvalue gamma of Radau IIA and Hairer-Wanner L-stable error weights.
  const gamma = 0.27488882959567734;
  const e1 = -2.762305454748599;
  const e2 = 0.379935598252729;
  const e3 = -0.09162960986522578;

  var currentTime = t0;
  var y = y0.copy();
  var f0 = f(currentTime, y);
  var eventValues = [for (final ev in events) ev.condition(currentTime, y)];

  Matrix<double>? cachedJac;
  double? luStep;
  LuDecomposition<double>? cachedStageLu;
  LuDecomposition<double>? cachedErrLu;
  Radau5Segment? prevSegment;

  const maxNewtonIters = 10;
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

    // Predictor for z = [z1, z2, z3] using previous collocation polynomial.
    final z = List<Vector<double>>.generate(3, (s) {
      if (prevSegment != null && prevSegment.t1 != prevSegment.t0) {
        final tStage = currentTime + c[s] * step;
        return prevSegment.evaluate(tStage) - y;
      }
      return massMatrix != null
          ? Vector<double>.filled(dim, 0.0, type: DataType.float64)
          : f0.scale(c[s] * step);
    });

    final needJac = cachedJac == null;
    if (needJac) {
      cachedJac =
          jacobian?.call(currentTime, y) ??
          calculus.jacobian((v) => f(currentTime, v), y, step: 1e-6);
    }
    if (needJac ||
        cachedStageLu == null ||
        cachedErrLu == null ||
        luStep == null ||
        (step - luStep).abs() > 0.2 * luStep.abs()) {
      final sysMat = Matrix<double>.filled(
        3 * dim,
        3 * dim,
        0.0,
        type: DataType.float64,
      );
      for (var s = 0; s < 3; s++) {
        for (var j = 0; j < 3; j++) {
          final coef = -step * a[s][j];
          for (var r = 0; r < dim; r++) {
            for (var col = 0; col < dim; col++) {
              final massEntry = s == j
                  ? (massMatrix != null
                        ? massMatrix.getUnchecked(r, col)
                        : (r == col ? 1.0 : 0.0))
                  : 0.0;
              sysMat.setUnchecked(
                s * dim + r,
                j * dim + col,
                massEntry + coef * cachedJac.getUnchecked(r, col),
              );
            }
          }
        }
      }
      cachedStageLu = LuDecomposition<double>(sysMat);
      final errMat = Matrix<double>.generate(dim, dim, (r, col) {
        final massEntry = massMatrix != null
            ? massMatrix.getUnchecked(r, col)
            : (r == col ? 1.0 : 0.0);
        return massEntry - step * gamma * cachedJac!.getUnchecked(r, col);
      }, type: DataType.float64);
      cachedErrLu = LuDecomposition<double>(errMat);
      luStep = step;
    }

    if (!cachedStageLu.isNonsingular || !cachedErrLu.isNonsingular) {
      if (step.abs() <= minStep * (1.0 + 1e-12)) {
        break;
      }
      cachedJac = null;
      cachedStageLu = null;
      step = direction * math.max(minStep, step.abs() * 0.5);
      continue;
    }

    final scales = [
      for (var i = 0; i < dim; i++)
        absoluteTolerance + relativeTolerance * y.getUnchecked(i).abs(),
    ];
    const newtonTol = 0.01;

    var newtonConverged = false;
    var prevDeltaNorm = double.infinity;
    final stageLu = cachedStageLu;

    for (var iter = 0; iter < maxNewtonIters; iter++) {
      final fStages = [
        f(currentTime + c[0] * step, y + z[0]),
        f(currentTime + c[1] * step, y + z[1]),
        f(currentTime + c[2] * step, y + z[2]),
      ];

      final rhs = Vector<double>.filled(3 * dim, 0.0, type: DataType.float64);
      var finiteRhs = true;
      for (var s = 0; s < 3; s++) {
        final mz = massMatrix != null ? massMatrix.apply(z[s]) : z[s];
        for (var i = 0; i < dim; i++) {
          final sumAf =
              a[s][0] * fStages[0].getUnchecked(i) +
              a[s][1] * fStages[1].getUnchecked(i) +
              a[s][2] * fStages[2].getUnchecked(i);
          final val = step * sumAf - mz.getUnchecked(i);
          if (!val.isFinite) {
            finiteRhs = false;
            break;
          }
          rhs.setUnchecked(s * dim + i, val);
        }
        if (!finiteRhs) break;
      }
      if (!finiteRhs) break;

      final delta = stageLu.solveVector(rhs);
      var deltaNormSq = 0.0;
      for (var s = 0; s < 3; s++) {
        for (var i = 0; i < dim; i++) {
          final d = delta.getUnchecked(s * dim + i);
          if (!d.isFinite) {
            deltaNormSq = double.infinity;
            break;
          }
          z[s].setUnchecked(i, z[s].getUnchecked(i) + d);
          final ratio = d / scales[i];
          deltaNormSq += ratio * ratio;
        }
      }
      if (!deltaNormSq.isFinite) break;

      final deltaNorm = math.sqrt(deltaNormSq / (3.0 * dim));
      if (iter > 0 && deltaNorm >= prevDeltaNorm) {
        // Recompute Jacobian if contraction stalls.
        if (iter == 2) {
          cachedJac =
              jacobian?.call(currentTime, y) ??
              calculus.jacobian((v) => f(currentTime, v), y, step: 1e-6);
          cachedStageLu = null;
          break;
        }
      }
      final theta = iter == 0 || prevDeltaNorm == 0.0
          ? 0.5
          : math.min(0.99, deltaNorm / prevDeltaNorm);
      final eta = theta / (1.0 - theta);
      if (deltaNorm <= newtonTol || eta * deltaNorm <= newtonTol) {
        newtonConverged = true;
        break;
      }
      prevDeltaNorm = deltaNorm;
    }

    if (!newtonConverged) {
      if (step.abs() <= minStep * (1.0 + 1e-12)) {
        break;
      }
      cachedJac = null;
      cachedStageLu = null;
      step = direction * math.max(minStep, step.abs() * 0.5);
      continue;
    }

    // Embedded L-stable error estimate:
    // (M - gamma*h*J) * err = gamma*h*f0 + M * (e1*z1 + e2*z2 + e3*z3).
    final zComb = (z[0].scale(e1))
      ..addScaled(z[1], e2)
      ..addScaled(z[2], e3);
    final errRhs = (f0.scale(gamma * step))
      ..addScaled(massMatrix != null ? massMatrix.apply(zComb) : zComb, 1.0);
    final errVec = cachedErrLu.solveVector(errRhs);

    final yNext = y + z[2];
    var errSq = 0.0;
    var finiteY = true;
    for (var i = 0; i < dim; i++) {
      final yi = yNext.getUnchecked(i);
      final ei = errVec.getUnchecked(i);
      if (!yi.isFinite || !ei.isFinite) {
        finiteY = false;
        break;
      }
      final sc =
          absoluteTolerance +
          relativeTolerance * math.max(y.getUnchecked(i).abs(), yi.abs());
      final r = ei / sc;
      errSq += r * r;
    }
    final errNorm = finiteY ? math.sqrt(errSq / dim) : double.infinity;

    if (errNorm <= 1.0) {
      final tNext = truncated ? tEnd : currentTime + step;
      final seg = Radau5Segment(
        currentTime,
        tNext,
        y.copy(),
        z[0].copy(),
        z[1].copy(),
        z[2].copy(),
      );
      prevSegment = seg;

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
              Radau5Segment(
                currentTime,
                tTerm,
                y.copy(),
                seg.evaluate(currentTime + c1 * (tTerm - currentTime)) - y,
                seg.evaluate(currentTime + c2 * (tTerm - currentTime)) - y,
                yTerm - y,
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
      currentTime = tNext;
      y = yNext;
      f0 = f(currentTime, y);
      tList.add(currentTime);
      yList.add(y.copy());

      // Refresh Jacobian on step acceptance if step failed twice earlier or normal drift.
      if (stepCount % 5 == 0) {
        cachedJac = null;
      }
    } else if (!truncated && step.abs() <= minStep * (1.0 + 1e-12)) {
      break;
    } else if (truncated && step.abs() <= 1e-15) {
      break;
    }

    var factor = 0.9 * math.pow(errNorm > 0.0 ? 1.0 / errNorm : 10.0, 0.25);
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
              : [CubicHermiteSegment(t0, t0, y0.copy(), y0.copy(), f0, f0)],
        )
      : null;
  final converged = terminated || (tEnd - currentTime).abs() <= timeTol;
  final sol = OdeSolution.dense(
    tList,
    yList,
    dense?.evaluate,
    events: occurrences,
    converged: converged,
  );
  return (solution: sol, denseOutput: dense);
}
