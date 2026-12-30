import '../algebra/expand.dart';
import '../algebra/helpers.dart';
import '../algebra/rational.dart';
import '../algebra/simplify.dart';
import '../assumptions.dart';
import '../ast.dart';
import '../functions/fn.dart';
import '../oracle/domain_oracle.dart';
import '../oracle/zero_equivalence.dart';
import 'differentiation.dart';
import 'integration/integration.dart';
import 'linear_form.dart';

/// Extension providing analytical Laplace and inverse Laplace transforms on
/// [Expr].
extension LaplaceTransformExtension on Expr {
  /// Computes the unilateral Laplace transform
  /// `L{f(t)}(s) = ∫_0^∞ f(t) * exp(-s * t) dt` with respect to [timeVar] into
  /// frequency variable [freqVar].
  ///
  /// Handles linearity, constant factors, powers `t^p` (`p > -1`),
  /// exponentials `exp(a * t + b)`, trigonometric and hyperbolic functions,
  /// frequency shifting (`exp(a * t + b) * g(t)`), and frequency
  /// differentiation (`t^n * g(t)` for `1 <= n <= 6`). Falls back to definite
  /// symbolic integration and returns an unevaluated [Integral] node when no
  /// closed form is found.
  ///
  /// Throws [ArgumentError] if [timeVar] equals [freqVar].
  Expr laplaceTransform(
    String timeVar,
    String freqVar, {
    Assumptions assumptions = Assumptions.none,
  }) => _laplaceTransform(this, timeVar, freqVar, assumptions: assumptions);

  /// Computes the inverse Laplace transform `L^-1{F(s)}(t)` with respect to
  /// [freqVar] into time variable [timeVar].
  ///
  /// Handles linearity, constant factors, time shifting
  /// (`exp(-a * s) * G(s)` for `a > 0`, returning a [Piecewise] step
  /// expression), powers `1 / s^p`, and rational functions via partial
  /// fractions (`apart`), covering linear poles, distinct/repeated quadratic
  /// denominators, and repeated complex-conjugate quadratic factors.
  ///
  /// Throws [ArgumentError] if [freqVar] equals [timeVar], and
  /// [UnsupportedError] when no closed-form inverse transform is found.
  Expr inverseLaplaceTransform(
    String freqVar,
    String timeVar, {
    Assumptions assumptions = Assumptions.none,
  }) => _inverseLaplaceTransform(
    this,
    freqVar,
    timeVar,
    assumptions: assumptions,
  );
}

Expr _laplaceTransform(
  Expr expr,
  String timeVar,
  String freqVar, {
  required Assumptions assumptions,
}) {
  if (timeVar == freqVar) {
    throw ArgumentError(
      'Time variable "$timeVar" and frequency variable "$freqVar" must differ.',
    );
  }
  final tAssumptions = assumptions.withPositive(timeVar);
  final node = expr.simplify(assumptions: tAssumptions);
  final direct = _laplaceCore(node, timeVar, freqVar, tAssumptions);
  if (direct != null && !_hasUnevaluatedIntegral(direct, timeVar)) {
    return direct.simplify(assumptions: assumptions);
  }

  final sVar = Variable(freqVar);
  final tVar = Variable(timeVar);
  final kernel = (node * Pow.of(Constant.e, -sVar * tVar)).simplify(
    assumptions: assumptions.withPositive(freqVar),
  );
  final integrated = kernel.integrate(
    timeVar,
    from: IntegerNumber.zero,
    to: Constant.infinity,
    assumptions: assumptions.withPositive(freqVar),
  );
  if (!_hasUnevaluatedIntegral(integrated, timeVar)) {
    return integrated.simplify(assumptions: assumptions);
  }
  return Integral(
    kernel,
    timeVar,
    lower: IntegerNumber.zero,
    upper: Constant.infinity,
  );
}

Expr? _laplaceCore(
  Expr node,
  String timeVar,
  String freqVar,
  Assumptions assumptions, {
  int depth = 0,
}) {
  if (depth > 8) return null;
  final sVar = Variable(freqVar);

  // Constant with respect to t: L{c} = c / s.
  if (!node.dependsOn(timeVar)) {
    return (node / sVar).simplify(assumptions: assumptions);
  }

  // Linearity over Add.
  if (node case Add(:final terms)) {
    final mapped = <Expr>[];
    for (final term in terms) {
      final lt = _laplaceCore(
        term,
        timeVar,
        freqVar,
        assumptions,
        depth: depth + 1,
      );
      if (lt == null) return null;
      mapped.add(lt);
    }
    return Add.of(mapped).simplify(assumptions: assumptions);
  }

  // Factor out constants independent of t.
  if (node case Mul(:final factors)) {
    final constFactors = <Expr>[];
    final varFactors = <Expr>[];
    for (final f in factors) {
      if (f.dependsOn(timeVar)) {
        varFactors.add(f);
      } else {
        constFactors.add(f);
      }
    }
    if (constFactors.isNotEmpty) {
      final inner = varFactors.length == 1
          ? varFactors.first
          : Mul.of(varFactors);
      final lt = _laplaceCore(
        inner,
        timeVar,
        freqVar,
        assumptions,
        depth: depth + 1,
      );
      if (lt == null) return null;
      return (Mul.of(constFactors) * lt).simplify(assumptions: assumptions);
    }

    // Frequency-shift theorem: L{exp(a*t + b) * g(t)}(s) = exp(b) * L{g}(s - a).
    for (var i = 0; i < varFactors.length; i++) {
      if (varFactors[i] case Pow(base: Constant.e, :final exponent)) {
        if (exponent.matchLinear(timeVar) case (:final a, :final b)) {
          final rest = [
            for (var j = 0; j < varFactors.length; j++)
              if (j != i) varFactors[j],
          ];
          final g = rest.length == 1 ? rest.first : Mul.of(rest);
          final lg = _laplaceCore(
            g,
            timeVar,
            freqVar,
            assumptions,
            depth: depth + 1,
          );
          if (lg != null) {
            final shifted = lg.substitute(freqVar, sVar - a);
            return (Pow.of(Constant.e, b) * shifted).simplify(
              assumptions: assumptions,
            );
          }
        }
      }
    }

    // Frequency-differentiation theorem: L{t^n * g(t)} = (-1)^n d^n/ds^n L{g}(s).
    for (var i = 0; i < varFactors.length; i++) {
      final f = varFactors[i];
      int? n;
      if (f is Variable && f.name == timeVar) {
        n = 1;
      } else if (f
          case Pow(
            base: Variable(:final name),
            exponent: IntegerNumber(asInt: final exp?),
          )
          when name == timeVar && exp >= 1 && exp <= 6) {
        n = exp;
      }
      if (n != null) {
        final rest = [
          for (var j = 0; j < varFactors.length; j++)
            if (j != i) varFactors[j],
        ];
        final g = rest.length == 1 ? rest.first : Mul.of(rest);
        final lg = _laplaceCore(
          g,
          timeVar,
          freqVar,
          assumptions,
          depth: depth + 1,
        );
        if (lg != null) {
          final deriv = lg.derivative(
            freqVar,
            order: n,
            assumptions: assumptions,
          );
          final sign = n.isOdd ? IntegerNumber.negativeOne : IntegerNumber.one;
          return (sign * deriv).simplify(assumptions: assumptions);
        }
      }
    }

    // Try expanding small products (e.g., (t + 1) * exp(t) or (t + 1)^2).
    if (depth < 2 && !exceedsNodeBudget(node, 80)) {
      final expanded = node.expand(assumptions: assumptions);
      if (expanded != node && expanded is Add) {
        return _laplaceCore(
          expanded,
          timeVar,
          freqVar,
          assumptions,
          depth: depth + 1,
        );
      }
    }
    return null;
  }

  // t -> 1 / s^2.
  if (node is Variable && node.name == timeVar) {
    return (IntegerNumber.one / Pow.of(sVar, IntegerNumber.two)).simplify(
      assumptions: assumptions,
    );
  }

  // Powers: t^p and exp(a*t + b).
  if (node case Pow(:final base, :final exponent)) {
    if (base is Variable &&
        base.name == timeVar &&
        !exponent.dependsOn(timeVar)) {
      if (exponent case IntegerNumber(asInt: final n?) when n >= 0) {
        return (_factorialExpr(n) / Pow.of(sVar, IntegerNumber.of(n + 1)))
            .simplify(assumptions: assumptions);
      }
      if (exponent is RealNumeric && exponent.toDouble() > -1.0) {
        return (Fn.gamma(exponent + IntegerNumber.one) /
                Pow.of(sVar, exponent + IntegerNumber.one))
            .simplify(assumptions: assumptions);
      }
    }
    if (base == Constant.e) {
      if (exponent.matchLinear(timeVar) case (:final a, :final b)) {
        return (Pow.of(Constant.e, b) / (sVar - a)).simplify(
          assumptions: assumptions,
        );
      }
    }
    if (depth < 2 &&
        exponent is IntegerNumber &&
        exponent.asInt != null &&
        exponent.asInt! >= 2 &&
        exponent.asInt! <= 6 &&
        !exceedsNodeBudget(node, 40)) {
      final expanded = node.expand(assumptions: assumptions);
      if (expanded != node && expanded is Add) {
        return _laplaceCore(
          expanded,
          timeVar,
          freqVar,
          assumptions,
          depth: depth + 1,
        );
      }
    }
    return null;
  }

  // Trig and hyperbolic functions with affine arguments w*t + phi.
  if (node case Call(:final id, args: [final arg])) {
    if (arg.matchLinear(timeVar) case (:final a, :final b)) {
      final sSq = Pow.of(sVar, IntegerNumber.two);
      final wSq = Pow.of(a, IntegerNumber.two);
      return switch (id) {
        FunctionId.sin =>
          ((a * Fn.cos(b) + sVar * Fn.sin(b)) / (sSq + wSq)).simplify(
            assumptions: assumptions,
          ),
        FunctionId.cos =>
          ((sVar * Fn.cos(b) - a * Fn.sin(b)) / (sSq + wSq)).simplify(
            assumptions: assumptions,
          ),
        FunctionId.sinh =>
          ((a * Fn.cosh(b) + sVar * Fn.sinh(b)) / (sSq - wSq)).simplify(
            assumptions: assumptions,
          ),
        FunctionId.cosh =>
          ((sVar * Fn.cosh(b) + a * Fn.sinh(b)) / (sSq - wSq)).simplify(
            assumptions: assumptions,
          ),
        _ => null,
      };
    }
  }

  return null;
}

Expr _inverseLaplaceTransform(
  Expr expr,
  String freqVar,
  String timeVar, {
  required Assumptions assumptions,
}) {
  if (freqVar == timeVar) {
    throw ArgumentError(
      'Frequency variable "$freqVar" and time variable "$timeVar" must differ.',
    );
  }
  final node = expr.simplify(assumptions: assumptions);
  final direct = _inverseLaplaceCore(node, freqVar, timeVar, assumptions);
  if (direct != null) {
    return direct.simplify(assumptions: assumptions);
  }

  // Try partial fraction decomposition for rational expressions in s.
  final decomposed = node
      .apart(freqVar, assumptions: assumptions)
      .simplify(assumptions: assumptions);
  if (decomposed != node) {
    final res = _inverseLaplaceCore(decomposed, freqVar, timeVar, assumptions);
    if (res != null) {
      return res.simplify(assumptions: assumptions);
    }
  }

  throw UnsupportedError(
    'Cannot compute closed-form inverse Laplace transform of $expr',
  );
}

Expr? _inverseLaplaceCore(
  Expr node,
  String freqVar,
  String timeVar,
  Assumptions assumptions, {
  int depth = 0,
}) {
  if (depth > 8) return null;
  final oracle = DomainOracle(assumptions);
  final tVar = Variable(timeVar);

  // Zero transforms to zero.
  if (isZeroExpr(node)) return IntegerNumber.zero;

  // Linearity over Add.
  if (node case Add(:final terms)) {
    final mapped = <Expr>[];
    for (final term in terms) {
      final inv = _inverseLaplaceCore(
        term,
        freqVar,
        timeVar,
        assumptions,
        depth: depth + 1,
      );
      if (inv == null) return null;
      mapped.add(inv);
    }
    return Add.of(mapped).simplify(assumptions: assumptions);
  }

  // Constant factor pull-out and time-shift theorem: exp(-a*s) * G(s).
  if (node case Mul(:final factors)) {
    final constFactors = <Expr>[];
    final varFactors = <Expr>[];
    for (final f in factors) {
      if (f.dependsOn(freqVar)) {
        varFactors.add(f);
      } else {
        constFactors.add(f);
      }
    }
    if (constFactors.isNotEmpty) {
      final inner = varFactors.length == 1
          ? varFactors.first
          : Mul.of(varFactors);
      final inv = _inverseLaplaceCore(
        inner,
        freqVar,
        timeVar,
        assumptions,
        depth: depth + 1,
      );
      if (inv == null) return null;
      return (Mul.of(constFactors) * inv).simplify(assumptions: assumptions);
    }

    for (var i = 0; i < varFactors.length; i++) {
      if (varFactors[i] case Pow(base: Constant.e, :final exponent)) {
        if (exponent.matchLinear(freqVar) case (:final a, :final b)
            when isZeroExpr(b)) {
          final delay = (-a).simplify(assumptions: assumptions);
          if (oracle.signOf(delay) == Sign.positive) {
            final rest = [
              for (var j = 0; j < varFactors.length; j++)
                if (j != i) varFactors[j],
            ];
            final g = rest.length == 1 ? rest.first : Mul.of(rest);
            final invG = _inverseLaplaceCore(
              g,
              freqVar,
              timeVar,
              assumptions,
              depth: depth + 1,
            );
            if (invG != null) {
              final shifted = invG
                  .substitute(timeVar, tVar - delay)
                  .simplify(assumptions: assumptions);
              return Piecewise([
                (relation: Relational.greaterEqual(tVar, delay), expr: shifted),
              ], otherwise: IntegerNumber.zero);
            }
          }
        }
      }
    }
  }

  // Split numerator and denominator to match canonical rational atoms.
  final (numExpr, denExpr) = splitNumeratorDenominator(node);
  if (denExpr == IntegerNumber.one || !denExpr.dependsOn(freqVar)) {
    return null;
  }

  // Fractional or integer power: c / s^p (p > 0).
  if (!numExpr.dependsOn(freqVar)) {
    if (denExpr is Variable && denExpr.name == freqVar) {
      return numExpr.simplify(assumptions: assumptions);
    }
    if (denExpr case Pow(base: Variable(:final name), exponent: final p)
        when name == freqVar && !p.dependsOn(freqVar)) {
      if (p case IntegerNumber(asInt: final n?) when n >= 1) {
        return (numExpr *
                Pow.of(tVar, IntegerNumber.of(n - 1)) /
                _factorialExpr(n - 1))
            .simplify(assumptions: assumptions);
      }
      if (p is RealNumeric && p.toDouble() > 0.0) {
        return (numExpr * Pow.of(tVar, p - IntegerNumber.one) / Fn.gamma(p))
            .simplify(assumptions: assumptions);
      }
    }
  }

  // Repeated or simple linear pole: c / (a*s + b)^n.
  if (!numExpr.dependsOn(freqVar)) {
    var base = denExpr;
    var order = 1;
    if (denExpr
        case Pow(base: final b, exponent: IntegerNumber(asInt: final n?))
        when n >= 1) {
      base = b;
      order = n;
    }
    if (base.matchLinear(freqVar) case (:final a, :final b)) {
      final root = (-b / a).simplify(assumptions: assumptions);
      final scale = (numExpr / Pow.of(a, IntegerNumber.of(order))).simplify(
        assumptions: assumptions,
      );
      final tPow = order == 1
          ? IntegerNumber.one
          : Pow.of(tVar, IntegerNumber.of(order - 1));
      return (scale *
              tPow *
              Pow.of(Constant.e, root * tVar) /
              _factorialExpr(order - 1))
          .simplify(assumptions: assumptions);
    }
  }

  // Quadratic denominator: (p*s + q) / (a*s^2 + b*s + c).
  final numLin = numExpr.dependsOn(freqVar)
      ? numExpr.matchLinear(freqVar)
      : (a: IntegerNumber.zero as Expr, b: numExpr);
  final denQuad = _matchQuadratic(denExpr, freqVar, assumptions);
  if (numLin != null && denQuad != null) {
    return _invertQuadraticFraction(
      p: numLin.a,
      q: numLin.b,
      a: denQuad.a,
      b: denQuad.b,
      c: denQuad.c,
      timeVar: timeVar,
      oracle: oracle,
      assumptions: assumptions,
    );
  }

  // Repeated quadratic: (p*s + q) / (a*s^2 + b*s + c)^2.
  if (numLin != null &&
      denExpr is Pow &&
      denExpr.exponent == IntegerNumber.two) {
    final innerQuad = _matchQuadratic(denExpr.base, freqVar, assumptions);
    if (innerQuad != null) {
      final alpha = (-innerQuad.b / (IntegerNumber.two * innerQuad.a)).simplify(
        assumptions: assumptions,
      );
      final betaSq =
          (innerQuad.c / innerQuad.a - Pow.of(alpha, IntegerNumber.two))
              .simplify(assumptions: assumptions);
      if (oracle.signOf(betaSq) == Sign.positive) {
        final w = Pow.of(
          betaSq,
          FractionNumber.half,
        ).simplify(assumptions: assumptions);
        final aSq = Pow.of(innerQuad.a, IntegerNumber.two);
        final p = numLin.a;
        final qShift = (numLin.b + p * alpha).simplify(
          assumptions: assumptions,
        );
        final wt = w * tVar;
        final sPart = p * tVar * Fn.sin(wt) / (IntegerNumber.two * w);
        final cPart =
            qShift *
            (Fn.sin(wt) - wt * Fn.cos(wt)) /
            (IntegerNumber.two * Pow.of(w, IntegerNumber.of(3)));
        return (Pow.of(Constant.e, alpha * tVar) * (sPart + cPart) / aSq)
            .simplify(assumptions: assumptions);
      }
    }
  }

  // Partial-fraction fallback for un-decomposed compound denominators.
  if (depth == 0) {
    final parted = node
        .apart(freqVar, assumptions: assumptions)
        .simplify(assumptions: assumptions);
    if (parted != node) {
      return _inverseLaplaceCore(
        parted,
        freqVar,
        timeVar,
        assumptions,
        depth: depth + 1,
      );
    }
  }

  return null;
}

Expr _invertQuadraticFraction({
  required Expr p,
  required Expr q,
  required Expr a,
  required Expr b,
  required Expr c,
  required String timeVar,
  required DomainOracle oracle,
  required Assumptions assumptions,
}) {
  final tVar = Variable(timeVar);
  final alpha = (-b / (IntegerNumber.two * a)).simplify(
    assumptions: assumptions,
  );
  final betaSq = (c / a - Pow.of(alpha, IntegerNumber.two)).simplify(
    assumptions: assumptions,
  );
  final qShift = (q + p * alpha).simplify(assumptions: assumptions);
  final expFactor = Pow.of(Constant.e, alpha * tVar) / a;
  final betaSign = oracle.signOf(betaSq);

  if (betaSign == Sign.zero) {
    return (expFactor * (p + qShift * tVar)).simplify(assumptions: assumptions);
  }
  if (betaSign == Sign.negative) {
    final w = Pow.of(
      -betaSq,
      FractionNumber.half,
    ).simplify(assumptions: assumptions);
    final wt = w * tVar;
    return (expFactor * (p * Fn.cosh(wt) + (qShift / w) * Fn.sinh(wt)))
        .simplify(assumptions: assumptions);
  }
  final w = Pow.of(
    betaSq,
    FractionNumber.half,
  ).simplify(assumptions: assumptions);
  final wt = w * tVar;
  return (expFactor * (p * Fn.cos(wt) + (qShift / w) * Fn.sin(wt))).simplify(
    assumptions: assumptions,
  );
}

({Expr a, Expr b, Expr c})? _matchQuadratic(
  Expr expr,
  String variable,
  Assumptions assumptions,
) {
  final expanded = expr.expand(assumptions: assumptions);
  final terms = expanded is Add ? expanded.terms : [expanded];
  var a = IntegerNumber.zero as Expr;
  var b = IntegerNumber.zero as Expr;
  var c = IntegerNumber.zero as Expr;

  for (final term in terms) {
    if (!term.dependsOn(variable)) {
      c = c + term;
      continue;
    }
    final factors = term is Mul ? term.factors : [term];
    var deg = 0;
    final coeffFactors = <Expr>[];
    for (final f in factors) {
      if (!f.dependsOn(variable)) {
        coeffFactors.add(f);
      } else if (f is Variable && f.name == variable) {
        deg += 1;
      } else if (f
          case Pow(
            base: Variable(:final name),
            exponent: IntegerNumber(asInt: final n?),
          )
          when name == variable && n >= 0) {
        deg += n;
      } else {
        return null;
      }
    }
    final coeff = coeffFactors.isEmpty
        ? IntegerNumber.one
        : (coeffFactors.length == 1
              ? coeffFactors.first
              : Mul.of(coeffFactors));
    if (deg == 2) {
      a = a + coeff;
    } else if (deg == 1) {
      b = b + coeff;
    } else if (deg == 0) {
      c = c + coeff;
    } else {
      return null;
    }
  }

  final sA = a.simplify(assumptions: assumptions);
  if (isZeroExpr(sA)) return null;
  return (
    a: sA,
    b: b.simplify(assumptions: assumptions),
    c: c.simplify(assumptions: assumptions),
  );
}

Expr _factorialExpr(int n) {
  var result = BigInt.one;
  for (var i = 2; i <= n; i++) {
    result *= BigInt.from(i);
  }
  return IntegerNumber(result);
}

bool _hasUnevaluatedIntegral(Expr expr, String variable) =>
    expr.anyNode((n) => n is Integral && n.variable == variable);
