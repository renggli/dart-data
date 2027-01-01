import 'dart:math' as math;

import '../../linear/decomposition/lu.dart';
import '../../linear/sparse/coo_matrix.dart';
import '../../linear/sparse/sparse_lu.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';

/// Solution of a two-point ODE boundary-value problem returned by [solveBvp].
final class BvpSolution {
  /// Creates a BVP solution on mesh [x] with nodal states [y] and derivatives
  /// [yp].
  new({
    required List<double> x,
    required List<Vector<double>> y,
    required List<Vector<double>> yp,
    required this.maxResidual,
    required this.iterations,
    required this.converged,
  }) : x = List<double>.unmodifiable(x),
       y = List<Vector<double>>.unmodifiable(y),
       yp = List<Vector<double>>.unmodifiable(yp);

  /// Strictly increasing mesh nodes `[a, ..., b]`.
  final List<double> x;

  /// Nodal state vectors `y(x_k)`.
  final List<Vector<double>> y;

  /// Nodal derivative vectors `y'(x_k) = f(x_k, y(x_k))`.
  final List<Vector<double>> yp;

  /// Maximum estimated relative collocation residual across all mesh intervals.
  final double maxResidual;

  /// Number of mesh-adaptation iterations performed.
  final int iterations;

  /// Whether the solver converged within the requested tolerance.
  final bool converged;

  /// Evaluates the continuous 4th-order cubic Hermite collocation polynomial at
  /// [xEval] within `[x.first, x.last]`.
  Vector<double> at(double xEval) {
    final a = x.first;
    final b = x.last;
    if (!xEval.isFinite || xEval < a - 1e-12 || xEval > b + 1e-12) {
      throw RangeError('Evaluation point $xEval is outside domain [$a, $b].');
    }
    final clamped = xEval.clamp(a, b);
    var lo = 0;
    var hi = x.length - 2;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (x[mid] <= clamped) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return _evalHermite(
      x[lo],
      x[lo + 1],
      y[lo],
      y[lo + 1],
      yp[lo],
      yp[lo + 1],
      clamped,
    );
  }
}

/// Solves a two-point first-order ODE boundary-value problem
/// `dy/dx = f(x, y)` on `[x.first, x.last]` subject to boundary conditions
/// `bc(y(a), y(b)) = 0` using 4th-order Lobatto IIIA collocation with damped
/// Newton-Raphson and adaptive mesh refinement.
///
/// [x] specifies the initial strictly increasing mesh nodes (at least 2), and
/// [yGuess] supplies an initial state guess at each mesh node (`yGuess.length == x.length`).
///
/// Throws [ArgumentError] on invalid mesh, empty or mismatched initial guess,
/// or non-positive tolerances / limits.
///
/// ```dart
/// // Solve y'' + y = 0 with y(0) = 0, y(pi / 2) = 1 => y(x) = sin(x).
/// final mesh = linearSpaced(0.0, math.pi / 2, count: 6).toList();
/// final guess = [for (var i = 0; i < mesh.length; i++) Vector.fromList([0.5, 0.5])];
/// final sol = solveBvp(
///   f: (x, y) => Vector.fromList([y[1], -y[0]]),
///   bc: (ya, yb) => Vector.fromList([ya[0], yb[0] - 1.0]),
///   x: mesh,
///   yGuess: guess,
/// );
/// print(sol.at(math.pi / 6)[0]); // ~0.5
/// ```
BvpSolution solveBvp({
  required Vector<double> Function(double x, Vector<double> y) f,
  required Vector<double> Function(Vector<double> ya, Vector<double> yb) bc,
  required List<double> x,
  required List<Vector<double>> yGuess,
  double tolerance = 1e-6,
  int maxNodes = 1000,
  int maxIterations = 25,
}) {
  if (x.length < 2) {
    throw ArgumentError('Initial mesh x must contain at least 2 nodes.');
  }
  for (var i = 0; i < x.length; i++) {
    if (!x[i].isFinite) {
      throw ArgumentError('Mesh node x[$i] must be finite.');
    }
    if (i > 0 && x[i] <= x[i - 1]) {
      throw ArgumentError('Mesh nodes x must be strictly increasing.');
    }
  }
  if (yGuess.length != x.length) {
    throw ArgumentError(
      'yGuess length (${yGuess.length}) must match mesh length (${x.length}).',
    );
  }
  final n = yGuess.first.length;
  if (n == 0) {
    throw ArgumentError('State dimension cannot be empty.');
  }
  for (var i = 0; i < yGuess.length; i++) {
    if (yGuess[i].length != n) {
      throw ArgumentError(
        'yGuess[$i] length (${yGuess[i].length}) must match state dimension ($n).',
      );
    }
  }
  if (!tolerance.isFinite || tolerance <= 0.0) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite.',
    );
  }
  if (maxNodes < x.length) {
    throw ArgumentError.value(
      maxNodes,
      'maxNodes',
      'maxNodes must be >= initial mesh length (${x.length}).',
    );
  }
  if (maxIterations < 1) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'maxIterations must be >= 1.',
    );
  }

  var mesh = List<double>.of(x);
  var states = [for (final v in yGuess) v.copy()];
  var maxRes = double.infinity;
  var converged = false;
  var iterations = 0;

  for (var outer = 1; outer <= maxIterations; outer++) {
    iterations = outer;
    final newtonOk = _solveCollocationNewton(
      f: f,
      bc: bc,
      mesh: mesh,
      states: states,
      n: n,
      tol: tolerance * 0.1,
    );

    final fNodes = [
      for (var k = 0; k < mesh.length; k++) f(mesh[k], states[k]),
    ];
    final intervalResiduals = _estimateCollocationResiduals(
      f,
      mesh,
      states,
      fNodes,
      n,
    );
    maxRes = 0.0;
    for (final r in intervalResiduals) {
      if (r > maxRes) maxRes = r;
    }

    if (newtonOk && maxRes <= tolerance) {
      converged = true;
      return BvpSolution(
        x: mesh,
        y: states,
        yp: fNodes,
        maxResidual: maxRes,
        iterations: iterations,
        converged: true,
      );
    }

    // Refine intervals exceeding tolerance.
    final nextMesh = <double>[mesh.first];
    final nextStates = <Vector<double>>[states.first.copy()];
    var added = 0;
    for (var k = 0; k < mesh.length - 1; k++) {
      final r = intervalResiduals[k];
      final x0 = mesh[k];
      final x1 = mesh[k + 1];
      final sub = r > tolerance ? (r > 100.0 * tolerance ? 3 : 2) : 1;
      if (sub > 1 &&
          nextMesh.length + sub + (mesh.length - 1 - k) <= maxNodes) {
        added += sub - 1;
        for (var s = 1; s < sub; s++) {
          final xs = x0 + (x1 - x0) * (s / sub);
          nextMesh.add(xs);
          nextStates.add(
            _evalHermite(
              x0,
              x1,
              states[k],
              states[k + 1],
              fNodes[k],
              fNodes[k + 1],
              xs,
            ),
          );
        }
      }
      nextMesh.add(x1);
      nextStates.add(states[k + 1].copy());
    }

    if (added == 0) {
      return BvpSolution(
        x: mesh,
        y: states,
        yp: fNodes,
        maxResidual: maxRes,
        iterations: iterations,
        converged: converged,
      );
    }
    mesh = nextMesh;
    states = nextStates;
  }

  final fFinal = [for (var k = 0; k < mesh.length; k++) f(mesh[k], states[k])];
  return BvpSolution(
    x: mesh,
    y: states,
    yp: fFinal,
    maxResidual: maxRes,
    iterations: iterations,
    converged: converged,
  );
}

bool _solveCollocationNewton({
  required Vector<double> Function(double x, Vector<double> y) f,
  required Vector<double> Function(Vector<double> ya, Vector<double> yb) bc,
  required List<double> mesh,
  required List<Vector<double>> states,
  required int n,
  required double tol,
}) {
  final m = mesh.length;
  final total = m * n;
  const maxNewton = 25;

  for (var iter = 0; iter < maxNewton; iter++) {
    final res = _collocationResidual(f, bc, mesh, states, n);
    final resNorm = res.norm();
    if (!resNorm.isFinite) return false;
    if (resNorm <= tol) return true;

    final delta = _solveCollocationLinearStep(f, bc, mesh, states, res, n);
    if (delta == null) return false;

    // Backtracking line search to guarantee residual decrease.
    var alpha = 1.0;
    var accepted = false;
    while (alpha >= 1e-4) {
      final trial = [
        for (var k = 0; k < m; k++)
          Vector<double>.generate(
            n,
            (i) =>
                states[k].getUnchecked(i) +
                alpha * delta.getUnchecked(k * n + i),
            type: DataType.float64,
          ),
      ];
      final trialRes = _collocationResidual(f, bc, mesh, trial, n);
      final trialNorm = trialRes.norm();
      if (trialNorm.isFinite &&
          (trialNorm < (1.0 - 1e-4 * alpha) * resNorm || trialNorm <= tol)) {
        for (var k = 0; k < m; k++) {
          states[k] = trial[k];
        }
        accepted = true;
        if (trialNorm <= tol || alpha * delta.norm() <= tol * (1.0 + total)) {
          return trialNorm <= math.max(tol * 10.0, 1e-9);
        }
        break;
      }
      alpha *= 0.5;
    }
    if (!accepted) return resNorm <= math.max(tol * 100.0, 1e-7);
  }
  return _collocationResidual(f, bc, mesh, states, n).norm() <=
      math.max(tol * 10.0, 1e-8);
}

Vector<double> _collocationResidual(
  Vector<double> Function(double x, Vector<double> y) f,
  Vector<double> Function(Vector<double> ya, Vector<double> yb) bc,
  List<double> mesh,
  List<Vector<double>> states,
  int n,
) {
  final m = mesh.length;
  final out = Vector<double>.filled(m * n, 0.0, type: DataType.float64);
  final fNodes = [for (var k = 0; k < m; k++) f(mesh[k], states[k])];

  for (var k = 0; k < m - 1; k++) {
    final h = mesh[k + 1] - mesh[k];
    final yk = states[k];
    final yk1 = states[k + 1];
    final fk = fNodes[k];
    final fk1 = fNodes[k + 1];
    final yMid = Vector<double>.generate(
      n,
      (i) =>
          0.5 * (yk.getUnchecked(i) + yk1.getUnchecked(i)) +
          (h / 8.0) * (fk.getUnchecked(i) - fk1.getUnchecked(i)),
      type: DataType.float64,
    );
    final fMid = f(mesh[k] + 0.5 * h, yMid);
    final rowOff = k * n;
    for (var i = 0; i < n; i++) {
      final phi =
          yk1.getUnchecked(i) -
          yk.getUnchecked(i) -
          (h / 6.0) *
              (fk.getUnchecked(i) +
                  4.0 * fMid.getUnchecked(i) +
                  fk1.getUnchecked(i));
      out.setUnchecked(rowOff + i, phi);
    }
  }

  final bcRes = bc(states.first, states.last);
  final bcOff = (m - 1) * n;
  for (var i = 0; i < n; i++) {
    out.setUnchecked(bcOff + i, bcRes.getUnchecked(i));
  }
  return out;
}

Vector<double>? _solveCollocationLinearStep(
  Vector<double> Function(double x, Vector<double> y) f,
  Vector<double> Function(Vector<double> ya, Vector<double> yb) bc,
  List<double> mesh,
  List<Vector<double>> states,
  Vector<double> baseRes,
  int n,
) {
  final m = mesh.length;
  final total = m * n;
  const eps = 1e-7;

  // Assemble sparse block-bidiagonal + boundary Jacobian via local finite
  // differences (O(m * n^2) work instead of O(m^2 * n^2)).
  final fNodes = [for (var k = 0; k < m; k++) f(mesh[k], states[k])];
  final rowIndices = <int>[];
  final colIndices = <int>[];
  final values = <double>[];
  void addEntry(int r, int c, double v) {
    if (v != 0.0) {
      rowIndices.add(r);
      colIndices.add(c);
      values.add(v);
    }
  }

  Vector<double> evalIntervalPhi(
    int k,
    Vector<double> y0,
    Vector<double> y1,
    Vector<double> f0,
    Vector<double> f1,
  ) {
    final h = mesh[k + 1] - mesh[k];
    final yMid = Vector<double>.generate(
      n,
      (i) =>
          0.5 * (y0.getUnchecked(i) + y1.getUnchecked(i)) +
          (h / 8.0) * (f0.getUnchecked(i) - f1.getUnchecked(i)),
      type: DataType.float64,
    );
    final fMid = f(mesh[k] + 0.5 * h, yMid);
    return Vector<double>.generate(
      n,
      (i) =>
          y1.getUnchecked(i) -
          y0.getUnchecked(i) -
          (h / 6.0) *
              (f0.getUnchecked(i) +
                  4.0 * fMid.getUnchecked(i) +
                  f1.getUnchecked(i)),
      type: DataType.float64,
    );
  }

  for (var k = 0; k < m - 1; k++) {
    final rowOff = k * n;
    final y0 = states[k];
    final y1 = states[k + 1];
    final f0 = fNodes[k];
    final f1 = fNodes[k + 1];
    final basePhi = Vector<double>.generate(
      n,
      (i) => baseRes.getUnchecked(rowOff + i),
      type: DataType.float64,
    );

    // Block dPhi_k / dy_k.
    for (var j = 0; j < n; j++) {
      final step = eps * math.max(1.0, y0.getUnchecked(j).abs());
      final yp = y0.copy()..setUnchecked(j, y0.getUnchecked(j) + step);
      final fp = f(mesh[k], yp);
      final phiP = evalIntervalPhi(k, yp, y1, fp, f1);
      for (var i = 0; i < n; i++) {
        final d = (phiP.getUnchecked(i) - basePhi.getUnchecked(i)) / step;
        addEntry(rowOff + i, k * n + j, d);
      }
    }
    // Block dPhi_k / dy_{k+1}.
    for (var j = 0; j < n; j++) {
      final step = eps * math.max(1.0, y1.getUnchecked(j).abs());
      final yp = y1.copy()..setUnchecked(j, y1.getUnchecked(j) + step);
      final fp = f(mesh[k + 1], yp);
      final phiP = evalIntervalPhi(k, y0, yp, f0, fp);
      for (var i = 0; i < n; i++) {
        final d = (phiP.getUnchecked(i) - basePhi.getUnchecked(i)) / step;
        addEntry(rowOff + i, (k + 1) * n + j, d);
      }
    }
  }

  // Boundary condition blocks dbc / dya and dbc / dyb.
  final bcOff = (m - 1) * n;
  final baseBc = Vector<double>.generate(
    n,
    (i) => baseRes.getUnchecked(bcOff + i),
    type: DataType.float64,
  );
  final ya = states.first;
  final yb = states.last;
  for (var j = 0; j < n; j++) {
    final stepA = eps * math.max(1.0, ya.getUnchecked(j).abs());
    final yaP = ya.copy()..setUnchecked(j, ya.getUnchecked(j) + stepA);
    final bcA = bc(yaP, yb);
    for (var i = 0; i < n; i++) {
      final d = (bcA.getUnchecked(i) - baseBc.getUnchecked(i)) / stepA;
      addEntry(bcOff + i, j, d);
    }

    final stepB = eps * math.max(1.0, yb.getUnchecked(j).abs());
    final ybP = yb.copy()..setUnchecked(j, yb.getUnchecked(j) + stepB);
    final bcB = bc(ya, ybP);
    for (var i = 0; i < n; i++) {
      final d = (bcB.getUnchecked(i) - baseBc.getUnchecked(i)) / stepB;
      addEntry(bcOff + i, (m - 1) * n + j, d);
    }
  }

  final coo = CooMatrix<double>(
    rowCount: total,
    columnCount: total,
    rowIndices: rowIndices,
    columnIndices: colIndices,
    values: values,
    type: DataType.float64,
  );
  final negRes = baseRes.scale(-1.0);
  try {
    if (total <= 48) {
      final dense = coo.toDense();
      final lu = LuDecomposition<double>(dense);
      if (!lu.isNonsingular) return null;
      return lu.solveVector(negRes);
    }
    final csc = coo.toCsc();
    final slu = SparseLuDecomposition(csc);
    return slu.solveVector(negRes);
  } on StateError {
    return null;
  }
}

List<double> _estimateCollocationResiduals(
  Vector<double> Function(double x, Vector<double> y) f,
  List<double> mesh,
  List<Vector<double>> states,
  List<Vector<double>> fNodes,
  int n,
) {
  // 5-point Lobatto quadrature interior points: 0.5 ± sqrt(3/20).
  final offset = math.sqrt(3.0 / 20.0);
  final s1 = 0.5 - offset;
  final s2 = 0.5 + offset;
  const wLobatto = 5.0 / 12.0; // weight of each interior point on [0, 1].

  final residuals = List<double>.filled(mesh.length - 1, 0.0);
  for (var k = 0; k < mesh.length - 1; k++) {
    final x0 = mesh[k];
    final x1 = mesh[k + 1];
    final h = x1 - x0;
    final y0 = states[k];
    final y1 = states[k + 1];
    final f0 = fNodes[k];
    final f1 = fNodes[k + 1];

    var rmsSq = 0.0;
    for (final s in [s1, s2]) {
      final xs = x0 + s * h;
      final ys = _evalHermite(x0, x1, y0, y1, f0, f1, xs);
      final yps = _evalHermiteDerivative(x0, x1, y0, y1, f0, f1, xs);
      final fs = f(xs, ys);
      for (var i = 0; i < n; i++) {
        final diff = yps.getUnchecked(i) - fs.getUnchecked(i);
        final scale = 1.0 + fs.getUnchecked(i).abs();
        final rel = diff / scale;
        rmsSq += wLobatto * h * rel * rel;
      }
    }
    residuals[k] = math.sqrt(rmsSq / n);
  }
  return residuals;
}

Vector<double> _evalHermite(
  double x0,
  double x1,
  Vector<double> y0,
  Vector<double> y1,
  Vector<double> f0,
  Vector<double> f1,
  double x,
) {
  final h = x1 - x0;
  final t = (x - x0) / h;
  final t2 = t * t;
  final t3 = t2 * t;
  final h00 = 2.0 * t3 - 3.0 * t2 + 1.0;
  final h10 = t3 - 2.0 * t2 + t;
  final h01 = -2.0 * t3 + 3.0 * t2;
  final h11 = t3 - t2;
  return Vector<double>.generate(
    y0.length,
    (i) =>
        h00 * y0.getUnchecked(i) +
        h10 * h * f0.getUnchecked(i) +
        h01 * y1.getUnchecked(i) +
        h11 * h * f1.getUnchecked(i),
    type: DataType.float64,
  );
}

Vector<double> _evalHermiteDerivative(
  double x0,
  double x1,
  Vector<double> y0,
  Vector<double> y1,
  Vector<double> f0,
  Vector<double> f1,
  double x,
) {
  final h = x1 - x0;
  final t = (x - x0) / h;
  final t2 = t * t;
  final dh00 = (6.0 * t2 - 6.0 * t) / h;
  final dh10 = 3.0 * t2 - 4.0 * t + 1.0;
  final dh01 = (-6.0 * t2 + 6.0 * t) / h;
  final dh11 = 3.0 * t2 - 2.0 * t;
  return Vector<double>.generate(
    y0.length,
    (i) =>
        dh00 * y0.getUnchecked(i) +
        dh10 * f0.getUnchecked(i) +
        dh01 * y1.getUnchecked(i) +
        dh11 * f1.getUnchecked(i),
    type: DataType.float64,
  );
}
