import 'dart:math' as math;

import '../../linear/decomposition/lu.dart';
import '../../linear/decomposition/svd.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import 'linear_program.dart';
import 'optimization_types.dart';

/// Termination status of [solveQuadraticProgram].
enum QuadraticProgramStatus {
  /// A finite KKT-optimal feasible solution was found.
  optimal,

  /// No feasible point satisfies all linear constraints and bounds.
  infeasible,

  /// The quadratic objective is unbounded below over the feasible region.
  unbounded,

  /// The solver reached `maxIterations` before certifying optimality.
  iterationLimit,
}

/// Solution returned by [solveQuadraticProgram].
final class QuadraticProgramResult {
  /// Creates a quadratic programming result.
  const new({
    required this.status,
    required this.iterations,
    this.point,
    this.value,
  });

  /// Solver termination status.
  final QuadraticProgramStatus status;

  /// Optimal primal vector when [isOptimal] is `true`, otherwise `null`.
  final Vector<double>? point;

  /// Optimal objective value `0.5 * x^T * hessian * x + linear^T * x` when
  /// [isOptimal] is `true`, otherwise `null`.
  final double? value;

  /// Total active-set iterations executed.
  final int iterations;

  /// Whether [status] is [QuadraticProgramStatus.optimal].
  bool get isOptimal => status == QuadraticProgramStatus.optimal;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuadraticProgramResult &&
          other.status == status &&
          other.point == point &&
          other.value == value &&
          other.iterations == iterations;

  @override
  int get hashCode => Object.hash(status, point, value, iterations);

  @override
  String toString() =>
      'QuadraticProgramResult(status: $status, value: $value, iterations: $iterations)';
}

/// Solves a convex quadratic programming problem using a primal active-set
/// algorithm initialized via two-phase revised simplex feasibility:
///
/// `minimize    0.5 * x^T * hessian * x + linear^T * x`
/// `subject to  inequalityMatrix * x <= inequalityBounds`
/// `            equalityMatrix * x == equalityValues`
/// `            bounds[j].lower <= x[j] <= bounds[j].upper`
///
/// [hessian] must be a symmetric positive-definite (or positive-semidefinite)
/// `n x n` Hessian matrix; `0.5 * (hessian + hessian^T)` is used internally.
/// When [bounds] is omitted, variables are unbounded `(-infinity, +infinity)`.
///
/// Throws [ArgumentError] on empty/non-finite inputs, mismatched dimensions, or
/// invalid parameters.
///
/// ```dart
/// // Minimize (x - 2)^2 + (y - 2)^2 subject to x + y <= 2, x >= 0, y >= 0.
/// final hessian = Matrix<double>.fromRows([
///   [2.0, 0.0],
///   [0.0, 2.0],
/// ]);
/// final linear = Vector<double>.fromList([-4.0, -4.0]);
/// final res = solveQuadraticProgram(
///   hessian: hessian,
///   linear: linear,
///   inequalityMatrix: Matrix<double>.fromRows([
///     [1.0, 1.0],
///   ]),
///   inequalityBounds: Vector<double>.fromList([2.0]),
///   bounds: const [BoxBound(lower: 0.0), BoxBound(lower: 0.0)],
/// );
/// print(res.point); // [1.0, 1.0]
/// ```
QuadraticProgramResult solveQuadraticProgram({
  required Matrix<double> hessian,
  required Vector<double> linear,
  Matrix<double>? inequalityMatrix,
  Vector<double>? inequalityBounds,
  Matrix<double>? equalityMatrix,
  Vector<double>? equalityValues,
  List<BoxBound>? bounds,
  double tolerance = 1e-9,
  int maxIterations = 500,
}) {
  final q = hessian;
  final c = linear;
  final n = c.length;
  if (n == 0) {
    throw ArgumentError('Linear objective vector cannot be empty.');
  }
  if (q.rowCount != n || q.columnCount != n) {
    throw ArgumentError(
      'Hessian matrix must be $n x $n, got ${q.rowCount} x ${q.columnCount}.',
    );
  }
  for (var i = 0; i < n; i++) {
    if (!c.getUnchecked(i).isFinite) {
      throw ArgumentError('Linear objective entry linear[$i] must be finite.');
    }
    for (var j = 0; j < n; j++) {
      if (!q.getUnchecked(i, j).isFinite) {
        throw ArgumentError('Hessian entry hessian[$i, $j] must be finite.');
      }
    }
  }
  if ((inequalityMatrix == null) != (inequalityBounds == null)) {
    throw ArgumentError(
      'Both inequalityMatrix and inequalityBounds must be provided together.',
    );
  }
  if ((equalityMatrix == null) != (equalityValues == null)) {
    throw ArgumentError(
      'Both equalityMatrix and equalityValues must be provided together.',
    );
  }
  if (inequalityMatrix != null &&
      (inequalityMatrix.columnCount != n ||
          inequalityMatrix.rowCount != inequalityBounds!.length)) {
    throw ArgumentError(
      'inequalityMatrix (${inequalityMatrix.rowCount} x ${inequalityMatrix.columnCount}) and inequalityBounds (${inequalityBounds!.length}) dimensions are incompatible with n = $n.',
    );
  }
  if (equalityMatrix != null &&
      (equalityMatrix.columnCount != n ||
          equalityMatrix.rowCount != equalityValues!.length)) {
    throw ArgumentError(
      'equalityMatrix (${equalityMatrix.rowCount} x ${equalityMatrix.columnCount}) and equalityValues (${equalityValues!.length}) dimensions are incompatible with n = $n.',
    );
  }
  if (bounds != null && bounds.length != n) {
    throw ArgumentError(
      'bounds length (${bounds.length}) must match dimension n ($n).',
    );
  }
  if (!tolerance.isFinite || tolerance <= 0.0) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite.',
    );
  }
  if (maxIterations < 1) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'maxIterations must be >= 1.',
    );
  }

  // Symmetrize Q.
  final qSym = Matrix<double>.generate(
    n,
    n,
    (r, col) => 0.5 * (q.getUnchecked(r, col) + q.getUnchecked(col, r)),
    type: DataType.float64,
  );

  // Collect unified equality rows (a_i^T x == b_i) and inequality rows
  // (a_i^T x <= b_i).
  final eqRows = <List<double>>[];
  final eqRhs = <double>[];
  final ineqRows = <List<double>>[];
  final ineqRhs = <double>[];

  if (equalityMatrix != null && equalityValues != null) {
    for (var r = 0; r < equalityMatrix.rowCount; r++) {
      eqRows.add([
        for (var j = 0; j < n; j++) equalityMatrix.getUnchecked(r, j),
      ]);
      eqRhs.add(equalityValues.getUnchecked(r));
    }
  }
  if (inequalityMatrix != null && inequalityBounds != null) {
    for (var r = 0; r < inequalityMatrix.rowCount; r++) {
      ineqRows.add([
        for (var j = 0; j < n; j++) inequalityMatrix.getUnchecked(r, j),
      ]);
      ineqRhs.add(inequalityBounds.getUnchecked(r));
    }
  }
  if (bounds != null) {
    for (var j = 0; j < n; j++) {
      final lo = bounds[j].lower;
      final hi = bounds[j].upper;
      if (lo != null && hi != null && lo > hi + tolerance) {
        return const QuadraticProgramResult(
          status: QuadraticProgramStatus.infeasible,
          iterations: 0,
        );
      }
      if (lo != null && hi != null && (hi - lo).abs() <= tolerance) {
        final row = List<double>.filled(n, 0.0);
        row[j] = 1.0;
        eqRows.add(row);
        eqRhs.add(0.5 * (lo + hi));
      } else {
        if (hi != null && hi.isFinite) {
          final row = List<double>.filled(n, 0.0);
          row[j] = 1.0;
          ineqRows.add(row);
          ineqRhs.add(hi);
        }
        if (lo != null && lo.isFinite) {
          final row = List<double>.filled(n, 0.0);
          row[j] = -1.0;
          ineqRows.add(row);
          ineqRhs.add(-lo);
        }
      }
    }
  }

  double evalObj(Vector<double> x) {
    final qx = qSym.apply(x);
    var quad = 0.0;
    var lin = 0.0;
    for (var i = 0; i < n; i++) {
      final xi = x.getUnchecked(i);
      quad += xi * qx.getUnchecked(i);
      lin += c.getUnchecked(i) * xi;
    }
    return 0.5 * quad + lin;
  }

  // Fast path: unconstrained QP.
  if (eqRows.isEmpty && ineqRows.isEmpty) {
    final lu = LuDecomposition<double>(qSym);
    final Vector<double> xOpt;
    if (lu.isNonsingular) {
      xOpt = lu.solveVector(c.scale(-1.0));
    } else {
      // Positive-semidefinite Q: finite minimum exists iff Q * x = -c is
      // consistent (c in range(Q)).
      final svd = SingularValueDecomposition(qSym);
      final s = svd.s;
      final sMax = s.length > 0 ? s.getUnchecked(0).abs() : 0.0;
      final cutoff = sMax * 1e-12;
      final u = svd.u;
      final v = svd.v;
      final xBuf = List<double>.filled(n, 0.0);
      for (var k = 0; k < s.length; k++) {
        final sk = s.getUnchecked(k);
        if (sk.abs() <= cutoff) continue;
        var utNegC = 0.0;
        for (var i = 0; i < n; i++) {
          utNegC -= u.getUnchecked(i, k) * c.getUnchecked(i);
        }
        final coeff = utNegC / sk;
        for (var i = 0; i < n; i++) {
          xBuf[i] += coeff * v.getUnchecked(i, k);
        }
      }
      xOpt = Vector<double>.fromList(xBuf, type: DataType.float64);
      final residual = (qSym.apply(xOpt) + c).norm();
      if (residual > tolerance * (1.0 + c.norm())) {
        return const QuadraticProgramResult(
          status: QuadraticProgramStatus.unbounded,
          iterations: 1,
        );
      }
    }
    return QuadraticProgramResult(
      status: QuadraticProgramStatus.optimal,
      point: xOpt,
      value: evalObj(xOpt),
      iterations: 1,
    );
  }

  // Phase I: Find an initial feasible point via linear programming.
  final lpBounds = bounds ?? List<BoxBound>.filled(n, const BoxBound());
  final lpRes = solveLinearProgram(
    objective: Vector<double>.filled(n, 0.0, type: DataType.float64),
    inequalityMatrix: inequalityMatrix,
    inequalityBounds: inequalityBounds,
    equalityMatrix: equalityMatrix,
    equalityValues: equalityValues,
    bounds: lpBounds,
    tolerance: tolerance,
  );
  if (lpRes.status == LinearProgramStatus.infeasible) {
    return const QuadraticProgramResult(
      status: QuadraticProgramStatus.infeasible,
      iterations: 0,
    );
  }
  if (lpRes.point == null) {
    return const QuadraticProgramResult(
      status: QuadraticProgramStatus.iterationLimit,
      iterations: 0,
    );
  }

  var x = lpRes.point!.copy();

  // Build linearly independent subset of equality rows plus active inequality
  // rows into the initial working set.
  final activeEqIndices = <int>[];
  final workingBasis = <List<double>>[];
  for (var i = 0; i < eqRows.length; i++) {
    if (_isIndependentRow(workingBasis, eqRows[i], tolerance)) {
      activeEqIndices.add(i);
      workingBasis.add(eqRows[i]);
    }
  }
  final activeIneq = <int>[];
  for (var i = 0; i < ineqRows.length; i++) {
    final gap = ineqRhs[i] - _rowDot(ineqRows[i], x);
    if (gap.abs() <= tolerance * math.max(1.0, ineqRhs[i].abs())) {
      if (_isIndependentRow(workingBasis, ineqRows[i], tolerance)) {
        activeIneq.add(i);
        workingBasis.add(ineqRows[i]);
      }
    }
  }

  final nEq = activeEqIndices.length;

  for (var iter = 1; iter <= maxIterations; iter++) {
    final g = qSym.apply(x) + c;
    final mWork = nEq + activeIneq.length;
    final workRows = <List<double>>[
      for (final idx in activeEqIndices) eqRows[idx],
      for (final idx in activeIneq) ineqRows[idx],
    ];

    // Solve KKT system: [[Q, A_W^T], [A_W, 0]] * [p; lambda] = [-g; 0].
    final kktSize = n + mWork;
    final kkt = Matrix<double>.filled(
      kktSize,
      kktSize,
      0.0,
      type: DataType.float64,
    );
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        kkt.setUnchecked(i, j, qSym.getUnchecked(i, j));
      }
    }
    for (var r = 0; r < mWork; r++) {
      final row = workRows[r];
      for (var j = 0; j < n; j++) {
        kkt.setUnchecked(j, n + r, row[j]);
        kkt.setUnchecked(n + r, j, row[j]);
      }
    }
    final rhs = Vector<double>.filled(kktSize, 0.0, type: DataType.float64);
    for (var i = 0; i < n; i++) {
      rhs.setUnchecked(i, -g.getUnchecked(i));
    }

    final lu = LuDecomposition<double>(kkt);
    if (!lu.isNonsingular) {
      // Fall back to small Levenberg regularization on Q for semidefinite Q.
      for (var i = 0; i < n; i++) {
        kkt.setUnchecked(i, i, kkt.getUnchecked(i, i) + 1e-12);
      }
    }
    final luReg = lu.isNonsingular ? lu : LuDecomposition<double>(kkt);
    if (!luReg.isNonsingular) {
      return const QuadraticProgramResult(
        status: QuadraticProgramStatus.unbounded,
        iterations: 0,
      );
    }
    final sol = luReg.solveVector(rhs);
    final p = Vector<double>.generate(
      n,
      sol.getUnchecked,
      type: DataType.float64,
    );

    final pNorm = p.norm();
    if (pNorm <= tolerance * (1.0 + x.norm())) {
      // Check inequality Lagrange multipliers (for a_i^T x <= b_i, KKT
      // stationarity g + sum lambda_i a_i = 0 requires lambda_i >= 0).
      var minMult = -tolerance;
      var dropPos = -1;
      for (var k = 0; k < activeIneq.length; k++) {
        final mult = sol.getUnchecked(n + nEq + k);
        if (mult < minMult) {
          minMult = mult;
          dropPos = k;
        }
      }
      if (dropPos < 0) {
        return QuadraticProgramResult(
          status: QuadraticProgramStatus.optimal,
          point: x,
          value: evalObj(x),
          iterations: iter,
        );
      }
      activeIneq.removeAt(dropPos);
      continue;
    }

    // Check unboundedness along p when p^T Q p <= 0 and no constraint blocks p.
    final qp = qSym.apply(p);
    var pQp = 0.0;
    for (var i = 0; i < n; i++) {
      pQp += p.getUnchecked(i) * qp.getUnchecked(i);
    }

    // Compute maximum feasible step alpha in [0, 1] (or unbounded if pQp <= 0).
    var alpha = pQp > tolerance ? 1.0 : double.infinity;
    var blockingIdx = -1;
    final activeSet = activeIneq.toSet();
    for (var i = 0; i < ineqRows.length; i++) {
      if (activeSet.contains(i)) continue;
      final ap = _rowDot(ineqRows[i], p);
      if (ap > tolerance) {
        final slack = ineqRhs[i] - _rowDot(ineqRows[i], x);
        final step = math.max(0.0, slack) / ap;
        if (step < alpha) {
          alpha = step;
          blockingIdx = i;
        }
      }
    }

    if (!alpha.isFinite) {
      return QuadraticProgramResult(
        status: QuadraticProgramStatus.unbounded,
        iterations: iter,
      );
    }

    x = x + p.scale(alpha);
    if (blockingIdx >= 0 && (alpha < 1.0 || pQp <= tolerance)) {
      final basis = <List<double>>[
        for (final idx in activeEqIndices) eqRows[idx],
        for (final idx in activeIneq) ineqRows[idx],
      ];
      if (_isIndependentRow(basis, ineqRows[blockingIdx], tolerance)) {
        activeIneq.add(blockingIdx);
      }
    }
  }

  return QuadraticProgramResult(
    status: QuadraticProgramStatus.iterationLimit,
    point: x,
    value: evalObj(x),
    iterations: maxIterations,
  );
}

double _rowDot(List<double> row, Vector<double> x) {
  var sum = 0.0;
  for (var i = 0; i < row.length; i++) {
    sum += row[i] * x.getUnchecked(i);
  }
  return sum;
}

bool _isIndependentRow(
  List<List<double>> existing,
  List<double> candidate,
  double tol,
) {
  final n = candidate.length;
  if (existing.length >= n) return false;
  // Gram-Schmidt orthogonalization check.
  final ortho = <List<double>>[];
  for (final r in existing) {
    final v = List<double>.of(r);
    for (final q in ortho) {
      var dot = 0.0;
      for (var i = 0; i < n; i++) {
        dot += v[i] * q[i];
      }
      for (var i = 0; i < n; i++) {
        v[i] -= dot * q[i];
      }
    }
    var normSq = 0.0;
    for (var i = 0; i < n; i++) {
      normSq += v[i] * v[i];
    }
    if (normSq > tol * tol) {
      final inv = 1.0 / math.sqrt(normSq);
      for (var i = 0; i < n; i++) {
        v[i] *= inv;
      }
      ortho.add(v);
    }
  }
  final c = List<double>.of(candidate);
  var origNormSq = 0.0;
  for (var i = 0; i < n; i++) {
    origNormSq += c[i] * c[i];
  }
  if (origNormSq <= tol * tol) return false;
  for (final q in ortho) {
    var dot = 0.0;
    for (var i = 0; i < n; i++) {
      dot += c[i] * q[i];
    }
    for (var i = 0; i < n; i++) {
      c[i] -= dot * q[i];
    }
  }
  var remNormSq = 0.0;
  for (var i = 0; i < n; i++) {
    remNormSq += c[i] * c[i];
  }
  return math.sqrt(remNormSq) > tol * math.sqrt(origNormSq);
}
