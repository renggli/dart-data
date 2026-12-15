import '../../algebra/expand.dart';
import '../../algebra/helpers.dart';
import '../../algebra/simplify.dart';
import '../../assumptions.dart';
import '../../ast.dart';
import '../linear_form.dart';

/// Sparse univariate polynomial represented as a degree-to-coefficient map.
typedef ExprPoly = Map<int, Expr>;

/// Arithmetic ring for sparse univariate polynomials [ExprPoly] with
/// customizable coefficient simplification, zero-testing, and budget hooks.
final class ExprPolyRing {
  /// Creates a polynomial ring with [simplifyCoeff], optional [isZeroCoeff],
  /// and optional [isBudgetExhausted] guard.
  const new({
    required this.simplifyCoeff,
    this.isZeroCoeff = _defaultIsZero,
    this.isBudgetExhausted,
  });

  /// Creates a simple polynomial ring that simplifies coefficients via
  /// `Expr.simplify` under [assumptions].
  factory simple(Assumptions assumptions) =>
      ExprPolyRing(simplifyCoeff: (e) => e.simplify(assumptions: assumptions));

  /// Simplifies a coefficient expression, returning `null` if the operation
  /// exceeds a simplification or work budget.
  final Expr? Function(Expr) simplifyCoeff;

  /// Returns `true` when the coefficient is algebraically zero.
  final bool Function(Expr) isZeroCoeff;

  /// Optional callback returning `true` when the active integration budget is
  /// exhausted.
  final bool Function()? isBudgetExhausted;

  /// Returns the degree of [poly], or `-1` if [poly] is the zero polynomial.
  int degree(ExprPoly poly) =>
      poly.isEmpty ? -1 : poly.keys.reduce((a, b) => a > b ? a : b);

  /// Simplifies and removes zero coefficients from [poly].
  ExprPoly? trim(ExprPoly poly) {
    final result = <int, Expr>{};
    for (final MapEntry(key: deg, value: coeff) in poly.entries) {
      final simplified = simplifyCoeff(coeff);
      if (simplified == null) return null;
      if (!isZeroCoeff(simplified)) {
        result[deg] = simplified;
      }
    }
    return result;
  }

  /// Returns the sum `a + b`, or `null` on budget exhaustion.
  ExprPoly? add(ExprPoly a, ExprPoly b) {
    final result = Map<int, Expr>.of(a);
    for (final MapEntry(key: deg, value: coeff) in b.entries) {
      final combined = result.containsKey(deg) ? result[deg]! + coeff : coeff;
      final simplified = simplifyCoeff(combined);
      if (simplified == null) return null;
      if (isZeroCoeff(simplified)) {
        result.remove(deg);
      } else {
        result[deg] = simplified;
      }
    }
    return result;
  }

  /// Returns the difference `a - b`, or `null` on budget exhaustion.
  ExprPoly? subtract(ExprPoly a, ExprPoly b) {
    final result = Map<int, Expr>.of(a);
    for (final MapEntry(key: deg, value: coeff) in b.entries) {
      final combined = result.containsKey(deg) ? result[deg]! - coeff : -coeff;
      final simplified = simplifyCoeff(combined);
      if (simplified == null) return null;
      if (isZeroCoeff(simplified)) {
        result.remove(deg);
      } else {
        result[deg] = simplified;
      }
    }
    return result;
  }

  /// Returns `scalar * poly`, or `null` on budget exhaustion.
  ExprPoly? scale(ExprPoly poly, Expr scalar) {
    if (isZeroCoeff(scalar) || poly.isEmpty) return const <int, Expr>{};
    final result = <int, Expr>{};
    for (final MapEntry(key: deg, value: coeff) in poly.entries) {
      final prod = simplifyCoeff(coeff * scalar);
      if (prod == null) return null;
      if (!isZeroCoeff(prod)) {
        result[deg] = prod;
      }
    }
    return result;
  }

  /// Shifts all degrees in [poly] by [delta], dropping negative degrees.
  ExprPoly shift(ExprPoly poly, int delta) => {
    for (final MapEntry(key: deg, value: coeff) in poly.entries)
      if (deg + delta >= 0) deg + delta: coeff,
  };

  /// Returns the product `a * b`, or `null` on budget exhaustion.
  ExprPoly? multiply(ExprPoly a, ExprPoly b) {
    if (a.isEmpty || b.isEmpty) return const <int, Expr>{};
    if (isBudgetExhausted?.call() ?? false) return null;
    final raw = <int, Expr>{};
    for (final MapEntry(key: degA, value: coeffA) in a.entries) {
      for (final MapEntry(key: degB, value: coeffB) in b.entries) {
        final deg = degA + degB;
        final prod = coeffA * coeffB;
        raw[deg] = raw.containsKey(deg) ? raw[deg]! + prod : prod;
      }
    }
    return trim(raw);
  }

  /// Returns `poly^exponent` by binary exponentiation for non-negative
  /// [exponent], or `null` on budget exhaustion.
  ExprPoly? power(ExprPoly poly, int exponent) {
    if (exponent == 0) return <int, Expr>{0: IntegerNumber.one};
    var result = <int, Expr>{0: IntegerNumber.one};
    var current = poly;
    var remaining = exponent;
    while (remaining > 0) {
      if (isBudgetExhausted?.call() ?? false) return null;
      if (remaining.isOdd) {
        final next = multiply(result, current);
        if (next == null) return null;
        result = next;
      }
      remaining >>= 1;
      if (remaining > 0) {
        final squared = multiply(current, current);
        if (squared == null) return null;
        current = squared;
      }
    }
    return result;
  }

  /// Returns the formal derivative `d/dt(poly)`, or `null` on budget
  /// exhaustion.
  ExprPoly? derivative(ExprPoly poly) {
    final result = <int, Expr>{};
    for (final MapEntry(key: deg, value: coeff) in poly.entries) {
      if (deg > 0) {
        final scaled = simplifyCoeff(IntegerNumber.of(deg) * coeff);
        if (scaled == null) return null;
        if (!isZeroCoeff(scaled)) {
          result[deg - 1] = scaled;
        }
      }
    }
    return result;
  }

  /// Performs Euclidean division `a = quotient * b + remainder`.
  ({ExprPoly quotient, ExprPoly remainder})? divRem(
    ExprPoly a,
    ExprPoly b, {
    int maxSteps = 20,
    bool requireDegreeDrop = false,
  }) {
    final degB = degree(b);
    if (degB < 0) return null;
    final leadB = b[degB]!;
    var remainder = Map<int, Expr>.of(a);
    final quotient = <int, Expr>{};
    var steps = 0;
    var degR = degree(remainder);
    while (degR >= degB) {
      if (steps++ >= maxSteps || (isBudgetExhausted?.call() ?? false)) {
        return null;
      }
      final shiftBy = degR - degB;
      final qCoeff = simplifyCoeff(remainder[degR]! / leadB);
      if (qCoeff == null) return null;
      if (!isZeroCoeff(qCoeff)) {
        quotient[shiftBy] = qCoeff;
        if (requireDegreeDrop) {
          final scaledDivisor = <int, Expr>{
            for (final MapEntry(key: k, value: v) in b.entries)
              k + shiftBy: v * qCoeff,
          };
          final nextRem = subtract(remainder, scaledDivisor);
          if (nextRem == null || degree(nextRem) >= degR) return null;
          remainder = nextRem;
        } else {
          for (final MapEntry(key: k, value: bv) in b.entries) {
            if (isBudgetExhausted?.call() ?? false) return null;
            final target = k + shiftBy;
            final updated = simplifyCoeff(
              (remainder[target] ?? IntegerNumber.zero) - qCoeff * bv,
            );
            if (updated == null) return null;
            if (isZeroCoeff(updated)) {
              remainder.remove(target);
            } else {
              remainder[target] = updated;
            }
          }
          remainder.remove(degR);
        }
      } else {
        remainder.remove(degR);
      }
      degR = degree(remainder);
    }
    return (quotient: quotient, remainder: remainder);
  }

  /// Computes the monic GCD of [a] and [b], or `null` on failure.
  ExprPoly? gcd(
    ExprPoly a,
    ExprPoly b, {
    int maxSteps = 16,
    bool requireDegreeDrop = false,
  }) {
    var r0 = a;
    var r1 = b;
    var steps = 0;
    while (degree(r1) >= 0) {
      if (steps++ >= maxSteps || (isBudgetExhausted?.call() ?? false)) {
        return null;
      }
      final div = divRem(r0, r1, requireDegreeDrop: requireDegreeDrop);
      if (div == null) return null;
      r0 = r1;
      r1 = div.remainder;
    }
    final degG = degree(r0);
    if (degG < 0) return const <int, Expr>{};
    final invLead = simplifyCoeff(IntegerNumber.one / r0[degG]!);
    if (invLead == null) return null;
    return scale(r0, invLead);
  }

  /// Computes the monic extended GCD `(gcd, s, t)` satisfying
  /// `s * a + t * b == gcd`, or `null` on failure.
  ({ExprPoly gcd, ExprPoly s, ExprPoly t})? extendedGcd(
    ExprPoly a,
    ExprPoly b, {
    int maxSteps = 16,
    bool requireDegreeDrop = false,
  }) {
    var r0 = a;
    var r1 = b;
    var s0 = <int, Expr>{0: IntegerNumber.one};
    var s1 = <int, Expr>{};
    var t0 = <int, Expr>{};
    var t1 = <int, Expr>{0: IntegerNumber.one};
    var steps = 0;
    while (degree(r1) >= 0) {
      if (steps++ >= maxSteps || (isBudgetExhausted?.call() ?? false)) {
        return null;
      }
      final div = divRem(r0, r1, requireDegreeDrop: requireDegreeDrop);
      if (div == null) return null;
      final qS1 = multiply(div.quotient, s1);
      final qT1 = multiply(div.quotient, t1);
      if (qS1 == null || qT1 == null) return null;
      final nextS = subtract(s0, qS1);
      final nextT = subtract(t0, qT1);
      if (nextS == null || nextT == null) return null;
      r0 = r1;
      r1 = div.remainder;
      s0 = s1;
      s1 = nextS;
      t0 = t1;
      t1 = nextT;
    }
    final degG = degree(r0);
    if (degG < 0) return null;
    final invLead = simplifyCoeff(IntegerNumber.one / r0[degG]!);
    if (invLead == null) return null;
    final gMonic = scale(r0, invLead);
    final sMonic = scale(s0, invLead);
    final tMonic = scale(t0, invLead);
    if (gMonic == null || sMonic == null || tMonic == null) return null;
    return (gcd: gMonic, s: sMonic, t: tMonic);
  }

  /// Evaluates [poly] at [kernel] and simplifies the resulting expression.
  Expr toExpr(ExprPoly poly, Expr kernel, {required Assumptions assumptions}) {
    if (poly.isEmpty) return IntegerNumber.zero;
    final terms = <Expr>[
      for (final MapEntry(key: deg, value: coeff) in poly.entries)
        if (deg == 0)
          coeff
        else if (deg == 1)
          coeff * kernel
        else
          coeff * Pow.of(kernel, IntegerNumber.of(deg)),
    ];
    return Add.of(terms).simplify(assumptions: assumptions);
  }

  static bool _defaultIsZero(Expr expr) => expr is Number && expr.isZero;
}

/// Abstracts transcendental atoms (`e`, constant powers of `e`, [Call],
/// [Constant]) into fresh polynomial variables so multivariate polynomial
/// arithmetic and exact division can cancel symbolic expressions cleanly.
final class TranscendentalAtomAbstractor {
  /// Creates an abstractor with variable [prefix] avoiding [usedVars].
  ///
  /// When [variable] is provided and [abstractVariableAtoms] is `false`,
  /// subexpressions depending on [variable] are left intact and only
  /// [variable]-independent transcendental atoms are abstracted. When
  /// [onVariableExpPower] is provided, it may rewrite variable-dependent
  /// `e^(g(x))` powers using [fresh] and [abstract].
  new({
    required this.prefix,
    required Set<String> usedVars,
    this.variable,
    this.abstractVariableAtoms = true,
    this.ePowerGcd = 1,
    this.onVariableExpPower,
  }) : _used = Set<String>.of(usedVars);

  /// Scans [exprs] for positive integer powers of `e` independent of
  /// [variable] and returns their GCD (or `1` if none or coprime).
  static int scanConstantEPowerGcd(Iterable<Expr> exprs, String variable) {
    var gcd = 0;
    void scan(Expr node) {
      if (node.dependsOn(variable)) {
        node.mapChildren((child) {
          scan(child);
          return child;
        });
        return;
      }
      if (node == Constant.e) {
        gcd = 1;
        return;
      }
      if (node
          case Pow(base: Constant.e, exponent: IntegerNumber(asInt: final k?))
          when k >= 1 && k <= 24) {
        gcd = gcd == 0 ? k : gcd.gcd(k);
        return;
      }
      node.mapChildren((child) {
        scan(child);
        return child;
      });
    }

    for (final expr in exprs) {
      scan(expr);
    }
    return gcd <= 1 ? 1 : gcd;
  }

  /// Variable name prefix for generated placeholder atoms.
  final String prefix;

  /// Integration variable name, if constant-only abstraction or variable-exp
  /// handling is active.
  final String? variable;

  /// Whether atoms depending on [variable] are abstracted.
  final bool abstractVariableAtoms;

  /// GCD step used to compress constant integer powers of `e`.
  final int ePowerGcd;

  /// Optional custom handler for `Pow(Constant.e, exponent)` when `exponent`
  /// depends on [variable].
  final Expr? Function(
    Expr exponent,
    String Function(Expr atom) fresh,
    Expr Function(Expr expr) abstract,
  )?
  onVariableExpPower;

  final Set<String> _used;
  final Map<Expr, String> _atomToName = <Expr, String>{};

  /// Mapping from generated placeholder variable name back to original atom.
  final Map<String, Expr> nameToAtom = <String, Expr>{};

  /// All variables encountered or generated during abstraction.
  final List<String> variables = <String>[];

  /// Number of distinct atoms abstracted so far.
  int get atomCount => _atomToName.length;

  /// Returns the placeholder variable name for [atom], creating one if needed.
  String fresh(Expr atom) {
    final existing = _atomToName[atom];
    if (existing != null) return existing;
    var idx = _atomToName.length;
    while (_used.contains('$prefix$idx')) {
      idx++;
    }
    final name = '$prefix$idx';
    _used.add(name);
    _atomToName[atom] = name;
    nameToAtom[name] = atom;
    variables.add(name);
    return name;
  }

  /// Replaces transcendental atoms in [expr] with fresh [Variable] nodes.
  Expr abstract(Expr expr) {
    final targetVar = variable;
    if (!abstractVariableAtoms &&
        targetVar != null &&
        expr.dependsOn(targetVar)) {
      return expr.mapChildren(abstract);
    }
    if (expr is Number) return expr;
    if (expr is Variable) {
      if (!variables.contains(expr.name)) variables.add(expr.name);
      return expr;
    }
    if (expr == Constant.e) return Variable(fresh(Constant.e));
    if (expr case Pow(base: Constant.e, :final exponent)) {
      if (exponent case IntegerNumber(asInt: final k?)
          when k != 0 &&
              k.abs() <= 24 &&
              (abstractVariableAtoms || (k >= 1 && k % ePowerGcd == 0))) {
        final step = abstractVariableAtoms ? k : k ~/ ePowerGcd;
        final baseAtom = (!abstractVariableAtoms && ePowerGcd > 1)
            ? Pow.of(Constant.e, IntegerNumber.of(ePowerGcd))
            : Constant.e;
        final baseVar = Variable(fresh(baseAtom));
        return step == 1 ? baseVar : Pow.of(baseVar, IntegerNumber.of(step));
      }
      if (targetVar != null &&
          exponent.dependsOn(targetVar) &&
          onVariableExpPower != null) {
        final custom = onVariableExpPower!(exponent, fresh, abstract);
        if (custom != null) return custom;
      }
      if (abstractVariableAtoms) {
        return Variable(fresh(expr));
      }
    }
    if (expr is Call || expr is Constant) return Variable(fresh(expr));
    return expr.mapChildren(abstract);
  }

  /// Substitutes all abstracted placeholder names in [expr] back to their
  /// original transcendental atoms and simplifies under [assumptions].
  Expr restore(Expr expr, {required Assumptions assumptions}) {
    var current = expr;
    for (final MapEntry(key: name, value: atom) in nameToAtom.entries) {
      current = current.substitute(name, atom);
    }
    return current.simplify(assumptions: assumptions);
  }
}

/// Detects an expanded perfect-power polynomial `lead * (x + shift)^degree`
/// for `2 <= degree <= maxDegree`.
({Expr lead, Expr linearBase, Expr shift, int degree})?
matchPerfectPowerPolynomial(
  Expr expr,
  String variable, {
  required Assumptions assumptions,
  Map<int, Expr>? coefficients,
  int maxDegree = 6,
}) {
  final coeffs = coefficients ?? extractPolynomialCoefficients(expr, variable);
  if (coeffs == null) return null;
  final deg = maxPolynomialDegree(coeffs);
  if (deg < 2 || deg > maxDegree) return null;
  final lead = coeffs[deg]!;
  final subLead = coeffs[deg - 1] ?? IntegerNumber.zero;
  final shift = (subLead / (IntegerNumber.of(deg) * lead)).simplify(
    assumptions: assumptions,
  );
  final linearBase = (Variable(variable) + shift).simplify(
    assumptions: assumptions,
  );
  final diff = (expr - lead * Pow.of(linearBase, IntegerNumber.of(deg)))
      .expand()
      .simplify(assumptions: assumptions);
  if (diff is Number && diff.isZero) {
    return (lead: lead, linearBase: linearBase, shift: shift, degree: deg);
  }
  return null;
}

/// Matches a monomial power `coeff * variable^power` where `coeff` and `power`
/// are independent of [variable] and `power != 0`.
({Expr coeff, Expr power})? matchMonomialPower(
  Expr expr,
  String variable, {
  Assumptions assumptions = Assumptions.none,
}) {
  final factors = expr is Mul ? expr.factors : [expr];
  final constFactors = <Expr>[];
  var power = IntegerNumber.zero as Expr;
  var hasVar = false;
  for (final factor in factors) {
    if (!factor.dependsOn(variable)) {
      constFactors.add(factor);
    } else if (factor case Variable(:final name) when name == variable) {
      power = (power + IntegerNumber.one).simplify(assumptions: assumptions);
      hasVar = true;
    } else if (factor case Pow(base: Variable(:final name), :final exponent)
        when name == variable && !exponent.dependsOn(variable)) {
      power = (power + exponent).simplify(assumptions: assumptions);
      hasVar = true;
    } else {
      return null;
    }
  }
  if (!hasVar || (power is Number && power.isZero)) return null;
  final coeff = constFactors.isEmpty
      ? IntegerNumber.one as Expr
      : Mul.of(constFactors).simplify(assumptions: assumptions);
  return (coeff: coeff, power: power);
}

/// Matches a scaled power of a linear form `c * (slope * x + shift)^r`.
({Expr scale, Expr linearBase, Expr slope, Expr exponent})?
matchScaledLinearPower(
  Expr expr,
  String variable, {
  Assumptions assumptions = Assumptions.none,
}) {
  final factors = expr is Mul ? expr.factors : [expr];
  final constFactors = <Expr>[];
  final varFactors = <Expr>[];
  for (final factor in factors) {
    if (!factor.dependsOn(variable)) {
      constFactors.add(factor);
    } else {
      varFactors.add(factor);
    }
  }
  if (varFactors.length != 1) return null;
  final varFactor = varFactors.first;
  final Expr linearBase;
  final Expr exponent;
  if (varFactor case Pow(:final base, exponent: final exp)
      when !exp.dependsOn(variable)) {
    linearBase = base;
    exponent = exp;
  } else {
    linearBase = varFactor;
    exponent = IntegerNumber.one;
  }
  final linear = linearBase.matchLinear(variable);
  if (linear == null) return null;
  final scale = constFactors.isEmpty
      ? IntegerNumber.one as Expr
      : Mul.of(constFactors).simplify(assumptions: assumptions);
  return (
    scale: scale,
    linearBase: linearBase,
    slope: linear.a,
    exponent: exponent,
  );
}

/// Solves an overdetermined 2-unknown exact-rational linear system
/// `c0 * coeff0(k) + c1 * coeff1(k) == rhs(k)` for all `k` in [keys].
///
/// When [allowRankOne] is `true`, a consistent rank-1 system returns a solution
/// with one of `c0` or `c1` set to zero; otherwise two linearly independent
/// equations are required.
({RationalNumber c0, RationalNumber c1})? solveTwoScalarLinearSystem<K>(
  Iterable<K> keys,
  RationalNumber Function(K key) coeff0,
  RationalNumber Function(K key) coeff1,
  RationalNumber Function(K key) rhs, {
  bool allowRankOne = false,
}) {
  final keyList = keys is List<K> ? keys : keys.toList(growable: false);
  if (keyList.isEmpty) return null;

  var hasRow1 = false;
  late K row1;
  var hasRow2 = false;
  late K row2;
  RationalNumber det = IntegerNumber.zero;

  for (final key in keyList) {
    final a = coeff0(key);
    final b = coeff1(key);
    if (a.isZero && b.isZero) {
      if (!rhs(key).isZero) return null;
      continue;
    }
    if (!hasRow1) {
      row1 = key;
      hasRow1 = true;
      continue;
    }
    final d = coeff0(row1)
        .mulRational(b)
        .subRational(coeff1(row1).mulRational(a));
    if (!d.isZero) {
      row2 = key;
      hasRow2 = true;
      det = d;
      break;
    }
  }
  if (!hasRow1) return null;
  if (!hasRow2 && !allowRankOne) return null;

  final RationalNumber c0;
  final RationalNumber c1;
  if (hasRow2) {
    final a1 = coeff0(row1);
    final b1 = coeff1(row1);
    final y1 = rhs(row1);
    final a2 = coeff0(row2);
    final b2 = coeff1(row2);
    final y2 = rhs(row2);
    c0 = y1.mulRational(b2).subRational(b1.mulRational(y2)).divRational(det);
    c1 = a1.mulRational(y2).subRational(y1.mulRational(a2)).divRational(det);
  } else {
    final a1 = coeff0(row1);
    final b1 = coeff1(row1);
    final y1 = rhs(row1);
    if (!a1.isZero) {
      c0 = y1.divRational(a1);
      c1 = IntegerNumber.zero;
    } else {
      c0 = IntegerNumber.zero;
      c1 = y1.divRational(b1);
    }
  }

  for (final key in keyList) {
    final lhs = c0
        .mulRational(coeff0(key))
        .addRational(c1.mulRational(coeff1(key)));
    if (lhs != rhs(key)) return null;
  }
  return (c0: c0, c1: c1);
}
