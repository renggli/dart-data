import '../../algebra/expand.dart';
import '../../algebra/helpers.dart';
import '../../algebra/simplify.dart';
import '../../assumptions.dart';
import '../../ast.dart';
import '../../functions/fn.dart';
import '../../oracle/sign.dart';
import '../differentiation.dart';
import '../limit.dart';
import '../linear_form.dart';
import 'definite.dart';
import 'integration.dart';
import 'integration_helpers.dart';
import 'integration_power_mul.dart';

/// Integrates `sin(inner)` with respect to [variable].
Expr? antiDerivSin(Expr inner, String variable) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return (-Fn.cos(inner) / a).simplify();
  }
  if (_matchQuadraticArgs(inner, variable) case (
    :final a,
    :final b,
    :final c,
  )) {
    final shift = (b / (IntegerNumber.two * a)).simplify();
    final phi = (c - b * b / (IntegerNumber.of(4) * a)).simplify();
    final u = (Variable(variable) + shift).simplify();
    final absA = isNegativeConstant(a) ? (-a).simplify() : a;
    final sign = isNegativeConstant(a)
        ? IntegerNumber.negativeOne
        : IntegerNumber.one;
    final twoA = (IntegerNumber.two * absA).simplify();
    final scale = Pow.of(Constant.pi / twoA, FractionNumber.half);
    final arg = (Pow.of(twoA / Constant.pi, FractionNumber.half) * u)
        .simplify();
    final sPart = (sign * scale * Fn.fresnelS(arg)).simplify();
    if (phi is Number && phi.isZero) return sPart;
    final cPart = (scale * Fn.fresnelC(arg)).simplify();
    return (Fn.cos(phi) * sPart + Fn.sin(phi) * cPart).simplify();
  }
  return null;
}

/// Integrates `cos(inner)` with respect to [variable].
Expr? antiDerivCos(Expr inner, String variable) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return (Fn.sin(inner) / a).simplify();
  }
  if (_matchQuadraticArgs(inner, variable) case (
    :final a,
    :final b,
    :final c,
  )) {
    final shift = (b / (IntegerNumber.two * a)).simplify();
    final phi = (c - b * b / (IntegerNumber.of(4) * a)).simplify();
    final u = (Variable(variable) + shift).simplify();
    final absA = isNegativeConstant(a) ? (-a).simplify() : a;
    final sign = isNegativeConstant(a)
        ? IntegerNumber.negativeOne
        : IntegerNumber.one;
    final twoA = (IntegerNumber.two * absA).simplify();
    final scale = Pow.of(Constant.pi / twoA, FractionNumber.half);
    final arg = (Pow.of(twoA / Constant.pi, FractionNumber.half) * u)
        .simplify();
    final cPart = (scale * Fn.fresnelC(arg)).simplify();
    if (phi is Number && phi.isZero) return cPart;
    final sPart = (sign * scale * Fn.fresnelS(arg)).simplify();
    return (Fn.cos(phi) * cPart - Fn.sin(phi) * sPart).simplify();
  }
  return null;
}

({Expr a, Expr b, Expr c})? _matchQuadraticArgs(Expr expr, String variable) {
  final coeffs = extractPolynomialCoefficients(expr, variable);
  if (coeffs == null || maxPolynomialDegree(coeffs) != 2) return null;
  final a = coeffs[2];
  if (a == null || (a is Number && a.isZero)) return null;
  return (
    a: a,
    b: coeffs[1] ?? IntegerNumber.zero,
    c: coeffs[0] ?? IntegerNumber.zero,
  );
}

/// Matches a scaled square `c * u(x)^2` and returns the base `sqrt(c) * u(x)`.
Expr? matchScaledSquare(Expr expr, String variable) {
  final coeffs = extractPolynomialCoefficients(expr, variable);
  if (coeffs == null || maxPolynomialDegree(coeffs) != 2) return null;
  final c1 = coeffs[1] ?? IntegerNumber.zero;
  final c0 = coeffs[0] ?? IntegerNumber.zero;
  if (c1 != IntegerNumber.zero || c0 != IntegerNumber.zero) return null;
  return coeffs[2];
}

/// Returns `ln(u)` when `u` is proven positive under [assumptions] or may
/// evaluate to a complex value, otherwise `ln(abs(u))`, factoring out always-
/// holomorphic exponential factors `e^g` cleanly without introducing non-
/// holomorphic `exp(re(g))` terms.
Expr logAntiderivative(Expr u, Assumptions assumptions) {
  if (u case Pow(base: Constant.e, :final exponent)) {
    return exponent;
  }
  if (u case Mul(:final factors)) {
    final expTerms = <Expr>[];
    final rest = <Expr>[];
    for (final f in factors) {
      if (f case Pow(base: Constant.e, :final exponent)) {
        expTerms.add(exponent);
      } else {
        rest.add(f);
      }
    }
    if (expTerms.isNotEmpty) {
      final linSum = expTerms.length == 1
          ? expTerms.first
          : Add.of(expTerms).simplify(assumptions: assumptions);
      if (rest.isEmpty) return linSum;
      final restProd = rest.length == 1
          ? rest.first
          : Mul.of(rest).simplify(assumptions: assumptions);
      return (linSum + logAntiderivative(restProd, assumptions)).simplify(
        assumptions: assumptions,
      );
    }
  }
  return isPositiveExpr(u, assumptions: assumptions) || mayBeComplexExpr(u)
      ? Fn.ln(u)
      : Fn.ln(Fn.abs(u));
}

/// Integrates `tan(inner)` with respect to [variable].
Expr? antiDerivTan(
  Expr inner,
  String variable, {
  required Assumptions assumptions,
}) => switch (inner.matchLinear(variable)) {
  (:final a, b: _) =>
    (-logAntiderivative(Fn.cos(inner), assumptions) / a).simplify(
      assumptions: assumptions,
    ),
  null => null,
};

Expr? _matchReciprocalLinear(Expr inner, String variable) {
  final prod = (inner * Variable(variable)).simplify();
  return prod.dependsOn(variable) ? null : prod;
}

/// Integrates `asin(inner)` with respect to [variable].
Expr? antiDerivAsin(Expr inner, String variable) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return ((inner * Fn.asin(inner) +
                Pow.of(
                  IntegerNumber.one - Pow.of(inner, IntegerNumber.two),
                  FractionNumber.half,
                )) /
            a)
        .simplify();
  }
  if (_matchReciprocalLinear(inner, variable) case final c?) {
    final xVar = Variable(variable);
    final s = Pow.of(
      IntegerNumber.one - Pow.of(inner, IntegerNumber.two),
      FractionNumber.half,
    );
    return (xVar * Fn.asin(inner) +
            c *
                logAntiderivative(
                  (xVar * (IntegerNumber.one + s)) / c,
                  Assumptions.none,
                ))
        .simplify();
  }
  return null;
}

/// Integrates `acos(inner)` with respect to [variable].
Expr? antiDerivAcos(Expr inner, String variable) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return ((inner * Fn.acos(inner) -
                Pow.of(
                  IntegerNumber.one - Pow.of(inner, IntegerNumber.two),
                  FractionNumber.half,
                )) /
            a)
        .simplify();
  }
  if (_matchReciprocalLinear(inner, variable) case final c?) {
    final xVar = Variable(variable);
    final s = Pow.of(
      IntegerNumber.one - Pow.of(inner, IntegerNumber.two),
      FractionNumber.half,
    );
    return (xVar * Fn.acos(inner) -
            c *
                logAntiderivative(
                  (xVar * (IntegerNumber.one + s)) / c,
                  Assumptions.none,
                ))
        .simplify();
  }
  return null;
}

/// Integrates `atan(inner)` with respect to [variable].
Expr? antiDerivAtan(Expr inner, String variable) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return ((inner * Fn.atan(inner) -
                FractionNumber.half *
                    Fn.ln(
                      IntegerNumber.one + Pow.of(inner, IntegerNumber.two),
                    )) /
            a)
        .simplify();
  }
  if (_matchReciprocalLinear(inner, variable) case final c?) {
    final xVar = Variable(variable);
    return (xVar * Fn.atan(inner) +
            (c / IntegerNumber.two) *
                Fn.ln(
                  Pow.of(xVar, IntegerNumber.two) +
                      Pow.of(c, IntegerNumber.two),
                ))
        .simplify();
  }
  if (_matchExpScaledLinear(inner, variable) case (
    scale: _,
    :final base,
    :final a,
    b: _,
  )) {
    final lnBase = base == Constant.e ? IntegerNumber.one : Fn.ln(base);
    final cEff = (a * lnBase).simplify();
    return ((ComplexNumber.i / (IntegerNumber.two * cEff)) *
            (Fn.polylog(IntegerNumber.two, -ComplexNumber.i * inner) -
                Fn.polylog(IntegerNumber.two, ComplexNumber.i * inner)))
        .simplify();
  }
  return null;
}

/// Integrates `sinh(inner)` with respect to [variable].
Expr? antiDerivSinh(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) => (Fn.cosh(inner) / a).simplify(),
      null => null,
    };

/// Integrates `cosh(inner)` with respect to [variable].
Expr? antiDerivCosh(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) => (Fn.sinh(inner) / a).simplify(),
      null => null,
    };

/// Integrates `tanh(inner)` with respect to [variable].
Expr? antiDerivTanh(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) => (Fn.ln(Fn.cosh(inner)) / a).simplify(),
      null => null,
    };

/// Integrates `abs(inner)` with respect to [variable].
Expr? antiDerivAbs(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) =>
        ((inner * Fn.abs(inner)) / (IntegerNumber.two * a)).simplify(),
      null => null,
    };

/// Integrates `ln(inner)` with respect to [variable].
Expr? antiDerivLn(
  Expr inner,
  String variable, {
  required Assumptions assumptions,
  int depth = 0,
}) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return ((inner * Fn.ln(inner) - inner) / a).simplify(
      assumptions: assumptions,
    );
  }
  if (_matchLinPlusExp(inner, variable) case (
    :final constTerm,
    :final expTerm,
    :final base,
    :final slope,
  )) {
    final r = (expTerm / constTerm).simplify(assumptions: assumptions);
    final lnBase = base == Constant.e
        ? IntegerNumber.one
        : Fn.ln(base).simplify(assumptions: assumptions);
    final cEff = (slope * lnBase).simplify(assumptions: assumptions);
    return (Fn.ln(constTerm) * Variable(variable) -
            Fn.polylog(IntegerNumber.two, -r) / cEff)
        .simplify(assumptions: assumptions);
  }
  if (inner case Call(id: FunctionId.abs, args: [final sub])) {
    if (_matchLinPlusExp(sub, variable) case (
      :final constTerm,
      :final expTerm,
      :final base,
      :final slope,
    )) {
      final r = (expTerm / constTerm).simplify(assumptions: assumptions);
      final lnBase = base == Constant.e
          ? IntegerNumber.one
          : Fn.ln(base).simplify(assumptions: assumptions);
      final cEff = (slope * lnBase).simplify(assumptions: assumptions);
      return (Fn.ln(Fn.abs(constTerm)) * Variable(variable) -
              Fn.polylog(IntegerNumber.two, -r) / cEff)
          .simplify(assumptions: assumptions);
    }
  }
  if (depth < 3 && (inner is Mul || inner is Pow)) {
    final rawFactors = inner is Mul ? inner.factors : [inner];
    final items = <({Expr base, int exp})>[];
    var allPositiveOrAbs = true;
    for (final f in rawFactors) {
      if (f case Pow(:final base, exponent: IntegerNumber(asInt: final k?))) {
        if ((base is Call && base.id == FunctionId.abs) ||
            isPositiveExpr(base, assumptions: assumptions)) {
          items.add((base: base, exp: k));
        } else {
          allPositiveOrAbs = false;
          break;
        }
      } else if ((f is Call && f.id == FunctionId.abs) ||
          isPositiveExpr(f, assumptions: assumptions)) {
        items.add((base: f, exp: 1));
      } else {
        allPositiveOrAbs = false;
        break;
      }
    }
    if (allPositiveOrAbs &&
        items.any((it) => it.base.dependsOn(variable)) &&
        (items.length >= 2 || (items.length == 1 && items.first.exp != 1))) {
      final sumTerms = <Expr>[];
      var allOk = true;
      for (final (:base, :exp) in items) {
        if (!base.dependsOn(variable)) {
          sumTerms.add(
            (IntegerNumber.of(exp) * Fn.ln(base) * Variable(variable)).simplify(
              assumptions: assumptions,
            ),
          );
          continue;
        }
        final subInt = antiDerivative(
          Fn.ln(base),
          variable,
          assumptions: assumptions,
          depth: depth + 1,
        );
        if (hasUnevaluatedIntegral(subInt, variable)) {
          allOk = false;
          break;
        }
        sumTerms.add(
          (IntegerNumber.of(exp) * subInt).simplify(assumptions: assumptions),
        );
      }
      if (allOk) {
        return Add.of(sumTerms).simplify(assumptions: assumptions);
      }
    }
  }
  if (inner case Call(id: FunctionId.ln, args: [final arg])) {
    if (arg.matchLinear(variable) case (:final a, b: _)) {
      return ((arg * Fn.ln(inner) - Fn.li(arg)) / a).simplify(
        assumptions: assumptions,
      );
    }
  }
  if (depth < 2) {
    if (inner case Pow(:final base, :final exponent)
        when !base.dependsOn(variable) &&
            (base == Constant.e ||
                isPositiveExpr(base, assumptions: assumptions))) {
      final lnBase = base == Constant.e ? IntegerNumber.one : Fn.ln(base);
      final gInt = antiDerivative(
        exponent,
        variable,
        assumptions: assumptions,
        depth: depth + 1,
      );
      if (!hasUnevaluatedIntegral(gInt, variable)) {
        return (lnBase * gInt).simplify(assumptions: assumptions);
      }
    }
  }
  if (depth >= 2) return null;
  final uPrime = (inner.derivative(variable, assumptions: assumptions) / inner)
      .simplify(assumptions: assumptions);
  final (uNum, uDen) = splitNumeratorDenominator(uPrime);
  final uNumExp = uNum
      .expand(assumptions: assumptions)
      .simplify(assumptions: assumptions);
  final uDenExp = uDen
      .expand(assumptions: assumptions)
      .simplify(assumptions: assumptions);
  if (polynomialDegree(uNumExp, variable) != null &&
      polynomialDegree(uDenExp, variable) != null) {
    final rem = (Variable(variable) * uNumExp / uDenExp).simplify(
      assumptions: assumptions,
    );
    final remInt = antiDerivative(
      rem,
      variable,
      assumptions: assumptions,
      depth: depth + 1,
    );
    if (!hasUnevaluatedIntegral(remInt, variable)) {
      return (Variable(variable) * Fn.ln(inner) - remInt).simplify(
        assumptions: assumptions,
      );
    }
  }
  return null;
}

/// Integrates `lambertW(inner)` (branch [branch]) with respect to [variable].
Expr? antiDerivLambertW(Expr inner, int branch, String variable) {
  final wExpr = branch == 0
      ? Fn.lambertW(inner)
      : Fn.lambertW(inner, IntegerNumber.of(branch));
  return switch (inner.matchLinear(variable)) {
    (:final a, b: _) =>
      ((inner * (wExpr - IntegerNumber.one) + Pow.of(Constant.e, wExpr)) / a)
          .simplify(),
    null => null,
  };
}

/// Integrates `erf(inner)` with respect to [variable].
Expr? antiDerivErf(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) =>
        ((inner * Fn.erf(inner) +
                    Pow.of(Constant.e, -Pow.of(inner, IntegerNumber.two)) /
                        Pow.of(Constant.pi, FractionNumber.half)) /
                a)
            .simplify(),
      null => null,
    };

/// Integrates `erfc(inner)` with respect to [variable].
Expr? antiDerivErfc(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) =>
        ((inner * Fn.erfc(inner) -
                    Pow.of(Constant.e, -Pow.of(inner, IntegerNumber.two)) /
                        Pow.of(Constant.pi, FractionNumber.half)) /
                a)
            .simplify(),
      null => null,
    };

/// Integrates `erfi(inner)` with respect to [variable].
Expr? antiDerivErfi(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) =>
        ((inner * Fn.erfi(inner) -
                    Pow.of(Constant.e, Pow.of(inner, IntegerNumber.two)) /
                        Pow.of(Constant.pi, FractionNumber.half)) /
                a)
            .simplify(),
      null => null,
    };

/// Integrates `fresnelS(inner)` with respect to [variable].
Expr? antiDerivFresnelS(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) =>
        ((inner * Fn.fresnelS(inner) +
                    Fn.cos(
                          Constant.pi *
                              Pow.of(inner, IntegerNumber.two) /
                              IntegerNumber.two,
                        ) /
                        Constant.pi) /
                a)
            .simplify(),
      null => null,
    };

/// Integrates `fresnelC(inner)` with respect to [variable].
Expr? antiDerivFresnelC(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) =>
        ((inner * Fn.fresnelC(inner) -
                    Fn.sin(
                          Constant.pi *
                              Pow.of(inner, IntegerNumber.two) /
                              IntegerNumber.two,
                        ) /
                        Constant.pi) /
                a)
            .simplify(),
      null => null,
    };

/// Integrates `expIntegralEi(inner)` with respect to [variable].
Expr? antiDerivExpIntegralEi(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) =>
        ((inner * Fn.ei(inner) - Pow.of(Constant.e, inner)) / a).simplify(),
      null => null,
    };

/// Integrates `logIntegralLi(inner)` with respect to [variable].
Expr? antiDerivLogIntegralLi(Expr inner, String variable) =>
    switch (inner.matchLinear(variable)) {
      (:final a, b: _) =>
        ((inner * Fn.li(inner) - Fn.ei(IntegerNumber.two * Fn.ln(inner))) / a)
            .simplify(),
      null => null,
    };

/// Integrates `sinIntegralSi(inner)` with respect to [variable].
Expr? antiDerivSinIntegralSi(Expr inner, String variable) => switch (inner
    .matchLinear(variable)) {
  (:final a, b: _) => ((inner * Fn.si(inner) + Fn.cos(inner)) / a).simplify(),
  null => null,
};

/// Integrates `cosIntegralCi(inner)` with respect to [variable].
Expr? antiDerivCosIntegralCi(Expr inner, String variable) => switch (inner
    .matchLinear(variable)) {
  (:final a, b: _) => ((inner * Fn.ci(inner) - Fn.sin(inner)) / a).simplify(),
  null => null,
};

/// Integrates `sinhIntegralShi(inner)` with respect to [variable].
Expr? antiDerivSinhIntegralShi(Expr inner, String variable) => switch (inner
    .matchLinear(variable)) {
  (:final a, b: _) => ((inner * Fn.shi(inner) - Fn.cosh(inner)) / a).simplify(),
  null => null,
};

/// Integrates `coshIntegralChi(inner)` with respect to [variable].
Expr? antiDerivCoshIntegralChi(Expr inner, String variable) => switch (inner
    .matchLinear(variable)) {
  (:final a, b: _) => ((inner * Fn.chi(inner) - Fn.sinh(inner)) / a).simplify(),
  null => null,
};

/// Integrates `asinh(inner)` with respect to [variable].
Expr? antiDerivAsinh(Expr inner, String variable) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return ((inner * Fn.asinh(inner) -
                Pow.of(
                  Pow.of(inner, IntegerNumber.two) + IntegerNumber.one,
                  FractionNumber.half,
                )) /
            a)
        .simplify();
  }
  if (_matchReciprocalLinear(inner, variable) case final c?) {
    final xVar = Variable(variable);
    final s = Pow.of(
      IntegerNumber.one + Pow.of(inner, IntegerNumber.two),
      FractionNumber.half,
    );
    return (xVar * Fn.asinh(inner) +
            c *
                logAntiderivative(
                  (xVar * (IntegerNumber.one + s)) / c,
                  Assumptions.none,
                ))
        .simplify();
  }
  return null;
}

/// Integrates `acosh(inner)` with respect to [variable].
Expr? antiDerivAcosh(Expr inner, String variable) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return ((inner * Fn.acosh(inner) -
                Pow.of(
                  Pow.of(inner, IntegerNumber.two) - IntegerNumber.one,
                  FractionNumber.half,
                )) /
            a)
        .simplify();
  }
  if (_matchReciprocalLinear(inner, variable) case final c?) {
    final xVar = Variable(variable);
    final s =
        Pow.of(inner - IntegerNumber.one, FractionNumber.half) *
        Pow.of(inner + IntegerNumber.one, FractionNumber.half);
    return (xVar * Fn.acosh(inner) - c * Fn.atan(s)).simplify();
  }
  return null;
}

/// Integrates `atanh(inner)` with respect to [variable].
Expr? antiDerivAtanh(Expr inner, String variable) {
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    return ((inner * Fn.atanh(inner) +
                FractionNumber.half *
                    Fn.ln(
                      IntegerNumber.one - Pow.of(inner, IntegerNumber.two),
                    )) /
            a)
        .simplify();
  }
  if (_matchReciprocalLinear(inner, variable) case final c?) {
    final xVar = Variable(variable);
    return (xVar * Fn.atanh(inner) +
            (c / IntegerNumber.two) *
                logAntiderivative(
                  Pow.of(xVar, IntegerNumber.two) -
                      Pow.of(c, IntegerNumber.two),
                  Assumptions.none,
                ))
        .simplify();
  }
  if (_matchExpScaledLinear(inner, variable) case (
    scale: _,
    :final base,
    :final a,
    b: _,
  )) {
    final lnBase = base == Constant.e ? IntegerNumber.one : Fn.ln(base);
    final cEff = (a * lnBase).simplify();
    return ((IntegerNumber.one / (IntegerNumber.two * cEff)) *
            (Fn.polylog(IntegerNumber.two, inner) -
                Fn.polylog(IntegerNumber.two, -inner)))
        .simplify();
  }
  return null;
}

/// Integrates `zeta(s, a + b*x)` with respect to [variable].
Expr? antiDerivZeta(
  List<Expr> args,
  String variable, {
  required Assumptions assumptions,
}) {
  if (args.length < 2 || args[0].dependsOn(variable)) return null;
  final s = args[0];
  if (args[1].matchLinear(variable) case (:final a, b: _)) {
    if (s == IntegerNumber.two || (s is RealNumber && s.value == 2.0)) {
      return (Fn.digamma(args[1]) / a).simplify(assumptions: assumptions);
    }
    final oneMinusS = (IntegerNumber.one - s).simplify(
      assumptions: assumptions,
    );
    if (oneMinusS is Number && oneMinusS.isZero) return null;
    final sMinus1 = (s - IntegerNumber.one).simplify(assumptions: assumptions);
    return (Fn.zeta(sMinus1, args[1]) / (a * oneMinusS)).simplify(
      assumptions: assumptions,
    );
  }
  return null;
}

/// Integrates `digamma(a + b*x)` with respect to [variable].
Expr? antiDerivDigamma(
  Expr inner,
  String variable, {
  required Assumptions assumptions,
}) => switch (inner.matchLinear(variable)) {
  (:final a, b: _) => (Fn.logGamma(inner) / a).simplify(
    assumptions: assumptions,
  ),
  null => null,
};

/// Integrates `polygamma(n, a + b*x)` with respect to [variable].
Expr? antiDerivPolygamma(
  Expr order,
  Expr inner,
  String variable, {
  required Assumptions assumptions,
}) {
  if (order.dependsOn(variable)) return null;
  final isZeroOrder = switch (order) {
    IntegerNumber(:final value) =>
      value < BigInt.zero ? null : value == BigInt.zero,
    RealNumber(:final value) =>
      (!value.isFinite || value < 0.0 || value != value.truncateToDouble())
          ? null
          : value == 0.0,
    Number() => null,
    _ => order.freeVariables.isEmpty ? null : false,
  };
  if (isZeroOrder == null) return null;
  if (inner.matchLinear(variable) case (:final a, b: _)) {
    if (isZeroOrder) {
      return (Fn.logGamma(inner) / a).simplify(assumptions: assumptions);
    }
    final prevOrder = (order - IntegerNumber.one).simplify(
      assumptions: assumptions,
    );
    return (Fn.polygamma(prevOrder, inner) / a).simplify(
      assumptions: assumptions,
    );
  }
  return null;
}

/// Integrates `polylog(order, c * B^(a*x + b))` or `polylog(n, c * u^r)` with
/// respect to [variable].
Expr? antiDerivPolylog(
  Expr order,
  Expr arg,
  String variable, {
  required Assumptions assumptions,
  int depth = 0,
}) {
  if (order.dependsOn(variable)) return null;
  if (_matchExpScaledLinear(arg, variable) case (
    scale: _,
    :final base,
    :final a,
    b: _,
  )) {
    final lnBase = base == Constant.e
        ? IntegerNumber.one
        : Fn.ln(base).simplify(assumptions: assumptions);
    return (Fn.polylog(
              (order + IntegerNumber.one).simplify(assumptions: assumptions),
              arg,
            ) /
            (a * lnBase))
        .simplify(assumptions: assumptions);
  }
  return tryPolylogPowerProduct(
    Fn.polylog(order, arg),
    variable,
    assumptions: assumptions,
    depth: depth,
  );
}

/// Integrates `c0 * u^m * polylog(n, c * u^r)` (where `u` is linear in
/// [variable], typically `x`) via direct antiderivative for `m == -1` and
/// integration by parts reducing order `n` down to `ln(1 - c * u^r)`.
Expr? tryPolylogPowerProduct(
  Expr expr,
  String variable, {
  required Assumptions assumptions,
  int depth = 0,
}) {
  if (depth >= 4 || isIntegrationBudgetExhausted()) return null;
  final factors = expr is Mul ? expr.factors : [expr];
  Call? polylogCall;
  final otherVarFactors = <Expr>[];
  final constFactors = <Expr>[];
  for (final f in factors) {
    if (!f.dependsOn(variable)) {
      constFactors.add(f);
    } else if (f is Call && f.id == FunctionId.polylog && polylogCall == null) {
      polylogCall = f;
    } else {
      otherVarFactors.add(f);
    }
  }
  if (polylogCall == null) return null;
  final order = polylogCall.args[0];
  final arg = polylogCall.args[1];
  if (order.dependsOn(variable)) return null;

  // Match arg = c * u^r where u = slope * x + shift (typically u = x).
  final argMatch = matchScaledLinearPower(arg, variable);
  if (argMatch == null) return null;
  final (scale: c, linearBase: u, :slope, exponent: r) = argMatch;
  if (r is Number && r.isZero) return null;

  // Match product of otherVarFactors as branchScale * u^m.
  Expr m = IntegerNumber.zero;
  var branchScale = constFactors.isEmpty
      ? IntegerNumber.one as Expr
      : Mul.of(constFactors).simplify(assumptions: assumptions);
  for (final f in otherVarFactors) {
    if (f == u) {
      m = (m + IntegerNumber.one).simplify(assumptions: assumptions);
      continue;
    }
    if (f case Pow(:final base, :final exponent)
        when !exponent.dependsOn(variable)) {
      if (base == u) {
        m = (m + exponent).simplify(assumptions: assumptions);
        continue;
      }
      // Handle (d * x)^m when u == x (branch-exact pull of (d*x)^m / x^m).
      if (u is Variable && u.name == variable) {
        if (base.matchLinear(variable) case (a: _, b: final bLin)
            when bLin is Number && bLin.isZero) {
          m = (m + exponent).simplify(assumptions: assumptions);
          branchScale = (branchScale * f / Pow.of(u, exponent)).simplify(
            assumptions: assumptions,
          );
          continue;
        }
      }
    }
    return null;
  }

  // Case 1: m == -1 -> polylog(order + 1, arg) / (slope * r)
  final mPlus1 = (m + IntegerNumber.one).simplify(assumptions: assumptions);
  if (mPlus1 is Number && mPlus1.isZero) {
    return (branchScale *
            Fn.polylog(
              (order + IntegerNumber.one).simplify(assumptions: assumptions),
              arg,
            ) /
            (slope * r))
        .simplify(assumptions: assumptions);
  }

  // Case 2: integer order n >= 2, <= 6 -> IBP with u = polylog(n, arg), dv = u^m dx
  if (order case IntegerNumber(asInt: final n?) when n >= 2 && n <= 6) {
    final v = (Pow.of(u, mPlus1) / (slope * mPlus1)).simplify(
      assumptions: assumptions,
    );
    if (n == 2) {
      // int(u^m * polylog(2, c*u^r)) = V * polylog(2, arg)
      //   + (r / (m + 1)) * [ V * ln(1 - arg) + (c*r / (m + 1)) * int(u^(m+r) / (1 - c*u^r)) ]
      final oneMinusArg = (IntegerNumber.one - arg).simplify(
        assumptions: assumptions,
      );
      final ratIntegrand = (Pow.of(u, (m + r).simplify()) / oneMinusArg)
          .simplify(assumptions: assumptions);
      final ratInt = antiDerivative(
        ratIntegrand,
        variable,
        assumptions: assumptions,
        depth: depth + 1,
      );
      if (hasUnevaluatedIntegral(ratInt, variable)) return null;
      final logPart = (v * Fn.ln(oneMinusArg) + (c * r / mPlus1) * ratInt)
          .simplify(assumptions: assumptions);
      return (branchScale * (v * polylogCall + (r / mPlus1) * logPart))
          .simplify(assumptions: assumptions);
    }
    final lowerExpr = (Pow.of(u, m) * Fn.polylog(IntegerNumber.of(n - 1), arg))
        .simplify(assumptions: assumptions);
    final lowerInt = tryPolylogPowerProduct(
      lowerExpr,
      variable,
      assumptions: assumptions,
      depth: depth,
    );
    if (lowerInt == null) return null;
    return (branchScale * (v * polylogCall - (r / mPlus1) * lowerInt)).simplify(
      assumptions: assumptions,
    );
  }

  return null;
}

/// Integrates a [Piecewise] expression branch-by-branch with respect to
/// [variable], enforcing continuity across adjacent branch boundaries.
Expr antiDerivPiecewise(
  Piecewise expr,
  String variable, {
  required Assumptions assumptions,
}) {
  final m = expr.branches.length;
  final rawG = <Expr>[
    for (var i = 0; i < m; i++)
      antiDerivative(expr.branches[i].expr, variable, assumptions: assumptions),
  ];
  final rawOth = expr.otherwise != null
      ? antiDerivative(expr.otherwise!, variable, assumptions: assumptions)
      : null;

  Expr evalBoundary(Expr f, Expr pt, LimitDirection dir) {
    final sub = f.substitute(variable, pt).simplify(assumptions: assumptions);
    if (sub != Constant.undefined &&
        !sub.anyNode(
          (n) => n == Constant.undefined || n == Constant.infinity,
        )) {
      return sub;
    }
    return f.limit(variable, pt, direction: dir, assumptions: assumptions);
  }

  final constants = <Expr>[IntegerNumber.zero];
  for (var k = 0; k < m - 1; k++) {
    final pt = _extractBoundaryPoint(expr.branches[k].relation, variable);
    if (pt != null) {
      final vLeft =
          (evalBoundary(rawG[k], pt, LimitDirection.fromBelow) + constants[k])
              .simplify(assumptions: assumptions);
      final vRight = evalBoundary(rawG[k + 1], pt, LimitDirection.fromAbove);
      constants.add((vLeft - vRight).simplify(assumptions: assumptions));
    } else {
      constants.add(IntegerNumber.zero);
    }
  }

  Expr? constOth;
  if (rawOth != null && m > 0) {
    final pt = _extractBoundaryPoint(expr.branches[m - 1].relation, variable);
    if (pt != null) {
      final vLeft =
          (evalBoundary(rawG[m - 1], pt, LimitDirection.fromBelow) +
                  constants[m - 1])
              .simplify(assumptions: assumptions);
      final vRight = evalBoundary(rawOth, pt, LimitDirection.fromAbove);
      constOth = (vLeft - vRight).simplify(assumptions: assumptions);
    } else {
      constOth = IntegerNumber.zero;
    }
  }

  final newBranches = <PiecewiseBranch>[
    for (var i = 0; i < m; i++)
      (
        relation: expr.branches[i].relation,
        expr: (rawG[i] + constants[i]).simplify(),
      ),
  ];
  final newOtherwise = rawOth != null
      ? (rawOth + (constOth ?? IntegerNumber.zero)).simplify()
      : null;
  return Piecewise(newBranches, otherwise: newOtherwise);
}

Expr? _extractBoundaryPoint(Expr cond, String variable) => switch (cond) {
  Relational(
    op: RelationalOp.lessThan ||
        RelationalOp.lessEqual ||
        RelationalOp.greaterThan ||
        RelationalOp.greaterEqual,
    left: Variable(:final name),
    right: final bound,
  ) ||
  Relational(
    op: RelationalOp.lessThan ||
        RelationalOp.lessEqual ||
        RelationalOp.greaterThan ||
        RelationalOp.greaterEqual,
    left: final bound,
    right: Variable(:final name),
  ) when name == variable && !bound.dependsOn(variable) => bound,
  _ => null,
};

({Expr scale, Expr base, Expr a, Expr b})? _matchExpScaledLinear(
  Expr expr,
  String variable,
) {
  final factors = expr is Mul ? expr.factors : [expr];
  final consts = <Expr>[];
  Expr? base;
  Expr? slope;
  Expr? intercept;
  for (final f in factors) {
    if (!f.dependsOn(variable)) {
      consts.add(f);
    } else if (base == null &&
        f is Pow &&
        !f.base.dependsOn(variable) &&
        isValidExponentialBase(f.base)) {
      final lin = f.exponent.matchLinear(variable);
      if (lin == null) return null;
      base = f.base;
      slope = lin.a;
      intercept = lin.b;
    } else if (base == null &&
        f is Pow &&
        !f.exponent.dependsOn(variable) &&
        f.base is Pow &&
        !(f.base as Pow).base.dependsOn(variable) &&
        isValidExponentialBase((f.base as Pow).base)) {
      final inner = f.base as Pow;
      final lin = inner.exponent.matchLinear(variable);
      if (lin == null) return null;
      base = inner.base;
      slope = (lin.a * f.exponent).simplify();
      intercept = (lin.b * f.exponent).simplify();
    } else {
      return null;
    }
  }
  if (base == null || slope == null || intercept == null) return null;
  final scale = consts.isEmpty ? IntegerNumber.one : Mul.of(consts).simplify();
  return (scale: scale, base: base, a: slope, b: intercept);
}

({Expr constTerm, Expr expTerm, Expr base, Expr slope})? _matchLinPlusExp(
  Expr expr,
  String variable,
) {
  if (expr is! Add) return null;
  final constTerms = <Expr>[];
  final varTerms = <Expr>[];
  for (final t in expr.terms) {
    if (!t.dependsOn(variable)) {
      constTerms.add(t);
    } else {
      varTerms.add(t);
    }
  }
  if (constTerms.isEmpty || varTerms.length != 1) return null;
  final constTerm = constTerms.length == 1
      ? constTerms.first
      : Add.of(constTerms).simplify();
  if (constTerm is Number && constTerm.isZero) return null;
  final expMatch = _matchExpScaledLinear(varTerms.first, variable);
  if (expMatch == null) return null;
  return (
    constTerm: constTerm,
    expTerm: varTerms.first,
    base: expMatch.base,
    slope: expMatch.a,
  );
}
