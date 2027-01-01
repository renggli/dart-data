import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../algebra/expand.dart';
import '../algebra/simplify.dart';
import '../algebra/simplify/complex.dart' show decomposeComplex;
import '../assumptions.dart';
import '../ast.dart';
import '../calculus/integration/integration.dart';
import '../functions/fn.dart';
import '../linear/matrix.dart';
import '../oracle/zero_equivalence.dart';
import '../type/expr_data_type.dart' show ExprDataType;

/// Extension providing exact symbolic matrix exponentials and coupled
/// constant-coefficient linear ODE system solving on `Matrix<Expr>`.
extension OdeSystemMatrixExtension on Matrix<Expr> {
  /// Computes the exact symbolic matrix exponential `exp(A * t)` of this
  /// constant square matrix `A` with respect to [variable] using Putzer's
  /// algorithm.
  ///
  /// Handles distinct real eigenvalues, repeated/defective Jordan blocks
  /// (producing `t^k * exp(lambda * t)` terms), and complex-conjugate
  /// eigenvalue pairs (simplified into real `exp(a * t) * cos(b * t)` and
  /// `exp(a * t) * sin(b * t)` entries when `A` has real entries).
  ///
  /// Throws [ArgumentError] if this matrix is not square or depends on
  /// [variable].
  ///
  /// ```dart
  /// final a = Matrix<Expr>.fromRows([
  ///   [IntegerNumber.zero, IntegerNumber.negativeOne],
  ///   [IntegerNumber.one, IntegerNumber.zero],
  /// ], type: ExprDataType.instance);
  /// final phi = a.expm('t');
  /// // [[cos(t), -sin(t)], [sin(t), cos(t)]]
  /// ```
  Matrix<Expr> expm(
    String variable, {
    Assumptions assumptions = Assumptions.none,
  }) => _matrixExpm(this, variable, assumptions: assumptions);

  /// Solves the coupled first-order constant-coefficient linear ODE system
  /// `x'(t) = A * x(t) + forcing(t)` with respect to [independent].
  ///
  /// When [initialValues] is omitted, returns the general solution parameterized
  /// by constants `C1, C2, ...` (using [constantPrefix]). When [initialValues]
  /// is supplied, returns the unique solution satisfying
  /// `x(at) = initialValues` (defaulting [at] to `0`).
  ///
  /// Non-homogeneous [forcing] vectors `b(t)` are handled via variation of
  /// parameters `x_p(t) = Phi(t) * integrate(Phi(-t) * b(t), t)`.
  ///
  /// Throws [ArgumentError] if dimensions are incompatible or `A` depends on
  /// [independent].
  Vector<Expr> solveOdeSystem({
    required String independent,
    Vector<Expr>? forcing,
    Object? at,
    Vector<Expr>? initialValues,
    String constantPrefix = 'C',
    Assumptions assumptions = Assumptions.none,
  }) => _solveMatrixOdeSystem(
    this,
    independent: independent,
    forcing: forcing,
    at: at,
    initialValues: initialValues,
    constantPrefix: constantPrefix,
    assumptions: assumptions,
  );
}

/// Extension solving coupled first-order linear ODE systems expressed as a
/// collection of symbolic equations.
extension OdeSystemIterableExtension on Iterable<Expr> {
  /// Solves a coupled system of first-order constant-coefficient linear ODEs
  /// `x_i'(t) = sum_j A_{i,j} * x_j + b_i(t)` for [dependents] with respect to
  /// [independent].
  ///
  /// Each element may be an equality [Relational] (`D(x, t) == ...`) or an
  /// expression implicitly set to zero (`D(x, t) - ...`). Returns a map from
  /// each dependent variable name to its symbolic solution expression.
  ///
  /// ```dart
  /// const x = Variable('x');
  /// const y = Variable('y');
  /// final eqs = [
  ///   Relational.equal(Derivative(x, 't'), y),
  ///   Relational.equal(Derivative(y, 't'), -x),
  /// ];
  /// final sol = eqs.solveOdeSystem(
  ///   dependents: ['x', 'y'],
  ///   independent: 't',
  ///   initialValues: {'x': 1, 'y': 0},
  /// );
  /// // sol['x'] == cos(t), sol['y'] == -sin(t)
  /// ```
  Map<String, Expr> solveOdeSystem({
    required List<String> dependents,
    required String independent,
    Object? at,
    Map<String, Object>? initialValues,
    String constantPrefix = 'C',
    Assumptions assumptions = Assumptions.none,
  }) => _solveEquationOdeSystem(
    toList(growable: false),
    dependents: dependents,
    independent: independent,
    at: at,
    initialValues: initialValues,
    constantPrefix: constantPrefix,
    assumptions: assumptions,
  );
}

typedef _ExpPolyTerm = ({Expr coeff, int power, Expr rate});

bool _isZeroLiteral(Expr e) => e is Number && e.isZero;

Expr _coerceExpr(Object value) => switch (value) {
  final Expr e => e,
  final int i => IntegerNumber.of(i),
  final BigInt b => IntegerNumber(b),
  final double d => RealNumber.fromDouble(d),
  final String s => Expr.parse(s),
  _ => throw ArgumentError.value(
    value,
    'value',
    'Expected Expr, num, BigInt, or String.',
  ),
};

Matrix<Expr> _matrixExpm(
  Matrix<Expr> a,
  String variable, {
  required Assumptions assumptions,
}) {
  if (!a.isSquare) {
    throw ArgumentError(
      'Matrix must be square to compute expm, got ${a.rowCount} x ${a.columnCount}.',
    );
  }
  final n = a.rowCount;
  if (n == 0) {
    return Matrix<Expr>.filled(
      0,
      0,
      IntegerNumber.zero,
      type: ExprDataType.instance,
    );
  }
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      if (a.getUnchecked(r, c).dependsOn(variable)) {
        throw ArgumentError(
          'Matrix A in expm($variable) must be constant with respect to "$variable".',
        );
      }
    }
  }

  final eigs = a.eigenvalues(assumptions: assumptions);
  if (eigs.length != n) {
    throw UnsupportedError(
      'Could not determine all $n eigenvalues of matrix A to compute expm.',
    );
  }

  // Putzer matrix sequence: P_0 = I, P_k = (A - lambda_k * I) * P_{k-1}.
  final pMats = <Matrix<Expr>>[
    Matrix<Expr>.identity(n, type: ExprDataType.instance),
  ];
  for (var k = 0; k < n - 1; k++) {
    final shifted = _matrixShift(a, -eigs[k], assumptions);
    pMats.add(_matrixMul(shifted, pMats[k], assumptions));
  }

  // Putzer scalar functions r_1(t), ..., r_n(t).
  final rFuncs = <List<_ExpPolyTerm>>[
    [(coeff: IntegerNumber.one, power: 0, rate: eigs[0])],
  ];
  for (var k = 1; k < n; k++) {
    rFuncs.add(_putzerNext(rFuncs[k - 1], eigs[k], assumptions));
  }

  final tVar = Variable(variable);
  final realAssumptions = assumptions.withReal(variable);
  final matrixHasComplex = _matrixContainsComplex(a);
  final scalarExprs = [
    for (final terms in rFuncs)
      _termsToExpr(
        terms,
        tVar,
        realAssumptions,
        expandEuler: !matrixHasComplex,
      ),
  ];

  // Assemble exp(A * t) = sum_{k=0..n-1} r_{k+1}(t) * P_k.
  final out = Matrix<Expr>.filled(
    n,
    n,
    IntegerNumber.zero,
    type: ExprDataType.instance,
  );
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      Expr sum = IntegerNumber.zero;
      for (var k = 0; k < n; k++) {
        final pk = pMats[k].getUnchecked(r, c);
        if (_isZeroLiteral(pk)) continue;
        sum = sum + scalarExprs[k] * pk;
      }
      var entry = sum
          .expand(assumptions: realAssumptions)
          .simplify(assumptions: realAssumptions);
      if (!matrixHasComplex && entry.hasComplex) {
        final (:re, :im) = decomposeComplex(entry, realAssumptions);
        if (isZeroExpr(im, assumptions: realAssumptions)) {
          entry = re.simplify(assumptions: realAssumptions);
        }
      }
      out.setUnchecked(r, c, entry);
    }
  }
  return out;
}

List<_ExpPolyTerm> _putzerNext(
  List<_ExpPolyTerm> prev,
  Expr lambda,
  Assumptions assumptions,
) {
  final raw = <_ExpPolyTerm>[];
  for (final (:coeff, :power, :rate) in prev) {
    final diff = (rate - lambda).simplify(assumptions: assumptions);
    if (isZeroExpr(diff, assumptions: assumptions)) {
      raw.add((
        coeff: (coeff / IntegerNumber.of(power + 1)).simplify(
          assumptions: assumptions,
        ),
        power: power + 1,
        rate: lambda,
      ));
      continue;
    }
    var fallingFact = 1;
    var diffPow = diff;
    for (var j = 0; j <= power; j++) {
      if (j > 0) {
        fallingFact *= power - j + 1;
        diffPow = (diffPow * diff).simplify(assumptions: assumptions);
      }
      final sign = j.isEven ? IntegerNumber.one : IntegerNumber.negativeOne;
      final termCoeff = (coeff * sign * IntegerNumber.of(fallingFact) / diffPow)
          .simplify(assumptions: assumptions);
      raw.add((coeff: termCoeff, power: power - j, rate: rate));
    }
    final signM = power.isEven ? IntegerNumber.one : IntegerNumber.negativeOne;
    final zeroCoeff = (-coeff * signM * IntegerNumber.of(fallingFact) / diffPow)
        .simplify(assumptions: assumptions);
    raw.add((coeff: zeroCoeff, power: 0, rate: lambda));
  }

  final merged = <_ExpPolyTerm>[];
  for (final term in raw) {
    if (_isZeroLiteral(term.coeff)) continue;
    var found = false;
    for (var i = 0; i < merged.length; i++) {
      if (merged[i].power == term.power &&
          isZeroExpr(merged[i].rate - term.rate, assumptions: assumptions)) {
        final nextCoeff = (merged[i].coeff + term.coeff).simplify(
          assumptions: assumptions,
        );
        merged[i] = (coeff: nextCoeff, power: term.power, rate: merged[i].rate);
        found = true;
        break;
      }
    }
    if (!found) merged.add(term);
  }
  return [
    for (final t in merged)
      if (!_isZeroLiteral(t.coeff)) t,
  ];
}

Expr _termsToExpr(
  List<_ExpPolyTerm> terms,
  Variable tVar,
  Assumptions assumptions, {
  required bool expandEuler,
}) {
  Expr sum = IntegerNumber.zero;
  for (final (:coeff, :power, :rate) in terms) {
    if (_isZeroLiteral(coeff)) continue;
    final tPow = power == 0
        ? IntegerNumber.one
        : (power == 1 ? tVar : Pow.of(tVar, IntegerNumber.of(power)));
    final Expr expPart;
    if (_isZeroLiteral(rate)) {
      expPart = IntegerNumber.one;
    } else if (expandEuler && rate.hasComplex) {
      final (:re, :im) = decomposeComplex(rate, assumptions);
      final realExp = _isZeroLiteral(re)
          ? IntegerNumber.one
          : Pow.of(Constant.e, (re * tVar).simplify(assumptions: assumptions));
      final angle = (im * tVar).simplify(assumptions: assumptions);
      final osc = Fn.cos(angle) + ComplexNumber.i * Fn.sin(angle);
      expPart = realExp * osc;
    } else {
      expPart = Pow.of(
        Constant.e,
        (rate * tVar).simplify(assumptions: assumptions),
      );
    }
    sum = sum + coeff * tPow * expPart;
  }
  return sum.simplify(assumptions: assumptions);
}

Vector<Expr> _solveMatrixOdeSystem(
  Matrix<Expr> a, {
  required String independent,
  Vector<Expr>? forcing,
  Object? at,
  Vector<Expr>? initialValues,
  required String constantPrefix,
  required Assumptions assumptions,
}) {
  if (!a.isSquare) {
    throw ArgumentError(
      'Coefficient matrix A must be square, got ${a.rowCount} x ${a.columnCount}.',
    );
  }
  final n = a.rowCount;
  if (forcing != null && forcing.length != n) {
    throw ArgumentError(
      'Forcing vector length (${forcing.length}) must match matrix dimension ($n).',
    );
  }
  if (initialValues != null && initialValues.length != n) {
    throw ArgumentError(
      'Initial value vector length (${initialValues.length}) must match matrix dimension ($n).',
    );
  }
  if (n == 0) {
    return Vector<Expr>.filled(
      0,
      IntegerNumber.zero,
      type: ExprDataType.instance,
    );
  }

  final realAssumptions = assumptions.withReal(independent);
  final tVar = Variable(independent);
  final phi = _matrixExpm(a, independent, assumptions: realAssumptions);

  Vector<Expr>? particular;
  final hasNonZeroForcing =
      forcing != null &&
      [for (var i = 0; i < n; i++) !_isZeroLiteral(forcing.getUnchecked(i))]
          .any((nz) => nz);
  if (hasNonZeroForcing) {
    final phiNeg = Matrix<Expr>.generate(
      n,
      n,
      (r, c) => phi
          .getUnchecked(r, c)
          .substitute(independent, -tVar)
          .simplify(assumptions: realAssumptions),
      type: ExprDataType.instance,
    );
    final integrandVec = _matVecMul(phiNeg, forcing, realAssumptions);
    final uVec = Vector<Expr>.generate(
      n,
      (i) => integrandVec
          .getUnchecked(i)
          .integrate(independent, assumptions: realAssumptions)
          .simplify(assumptions: realAssumptions),
      type: ExprDataType.instance,
    );
    particular = _matVecMul(phi, uVec, realAssumptions);
  }

  final Vector<Expr> cVec;
  if (initialValues != null) {
    final t0 = at == null ? IntegerNumber.zero : _coerceExpr(at);
    final rhs = Vector<Expr>.generate(n, (i) {
      var target = initialValues.getUnchecked(i);
      if (particular != null) {
        final xpAt = particular
            .getUnchecked(i)
            .substitute(independent, t0)
            .simplify(assumptions: realAssumptions);
        target = (target - xpAt).simplify(assumptions: realAssumptions);
      }
      return target;
    }, type: ExprDataType.instance);
    final phiInvAt = Matrix<Expr>.generate(
      n,
      n,
      (r, c) => phi
          .getUnchecked(r, c)
          .substitute(independent, (-t0).simplify(assumptions: realAssumptions))
          .simplify(assumptions: realAssumptions),
      type: ExprDataType.instance,
    );
    cVec = _matVecMul(phiInvAt, rhs, realAssumptions);
  } else {
    cVec = Vector<Expr>.generate(
      n,
      (i) => Variable('$constantPrefix${i + 1}'),
      type: ExprDataType.instance,
    );
  }

  final homog = _matVecMul(phi, cVec, realAssumptions);
  return Vector<Expr>.generate(n, (i) {
    var sol = homog.getUnchecked(i);
    if (particular != null) {
      sol = sol + particular.getUnchecked(i);
    }
    return sol.simplify(assumptions: realAssumptions);
  }, type: ExprDataType.instance);
}

Map<String, Expr> _solveEquationOdeSystem(
  List<Expr> equations, {
  required List<String> dependents,
  required String independent,
  Object? at,
  Map<String, Object>? initialValues,
  required String constantPrefix,
  required Assumptions assumptions,
}) {
  final n = dependents.length;
  if (n == 0) return const {};
  if (equations.length != n) {
    throw ArgumentError(
      'Equation count (${equations.length}) must match dependent variable count ($n).',
    );
  }
  final depSet = dependents.toSet();
  if (depSet.length != n) {
    throw ArgumentError('Dependent variable names must be distinct.');
  }
  if (depSet.contains(independent)) {
    throw ArgumentError(
      'Independent variable "$independent" cannot also be a dependent variable.',
    );
  }

  final mMat = Matrix<Expr>.filled(
    n,
    n,
    IntegerNumber.zero,
    type: ExprDataType.instance,
  );
  final kMat = Matrix<Expr>.filled(
    n,
    n,
    IntegerNumber.zero,
    type: ExprDataType.instance,
  );
  final fVec = Vector<Expr>.filled(
    n,
    IntegerNumber.zero,
    type: ExprDataType.instance,
  );
  final derivPlaceholders = <String>[
    for (var j = 0; j < n; j++) '__ode_sys_d_${j}_${dependents[j]}',
  ];

  for (var i = 0; i < n; i++) {
    final raw = equations[i];
    final Expr eq;
    if (raw case Relational(
      op: RelationalOp.equal,
      :final left,
      :final right,
    )) {
      eq = left - right;
    } else if (raw is Relational) {
      throw ArgumentError('Expected equality equation, got $raw.');
    } else {
      eq = raw;
    }

    final replaced = _replaceFirstDerivatives(
      eq,
      dependents,
      independent,
      derivPlaceholders,
    ).expand(assumptions: assumptions).simplify(assumptions: assumptions);

    var rem = replaced;
    for (var j = 0; j < n; j++) {
      final pName = derivPlaceholders[j];
      final dCoeff = _extractLinearCoeff(rem, pName, assumptions);
      if (dCoeff == null) {
        throw UnsupportedError(
          'Equation ${i + 1} is not linear in d${dependents[j]}/d$independent.',
        );
      }
      mMat.setUnchecked(i, j, dCoeff.coeff);
      rem = dCoeff.remainder;
    }
    for (var j = 0; j < n; j++) {
      final xName = dependents[j];
      final xCoeff = _extractLinearCoeff(rem, xName, assumptions);
      if (xCoeff == null) {
        throw UnsupportedError('Equation ${i + 1} is not linear in $xName.');
      }
      kMat.setUnchecked(
        i,
        j,
        (-xCoeff.coeff).simplify(assumptions: assumptions),
      );
      rem = xCoeff.remainder;
    }
    for (var j = 0; j < n; j++) {
      if (mMat.getUnchecked(i, j).dependsOn(independent) ||
          kMat.getUnchecked(i, j).dependsOn(independent)) {
        throw UnsupportedError(
          'Only constant-coefficient linear ODE systems are supported.',
        );
      }
    }
    fVec.setUnchecked(i, (-rem).simplify(assumptions: assumptions));
  }

  final isIdentityM = _isIdentityMatrix(mMat, assumptions);
  final Matrix<Expr> aMat;
  final Vector<Expr> bVec;
  if (isIdentityM) {
    aMat = kMat;
    bVec = fVec;
  } else {
    final mInv = mMat.inverse(assumptions: assumptions);
    if (mInv == null) {
      throw UnsupportedError(
        'Derivative coefficient matrix is singular (DAE system not supported).',
      );
    }
    aMat = _matrixMul(mInv, kMat, assumptions);
    bVec = _matVecMul(mInv, fVec, assumptions);
  }

  Vector<Expr>? initVec;
  if (initialValues != null) {
    if (initialValues.length != n ||
        !dependents.every(initialValues.containsKey)) {
      throw ArgumentError(
        'initialValues must specify values for all dependents: $dependents.',
      );
    }
    initVec = Vector<Expr>.generate(
      n,
      (i) => _coerceExpr(initialValues[dependents[i]]!),
      type: ExprDataType.instance,
    );
  }

  final solVec = _solveMatrixOdeSystem(
    aMat,
    independent: independent,
    forcing: bVec,
    at: at,
    initialValues: initVec,
    constantPrefix: constantPrefix,
    assumptions: assumptions,
  );
  return {for (var i = 0; i < n; i++) dependents[i]: solVec.getUnchecked(i)};
}

Expr _replaceFirstDerivatives(
  Expr expr,
  List<String> dependents,
  String independent,
  List<String> placeholders,
) {
  if (expr
      case Derivative(
        expr: Variable(name: final depName),
        variable: final indName,
        :final order,
      )
      when indName == independent) {
    final idx = dependents.indexOf(depName);
    if (idx >= 0) {
      if (order != 1) {
        throw UnsupportedError(
          'Higher-order derivative order $order in coupled ODE system is not supported directly.',
        );
      }
      return Variable(placeholders[idx]);
    }
  }
  return expr.mapChildren(
    (c) => _replaceFirstDerivatives(c, dependents, independent, placeholders),
  );
}

({Expr coeff, Expr remainder})? _extractLinearCoeff(
  Expr expr,
  String variable,
  Assumptions assumptions,
) {
  if (!expr.dependsOn(variable)) {
    return (coeff: IntegerNumber.zero, remainder: expr);
  }
  final v = Variable(variable);
  final rem = expr
      .substitute(variable, IntegerNumber.zero)
      .simplify(assumptions: assumptions);
  final diff = (expr - rem)
      .expand(assumptions: assumptions)
      .simplify(assumptions: assumptions);
  final coeff = (diff / v).simplify(assumptions: assumptions);
  if (coeff.dependsOn(variable)) return null;
  return (coeff: coeff, remainder: rem);
}

bool _isIdentityMatrix(Matrix<Expr> m, Assumptions assumptions) {
  for (var r = 0; r < m.rowCount; r++) {
    for (var c = 0; c < m.columnCount; c++) {
      final expected = r == c ? IntegerNumber.one : IntegerNumber.zero;
      if (!isZeroExpr(
        m.getUnchecked(r, c) - expected,
        assumptions: assumptions,
      )) {
        return false;
      }
    }
  }
  return true;
}

bool _matrixContainsComplex(Matrix<Expr> m) {
  for (var r = 0; r < m.rowCount; r++) {
    for (var c = 0; c < m.columnCount; c++) {
      if (m.getUnchecked(r, c).hasComplex) return true;
    }
  }
  return false;
}

Matrix<Expr> _matrixShift(Matrix<Expr> a, Expr shift, Assumptions assumptions) {
  final n = a.rowCount;
  return Matrix<Expr>.generate(
    n,
    n,
    (r, c) => r == c
        ? (a.getUnchecked(r, c) + shift).simplify(assumptions: assumptions)
        : a.getUnchecked(r, c),
    type: ExprDataType.instance,
  );
}

Matrix<Expr> _matrixMul(
  Matrix<Expr> a,
  Matrix<Expr> b,
  Assumptions assumptions,
) {
  final n = a.rowCount;
  final m = b.columnCount;
  final kLen = a.columnCount;
  return Matrix<Expr>.generate(n, m, (r, c) {
    Expr sum = IntegerNumber.zero;
    for (var k = 0; k < kLen; k++) {
      final aik = a.getUnchecked(r, k);
      final bkj = b.getUnchecked(k, c);
      if (_isZeroLiteral(aik) || _isZeroLiteral(bkj)) continue;
      sum = sum + aik * bkj;
    }
    return sum.simplify(assumptions: assumptions);
  }, type: ExprDataType.instance);
}

Vector<Expr> _matVecMul(
  Matrix<Expr> a,
  Vector<Expr> v,
  Assumptions assumptions,
) => Vector<Expr>.generate(a.rowCount, (r) {
  Expr sum = IntegerNumber.zero;
  for (var c = 0; c < a.columnCount; c++) {
    final arc = a.getUnchecked(r, c);
    final vc = v.getUnchecked(c);
    if (_isZeroLiteral(arc) || _isZeroLiteral(vc)) continue;
    sum = sum + arc * vc;
  }
  return sum.simplify(assumptions: assumptions);
}, type: ExprDataType.instance);
