import 'dart:math' as math;

import '../../linear/decomposition/lu.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import '../calculus/gradient.dart' as calculus;
import 'optimization_types.dart';

/// Minimizes a differentiable scalar function [fn] subject to box bounds
/// `l <= x <= u` via active-set Limited-Memory BFGS (L-BFGS-B).
///
/// Uses Byrd-Lu-Nocedal-Zhu compact limited-memory Hessian updates combined with
/// exact generalized Cauchy-point active-set identification, Woodbury free-
/// subspace minimization, and projected backtracking Armijo line search. Unlike
/// nonlinear boundary transformations, active box constraints are attained
/// directly without asymptotic distortion.
///
/// Throws [ArgumentError] if [initialPoint] is empty, [bounds] length disagrees
/// with problem dimension, any bound is `NaN` or satisfies `lower > upper`, or
/// solver parameters are invalid.
({
  Vector<double> point,
  double value,
  double gradientNorm,
  int iterations,
  bool converged,
})
lbfgsB(
  double Function(Vector<double>) fn,
  Vector<double> initialPoint, {
  Vector<double> Function(Vector<double>)? gradient,
  List<BoxBound>? bounds,
  int memorySize = 7,
  double tolerance = 1e-8,
  int maxIterations = 500,
}) {
  final n = initialPoint.length;
  if (n == 0) {
    throw ArgumentError('Initial point cannot be empty.');
  }
  if (tolerance <= 0.0 || !tolerance.isFinite) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite.',
    );
  }
  if (maxIterations <= 0) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'Max iterations must be positive.',
    );
  }
  if (memorySize <= 0) {
    throw ArgumentError.value(
      memorySize,
      'memorySize',
      'Memory size must be positive.',
    );
  }
  if (bounds != null && bounds.isNotEmpty && bounds.length != n) {
    throw ArgumentError(
      'Bounds length (${bounds.length}) must match initial point dimension ($n).',
    );
  }

  final lower = List<double>.filled(n, double.negativeInfinity);
  final upper = List<double>.filled(n, double.infinity);
  for (var i = 0; i < n; i++) {
    if (bounds != null && bounds.isNotEmpty) {
      final lo = bounds[i].lower;
      final hi = bounds[i].upper;
      if (lo != null) {
        if (lo.isNaN || lo == double.infinity) {
          throw ArgumentError.value(
            lo,
            'bounds[$i].lower',
            'Lower bound cannot be NaN or +infinity.',
          );
        }
        lower[i] = lo;
      }
      if (hi != null) {
        if (hi.isNaN || hi == double.negativeInfinity) {
          throw ArgumentError.value(
            hi,
            'bounds[$i].upper',
            'Upper bound cannot be NaN or -infinity.',
          );
        }
        upper[i] = hi;
      }
      if (lower[i] > upper[i]) {
        throw ArgumentError(
          'Lower bound (${lower[i]}) must be <= upper bound (${upper[i]}) at coordinate $i.',
        );
      }
    }
  }

  final gradFn =
      gradient ?? ((Vector<double> vec) => calculus.gradient(fn, vec));

  Vector<double> clampVec(Vector<double> v) => Vector<double>.generate(
    n,
    (i) => _clamp(v.getUnchecked(i), lower[i], upper[i]),
    type: DataType.float64,
  );

  var x = clampVec(initialPoint);
  var fx = fn(x);
  var grad = gradFn(x);

  final sHist = <Vector<double>>[];
  final yHist = <Vector<double>>[];
  var theta = 1.0;

  double projectedGradInfNorm(Vector<double> pos, Vector<double> g) {
    var maxNorm = 0.0;
    for (var i = 0; i < n; i++) {
      final xi = pos.getUnchecked(i);
      final gi = g.getUnchecked(i);
      if (!gi.isFinite) return double.infinity;
      final pg = (xi - _clamp(xi - gi, lower[i], upper[i])).abs();
      if (pg > maxNorm) maxNorm = pg;
    }
    return maxNorm;
  }

  var iter = 0;
  for (; iter < maxIterations; iter++) {
    final pgNorm = projectedGradInfNorm(x, grad);
    if (!fx.isFinite || !pgNorm.isFinite) {
      return (
        point: x,
        value: fx,
        gradientNorm: pgNorm,
        iterations: iter,
        converged: false,
      );
    }
    if (pgNorm <= tolerance) {
      return (
        point: x,
        value: fx,
        gradientNorm: pgNorm,
        iterations: iter,
        converged: true,
      );
    }

    final compact = _buildCompactModel(sHist, yHist, theta, n);
    final cauchy = _computeCauchyPoint(
      x: x,
      g: grad,
      lower: lower,
      upper: upper,
      compact: compact,
    );
    final xBar = _subspaceMinimize(
      x: x,
      g: grad,
      xCauchy: cauchy.xCauchy,
      cVec: cauchy.cVec,
      lower: lower,
      upper: upper,
      compact: compact,
    );

    var dir = xBar - x;
    final slope = grad.dot(dir);
    if (!slope.isFinite || slope >= 0.0) {
      final dCauchy = cauchy.xCauchy - x;
      final sCauchy = grad.dot(dCauchy);
      if (sCauchy.isFinite && sCauchy < 0.0) {
        dir = dCauchy;
      } else {
        dir = Vector<double>.generate(
          n,
          (i) =>
              _clamp(
                x.getUnchecked(i) - grad.getUnchecked(i),
                lower[i],
                upper[i],
              ) -
              x.getUnchecked(i),
          type: DataType.float64,
        );
      }
    }

    const c1 = 1e-4;
    var alpha = 1.0;
    var xNext = clampVec(x + dir);
    var step = xNext - x;
    var fxNext = fn(xNext);
    var armijoSlope = grad.dot(step);

    while ((!fxNext.isFinite || fxNext > fx + c1 * armijoSlope) &&
        alpha > 1e-14) {
      alpha *= 0.5;
      xNext = clampVec(x + dir.scale(alpha));
      step = xNext - x;
      fxNext = fn(xNext);
      armijoSlope = grad.dot(step);
    }

    if (!fxNext.isFinite || (fxNext > fx && step.norm() < 1e-15)) {
      return (
        point: x,
        value: fx,
        gradientNorm: pgNorm,
        iterations: iter,
        converged: false,
      );
    }

    final gradNext = gradFn(xNext);
    final yVec = gradNext - grad;
    final ys = yVec.dot(step);
    final yy = yVec.dot(yVec);
    final curBound = 1e-12 * yVec.norm() * step.norm();
    if (ys.isFinite && yy.isFinite && ys > 0.0 && ys > curBound && yy > 0.0) {
      if (sHist.length >= memorySize) {
        sHist.removeAt(0);
        yHist.removeAt(0);
      }
      sHist.add(step);
      yHist.add(yVec);
      theta = yy / ys;
    }

    x = xNext;
    fx = fxNext;
    grad = gradNext;
  }

  final finalPg = projectedGradInfNorm(x, grad);
  return (
    point: x,
    value: fx,
    gradientNorm: finalPg,
    iterations: iter,
    converged: fx.isFinite && finalPg <= tolerance,
  );
}

class _CompactModel {
  const new({
    required this.k,
    required this.theta,
    required this.wCols,
    required this.mInv,
    required this.m,
  });

  final int k; // number of pairs; W has 2*k columns
  final double theta;
  final List<Vector<double>> wCols; // length 2*k, each length n
  final Matrix<double>? mInv; // 2k x 2k
  final Matrix<double>? m; // 2k x 2k
}

_CompactModel _buildCompactModel(
  List<Vector<double>> sHist,
  List<Vector<double>> yHist,
  double theta,
  int n,
) {
  final k = sHist.length;
  if (k == 0) {
    return _CompactModel(
      k: 0,
      theta: theta,
      wCols: const [],
      mInv: null,
      m: null,
    );
  }
  final mDim = 2 * k;
  final wCols = <Vector<double>>[
    for (var j = 0; j < k; j++) yHist[j],
    for (var j = 0; j < k; j++) sHist[j].scale(theta),
  ];

  // Build M^{-1} = [-D, L^T; L, theta * S^T S].
  final mInv = Matrix<double>.filled(mDim, mDim, 0.0, type: DataType.float64);
  for (var i = 0; i < k; i++) {
    mInv.setUnchecked(i, i, -sHist[i].dot(yHist[i]));
    for (var j = 0; j < k; j++) {
      if (i > j) {
        final sij = sHist[i].dot(yHist[j]);
        mInv.setUnchecked(k + i, j, sij);
        mInv.setUnchecked(j, k + i, sij);
      }
      final ss = theta * sHist[i].dot(sHist[j]);
      mInv.setUnchecked(k + i, k + j, ss);
    }
  }

  final lu = LUDecomposition<double>(mInv);
  if (!lu.isNonsingular) {
    return _CompactModel(
      k: 0,
      theta: theta,
      wCols: const [],
      mInv: null,
      m: null,
    );
  }
  return _CompactModel(
    k: k,
    theta: theta,
    wCols: wCols,
    mInv: mInv,
    m: lu.inverse,
  );
}

({Vector<double> xCauchy, Vector<double> cVec}) _computeCauchyPoint({
  required Vector<double> x,
  required Vector<double> g,
  required List<double> lower,
  required List<double> upper,
  required _CompactModel compact,
}) {
  final n = x.length;
  final mDim = 2 * compact.k;
  final xC = x.copy();
  final d = List<double>.filled(n, 0.0);
  final breaks = <({int index, double t})>[];

  for (var i = 0; i < n; i++) {
    final xi = x.getUnchecked(i);
    final gi = g.getUnchecked(i);
    final lo = lower[i];
    final hi = upper[i];
    if (gi > 0.0) {
      if (lo.isFinite) {
        if (xi > lo) {
          d[i] = -gi;
          breaks.add((index: i, t: (xi - lo) / gi));
        }
      } else {
        d[i] = -gi;
      }
    } else if (gi < 0.0) {
      if (hi.isFinite) {
        if (xi < hi) {
          d[i] = -gi;
          breaks.add((index: i, t: (xi - hi) / gi));
        }
      } else {
        d[i] = -gi;
      }
    } else {
      final stuckLow = xi <= lo && lo.isFinite;
      final stuckHigh = xi >= hi && hi.isFinite;
      if (!stuckLow && !stuckHigh) {
        d[i] = 0.0;
      }
    }
  }

  breaks.sort((a, b) => a.t.compareTo(b.t));

  final p = List<double>.filled(mDim, 0.0);
  final c = List<double>.filled(mDim, 0.0);
  for (var mIdx = 0; mIdx < mDim; mIdx++) {
    final col = compact.wCols[mIdx];
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      sum += col.getUnchecked(i) * d[i];
    }
    p[mIdx] = sum;
  }

  var tPrev = 0.0;
  var cursor = 0;

  while (true) {
    // Exact quadratic derivative f'(tau) = f1 + tau * f2 along [tPrev, tNext].
    var gDotD = 0.0;
    var zDotD = 0.0;
    var dDotD = 0.0;
    for (var i = 0; i < n; i++) {
      final di = d[i];
      if (di == 0.0) continue;
      gDotD += g.getUnchecked(i) * di;
      zDotD += (xC.getUnchecked(i) - x.getUnchecked(i)) * di;
      dDotD += di * di;
    }
    if (dDotD == 0.0) break;

    var f1 = gDotD + compact.theta * zDotD;
    var f2 = compact.theta * dDotD;
    if (mDim > 0 && compact.m != null) {
      final mMat = compact.m!;
      for (var r = 0; r < mDim; r++) {
        var mc = 0.0;
        var mp = 0.0;
        for (var col = 0; col < mDim; col++) {
          final mij = mMat.getUnchecked(r, col);
          mc += mij * c[col];
          mp += mij * p[col];
        }
        f1 -= p[r] * mc;
        f2 -= p[r] * mp;
      }
    }

    final tNext = cursor < breaks.length ? breaks[cursor].t : double.infinity;
    final dt = tNext - tPrev;
    final dtMin = f2 > 0.0 ? -f1 / f2 : (f1 < 0.0 ? dt : 0.0);

    if (f1 >= 0.0) {
      break;
    }
    if (dtMin < dt) {
      final stepTau = math.max(0.0, dtMin);
      for (var i = 0; i < n; i++) {
        if (d[i] != 0.0) {
          xC.setUnchecked(
            i,
            _clamp(xC.getUnchecked(i) + stepTau * d[i], lower[i], upper[i]),
          );
        }
      }
      for (var mIdx = 0; mIdx < mDim; mIdx++) {
        c[mIdx] += stepTau * p[mIdx];
      }
      break;
    }

    if (!tNext.isFinite) break;

    // Advance cleanly to breakpoint tNext and zero newly bound coordinates.
    for (var i = 0; i < n; i++) {
      if (d[i] != 0.0) {
        xC.setUnchecked(
          i,
          _clamp(xC.getUnchecked(i) + dt * d[i], lower[i], upper[i]),
        );
      }
    }
    for (var mIdx = 0; mIdx < mDim; mIdx++) {
      c[mIdx] += dt * p[mIdx];
    }

    while (cursor < breaks.length &&
        (breaks[cursor].t - tNext).abs() <= 1e-15) {
      final idx = breaks[cursor].index;
      final gi = g.getUnchecked(idx);
      xC.setUnchecked(idx, gi > 0.0 ? lower[idx] : upper[idx]);
      final dOld = d[idx];
      d[idx] = 0.0;
      for (var mIdx = 0; mIdx < mDim; mIdx++) {
        p[mIdx] -= compact.wCols[mIdx].getUnchecked(idx) * dOld;
      }
      cursor++;
    }
    tPrev = tNext;
  }

  return (
    xCauchy: xC,
    cVec: Vector<double>.fromList(c, type: DataType.float64),
  );
}

Vector<double> _subspaceMinimize({
  required Vector<double> x,
  required Vector<double> g,
  required Vector<double> xCauchy,
  required Vector<double> cVec,
  required List<double> lower,
  required List<double> upper,
  required _CompactModel compact,
}) {
  final n = x.length;
  final freeIdx = <int>[];
  for (var i = 0; i < n; i++) {
    final xi = xCauchy.getUnchecked(i);
    final atLo = lower[i].isFinite && xi <= lower[i] + 1e-15;
    final atHi = upper[i].isFinite && xi >= upper[i] - 1e-15;
    if (!atLo && !atHi) {
      freeIdx.add(i);
    }
  }
  final fCount = freeIdx.length;
  if (fCount == 0) return xCauchy;

  final mDim = 2 * compact.k;
  final mC = List<double>.filled(mDim, 0.0);
  if (mDim > 0 && compact.m != null) {
    final mMat = compact.m!;
    for (var r = 0; r < mDim; r++) {
      var s = 0.0;
      for (var col = 0; col < mDim; col++) {
        s += mMat.getUnchecked(r, col) * cVec.getUnchecked(col);
      }
      mC[r] = s;
    }
  }

  // Compute reduced gradient r_F = Z^T (g + B (xCauchy - x)).
  final rF = List<double>.filled(fCount, 0.0);
  for (var kIdx = 0; kIdx < fCount; kIdx++) {
    final i = freeIdx[kIdx];
    var val =
        g.getUnchecked(i) +
        compact.theta * (xCauchy.getUnchecked(i) - x.getUnchecked(i));
    for (var mIdx = 0; mIdx < mDim; mIdx++) {
      val -= compact.wCols[mIdx].getUnchecked(i) * mC[mIdx];
    }
    rF[kIdx] = val;
  }

  final invTheta = 1.0 / compact.theta;
  final dF = List<double>.generate(fCount, (idx) => -invTheta * rF[idx]);

  if (mDim > 0 && compact.mInv != null) {
    final mInv = compact.mInv!;
    final wtR = Vector<double>.filled(mDim, 0.0, type: DataType.float64);
    for (var mIdx = 0; mIdx < mDim; mIdx++) {
      final col = compact.wCols[mIdx];
      var s = 0.0;
      for (var kIdx = 0; kIdx < fCount; kIdx++) {
        s += col.getUnchecked(freeIdx[kIdx]) * rF[kIdx];
      }
      wtR.setUnchecked(mIdx, s);
    }

    // Build N_sys = M^{-1} - (1/theta) * W_F^T W_F.
    final nSys = Matrix<double>.filled(mDim, mDim, 0.0, type: DataType.float64);
    for (var a = 0; a < mDim; a++) {
      final colA = compact.wCols[a];
      for (var b = a; b < mDim; b++) {
        final colB = compact.wCols[b];
        var dotFree = 0.0;
        for (var kIdx = 0; kIdx < fCount; kIdx++) {
          final i = freeIdx[kIdx];
          dotFree += colA.getUnchecked(i) * colB.getUnchecked(i);
        }
        final va = mInv.getUnchecked(a, b) - invTheta * dotFree;
        nSys.setUnchecked(a, b, va);
        if (b != a) {
          nSys.setUnchecked(b, a, mInv.getUnchecked(b, a) - invTheta * dotFree);
        }
      }
    }

    final lu = LUDecomposition<double>(nSys);
    if (lu.isNonsingular) {
      final v = lu.solveVector(wtR);
      final candidate = List<double>.of(dF);
      final invTheta2 = invTheta * invTheta;
      var slope = 0.0;
      var allFinite = true;
      for (var kIdx = 0; kIdx < fCount; kIdx++) {
        final i = freeIdx[kIdx];
        var correction = 0.0;
        for (var mIdx = 0; mIdx < mDim; mIdx++) {
          correction +=
              compact.wCols[mIdx].getUnchecked(i) * v.getUnchecked(mIdx);
        }
        candidate[kIdx] -= invTheta2 * correction;
        if (!candidate[kIdx].isFinite) {
          allFinite = false;
          break;
        }
        slope += rF[kIdx] * candidate[kIdx];
      }
      if (allFinite && slope < 0.0) {
        for (var kIdx = 0; kIdx < fCount; kIdx++) {
          dF[kIdx] = candidate[kIdx];
        }
      }
    }
  }

  var alphaSub = 1.0;
  for (var kIdx = 0; kIdx < fCount; kIdx++) {
    final i = freeIdx[kIdx];
    final di = dF[kIdx];
    final xi = xCauchy.getUnchecked(i);
    if (di < 0.0 && lower[i].isFinite) {
      alphaSub = math.min(alphaSub, (lower[i] - xi) / di);
    } else if (di > 0.0 && upper[i].isFinite) {
      alphaSub = math.min(alphaSub, (upper[i] - xi) / di);
    }
  }
  alphaSub = math.max(0.0, alphaSub);

  final xBar = xCauchy.copy();
  for (var kIdx = 0; kIdx < fCount; kIdx++) {
    final i = freeIdx[kIdx];
    xBar.setUnchecked(
      i,
      _clamp(xCauchy.getUnchecked(i) + alphaSub * dF[kIdx], lower[i], upper[i]),
    );
  }
  return xBar;
}

double _clamp(double value, double lo, double hi) {
  if (value < lo) return lo;
  if (value > hi) return hi;
  return value;
}
