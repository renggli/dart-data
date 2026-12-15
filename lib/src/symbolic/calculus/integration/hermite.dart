import '../../algebra/expand.dart';
import '../../algebra/helpers.dart';
import '../../algebra/rational.dart';
import '../../algebra/simplify.dart';
import '../../assumptions.dart';
import '../../ast.dart';
import '../../functions/fn.dart';
import '../../poly/bridge.dart';
import '../../poly/factor.dart';
import '../../poly/multivariate.dart';
import '../../poly/univariate.dart';
import '../differentiation.dart';
import 'integration.dart';
import 'integration_elementary.dart';
import 'integration_helpers.dart';

/// Result of Hermite reduction decomposing `A(x) / D(x)` into an integrated
/// rational part plus a remaining proper fraction `num / den` with square-free
/// monic denominator [den].
class HermiteReductionResult {
  /// Creates a Hermite reduction result.
  const new({required this.rationalPart, required this.num, required this.den});

  /// The rational antiderivative extracted from repeated denominator factors
  /// and polynomial quotient terms.
  final Expr rationalPart;

  /// Reduced remainder numerator strictly below the degree of [den].
  final PolyQ num;

  /// Square-free monic denominator polynomial (or [PolyQ.one] if [num] is zero).
  final PolyQ den;
}

/// Performs Hermite reduction over `Q[x]` on the rational function `num / den`
/// with respect to [variable].
///
/// Decomposes `num / den = d/dx(rationalPart) + r / Q` where `Q` is square-free
/// and monic, using [PolyQ.squareFreeDecomposition] and [PolyQ.extendedGcd].
HermiteReductionResult hermiteReduce(
  PolyQ num,
  PolyQ den,
  String variable, {
  Assumptions assumptions = Assumptions.none,
}) {
  if (den.isZero) {
    throw ArgumentError('Denominator polynomial cannot be zero');
  }
  if (num.isZero) {
    return HermiteReductionResult(
      rationalPart: IntegerNumber.zero,
      num: PolyQ.zero,
      den: PolyQ.one,
    );
  }

  final rationalTerms = <Expr>[];
  final (:quotient, :remainder) = num.divRem(den);
  if (!quotient.isZero) {
    rationalTerms.add(_integratePolyQ(quotient, variable));
  }
  if (remainder.isZero) {
    return HermiteReductionResult(
      rationalPart: _sumExprs(rationalTerms, assumptions),
      num: PolyQ.zero,
      den: PolyQ.one,
    );
  }

  final invLead = den.leadingCoeff.reciprocal();
  var curNum = remainder.scale(invLead);
  final sqFree = den.monic().squareFreeDecomposition();
  final factors = [for (final item in sqFree) item.factor];
  final mults = [for (final item in sqFree) item.multiplicity];

  for (var idx = 0; idx < factors.length; idx++) {
    final v = factors[idx];
    final vExpr = polyQToExpr(v, variable);
    final vDeriv = v.derivative();
    while (mults[idx] >= 2) {
      final m = mults[idx];
      var w = PolyQ.one;
      for (var j = 0; j < factors.length; j++) {
        if (j == idx) continue;
        final mj = mults[j];
        if (mj > 0) {
          w = w * _polyQPow(factors[j], mj);
        }
      }
      final stepCoeffPoly = (w * vDeriv).scale(IntegerNumber.of(-(m - 1)));
      final (:gcd, :s, :t) = stepCoeffPoly.extendedGcd(v);
      if (!gcd.isConstant) {
        // coverage:ignore-start
        throw StateError('Square-free Hermite factor is not coprime: $v');
        // coverage:ignore-end
      }
      final invG = gcd.leadingCoeff.reciprocal();
      final sNorm = s.scale(invG);
      final tNorm = t.scale(invG);

      final (quotient: qDiv, remainder: b) = (curNum * sNorm).divRem(v);
      if (!b.isZero) {
        final bExpr = polyQToExpr(b, variable);
        final denomExpr = m == 2
            ? vExpr
            : Pow.of(vExpr, IntegerNumber.of(m - 1));
        rationalTerms.add(
          (bExpr / denomExpr).simplify(assumptions: assumptions),
        );
      }
      curNum = curNum * tNorm + qDiv * stepCoeffPoly - b.derivative() * w;
      mults[idx] = m - 1;
    }
  }

  var squareFreeDen = PolyQ.one;
  for (var i = 0; i < factors.length; i++) {
    if (mults[i] > 0) {
      squareFreeDen = squareFreeDen * factors[i];
    }
  }
  return HermiteReductionResult(
    rationalPart: _sumExprs(rationalTerms, assumptions),
    num: curNum,
    den: curNum.isZero ? PolyQ.one : squareFreeDen,
  );
}

/// Performs Hermite reduction over `K[x]` (polynomials in [variable] whose
/// coefficients may contain symbolic parameters or transcendental constants
/// such as `e`, `ln(2)`, or `ln(ln(12))`) when [denExpr] has repeated factors.
///
/// Returns `null` if [denExpr] is already square-free or exceeds the degree /
/// coefficient budget.
({Expr rationalPart, Expr remNum, Expr remDen})? hermiteReduceExpr(
  Expr numExpr,
  Expr denExpr,
  String variable, {
  Assumptions assumptions = Assumptions.none,
}) {
  // Abstract constant transcendental atoms (e, exp(k), constant Calls) to
  // temporary polynomial variables so multivariate cancellation is exact.
  final usedVars = <String>{
    variable,
    ...numExpr.freeVariables,
    ...denExpr.freeVariables,
  };
  final ePowerGcd = TranscendentalAtomAbstractor.scanConstantEPowerGcd([
    numExpr,
    denExpr,
  ], variable);
  final abstractor = TranscendentalAtomAbstractor(
    prefix: '_hc',
    usedVars: usedVars,
    variable: variable,
    abstractVariableAtoms: false,
    ePowerGcd: ePowerGcd,
  );

  final absNum = abstractor
      .abstract(numExpr)
      .expand()
      .simplify(assumptions: assumptions);
  final absDen = abstractor
      .abstract(denExpr)
      .expand()
      .simplify(assumptions: assumptions);
  if (abstractor.atomCount > 5) return null;

  final numMap = extractPolynomialCoefficients(absNum, variable);
  final denMap = extractPolynomialCoefficients(absDen, variable);
  if (numMap == null || denMap == null) return null;
  final degDen = maxPolynomialDegree(denMap);
  final degNum = maxPolynomialDegree(numMap);
  if (degDen < 2 || degDen > 8 || degNum > 12) return null;

  final paramVars = <String>{
    ...absNum.freeVariables.where((v) => v != variable),
    ...absDen.freeVariables.where((v) => v != variable),
  }.toList();
  if (paramVars.length > 5) return null;

  Expr? simpCoeff(Expr e) {
    if (e is Number) return e;
    if (consumeIntegrationWork() || exceedsNodeBudget(e, 200)) return null;
    if (paramVars.isEmpty) {
      return e.simplify(assumptions: assumptions);
    }
    final combined = e.together(assumptions: assumptions);
    if (exceedsNodeBudget(combined, 250)) return null;
    final (n, d) = splitNumeratorDenominator(combined);
    final nPoly = MultivariatePolynomial.tryFromExpr(n, paramVars);
    final dPoly = MultivariatePolynomial.tryFromExpr(d, paramVars);
    if (nPoly != null && dPoly != null && !dPoly.isZero) {
      if (nPoly.isZero) return IntegerNumber.zero;
      if (nPoly.totalDegree > 12 ||
          dPoly.totalDegree > 12 ||
          nPoly.terms.length > 40 ||
          dPoly.terms.length > 40 ||
          _hasHugeRationalCoeffs(nPoly) ||
          _hasHugeRationalCoeffs(dPoly)) {
        return null;
      }
      if (nPoly.tryDivideExact(dPoly) case final q?) {
        return q.toExpr();
      }
      if (paramVars.length == 1) {
        final pVar = paramVars.first;
        final nUni = exprToPolyQ(nPoly.toExpr(), pVar, expanded: true);
        final dUni = exprToPolyQ(dPoly.toExpr(), pVar, expanded: true);
        if (nUni != null && dUni != null && !dUni.isZero) {
          final gUni = nUni.gcd(dUni);
          if (!gUni.isConstant) {
            final qn = nUni.divRem(gUni).quotient;
            final qd = dUni.divRem(gUni).quotient;
            return (polyQToExpr(qn, pVar) / polyQToExpr(qd, pVar)).simplify(
              assumptions: assumptions,
            );
          }
        }
      }
      final g = _multiPolyContentGcd(nPoly, dPoly);
      if (g != null && !g.isZero) {
        final qn = nPoly.tryDivideExact(g);
        final qd = dPoly.tryDivideExact(g);
        if (qn != null && qd != null) {
          return (qn.toExpr() / qd.toExpr()).simplify(assumptions: assumptions);
        }
      }
      return (nPoly.toExpr() / dPoly.toExpr()).simplify(
        assumptions: assumptions,
      );
    }
    if (consumeIntegrationWork(4)) return null;
    final canceled = combined
        .cancel(assumptions: assumptions)
        .simplify(assumptions: assumptions);
    return exceedsNodeBudget(canceled, 200) ? null : canceled;
  }

  final polyRing = ExprPolyRing(simplifyCoeff: simpCoeff);
  final varExpr = Variable(variable);

  Expr restore(Expr e) => abstractor.restore(e, assumptions: assumptions);
  Expr evalPoly(ExprPoly p) =>
      polyRing.toExpr(p, varExpr, assumptions: assumptions);

  // Exact specialization square-free pre-check: if evaluating parameters at
  // small primes preserves degree and yields gcd(D_spec, D_spec') == 1 in Q[x],
  // then Res_x(D, D') != 0 identically and D is guaranteed square-free.
  if (paramVars.isNotEmpty) {
    const primes = [3, 5, 7, 11, 13];
    var specDen = absDen;
    for (var i = 0; i < paramVars.length; i++) {
      specDen = specDen.substitute(paramVars[i], IntegerNumber.of(primes[i]));
    }
    final specPoly = exprToPolyQ(specDen.simplify(), variable, expanded: true);
    if (specPoly != null &&
        specPoly.degree == degDen &&
        specPoly.gcd(specPoly.derivative()).isConstant) {
      return null;
    }
  }

  final pTrim = polyRing.trim(numMap);
  final dTrim = polyRing.trim(denMap);
  if (pTrim == null || dTrim == null || polyRing.degree(dTrim) < 2) return null;

  // Quick square-free check: if gcd(D, D') is constant, nothing for Hermite to do.
  final dPrime = polyRing.derivative(dTrim);
  if (dPrime == null) return null;
  final gInit = polyRing.gcd(dTrim, dPrime, requireDegreeDrop: true);
  if (gInit == null || polyRing.degree(gInit) < 1) return null;

  // Polynomial division P = Q*D + R.
  final rationalTerms = <Expr>[];
  final initDiv = polyRing.divRem(pTrim, dTrim, requireDegreeDrop: true);
  if (initDiv == null) return null;
  if (polyRing.degree(initDiv.quotient) >= 0) {
    final qTerms = <Expr>[
      for (final MapEntry(key: d, value: c) in initDiv.quotient.entries)
        c * Pow.of(varExpr, IntegerNumber.of(d + 1)) / IntegerNumber.of(d + 1),
    ];
    rationalTerms.add(restore(Add.of(qTerms)));
  }

  final leadD = dTrim[polyRing.degree(dTrim)]!;
  final invLeadD = simpCoeff(IntegerNumber.one / leadD);
  if (invLeadD == null) return null;
  var curNum = polyRing.scale(initDiv.remainder, invLeadD);
  final dMonic = polyRing.scale(dTrim, invLeadD);
  if (curNum == null || dMonic == null) return null;

  // Square-free decomposition of monic D via repeated gcd.
  final factors = <ExprPoly>[];
  final mults = <int>[];
  var g = gInit;
  final wDiv = polyRing.divRem(dMonic, g, requireDegreeDrop: true);
  if (wDiv == null || polyRing.degree(wDiv.remainder) >= 0) return null;
  var w = wDiv.quotient;
  var mult = 1;
  var sqGuard = 0;
  while (polyRing.degree(w) >= 1 && sqGuard++ < 12) {
    final y = polyRing.gcd(w, g, requireDegreeDrop: true);
    if (y == null) return null;
    final zDiv = polyRing.divRem(w, y, requireDegreeDrop: true);
    if (zDiv == null || polyRing.degree(zDiv.remainder) >= 0) return null;
    if (polyRing.degree(zDiv.quotient) >= 1) {
      factors.add(zDiv.quotient);
      mults.add(mult);
    }
    w = y;
    final gNext = polyRing.divRem(g, y, requireDegreeDrop: true);
    if (gNext == null || polyRing.degree(gNext.remainder) >= 0) return null;
    g = gNext.quotient;
    mult++;
  }
  if (polyRing.degree(w) >= 1 || !mults.any((m) => m >= 2)) return null;

  // Mack's Hermite reduction loop.
  for (var idx = 0; idx < factors.length; idx++) {
    final v = factors[idx];
    final vExpr = evalPoly(v);
    final vDeriv = polyRing.derivative(v);
    if (vDeriv == null) return null;
    while (mults[idx] >= 2) {
      final m = mults[idx];
      var rest = <int, Expr>{0: IntegerNumber.one};
      for (var j = 0; j < factors.length; j++) {
        if (j == idx || mults[j] <= 0) continue;
        for (var p = 0; p < mults[j]; p++) {
          final nextRest = polyRing.multiply(rest, factors[j]);
          if (nextRest == null) return null;
          rest = nextRest;
        }
      }
      final wvPrime = polyRing.multiply(rest, vDeriv);
      if (wvPrime == null) return null;
      final stepCoeff = polyRing.scale(wvPrime, IntegerNumber.of(-(m - 1)));
      if (stepCoeff == null) return null;
      final ext = polyRing.extendedGcd(stepCoeff, v, requireDegreeDrop: true);
      if (ext == null || polyRing.degree(ext.gcd) != 0) return null;

      final numS = polyRing.multiply(curNum!, ext.s);
      if (numS == null) return null;
      final bDiv = polyRing.divRem(numS, v, requireDegreeDrop: true);
      if (bDiv == null) return null;
      final b = bDiv.remainder;
      if (polyRing.degree(b) >= 0) {
        final bExpr = evalPoly(b);
        final denTerm = m == 2 ? vExpr : Pow.of(vExpr, IntegerNumber.of(m - 1));
        rationalTerms.add(restore(bExpr / denTerm));
      }
      final bDeriv = polyRing.derivative(b);
      if (bDeriv == null) return null;
      final numT = polyRing.multiply(curNum, ext.t);
      final qStep = polyRing.multiply(bDiv.quotient, stepCoeff);
      final bPrimeW = polyRing.multiply(bDeriv, rest);
      if (numT == null || qStep == null || bPrimeW == null) return null;
      final sum1 = polyRing.add(numT, qStep);
      if (sum1 == null) return null;
      curNum = polyRing.subtract(sum1, bPrimeW);
      if (curNum == null) return null;
      mults[idx] = m - 1;
    }
  }

  var sqFreeDen = <int, Expr>{0: IntegerNumber.one};
  for (var i = 0; i < factors.length; i++) {
    if (mults[i] > 0) {
      final next = polyRing.multiply(sqFreeDen, factors[i]);
      if (next == null) return null;
      sqFreeDen = next;
    }
  }

  return (
    rationalPart: _sumExprs(rationalTerms, assumptions),
    remNum: restore(evalPoly(curNum!)),
    remDen: polyRing.degree(curNum) < 0
        ? IntegerNumber.one
        : restore(evalPoly(sqFreeDen)),
  );
}

/// Integrates a square-free rational function `num / den` over `Q[x]`, returning
/// `null` only if an irreducible factor of degree >= 3 cannot be split via
/// Rothstein-Trager rational-root logs.
Expr? integrateSquareFreeRational(
  PolyQ num,
  PolyQ den,
  String variable, {
  Assumptions assumptions = Assumptions.none,
}) {
  if (den.isZero) {
    throw ArgumentError('Denominator polynomial cannot be zero');
  }
  if (num.isZero) return IntegerNumber.zero;

  final invLead = den.leadingCoeff.reciprocal();
  final scaledNum = num.scale(invLead);
  final monicDen = den.monic();
  final (:quotient, :remainder) = scaledNum.divRem(monicDen);
  final terms = <Expr>[];
  if (!quotient.isZero) {
    terms.add(_integratePolyQ(quotient, variable));
  }
  if (remainder.isZero) {
    return _sumExprs(terms, assumptions);
  }

  final factored = factorPolyQ(monicDen);
  if (factored.factors.any((entry) => entry.multiplicity != 1)) {
    return null;
  }
  final irred = [
    for (final entry in factored.factors) entry.factor.toPolyQ().monic(),
  ];

  var remNum = remainder;
  for (var i = 0; i < irred.length; i++) {
    final fi = irred[i];
    Expr? piece;
    if (i == irred.length - 1) {
      piece = _integrateIrreduciblePiece(remNum, fi, variable, assumptions);
    } else {
      var rest = PolyQ.one;
      for (var j = i + 1; j < irred.length; j++) {
        rest = rest * irred[j];
      }
      final (:gcd, :s, :t) = fi.extendedGcd(rest);
      if (!gcd.isConstant) return null;
      final invG = gcd.leadingCoeff.reciprocal();
      final sNorm = s.scale(invG);
      final tNorm = t.scale(invG);
      final (quotient: qSplit, remainder: ni) = (remNum * tNorm).divRem(fi);
      remNum = remNum * sNorm + qSplit * rest;
      piece = _integrateIrreduciblePiece(ni, fi, variable, assumptions);
    }
    if (piece == null) return null;
    terms.add(piece);
  }

  return _sumExprs(terms, assumptions);
}

Expr? _integrateIrreduciblePiece(
  PolyQ num,
  PolyQ den,
  String variable,
  Assumptions assumptions,
) {
  if (num.isZero) return IntegerNumber.zero;
  final deg = den.degree;
  final fExpr = polyQToExpr(den, variable);

  if (deg == 1) {
    final coeff = num.coeffs.first;
    return (coeff * logAntiderivative(fExpr, assumptions)).simplify(
      assumptions: assumptions,
    );
  }

  if (deg == 2) {
    // den = x^2 + p*x + q, num = d*x + e
    final p = den.coeffs[1];
    final q = den.coeffs[0];
    final e = num.coeffs[0];
    final d = num.degree >= 1 ? num.coeffs[1] : IntegerNumber.zero;
    final parts = <Expr>[];
    if (!d.isZero) {
      final halfD = d.mulRational(FractionNumber.half);
      parts.add(
        (halfD * logAntiderivative(fExpr, assumptions)).simplify(
          assumptions: assumptions,
        ),
      );
    }
    final remConst = e.subRational(
      d.mulRational(p).mulRational(FractionNumber.half),
    );
    if (!remConst.isZero) {
      final disc = p
          .mulRational(p)
          .subRational(IntegerNumber.of(4).mulRational(q));
      final linearShift = (IntegerNumber.two * Variable(variable) + p).simplify(
        assumptions: assumptions,
      );
      if (disc.isNegative) {
        final posDelta = disc.neg();
        final rootDelta = Pow.of(
          posDelta,
          FractionNumber.half,
        ).simplify(assumptions: assumptions);
        final coeff = (IntegerNumber.two * remConst / rootDelta).simplify(
          assumptions: assumptions,
        );
        parts.add(
          (coeff *
                  Fn.atan(
                    (linearShift / rootDelta).simplify(
                      assumptions: assumptions,
                    ),
                  ))
              .simplify(assumptions: assumptions),
        );
      } else {
        final rootDisc = Pow.of(
          disc,
          FractionNumber.half,
        ).simplify(assumptions: assumptions);
        final coeff = (remConst / rootDisc).simplify(assumptions: assumptions);
        final lower = (linearShift - rootDisc).simplify(
          assumptions: assumptions,
        );
        final upper = (linearShift + rootDisc).simplify(
          assumptions: assumptions,
        );
        final logRatio =
            (logAntiderivative(lower, assumptions) -
                    logAntiderivative(upper, assumptions))
                .simplify(assumptions: assumptions);
        parts.add((coeff * logRatio).simplify(assumptions: assumptions));
      }
    }
    return _sumExprs(parts, assumptions);
  }

  // Degree >= 3: quick derivative multiple check and Rothstein-Trager rational-root logs.
  final denDeriv = den.derivative();
  final (quotient: qDer, remainder: rDer) = num.divRem(denDeriv);
  if (rDer.isZero && qDer.isConstant) {
    final c = qDer.isZero ? IntegerNumber.zero : qDer.coeffs.first;
    return (c * logAntiderivative(fExpr, assumptions)).simplify(
      assumptions: assumptions,
    );
  }
  if (deg <= 8) {
    final resultantPoly = _rothsteinTragerResultantPoly(num, den, denDeriv);
    if (!resultantPoly.isZero && resultantPoly.degree >= 1) {
      final rtFactored = factorPolyQ(resultantPoly);
      final canSplitLinear = rtFactored.factors.every(
        (item) => item.factor.degree == 1,
      );
      if (canSplitLinear && rtFactored.factors.isNotEmpty) {
        final logTerms = <Expr>[];
        for (final item in rtFactored.factors) {
          final lin = item.factor.toPolyQ();
          // lin = c1 * t + c0 -> root = -c0 / c1
          final root = lin.coeffs[0].neg().divRational(lin.coeffs[1]);
          final shifted = num - denDeriv.scale(root);
          final g = den.gcd(shifted);
          if (g.degree >= 1 && !root.isZero) {
            logTerms.add(
              (root * logAntiderivative(polyQToExpr(g, variable), assumptions))
                  .simplify(assumptions: assumptions),
            );
          }
        }
        if (logTerms.isNotEmpty) {
          final candidate = _sumExprs(logTerms, assumptions);
          final residual =
              (candidate.derivative(variable, assumptions: assumptions) -
                      polyQToExpr(num, variable) / fExpr)
                  .cancel(assumptions: assumptions);
          if (residual == IntegerNumber.zero) {
            return candidate;
          }
        }
      }
    }
  }
  return null;
}

PolyQ _rothsteinTragerResultantPoly(PolyQ num, PolyQ den, PolyQ denDeriv) {
  final deg = den.degree;
  final y = <RationalNumber>[
    for (var k = 0; k <= deg; k++)
      den.resultant(num - denDeriv.scale(IntegerNumber.of(k))),
  ];
  // Newton forward difference interpolation at t = 0, 1, ..., deg.
  for (var j = 1; j <= deg; j++) {
    for (var i = deg; i >= j; i--) {
      y[i] = y[i].subRational(y[i - 1]);
    }
  }
  var poly = PolyQ.zero;
  var falling = PolyQ.one;
  var fact = BigInt.one;
  for (var j = 0; j <= deg; j++) {
    if (j > 0) {
      fact *= BigInt.from(j);
      falling =
          falling * PolyQ([IntegerNumber.of(-(j - 1)), IntegerNumber.one]);
    }
    if (!y[j].isZero) {
      final weight = y[j].divRational(IntegerNumber(fact));
      poly = poly + falling.scale(weight);
    }
  }
  return poly;
}

PolyQ _polyQPow(PolyQ base, int exp) {
  var result = PolyQ.one;
  var cur = base;
  var e = exp;
  while (e > 0) {
    if (e.isOdd) result = result * cur;
    e >>= 1;
    if (e > 0) cur = cur * cur;
  }
  return result;
}

Expr _integratePolyQ(PolyQ poly, String variable) {
  final x = Variable(variable);
  final terms = <Expr>[];
  for (var i = 0; i < poly.coeffs.length; i++) {
    final c = poly.coeffs[i];
    if (c.isZero) continue;
    final newPow = i + 1;
    final scaledCoeff = c.divRational(IntegerNumber.of(newPow));
    final mon = newPow == 1 ? x : Pow.of(x, IntegerNumber.of(newPow));
    terms.add(scaledCoeff.isOne ? mon : scaledCoeff * mon);
  }
  return switch (terms) {
    [] => IntegerNumber.zero,
    [final single] => single,
    _ => Add.of(terms),
  };
}

Expr _sumExprs(List<Expr> terms, Assumptions assumptions) => switch (terms) {
  [] => IntegerNumber.zero,
  [final single] => single.simplify(assumptions: assumptions),
  _ => Add.of(terms).simplify(assumptions: assumptions),
};

/// Returns the shared monomial factor of two [MultivariatePolynomial]s (or `null`
/// if trivial), providing O(terms) common-factor cancellation without full
/// multivariate GCD overhead.
MultivariatePolynomial? _multiPolyContentGcd(
  MultivariatePolynomial a,
  MultivariatePolynomial b,
) {
  if (a.isZero || b.isZero) return null;
  final nVars = a.variables.length;
  final minExps = List<int>.filled(nVars, 1 << 30);
  void scan(MultivariatePolynomial p) {
    for (final m in p.terms.keys) {
      for (var i = 0; i < nVars; i++) {
        if (m.exponents[i] < minExps[i]) minExps[i] = m.exponents[i];
      }
    }
  }

  scan(a);
  scan(b);
  if (minExps.every((e) => e == 0)) return null;
  return MultivariatePolynomial(a.variables, {
    Monomial(minExps): IntegerNumber.one,
  });
}

bool _hasHugeRationalCoeffs(MultivariatePolynomial p) {
  for (final c in p.terms.values) {
    if (c.numerator.bitLength > 256 || c.denominator.bitLength > 256) {
      return true;
    }
  }
  return false;
}
