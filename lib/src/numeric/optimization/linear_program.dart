import 'dart:math' as math;

import '../../linear/decomposition/lu.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import 'optimization_types.dart';

/// Termination status of [solveLinearProgram].
enum LinearProgramStatus {
  /// A finite optimal feasible solution was found.
  optimal,

  /// The problem is unbounded below along an improving ray.
  unbounded,

  /// No feasible point satisfies all constraints and bounds.
  infeasible,

  /// The simplex solver reached `maxIterations` without certifying optimality.
  iterationLimit,
}

/// Solution returned by [solveLinearProgram].
class LinearProgramResult {
  /// Constructs a linear programming result.
  const new({
    required this.status,
    required this.iterations,
    this.x,
    this.objectiveValue,
  });

  /// Solver termination status.
  final LinearProgramStatus status;

  /// Optimal primal variable vector when [isOptimal] is `true`, otherwise
  /// `null`.
  final Vector<double>? x;

  /// Optimal objective value `c^T x` when [isOptimal] is `true`, otherwise
  /// `null`.
  final double? objectiveValue;

  /// Total simplex pivots executed across Phase I and Phase II.
  final int iterations;

  /// Whether [status] is [LinearProgramStatus.optimal].
  bool get isOptimal => status == LinearProgramStatus.optimal;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LinearProgramResult &&
          other.status == status &&
          other.x == x &&
          other.objectiveValue == objectiveValue &&
          other.iterations == iterations;

  @override
  int get hashCode => Object.hash(status, x, objectiveValue, iterations);

  @override
  String toString() =>
      'LinearProgramResult(status: $status, objectiveValue: $objectiveValue, iterations: $iterations)';
}

/// Solves a linear programming problem in canonical form using a two-phase
/// revised simplex algorithm with Bland's anti-cycling rule and LU basis
/// factorizations:
///
/// `minimize    c^T x`
/// `subject to  aUb * x <= bUb`
/// `            aEq * x == bEq`
/// `            bounds[j].lower <= x[j] <= bounds[j].upper`
///
/// When [bounds] is omitted, variables default to non-negative `[0, +infinity)`.
///
/// Throws [ArgumentError] on empty/non-finite inputs, mismatched dimensions,
/// invalid bounds (`NaN`, `lower == +inf`, `upper == -inf`), or non-positive
/// parameters.
LinearProgramResult solveLinearProgram({
  required Vector<double> c,
  Matrix<double>? aUb,
  Vector<double>? bUb,
  Matrix<double>? aEq,
  Vector<double>? bEq,
  List<BoxBound>? bounds,
  double tolerance = 1e-9,
  int maxIterations = 10000,
}) {
  final n = c.length;
  if (n == 0) {
    throw ArgumentError('Objective vector c cannot be empty.');
  }
  for (var j = 0; j < n; j++) {
    if (!c.getUnchecked(j).isFinite) {
      throw ArgumentError('Objective coefficient c[$j] must be finite.');
    }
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
  if ((aUb == null) != (bUb == null)) {
    throw ArgumentError('aUb and bUb must both be provided or both omitted.');
  }
  if (aUb != null && bUb != null) {
    if (aUb.colCount != n) {
      throw ArgumentError(
        'aUb column count (${aUb.colCount}) must match c length ($n).',
      );
    }
    if (aUb.rowCount != bUb.length) {
      throw ArgumentError(
        'aUb row count (${aUb.rowCount}) must match bUb length (${bUb.length}).',
      );
    }
    _checkFiniteMatrix(aUb, 'aUb');
    _checkFiniteVector(bUb, 'bUb');
  }
  if ((aEq == null) != (bEq == null)) {
    throw ArgumentError('aEq and bEq must both be provided or both omitted.');
  }
  if (aEq != null && bEq != null) {
    if (aEq.colCount != n) {
      throw ArgumentError(
        'aEq column count (${aEq.colCount}) must match c length ($n).',
      );
    }
    if (aEq.rowCount != bEq.length) {
      throw ArgumentError(
        'aEq row count (${aEq.rowCount}) must match bEq length (${bEq.length}).',
      );
    }
    _checkFiniteMatrix(aEq, 'aEq');
    _checkFiniteVector(bEq, 'bEq');
  }
  if (bounds != null && bounds.isNotEmpty && bounds.length != n) {
    throw ArgumentError(
      'Bounds length (${bounds.length}) must match variable count ($n).',
    );
  }

  final lower = List<double>.filled(n, 0.0);
  final upper = List<double>.filled(n, double.infinity);
  if (bounds != null && bounds.isNotEmpty) {
    for (var j = 0; j < n; j++) {
      final lo = bounds[j].lower;
      final hi = bounds[j].upper;
      if (lo != null) {
        if (lo.isNaN || lo == double.infinity) {
          throw ArgumentError.value(
            lo,
            'bounds[$j].lower',
            'Lower bound cannot be NaN or +infinity.',
          );
        }
        lower[j] = lo;
      } else {
        lower[j] = double.negativeInfinity;
      }
      if (hi != null) {
        if (hi.isNaN || hi == double.negativeInfinity) {
          throw ArgumentError.value(
            hi,
            'bounds[$j].upper',
            'Upper bound cannot be NaN or -infinity.',
          );
        }
        upper[j] = hi;
      } else {
        upper[j] = double.infinity;
      }
      if (lower[j] > upper[j]) {
        return const LinearProgramResult(
          status: LinearProgramStatus.infeasible,
          iterations: 0,
        );
      }
    }
  }

  // Transform variables x_j -> non-negative shifted/split standard variables.
  final varMaps = <_VarMapping>[];
  final stdCosts = <double>[];
  final boundUbRows = <({int stdCol, double rhs})>[];

  for (var j = 0; j < n; j++) {
    final lo = lower[j];
    final hi = upper[j];
    final cj = c.getUnchecked(j);

    if (lo.isFinite && hi.isFinite && (hi - lo).abs() <= tolerance) {
      varMaps.add(_VarMapping.fixed(j, lo));
    } else if (lo.isFinite) {
      final idx = stdCosts.length;
      stdCosts.add(cj);
      varMaps.add(_VarMapping.shiftedLower(j, idx, lo));
      if (hi.isFinite) {
        boundUbRows.add((stdCol: idx, rhs: hi - lo));
      }
    } else if (hi.isFinite) {
      final idx = stdCosts.length;
      stdCosts.add(-cj);
      varMaps.add(_VarMapping.shiftedUpper(j, idx, hi));
    } else {
      final idxPos = stdCosts.length;
      final idxNeg = idxPos + 1;
      stdCosts.add(cj);
      stdCosts.add(-cj);
      varMaps.add(_VarMapping.free(j, idxPos, idxNeg));
    }
  }

  final nShifted = stdCosts.length;

  // Build rows from aEq, aUb, and finite upper-bound constraints z_k <= u - l.
  final rows = <List<double>>[];
  final rhs = <double>[];
  final isInequality = <bool>[];

  void addMatrixRows(Matrix<double>? mat, Vector<double>? vec, bool isUb) {
    if (mat == null || vec == null) return;
    for (var r = 0; r < mat.rowCount; r++) {
      final row = List<double>.filled(nShifted, 0.0);
      var bVal = vec.getUnchecked(r);
      for (var j = 0; j < n; j++) {
        final aij = mat.getUnchecked(r, j);
        if (aij == 0.0) continue;
        final map = varMaps[j];
        switch (map.kind) {
          case _VarKind.fixed:
            bVal -= aij * map.shift;
          case _VarKind.shiftedLower:
            bVal -= aij * map.shift;
            row[map.colA] += aij;
          case _VarKind.shiftedUpper:
            bVal -= aij * map.shift;
            row[map.colA] -= aij;
          case _VarKind.free:
            row[map.colA] += aij;
            row[map.colB] -= aij;
        }
      }
      rows.add(row);
      rhs.add(bVal);
      isInequality.add(isUb);
    }
  }

  addMatrixRows(aEq, bEq, false);
  addMatrixRows(aUb, bUb, true);
  for (final ub in boundUbRows) {
    final row = List<double>.filled(nShifted, 0.0);
    row[ub.stdCol] = 1.0;
    rows.add(row);
    rhs.add(ub.rhs);
    isInequality.add(true);
  }

  // Degenerate case: only bounds (and/or fixed variables), no row constraints.
  if (rows.isEmpty) {
    final xOpt = List<double>.filled(n, 0.0);
    for (final map in varMaps) {
      switch (map.kind) {
        case _VarKind.fixed:
          xOpt[map.origIndex] = map.shift;
        case _VarKind.shiftedLower:
          final cj = stdCosts[map.colA];
          if (cj < -tolerance) {
            return const LinearProgramResult(
              status: LinearProgramStatus.unbounded,
              iterations: 0,
            );
          }
          xOpt[map.origIndex] = map.shift;
        case _VarKind.shiftedUpper:
          final cj = stdCosts[map.colA];
          if (cj < -tolerance) {
            return const LinearProgramResult(
              status: LinearProgramStatus.unbounded,
              iterations: 0,
            );
          }
          xOpt[map.origIndex] = map.shift;
        case _VarKind.free:
          final cj = stdCosts[map.colA];
          if (cj.abs() > tolerance) {
            return const LinearProgramResult(
              status: LinearProgramStatus.unbounded,
              iterations: 0,
            );
          }
          xOpt[map.origIndex] = 0.0;
      }
    }
    final xVec = Vector<double>.fromList(xOpt, type: DataType.float64);
    return LinearProgramResult(
      status: LinearProgramStatus.optimal,
      x: xVec,
      objectiveValue: c.dot(xVec),
      iterations: 0,
    );
  }

  // Add slacks and normalize RHS >= 0.
  final m = rows.length;
  final slackCols = <int, int>{}; // row -> colIndex
  var nextCol = nShifted;
  for (var r = 0; r < m; r++) {
    if (isInequality[r]) {
      slackCols[r] = nextCol++;
    }
  }

  var basis = List<int>.filled(m, -1);
  final artificialCols = <int>[];
  final artificialRow = <int>[];
  final rowHasUnitBasis = List<bool>.filled(m, false);

  for (var r = 0; r < m; r++) {
    if (rhs[r] < 0.0) {
      rhs[r] = -rhs[r];
      final row = rows[r];
      for (var k = 0; k < row.length; k++) {
        row[k] = -row[k];
      }
      // If it was inequality, slack sign flipped to -1 (not unit +1 basis).
    } else if (isInequality[r]) {
      basis[r] = slackCols[r]!;
      rowHasUnitBasis[r] = true;
    }
  }

  for (var r = 0; r < m; r++) {
    if (!rowHasUnitBasis[r]) {
      final artCol = nextCol++;
      basis[r] = artCol;
      artificialCols.add(artCol);
      artificialRow.add(r);
    }
  }

  final totalCols = nextCol;
  final aMat = Matrix<double>.filled(m, totalCols, 0.0, type: DataType.float64);
  for (var r = 0; r < m; r++) {
    final row = rows[r];
    for (var k = 0; k < nShifted; k++) {
      aMat.setUnchecked(r, k, row[k]);
    }
    final sCol = slackCols[r];
    if (sCol != null) {
      aMat.setUnchecked(r, sCol, rowHasUnitBasis[r] ? 1.0 : -1.0);
    }
  }
  for (var idx = 0; idx < artificialCols.length; idx++) {
    aMat.setUnchecked(artificialRow[idx], artificialCols[idx], 1.0);
  }

  final activeCols = List<bool>.filled(totalCols, true);
  final nonArtCount = totalCols - artificialCols.length;
  var totalIters = 0;

  var activeRows = m;
  var bVec = List<double>.of(rhs);
  var currentAMat = aMat;

  // Phase I when artificial variables are present.
  if (artificialCols.isNotEmpty) {
    final phase1Cost = List<double>.filled(totalCols, 0.0);
    for (final aCol in artificialCols) {
      phase1Cost[aCol] = 1.0;
    }

    final p1 = _runRevisedSimplex(
      aMat: currentAMat,
      bList: bVec,
      costs: phase1Cost,
      basis: basis,
      activeCols: activeCols,
      tolerance: tolerance,
      maxIterations: maxIterations,
    );
    totalIters += p1.iterations;

    if (p1.status == LinearProgramStatus.iterationLimit) {
      return LinearProgramResult(
        status: LinearProgramStatus.iterationLimit,
        iterations: totalIters,
      );
    }

    var artSum = 0.0;
    for (var r = 0; r < activeRows; r++) {
      if (basis[r] >= nonArtCount) {
        artSum += p1.xBasic[r];
      }
    }
    var rhsScale = 1.0;
    for (final v in bVec) {
      if (v.abs() > rhsScale) rhsScale = v.abs();
    }
    if (artSum > tolerance * rhsScale) {
      return LinearProgramResult(
        status: LinearProgramStatus.infeasible,
        iterations: totalIters,
      );
    }

    // Remove remaining artificial variables from basis (pivot out or drop redundant rows).
    final keepRows = <int>[];
    for (var r = 0; r < activeRows; r++) {
      if (basis[r] < nonArtCount) {
        keepRows.add(r);
        continue;
      }

      // Build current basis to test pivot candidates in row r.
      final bMat = _extractBasisMatrix(currentAMat, basis, activeRows);
      final lu = LUDecomposition<double>(bMat);
      var pivoted = false;
      if (lu.isNonsingular) {
        for (var j = 0; j < nonArtCount; j++) {
          if (basis.contains(j)) continue;
          final colVec = Vector<double>.generate(
            activeRows,
            (rowIdx) => currentAMat.getUnchecked(rowIdx, j),
            type: DataType.float64,
          );
          final d = lu.solveVector(colVec);
          if (d.getUnchecked(r).abs() > 1e-10) {
            basis[r] = j;
            pivoted = true;
            break;
          }
        }
      }
      if (pivoted) {
        keepRows.add(r);
      }
    }

    if (keepRows.length < activeRows) {
      final newM = keepRows.length;
      final reducedA = Matrix<double>.filled(
        newM,
        nonArtCount,
        0.0,
        type: DataType.float64,
      );
      final newB = List<double>.filled(newM, 0.0);
      final newBasis = List<int>.filled(newM, 0);
      for (var ni = 0; ni < newM; ni++) {
        final oldR = keepRows[ni];
        newB[ni] = bVec[oldR];
        newBasis[ni] = basis[oldR];
        for (var col = 0; col < nonArtCount; col++) {
          reducedA.setUnchecked(ni, col, currentAMat.getUnchecked(oldR, col));
        }
      }
      currentAMat = reducedA;
      bVec = newB;
      basis = newBasis;
      activeRows = newM;
    }

    for (var aCol = nonArtCount; aCol < totalCols; aCol++) {
      activeCols[aCol] = false;
    }
  }

  // Handle edge case where all rows were redundant and dropped.
  if (activeRows == 0) {
    return _finalizeZeroBasic(
      n: n,
      nShifted: nShifted,
      stdCosts: stdCosts,
      varMaps: varMaps,
      c: c,
      tolerance: tolerance,
      totalIters: totalIters,
    );
  }

  final phase2Cost = List<double>.filled(currentAMat.colCount, 0.0);
  for (var k = 0; k < nShifted; k++) {
    phase2Cost[k] = stdCosts[k];
  }

  final p2 = _runRevisedSimplex(
    aMat: currentAMat,
    bList: bVec,
    costs: phase2Cost,
    basis: basis,
    activeCols: activeCols.sublist(0, currentAMat.colCount),
    tolerance: tolerance,
    maxIterations: maxIterations - totalIters,
  );
  totalIters += p2.iterations;

  if (p2.status != LinearProgramStatus.optimal) {
    return LinearProgramResult(status: p2.status, iterations: totalIters);
  }

  final zVals = List<double>.filled(nShifted, 0.0);
  for (var r = 0; r < activeRows; r++) {
    final col = basis[r];
    if (col < nShifted) {
      zVals[col] = math.max(0.0, p2.xBasic[r]);
    }
  }

  final xOpt = List<double>.filled(n, 0.0);
  for (final map in varMaps) {
    switch (map.kind) {
      case _VarKind.fixed:
        xOpt[map.origIndex] = map.shift;
      case _VarKind.shiftedLower:
        xOpt[map.origIndex] = map.shift + zVals[map.colA];
      case _VarKind.shiftedUpper:
        xOpt[map.origIndex] = map.shift - zVals[map.colA];
      case _VarKind.free:
        xOpt[map.origIndex] = zVals[map.colA] - zVals[map.colB];
    }
  }

  final xVec = Vector<double>.fromList(xOpt, type: DataType.float64);
  return LinearProgramResult(
    status: LinearProgramStatus.optimal,
    x: xVec,
    objectiveValue: c.dot(xVec),
    iterations: totalIters,
  );
}

LinearProgramResult _finalizeZeroBasic({
  required int n,
  required int nShifted,
  required List<double> stdCosts,
  required List<_VarMapping> varMaps,
  required Vector<double> c,
  required double tolerance,
  required int totalIters,
}) {
  final xOpt = List<double>.filled(n, 0.0);
  for (final map in varMaps) {
    switch (map.kind) {
      case _VarKind.fixed:
        xOpt[map.origIndex] = map.shift;
      case _VarKind.shiftedLower:
      case _VarKind.shiftedUpper:
        if (stdCosts[map.colA] < -tolerance) {
          return LinearProgramResult(
            status: LinearProgramStatus.unbounded,
            iterations: totalIters,
          );
        }
        xOpt[map.origIndex] = map.shift;
      case _VarKind.free:
        if (stdCosts[map.colA].abs() > tolerance) {
          return LinearProgramResult(
            status: LinearProgramStatus.unbounded,
            iterations: totalIters,
          );
        }
        xOpt[map.origIndex] = 0.0;
    }
  }
  final xVec = Vector<double>.fromList(xOpt, type: DataType.float64);
  return LinearProgramResult(
    status: LinearProgramStatus.optimal,
    x: xVec,
    objectiveValue: c.dot(xVec),
    iterations: totalIters,
  );
}

({LinearProgramStatus status, List<double> xBasic, int iterations})
_runRevisedSimplex({
  required Matrix<double> aMat,
  required List<double> bList,
  required List<double> costs,
  required List<int> basis,
  required List<bool> activeCols,
  required double tolerance,
  required int maxIterations,
}) {
  final m = aMat.rowCount;
  final totalCols = aMat.colCount;
  final bVec = Vector<double>.fromList(bList, type: DataType.float64);

  var maxC = 1.0;
  for (var j = 0; j < totalCols; j++) {
    if (activeCols[j] && costs[j].abs() > maxC) {
      maxC = costs[j].abs();
    }
  }
  final dualTol = tolerance * maxC;

  final isBasic = List<bool>.filled(totalCols, false);
  for (final b in basis) {
    isBasic[b] = true;
  }

  var iters = 0;
  while (true) {
    final bMat = _extractBasisMatrix(aMat, basis, m);
    final lu = LUDecomposition<double>(bMat);
    if (!lu.isNonsingular) {
      return (
        status: LinearProgramStatus.infeasible,
        xBasic: List<double>.filled(m, 0.0),
        iterations: iters,
      );
    }

    final xBVec = lu.solveVector(bVec);
    final xB = [
      for (var r = 0; r < m; r++)
        if (xBVec.getUnchecked(r).abs() <= tolerance)
          0.0
        else
          xBVec.getUnchecked(r),
    ];

    final cB = Vector<double>.generate(
      m,
      (r) => costs[basis[r]],
      type: DataType.float64,
    );
    final y = bMat.transposed.lu.solveVector(cB);

    // Bland's rule: first active non-basic variable with negative reduced cost.
    var entering = -1;
    for (var j = 0; j < totalCols; j++) {
      if (!activeCols[j] || isBasic[j]) continue;
      var yDotAj = 0.0;
      for (var r = 0; r < m; r++) {
        yDotAj += y.getUnchecked(r) * aMat.getUnchecked(r, j);
      }
      final reducedCost = costs[j] - yDotAj;
      if (reducedCost < -dualTol) {
        entering = j;
        break;
      }
    }

    if (entering == -1) {
      return (
        status: LinearProgramStatus.optimal,
        xBasic: xB,
        iterations: iters,
      );
    }

    if (iters >= maxIterations) {
      return (
        status: LinearProgramStatus.iterationLimit,
        xBasic: xB,
        iterations: iters,
      );
    }

    final aEnter = Vector<double>.generate(
      m,
      (r) => aMat.getUnchecked(r, entering),
      type: DataType.float64,
    );
    final d = lu.solveVector(aEnter);

    var dScale = 1.0;
    for (var r = 0; r < m; r++) {
      final ad = d.getUnchecked(r).abs();
      if (ad > dScale) dScale = ad;
    }
    final pivotTol = tolerance * dScale;

    // Bland's leaving rule: minimum ratio, tie-broken by smallest basic index.
    var leavingRow = -1;
    var minRatio = double.infinity;
    var bestBasicVar = totalCols + 1;

    for (var r = 0; r < m; r++) {
      final dr = d.getUnchecked(r);
      if (dr <= pivotTol) continue;
      final ratio = math.max(0.0, xB[r]) / dr;
      final basicVar = basis[r];
      if (ratio < minRatio - tolerance ||
          ((ratio - minRatio).abs() <= tolerance && basicVar < bestBasicVar)) {
        minRatio = ratio;
        leavingRow = r;
        bestBasicVar = basicVar;
      }
    }

    if (leavingRow == -1) {
      return (
        status: LinearProgramStatus.unbounded,
        xBasic: xB,
        iterations: iters,
      );
    }

    isBasic[basis[leavingRow]] = false;
    basis[leavingRow] = entering;
    isBasic[entering] = true;
    iters++;
  }
}

Matrix<double> _extractBasisMatrix(
  Matrix<double> aMat,
  List<int> basis,
  int m,
) => Matrix<double>.generate(
  m,
  m,
  (r, col) => aMat.getUnchecked(r, basis[col]),
  type: DataType.float64,
);

void _checkFiniteMatrix(Matrix<double> mat, String name) {
  for (var r = 0; r < mat.rowCount; r++) {
    for (var c = 0; c < mat.colCount; c++) {
      if (!mat.getUnchecked(r, c).isFinite) {
        throw ArgumentError('$name[$r, $c] must be finite.');
      }
    }
  }
}

void _checkFiniteVector(Vector<double> vec, String name) {
  for (var i = 0; i < vec.length; i++) {
    if (!vec.getUnchecked(i).isFinite) {
      throw ArgumentError('$name[$i] must be finite.');
    }
  }
}

enum _VarKind { fixed, shiftedLower, shiftedUpper, free }

class _VarMapping {
  const new fixed(this.origIndex, this.shift)
    : kind = _VarKind.fixed,
      colA = -1,
      colB = -1;

  const new shiftedLower(this.origIndex, this.colA, this.shift)
    : kind = _VarKind.shiftedLower,
      colB = -1;

  const new shiftedUpper(this.origIndex, this.colA, this.shift)
    : kind = _VarKind.shiftedUpper,
      colB = -1;

  const new free(this.origIndex, this.colA, this.colB)
    : kind = _VarKind.free,
      shift = 0.0;

  final int origIndex;
  final _VarKind kind;
  final int colA;
  final int colB;
  final double shift;
}
