import '../../algebra/expand.dart';
import '../../algebra/helpers.dart';
import '../../algebra/rational.dart';
import '../../algebra/simplify.dart';
import '../../assumptions.dart';
import '../../ast.dart';
import '../../functions/fn.dart';
import '../../poly/bridge.dart';
import '../../poly/univariate.dart';
import 'definite.dart';
import 'integration.dart';
import 'radical.dart';

/// Attempts algebraic rational-part ansatz and pseudo-elliptic substitution
/// search on algebraic integrands of the form `P(x) * R(x)^(p/q) / Q(x)`.
Expr? tryAlgebraicIntegrand(
  Expr expr,
  String variable, {
  required Assumptions assumptions,
  int depth = 0,
}) {
  if (depth >= 2 || isIntegrationBudgetExhausted()) return null;
  if (exceedsNodeBudget(expr, 160)) return null;
  final parsed = _parseSingleRadicalForm(expr, variable, assumptions);
  if (parsed == null) return null;

  final (:scale, :pExpr, :qExpr, :rExpr, :numExp, :denExp) = parsed;

  // 1. Exact algebraic rational-part ansatz: F = (A(x) / S(x)) * R(x)^(alpha + 1).
  if (_tryAlgebraicRationalPart(
        pExpr,
        qExpr,
        rExpr,
        numExp,
        denExp,
        variable,
        assumptions,
      )
      case final algRes?) {
    return (scale * algRes).simplify(assumptions: assumptions);
  }

  // 2. Fast polynomial pseudo-elliptic atan / atanh substitution search.
  if (denExp == 2 && numExp.isOdd && numExp.abs() <= 3) {
    if (_tryPseudoEllipticSqrt(
          scale,
          pExpr,
          qExpr,
          rExpr,
          numExp,
          variable,
          assumptions,
        )
        case final pseudoRes?) {
      return pseudoRes;
    }
  }

  return null;
}

/// Applies Euler rationalization `t = sqrt(b)*x + sqrt(a + b*x^2)` to integrands
/// containing nested square roots over an even quadratic `a + b*x^2`.
Expr? tryEulerQuadraticRadicalSubstitution(
  Expr expr,
  String variable, {
  required Assumptions assumptions,
  int depth = 0,
}) {
  if (depth >= 2 || isIntegrationBudgetExhausted()) return null;
  Pow? innerQuadSqrt;
  void findNested(Expr node, bool insideRadical) {
    if (innerQuadSqrt != null || !node.dependsOn(variable)) return;
    if (node case Pow(:final base, :final exponent)) {
      final h = halfIntExponent(exponent);
      if (h != null) {
        if (insideRadical && h == 1) {
          final coeffs = extractPolynomialCoefficients(base, variable);
          if (coeffs != null && maxPolynomialDegree(coeffs) == 2) {
            final c1 = coeffs[1] ?? IntegerNumber.zero;
            final a = coeffs[0] ?? IntegerNumber.zero;
            final b = coeffs[2] ?? IntegerNumber.zero;
            if (c1 is Number &&
                c1.isZero &&
                !(a is Number && a.isZero) &&
                !(b is Number && b.isZero) &&
                isSymbolicPositive(b)) {
              innerQuadSqrt = node;
              return;
            }
          }
        }
        findNested(base, true);
        return;
      }
    }
    node.mapChildren((c) {
      findNested(c, insideRadical);
      return c;
    });
  }

  findNested(expr, false);
  final rad = innerQuadSqrt;
  if (rad == null) return null;

  final coeffs = extractPolynomialCoefficients(rad.base, variable)!;
  final a = coeffs[0] ?? IntegerNumber.zero;
  final b = coeffs[2] ?? IntegerNumber.zero;
  final sqrtB = Pow.of(
    b,
    FractionNumber.half,
  ).simplify(assumptions: assumptions);

  final tName = freshIntegrationVar('_et', expr, variable, depth);
  final tVar = Variable(tName);
  final t2 = Pow.of(tVar, IntegerNumber.two);
  final xInT = ((t2 - a) / (IntegerNumber.two * sqrtB * tVar)).simplify(
    assumptions: assumptions,
  );
  final radInT = ((t2 + a) / (IntegerNumber.two * tVar)).simplify(
    assumptions: assumptions,
  );
  final dxDt = ((t2 + a) / (IntegerNumber.two * sqrtB * t2)).simplify(
    assumptions: assumptions,
  );

  Expr replaceRad(Expr node) {
    if (node == rad) return radInT;
    if (node case Pow(:final base, :final exponent) when base == rad.base) {
      final h = halfIntExponent(exponent);
      if (h != null) return Pow.of(radInT, IntegerNumber.of(h));
    }
    return node.mapChildren(replaceRad);
  }

  var transformed = (replaceRad(expr).substitute(variable, xInT) * dxDt)
      .simplify(assumptions: assumptions);
  if (transformed.dependsOn(variable) || exceedsNodeBudget(transformed, 300)) {
    return null;
  }
  final branchUnits = <Expr>[];
  if (isSymbolicPositive(a)) {
    transformed = _simplifyPositiveSqrtSquares(
      transformed,
      tName,
      assumptions,
    ).simplify(assumptions: assumptions);
  } else {
    final topFactors = transformed is Mul ? transformed.factors : [transformed];
    final newFactors = <Expr>[];
    var changed = false;
    for (final f in topFactors) {
      if (f is Pow) {
        final rew = _rewritePerfectSquareSqrt(f, tName, assumptions);
        if (rew != null) {
          changed = true;
          branchUnits.add((f / rew).simplify(assumptions: assumptions));
          newFactors.add(rew);
          continue;
        }
      }
      newFactors.add(f);
    }
    if (changed) {
      transformed = Mul.of(newFactors).simplify(assumptions: assumptions);
    }
  }
  if (exceedsNodeBudget(transformed, 300)) return null;

  final tInt = antiDerivative(
    transformed,
    tName,
    assumptions: assumptions,
    depth: depth + 1,
  );
  if (hasUnevaluatedIntegral(tInt, tName)) return null;
  final backSub = (sqrtB * Variable(variable) + rad).simplify(
    assumptions: assumptions,
  );
  final result = branchUnits.isEmpty ? tInt : Mul.of(branchUnits) * tInt;
  return result.substitute(tName, backSub).simplify(assumptions: assumptions);
}

({Expr scale, Expr pExpr, Expr qExpr, Expr rExpr, int numExp, int denExp})?
_parseSingleRadicalForm(Expr expr, String variable, Assumptions assumptions) {
  final factors = expr is Mul ? expr.factors : [expr];
  final constFactors = <Expr>[];
  final numPolyFactors = <Expr>[];
  final denPolyFactors = <Expr>[];
  Pow? radical;
  int? numExp;
  int? denExp;

  for (final f in factors) {
    if (!f.dependsOn(variable)) {
      constFactors.add(f);
      continue;
    }
    if (f case Pow(:final base, :final exponent)) {
      if (fractionalExponent(exponent) case (:final p, :final q)) {
        if (radical != null) return null;
        final degR = polynomialDegree(base, variable);
        if (degR == null || degR < 2 || degR > 10) return null;
        radical = f;
        numExp = p;
        denExp = q;
        continue;
      }
      if (exponent case IntegerNumber(asInt: final k?)) {
        final degB = polynomialDegree(base, variable);
        if (degB == null) return null;
        if (k > 0) {
          numPolyFactors.add(f);
        } else {
          denPolyFactors.add(
            k == -1 ? base : Pow.of(base, IntegerNumber.of(-k)),
          );
        }
        continue;
      }
      return null;
    }
    if (polynomialDegree(f, variable) != null) {
      numPolyFactors.add(f);
    } else {
      return null;
    }
  }

  if (radical == null || numExp == null || denExp == null) return null;
  final pRaw = numPolyFactors.isEmpty
      ? IntegerNumber.one as Expr
      : Mul.of(numPolyFactors);
  final qRaw = denPolyFactors.isEmpty
      ? IntegerNumber.one as Expr
      : Mul.of(denPolyFactors);
  final degPRaw = polynomialDegree(pRaw, variable);
  final degQRaw = polynomialDegree(qRaw, variable);
  final degRRaw = polynomialDegree(radical.base, variable);
  if (degPRaw == null || degQRaw == null || degRRaw == null) return null;
  if (degPRaw > 14 || degQRaw > 14 || degRRaw < 2 || degRRaw > 10) return null;

  final pExpr = pRaw.expand().simplify(assumptions: assumptions);
  final qExpr = qRaw.expand().simplify(assumptions: assumptions);
  final rExpr = radical.base.expand().simplify(assumptions: assumptions);
  if (exceedsNodeBudget(pExpr, 120) ||
      exceedsNodeBudget(qExpr, 120) ||
      exceedsNodeBudget(rExpr, 120)) {
    return null;
  }

  final scale = constFactors.isEmpty
      ? IntegerNumber.one as Expr
      : Mul.of(constFactors).simplify(assumptions: assumptions);
  return (
    scale: scale,
    pExpr: pExpr,
    qExpr: qExpr,
    rExpr: rExpr,
    numExp: numExp,
    denExp: denExp,
  );
}

Expr? _tryAlgebraicRationalPart(
  Expr pExpr,
  Expr qExpr,
  Expr rExpr,
  int numExp,
  int denExp,
  String variable,
  Assumptions assumptions,
) {
  var pPoly = exprToPolyQ(pExpr, variable, expanded: true);
  var qPoly = exprToPolyQ(qExpr, variable, expanded: true);
  final rPoly = exprToPolyQ(rExpr, variable, expanded: true);
  if (pPoly == null || qPoly == null || rPoly == null) return null;
  if (qPoly.isZero || rPoly.isZero) return null;

  // Cancel any common factor gcd(P, Q).
  final gPQ = pPoly.gcd(qPoly);
  if (!gPQ.isConstant) {
    pPoly = pPoly.divRem(gPQ).quotient;
    qPoly = qPoly.divRem(gPQ).quotient;
  }

  // Exact denominator of algebraic antiderivative: S = gcd(Q, Q' * R).
  final qDeriv = qPoly.derivative();
  final sPoly = qPoly.gcd(qDeriv * rPoly);
  final sDeriv = sPoly.derivative();
  final rDeriv = rPoly.derivative();
  final alphaPlus1 = RationalNumber(numExp + denExp, denExp);

  // Degree bound for A(x) in F = (A / S) * R^(alpha + 1).
  final degEst1 = pPoly.degree - qPoly.degree + sPoly.degree - rPoly.degree + 1;
  final degEst2 =
      ((sPoly.degree * denExp - (numExp + denExp) * rPoly.degree) / denExp)
          .floor();
  final maxDegA = degEst1 > degEst2 ? degEst1 : degEst2;
  if (maxDegA < 0 || maxDegA > 10) return null;

  // Build linear system: Q * ((A'*S - A*S')*R + (alpha+1)*A*S*R') == P * S^2.
  final rhs = pPoly * sPoly * sPoly;
  final cols = maxDegA + 1;
  final basisOutputs = <PolyQ>[];
  var maxRowDeg = rhs.degree;

  for (var k = 0; k < cols; k++) {
    final ak = PolyQ([
      for (var i = 0; i < k; i++) IntegerNumber.zero,
      IntegerNumber.one,
    ]);
    final akDeriv = k == 0
        ? PolyQ.zero
        : PolyQ([
            for (var i = 0; i < k - 1; i++) IntegerNumber.zero,
            IntegerNumber.of(k),
          ]);
    final term =
        qPoly *
        (((akDeriv * sPoly - ak * sDeriv) * rPoly) +
            (ak * sPoly * rDeriv).scale(alphaPlus1));
    basisOutputs.add(term);
    if (term.degree > maxRowDeg) maxRowDeg = term.degree;
  }

  final rows = maxRowDeg + 1;
  if (rows > 32) return null;

  final matrix = List.generate(
    rows,
    (r) => List.generate(
      cols + 1,
      (c) => c < cols
          ? (r <= basisOutputs[c].degree
                ? basisOutputs[c].coeffs[r]
                : IntegerNumber.zero)
          : (r <= rhs.degree ? rhs.coeffs[r] : IntegerNumber.zero),
    ),
  );

  final solution = _solveExactRationalSystem(matrix, rows, cols);
  if (solution == null) return null;
  final aPoly = PolyQ(solution);
  if (aPoly.isZero) return null;

  final aExpr = polyQToExpr(aPoly, variable);
  final sExpr = polyQToExpr(sPoly, variable);
  final radPow = Pow.of(rExpr, alphaPlus1);
  return (aExpr * radPow / sExpr).simplify(assumptions: assumptions);
}

/// Fast zero-division polynomial search for `int(P / (Q * sqrt(R)))` equal to
/// `c * atan(kappa * w)` or `c * atanh(kappa * w)` with `w = (A / B) * R^(s/2)`.
Expr? _tryPseudoEllipticSqrt(
  Expr scale,
  Expr pExpr,
  Expr qExpr,
  Expr rExpr,
  int numExp,
  String variable,
  Assumptions assumptions,
) {
  final pRaw = exprToPolyQ(pExpr, variable, expanded: true);
  final qRaw = exprToPolyQ(qExpr, variable, expanded: true);
  final rPoly = exprToPolyQ(rExpr, variable, expanded: true);

  // Fast PolyQ path (microseconds, zero AST simplification during search).
  if (pRaw != null && qRaw != null && rPoly != null) {
    final pEff = numExp == 1
        ? pRaw * rPoly
        : (numExp == 3 ? pRaw * rPoly * rPoly : pRaw);
    final qEff = numExp == -3 ? qRaw * rPoly : qRaw;
    if (pEff.isZero || qEff.isZero) return null;

    final candidates = <({PolyQ a, PolyQ b, int s})>[];
    final seen = <String>{};
    void addCand(PolyQ a, PolyQ b, int s) {
      if (a.isZero || b.isZero) return;
      final g = a.gcd(b);
      final na = g.isConstant ? a : a.divRem(g).quotient;
      final nb = g.isConstant ? b : b.divRem(g).quotient;
      final key = '$s:${na.coeffs}:${nb.coeffs}';
      if (seen.add(key)) {
        candidates.add((a: na, b: nb, s: s));
      }
    }

    final one = PolyQ([IntegerNumber.one]);
    final q2 = qEff * qEff;
    final xQ2 = PolyQ([IntegerNumber.zero, IntegerNumber.one]) * q2;
    final leadRatios = <RationalNumber>[
      IntegerNumber.one,
      IntegerNumber.of(2),
      IntegerNumber.of(4),
    ];
    if (qEff.degree == rPoly.degree) {
      leadRatios.add(qEff.leadingCoeff.divRational(rPoly.leadingCoeff));
    }
    if (q2.degree == rPoly.degree) {
      leadRatios.add(q2.leadingCoeff.divRational(rPoly.leadingCoeff));
    }

    for (final c in leadRatios) {
      final cR = rPoly.scale(c);
      for (final sign in const [1, -1]) {
        final signedCR = sign == 1 ? cR : -cR;
        if (_polyExactSquareRoot(qEff + signedCR) case (
          :final root,
          scale: _,
        )) {
          addCand(root, one, -1);
        }
        if (_polyExactSquareRoot(q2 + signedCR) case (:final root, scale: _)) {
          addCand(one, root, 1);
          addCand(root, one, -1);
        }
        if (_polyExactSquareRoot(xQ2 + signedCR) case (:final root, scale: _)) {
          addCand(root, one, -1);
        }
      }
    }

    if (qEff.degree >= rPoly.degree) {
      final q0 = qEff.coeffs[0];
      final (:quotient, :remainder) = (qEff - PolyQ([q0])).divRem(rPoly);
      if (remainder.isZero && !quotient.isZero) {
        if (_polyExactSquareRoot(quotient) case (:final root, scale: _)) {
          addCand(root, one, 1);
        }
      }
    }

    for (final sign in const [4, -4]) {
      final disc = q2 + rPoly.scale(IntegerNumber.of(sign));
      if (_polyExactSquareRoot(disc) case (:final root, :final scale)
          when scale.isOne) {
        for (final pm in const [1, -1]) {
          final bPoly = pm == 1 ? qEff + root : qEff - root;
          if (!bPoly.isZero && !bPoly.isConstant) {
            addCand(one, bPoly.scale(FractionNumber.half), 1);
          }
        }
      }
    }

    // Monomial candidates x^k / sqrt(R), x^k * sqrt(R), x^k / R^(3/2).
    for (var k = 0; k <= 3; k++) {
      final xk = PolyQ([
        for (var i = 0; i < k; i++) IntegerNumber.zero,
        IntegerNumber.one,
      ]);
      addCand(xk, one, -1);
      if (k <= 2) addCand(xk, one, 1);
      if (k >= 1 && (numExp == 1 || numExp == -3)) addCand(xk, one, -3);
    }

    final rDeriv = rPoly.derivative();
    final two = IntegerNumber.two;
    for (final (:a, :b, :s) in candidates) {
      final aDeriv = a.derivative();
      final bDeriv = b.derivative();
      final wronskian = (aDeriv * b - a * bDeriv).scale(two) * rPoly;
      final abRPrime = (a * b * rDeriv).scale(IntegerNumber.of(s));
      final nw = wronskian + abRPrime;
      if (nw.isZero) continue;

      final a2 = a * a;
      final b2 = b * b;
      final PolyQ t0;
      final PolyQ t2;
      final PolyQ rhs;
      if (s == 1) {
        t0 = (pEff * b2).scale(two);
        t2 = (pEff * a2 * rPoly).scale(two);
        rhs = qEff * nw;
      } else if (s == -1) {
        t0 = (pEff * b2 * rPoly).scale(two);
        t2 = (pEff * a2).scale(two);
        rhs = qEff * nw;
      } else {
        // s == -3
        t0 = (pEff * b2 * rPoly * rPoly * rPoly).scale(two);
        t2 = (pEff * a2).scale(two);
        rhs = qEff * rPoly * nw;
      }

      if (_solveTwoScalarPolyQ(t0, t2, rhs) case (:final c0, :final c2)) {
        final wExpr = _buildCandidateW(
          polyQToExpr(a, variable),
          polyQToExpr(b, variable),
          rExpr,
          s,
          assumptions,
        );
        final res = _emitAtanAtanhFromScalars(c0, c2, wExpr, assumptions);
        if (res != null) {
          return (scale * res).simplify(assumptions: assumptions);
        }
      }
    }
    return null;
  }

  // Compact symbolic-parameter fast path (only for small polynomials, monomial w = x^k / sqrt(R) or x^k * sqrt(R)).
  if (numExp != -1) return null;
  final pMap = extractPolynomialCoefficients(pExpr, variable);
  final qMap = extractPolynomialCoefficients(qExpr, variable);
  final rMap = extractPolynomialCoefficients(rExpr, variable);
  if (pMap == null || qMap == null || rMap == null) return null;
  if (maxPolynomialDegree(pMap) > 8 ||
      maxPolynomialDegree(qMap) > 8 ||
      maxPolynomialDegree(rMap) > 8) {
    return null;
  }

  final rDerivMap = _polyMapDeriv(rMap);
  final xVar = Variable(variable);
  for (final s in const [-1, 1]) {
    for (var k = 1; k <= 2; k++) {
      // w = x^k * R^(s/2) => A = x^k, B = 1, Nw = 2*k*x^(k-1)*R + s*x^k*R'.
      final aMap = <int, Expr>{k: IntegerNumber.one};
      final a2Map = <int, Expr>{2 * k: IntegerNumber.one};
      final nw = _polyMapAdd(
        _polyMapScale(_polyMapShift(rMap, k - 1), IntegerNumber.of(2 * k)),
        _polyMapScale(_polyMapShift(rDerivMap, k), IntegerNumber.of(s)),
      );
      final t0 = s == -1
          ? _polyMapScale(_polyMapMul(pMap, rMap), IntegerNumber.two)
          : _polyMapScale(pMap, IntegerNumber.two);
      final t2 = s == -1
          ? _polyMapScale(_polyMapMul(pMap, a2Map), IntegerNumber.two)
          : _polyMapScale(
              _polyMapMul(_polyMapMul(pMap, a2Map), rMap),
              IntegerNumber.two,
            );
      final rhs = _polyMapMul(qMap, nw);
      if (_solveTwoScalarPolyMap(t0, t2, rhs, assumptions) case (
        :final c0,
        :final c2,
      )) {
        final aExpr = k == 1 ? xVar : Pow.of(xVar, IntegerNumber.of(k));
        final wExpr = _buildCandidateW(
          aExpr,
          IntegerNumber.one,
          rExpr,
          s,
          assumptions,
        );
        final res = _emitAtanAtanhFromScalars(c0, c2, wExpr, assumptions);
        if (res != null) {
          return (scale * res).simplify(assumptions: assumptions);
        }
      }
      if (aMap.isEmpty) break;
    }
  }
  return null;
}

Expr _buildCandidateW(
  Expr aExpr,
  Expr bExpr,
  Expr rExpr,
  int s,
  Assumptions assumptions,
) {
  final radPow = Pow.of(rExpr, RationalNumber(s, 2));
  return (aExpr * radPow / bExpr).simplify(assumptions: assumptions);
}

Expr? _emitAtanAtanhFromScalars(
  Expr c0,
  Expr c2,
  Expr w,
  Assumptions assumptions,
) {
  final c0Zero = c0 is Number && c0.isZero;
  final c2Zero = c2 is Number && c2.isZero;
  if (c0Zero && c2Zero) return null;
  if (c0Zero) {
    return (-IntegerNumber.one / (c2 * w)).simplify(assumptions: assumptions);
  }
  if (c2Zero) {
    return (w / c0).simplify(assumptions: assumptions);
  }
  final ratio = (c2 / c0).simplify(assumptions: assumptions);
  if (isSyntacticallyNegative(ratio) || isNegativeConstant(ratio)) {
    final kappa = (-ratio).simplify(assumptions: assumptions);
    final sqrtK = Pow.of(
      kappa,
      FractionNumber.half,
    ).simplify(assumptions: assumptions);
    return (Fn.atanh((sqrtK * w).simplify(assumptions: assumptions)) /
            (c0 * sqrtK))
        .simplify(assumptions: assumptions);
  }
  final sqrtK = Pow.of(
    ratio,
    FractionNumber.half,
  ).simplify(assumptions: assumptions);
  return (Fn.atan((sqrtK * w).simplify(assumptions: assumptions)) /
          (c0 * sqrtK))
      .simplify(assumptions: assumptions);
}

({RationalNumber c0, RationalNumber c2})? _solveTwoScalarPolyQ(
  PolyQ t0,
  PolyQ t2,
  PolyQ rhs,
) {
  final maxDeg = [
    t0.degree,
    t2.degree,
    rhs.degree,
  ].reduce((a, b) => a > b ? a : b);
  if (maxDeg < 0) return null;
  RationalNumber coeff(PolyQ p, int d) =>
      d <= p.degree ? p.coeffs[d] : IntegerNumber.zero;

  // Find two degrees with non-zero 2x2 determinant (or a single non-zero column).
  var r1 = -1;
  var r2 = -1;
  RationalNumber det = IntegerNumber.zero;
  for (var i = 0; i <= maxDeg; i++) {
    final a1 = coeff(t0, i);
    final b1 = coeff(t2, i);
    if (a1.isZero && b1.isZero) {
      if (!coeff(rhs, i).isZero) return null;
      continue;
    }
    if (r1 == -1) {
      r1 = i;
      continue;
    }
    final d = coeff(
      t0,
      r1,
    ).mulRational(b1).subRational(coeff(t2, r1).mulRational(a1));
    if (!d.isZero) {
      r2 = i;
      det = d;
      break;
    }
  }
  if (r1 == -1) return null;

  final RationalNumber c0;
  final RationalNumber c2;
  if (r2 != -1) {
    final a1 = coeff(t0, r1);
    final b1 = coeff(t2, r1);
    final y1 = coeff(rhs, r1);
    final a2 = coeff(t0, r2);
    final b2 = coeff(t2, r2);
    final y2 = coeff(rhs, r2);
    c0 = y1.mulRational(b2).subRational(b1.mulRational(y2)).divRational(det);
    c2 = a1.mulRational(y2).subRational(y1.mulRational(a2)).divRational(det);
  } else {
    final a1 = coeff(t0, r1);
    final b1 = coeff(t2, r1);
    final y1 = coeff(rhs, r1);
    if (!a1.isZero) {
      c0 = y1.divRational(a1);
      c2 = IntegerNumber.zero;
    } else {
      c0 = IntegerNumber.zero;
      c2 = y1.divRational(b1);
    }
  }

  for (var i = 0; i <= maxDeg; i++) {
    final lhs = c0
        .mulRational(coeff(t0, i))
        .addRational(c2.mulRational(coeff(t2, i)));
    if (lhs != coeff(rhs, i)) return null;
  }
  return (c0: c0, c2: c2);
}

({Expr c0, Expr c2})? _solveTwoScalarPolyMap(
  Map<int, Expr> t0,
  Map<int, Expr> t2,
  Map<int, Expr> rhs,
  Assumptions assumptions,
) {
  final degrees = <int>{...t0.keys, ...t2.keys, ...rhs.keys};
  if (degrees.isEmpty) return null;
  Expr coeff(Map<int, Expr> m, int d) =>
      (m[d] ?? IntegerNumber.zero).simplify(assumptions: assumptions);

  int? r1;
  int? r2;
  Expr? det;
  for (final d in degrees) {
    final a1 = coeff(t0, d);
    final b1 = coeff(t2, d);
    final aZero = a1 is Number && a1.isZero;
    final bZero = b1 is Number && b1.isZero;
    if (aZero && bZero) {
      final y = coeff(rhs, d);
      if (!(y is Number && y.isZero)) return null;
      continue;
    }
    if (r1 == null) {
      r1 = d;
      continue;
    }
    final candDet = (coeff(t0, r1) * b1 - coeff(t2, r1) * a1).expand().simplify(
      assumptions: assumptions,
    );
    if (!(candDet is Number && candDet.isZero)) {
      r2 = d;
      det = candDet;
      break;
    }
  }
  if (r1 == null || r2 == null || det == null) return null;

  final a1 = coeff(t0, r1);
  final b1 = coeff(t2, r1);
  final y1 = coeff(rhs, r1);
  final a2 = coeff(t0, r2);
  final b2 = coeff(t2, r2);
  final y2 = coeff(rhs, r2);
  final c0 = ((y1 * b2 - b1 * y2).expand() / det)
      .cancel(assumptions: assumptions)
      .simplify(assumptions: assumptions);
  final c2 = ((a1 * y2 - y1 * a2).expand() / det)
      .cancel(assumptions: assumptions)
      .simplify(assumptions: assumptions);

  for (final d in degrees) {
    final diff = (c0 * coeff(t0, d) + c2 * coeff(t2, d) - coeff(rhs, d))
        .expand()
        .simplify(assumptions: assumptions);
    if (!(diff is Number && diff.isZero)) return null;
  }
  return (c0: c0, c2: c2);
}

Map<int, Expr> _polyMapDeriv(Map<int, Expr> p) => {
  for (final MapEntry(key: deg, value: c) in p.entries)
    if (deg >= 1) deg - 1: (IntegerNumber.of(deg) * c).simplify(),
};

Map<int, Expr> _polyMapShift(Map<int, Expr> p, int shift) => {
  for (final MapEntry(key: deg, value: c) in p.entries)
    if (deg + shift >= 0) deg + shift: c,
};

Map<int, Expr> _polyMapScale(Map<int, Expr> p, Expr s) => {
  for (final MapEntry(key: deg, value: c) in p.entries) deg: (s * c).simplify(),
};

Map<int, Expr> _polyMapAdd(Map<int, Expr> a, Map<int, Expr> b) {
  final res = Map<int, Expr>.of(a);
  for (final MapEntry(key: deg, value: c) in b.entries) {
    res[deg] = res.containsKey(deg) ? (res[deg]! + c).simplify() : c;
  }
  return res;
}

Map<int, Expr> _polyMapMul(Map<int, Expr> a, Map<int, Expr> b) {
  final res = <int, Expr>{};
  for (final MapEntry(key: d1, value: c1) in a.entries) {
    for (final MapEntry(key: d2, value: c2) in b.entries) {
      final d = d1 + d2;
      final prod = (c1 * c2).simplify();
      res[d] = res.containsKey(d) ? (res[d]! + prod).simplify() : prod;
    }
  }
  return res;
}

({RationalNumber scale, PolyQ root})? _polyExactSquareRoot(PolyQ poly) {
  if (poly.isZero || poly.degree < 2 || poly.degree.isOdd) return null;
  final k = poly.degree ~/ 2;
  final lead = poly.leadingCoeff;
  final monic = poly.monic();
  final s = List<RationalNumber>.filled(k + 1, IntegerNumber.zero);
  s[k] = IntegerNumber.one;
  final two = IntegerNumber.two;
  for (var j = k - 1; j >= 0; j--) {
    RationalNumber sum = IntegerNumber.zero;
    for (var i = j + 1; i < k; i++) {
      final other = k + j - i;
      if (other >= j + 1 && other < k) {
        sum = sum.addRational(s[i].mulRational(s[other]));
      }
    }
    s[j] = monic.coeffs[k + j].subRational(sum).divRational(two);
  }
  final root = PolyQ(s);
  if (root * root != monic) return null;
  return (scale: lead, root: root);
}

List<RationalNumber>? _solveExactRationalSystem(
  List<List<RationalNumber>> aug,
  int rows,
  int cols,
) {
  final a = [for (final row in aug) List<RationalNumber>.of(row)];
  var pivotRow = 0;
  final pivotCols = <int>[];
  for (var col = 0; col < cols && pivotRow < rows; col++) {
    var found = -1;
    for (var r = pivotRow; r < rows; r++) {
      if (!a[r][col].isZero) {
        found = r;
        break;
      }
    }
    if (found == -1) continue;
    if (found != pivotRow) {
      final tmp = a[pivotRow];
      a[pivotRow] = a[found];
      a[found] = tmp;
    }
    final piv = a[pivotRow][col];
    for (var c = col; c <= cols; c++) {
      a[pivotRow][c] = a[pivotRow][c].divRational(piv);
    }
    for (var r = 0; r < rows; r++) {
      if (r == pivotRow || a[r][col].isZero) continue;
      final factor = a[r][col];
      for (var c = col; c <= cols; c++) {
        a[r][c] = a[r][c].subRational(factor.mulRational(a[pivotRow][c]));
      }
    }
    pivotCols.add(col);
    pivotRow++;
  }
  for (var r = pivotRow; r < rows; r++) {
    if (!a[r][cols].isZero) return null;
  }
  final sol = List<RationalNumber>.filled(cols, IntegerNumber.zero);
  for (var i = 0; i < pivotCols.length; i++) {
    sol[pivotCols[i]] = a[i][cols];
  }
  return sol;
}

/// Simplifies `sqrt(N(t) / D(t))` when `t > 0` and `N(t) = c * (t + r)^2` with
/// positive `c`, `r` (as arises after Euler substitution `t = sqrt(b)*x + sqrt(a + b*x^2)`).
Expr _simplifyPositiveSqrtSquares(
  Expr expr,
  String tName,
  Assumptions assumptions,
) {
  Expr walk(Expr e) {
    final mapped = e.mapChildren(walk);
    if (mapped is Pow) {
      return _rewritePerfectSquareSqrt(mapped, tName, assumptions) ?? mapped;
    }
    return mapped;
  }

  return walk(expr);
}

Expr? _rewritePerfectSquareSqrt(
  Pow pow,
  String tName,
  Assumptions assumptions,
) {
  final base = pow.base;
  final exponent = pow.exponent;
  final h = halfIntExponent(exponent);
  if (h == null || !base.dependsOn(tName)) return null;
  final combined = base
      .together(assumptions: assumptions)
      .simplify(assumptions: assumptions);
  final (numP, denP) = splitNumeratorDenominator(combined);
  final numExp = numP.expand().simplify(assumptions: assumptions);
  final coeffs = extractPolynomialCoefficients(numExp, tName);
  if (coeffs == null || maxPolynomialDegree(coeffs) != 2) return null;
  final c2 = coeffs[2] ?? IntegerNumber.zero;
  final c1 = coeffs[1] ?? IntegerNumber.zero;
  final c0 = coeffs[0] ?? IntegerNumber.zero;
  final disc = (c1 * c1 - IntegerNumber.of(4) * c2 * c0).expand().simplify(
    assumptions: assumptions,
  );
  if (disc is! Number || !disc.isZero || !isSymbolicPositive(c2)) return null;
  final r = (c1 / (IntegerNumber.two * c2)).simplify(assumptions: assumptions);
  if (!isSymbolicPositive(r)) return null;
  final lin = (Variable(tName) + r).simplify(assumptions: assumptions);
  final denFactors = denP is Mul ? denP.factors : [denP];
  final denConsts = <Expr>[];
  final denVars = <Expr>[];
  for (final f in denFactors) {
    if (!f.dependsOn(tName)) {
      denConsts.add(f);
    } else {
      denVars.add(f);
    }
  }
  final denConst = denConsts.isEmpty
      ? IntegerNumber.one as Expr
      : Mul.of(denConsts).simplify(assumptions: assumptions);
  final denVar = denVars.isEmpty
      ? IntegerNumber.one as Expr
      : Mul.of(denVars).simplify(assumptions: assumptions);
  final constRatio = (c2 / denConst).simplify(assumptions: assumptions);
  if (denVar != IntegerNumber.one && isSymbolicPositive(constRatio)) {
    return (Pow.of(lin, IntegerNumber.of(h)) *
            Pow.of(constRatio, exponent) *
            Pow.of(denVar, (-exponent).simplify()))
        .simplify(assumptions: assumptions);
  }
  final rest = (c2 / denP).simplify(assumptions: assumptions);
  return (Pow.of(lin, IntegerNumber.of(h)) * Pow.of(rest, exponent)).simplify(
    assumptions: assumptions,
  );
}
