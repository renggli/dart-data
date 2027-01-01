import '../../linear/matrix.dart';
import '../assumptions.dart';
import '../ast.dart';
import '../linear/bareiss.dart';
import '../poly/bridge.dart';
import '../poly/factor.dart';
import '../type/expr_data_type.dart';
import 'expand.dart';
import 'factor.dart';
import 'factor/fraction.dart';
import 'helpers.dart';
import 'simplify.dart';
import 'simplify/additive.dart';
import 'simplify/multiplicative.dart';
import 'simplify/power.dart';
import 'term_accumulator.dart';

/// Result of univariate polynomial long division `A(x) = Q(x) B(x) + R(x)`.
typedef PolynomialDivisionResult = ({Expr quotient, Expr remainder});

/// Rational-function and polynomial manipulation operations on [Expr].
extension RationalFunctionExtension on Expr {
  /// Returns the algebraic numerator of this expression after canonical
  /// simplification.
  ///
  /// Extracts the numerator of a [FractionNumber] or the product of all
  /// non-negative-exponent factors in a [Mul] expression.
  ///
  /// ```dart
  /// final e = Expr.parse('(x + 1) / (x - 1)');
  /// print(e.numerator); // 1 + x
  /// ```
  Expr get numerator {
    final (numPart, _) = splitNumeratorDenominator(simplify());
    return numPart;
  }

  /// Returns the algebraic denominator of this expression after canonical
  /// simplification.
  ///
  /// Extracts the denominator of a [FractionNumber] or the product of all
  /// negative-exponent factors (with negated exponents) in a [Mul] or [Pow]
  /// expression. Returns [IntegerNumber.one] when there is no denominator.
  ///
  /// ```dart
  /// final e = Expr.parse('(x + 1) / (x - 1)');
  /// print(e.denominator); // -1 + x
  /// ```
  Expr get denominator {
    final (_, denPart) = splitNumeratorDenominator(simplify());
    return denPart;
  }

  /// Combines rational subexpressions over a least common denominator.
  ///
  /// Recursively traverses the expression bottom-up and rewrites sums of
  /// fractions into a single rational expression `N / D`.
  ///
  /// ```dart
  /// final e = Expr.parse('1 / x + 1 / (x + 1)');
  /// print(e.together()); // (1 + 2 * x) / (x * (1 + x))
  /// ```
  Expr together({Assumptions assumptions = Assumptions.none}) =>
      _togetherExpr(simplify(assumptions: assumptions), assumptions);

  /// Cancels common polynomial and numeric factors between the numerator and
  /// denominator of this rational expression.
  ///
  /// First combines any nested rational sums over a common denominator via
  /// [together], expands the numerator and denominator, factors both, and
  /// cancels all common factors.
  ///
  /// ```dart
  /// final e = Expr.parse('(x^2 - 1) / (x^2 + 2*x + 1)');
  /// print(e.cancel()); // (-1 + x) / (1 + x)
  /// ```
  Expr cancel({Assumptions assumptions = Assumptions.none}) {
    if (exceedsNodeBudget(this, 1000)) {
      return simplify(assumptions: assumptions);
    }
    final combined = together(assumptions: assumptions);
    if (exceedsNodeBudget(combined, 1000)) {
      return combined.simplify(assumptions: assumptions);
    }
    final (rawNum, rawDen) = splitNumeratorDenominator(combined);
    if (rawDen == IntegerNumber.one) {
      return rawNum.simplify(assumptions: assumptions);
    }
    final combinedVars = combined.freeVariables;
    if (combinedVars.length == 1) {
      final v = combinedVars.first;
      final pNum = exprToPolyQ(rawNum, v);
      final pDen = exprToPolyQ(rawDen, v);
      if (pNum != null && pDen != null && !pDen.isZero) {
        final (scale: nScale, primitive: nPrim) = pNum.clearDenominators();
        final (scale: dScale, primitive: dPrim) = pDen.clearDenominators();
        final g = nPrim.gcd(dPrim);
        final remNum = nPrim.exactDivide(g) ?? nPrim;
        final remDen = dPrim.exactDivide(g) ?? dPrim;
        final totalScale = nScale.divRational(dScale);
        final numExpr = remNum.degree <= 8
            ? factorPolyQToExpr(remNum.toPolyQ(), v)
            : polyZToExpr(remNum, v);
        final denExpr = remDen.degree <= 8
            ? factorPolyQToExpr(remDen.toPolyQ(), v)
            : polyZToExpr(remDen, v);
        final factoredNum = totalScale.numerator == BigInt.one
            ? numExpr
            : (IntegerNumber(totalScale.numerator) * numExpr);
        final factoredDen = totalScale.denominator == BigInt.one
            ? denExpr
            : (IntegerNumber(totalScale.denominator) * denExpr);
        return cancelFactoredFraction(
          factoredNum,
          factoredDen,
        ).simplify(assumptions: assumptions);
      }
    }
    final preCancelled = cancelFactoredFraction(rawNum, rawDen);
    final (numPart, denPart) = splitNumeratorDenominator(preCancelled);
    if (denPart == IntegerNumber.one) {
      return numPart.simplify(assumptions: assumptions); // coverage:ignore-line
    }
    final expNum = numPart
        .expand(assumptions: assumptions)
        .simplify(assumptions: assumptions);
    return cancelFactoredFraction(
      _factorPolynomial(expNum, assumptions),
      _factorPolynomial(denPart, assumptions),
    ).simplify(assumptions: assumptions);
  }

  /// Expands and collects additive terms by powers of [variable].
  ///
  /// Rewrites a multivariate expression as `sum_k c_k x^k` where each
  /// coefficient `c_k` is simplified and independent of [variable]. If this
  /// expression has a non-unit denominator, collects both numerator and
  /// denominator with respect to [variable].
  ///
  /// ```dart
  /// final e = Expr.parse('a * x^2 + b * x^2 + c * x + d * x + 5');
  /// print(e.collect('x')); // 5 + (c + d) * x + (a + b) * x ^ 2
  /// ```
  Expr collect(String variable, {Assumptions assumptions = Assumptions.none}) {
    final simplified = simplify(assumptions: assumptions);
    final (numPart, denPart) = splitNumeratorDenominator(simplified);
    if (denPart != IntegerNumber.one) {
      final colNum = _collectAdditive(numPart, variable, assumptions);
      final colDen = _collectAdditive(denPart, variable, assumptions);
      return simplifyDiv(colNum, colDen, assumptions: assumptions);
    }
    return _collectAdditive(simplified, variable, assumptions);
  }

  /// Performs univariate polynomial long division of this expression by
  /// [divisor] with respect to [variable].
  ///
  /// Returns `(quotient: Q, remainder: R)` satisfying
  /// `this = Q * divisor + R` with
  /// `deg_x(R) < deg_x(divisor)` or `R = 0`.
  ///
  /// Throws [ArgumentError] if [divisor] is zero or if either expression is
  /// not a polynomial in [variable].
  ///
  /// ```dart
  /// final p = Expr.parse('x^3 + 2*x^2 - x - 2');
  /// final d = Expr.parse('x - 1');
  /// final res = p.polynomialDivide(d, 'x');
  /// // res.quotient == 2 + 3 * x + x ^ 2, res.remainder == 0
  /// ```
  PolynomialDivisionResult polynomialDivide(
    Expr divisor,
    String variable, {
    Assumptions assumptions = Assumptions.none,
  }) {
    const field = ExprField.instance;
    final simpDivisor = divisor
        .expand(assumptions: assumptions)
        .simplify(assumptions: assumptions);
    if (field.isZero(simpDivisor)) {
      throw ArgumentError.value(
        divisor,
        'divisor',
        'Polynomial division by zero.',
      );
    }

    final simplNum = simplify(assumptions: assumptions);
    final pNum = exprToPolyQ(simplNum, variable);
    final pDen = exprToPolyQ(simpDivisor, variable);
    if (pNum != null && pDen != null) {
      final (:quotient, :remainder) = pNum.divRem(pDen);
      return (
        quotient: polyQToExpr(quotient, variable),
        remainder: polyQToExpr(remainder, variable),
      );
    }

    final numCoeffs = extractPolynomialCoefficients(simplNum, variable);
    final denCoeffs = extractPolynomialCoefficients(simpDivisor, variable);
    if (numCoeffs == null) {
      throw ArgumentError(
        'Dividend is not a polynomial in "$variable": $this.',
      );
    }
    if (denCoeffs == null) {
      throw ArgumentError(
        'Divisor is not a polynomial in "$variable": $divisor.',
      );
    }

    final dDen = maxPolynomialDegree(denCoeffs);
    if (dDen < 0) {
      // coverage:ignore-start
      throw ArgumentError.value(
        divisor,
        'divisor',
        'Polynomial division by zero.',
      );
      // coverage:ignore-end
    }

    var dRem = maxPolynomialDegree(numCoeffs);
    if (dRem < 0) {
      return (quotient: IntegerNumber.zero, remainder: IntegerNumber.zero);
    }
    if (dDen == 0) {
      final c0 = denCoeffs[0]!;
      final scaledCoeffs = <int, Expr>{
        for (final MapEntry(key: deg, value: coeff) in numCoeffs.entries)
          deg: simplifyDiv(coeff, c0, assumptions: assumptions),
      };
      return (
        quotient: buildPolynomialFromCoefficients(scaledCoeffs, variable),
        remainder: IntegerNumber.zero,
      );
    }
    if (dRem < dDen) {
      return (
        quotient: IntegerNumber.zero,
        remainder: buildPolynomialFromCoefficients(numCoeffs, variable),
      );
    }

    final rem = Map<int, Expr>.from(numCoeffs);
    final quot = <int, Expr>{};
    final leadDen = denCoeffs[dDen]!;

    while (dRem >= dDen) {
      final shift = dRem - dDen;
      final factor = simplifyDiv(rem[dRem]!, leadDen, assumptions: assumptions);
      quot[shift] = factor;

      for (final MapEntry(key: deg, value: coeff) in denCoeffs.entries) {
        final targetDeg = deg + shift;
        final subTerm = simplifyMul([factor, coeff], assumptions: assumptions);
        final cur = rem[targetDeg] ?? IntegerNumber.zero;
        rem[targetDeg] = simplifyAdd([
          cur,
          simplifyNeg(subTerm, assumptions: assumptions),
        ], assumptions: assumptions);
      }
      rem.remove(dRem);
      dRem = maxPolynomialDegree(rem);
    }

    return (
      quotient: buildPolynomialFromCoefficients(quot, variable),
      remainder: buildPolynomialFromCoefficients(rem, variable),
    );
  }

  /// Computes the partial fraction decomposition of this rational expression
  /// with respect to [variable].
  ///
  /// Decomposes a rational function `P(x) / Q(x)` into a polynomial quotient
  /// plus proper partial fractions over the irreducible factors of `Q(x)`:
  ///
  /// `(P(x))/(Q(x)) = Q_0(x) + sum_{i=1}^m sum_{k=1}^{e_i} (N_{i,k}(x))/(F_i(x)^k)`
  ///
  /// where `deg_x(N_{i,k}) < deg_x(F_i)`. Uses exact polynomial factorization
  /// and fraction-free linear system solving via the method of undetermined
  /// coefficients.
  ///
  /// ```dart
  /// final e = Expr.parse('1 / (x^2 - 1)');
  /// print(e.apart('x')); // 1/2 / (-1 + x) - 1/2 / (1 + x)
  /// ```
  Expr apart(String variable, {Assumptions assumptions = Assumptions.none}) {
    final cancelled = cancel(assumptions: assumptions);
    final (numExpr, denExpr) = splitNumeratorDenominator(cancelled);
    if (!denExpr.dependsOn(variable)) {
      return (numExpr / denExpr)
          .expand(assumptions: assumptions)
          .simplify(assumptions: assumptions);
    }

    if (extractPolynomialCoefficients(numExpr, variable) == null ||
        extractPolynomialCoefficients(denExpr, variable) == null) {
      return cancelled;
    }

    final (:quotient, :remainder) = numExpr.polynomialDivide(
      denExpr,
      variable,
      assumptions: assumptions,
    );
    const field = ExprField.instance;
    if (field.isZero(remainder)) {
      return quotient;
    }

    final factoredDen = _factorPolynomial(denExpr, assumptions);
    final rawFactors = <Expr, int>{};
    RationalNumber scalar = IntegerNumber.one;
    flattenFactored(factoredDen, rawFactors, (s) {
      scalar = scalar.mulRational(s);
    });

    final constFactors = <Expr>[if (!scalar.isOne) scalar];
    final polyFactors = <({Expr base, int multiplicity, int degree})>[];

    for (final MapEntry(key: factorBase, value: mult) in rawFactors.entries) {
      if (!factorBase.dependsOn(variable)) {
        constFactors.add(
          mult == 1 ? factorBase : Pow.of(factorBase, IntegerNumber.of(mult)),
        );
      } else {
        final coeffs = extractPolynomialCoefficients(factorBase, variable);
        if (coeffs == null) return cancelled;
        final deg = maxPolynomialDegree(coeffs);
        if (deg <= 0) {
          // coverage:ignore-start
          constFactors.add(
            mult == 1 ? factorBase : Pow.of(factorBase, IntegerNumber.of(mult)),
          );
          // coverage:ignore-end
        } else {
          polyFactors.add((base: factorBase, multiplicity: mult, degree: deg));
        }
      }
    }

    if (polyFactors.isEmpty) {
      return cancelled;
    }

    if (polyFactors.length == 1 && polyFactors.first.multiplicity == 1) {
      final frac = cancelFactoredFraction(
        _factorPolynomial(remainder, assumptions),
        factoredDen,
      ).simplify(assumptions: assumptions);
      return field.isZero(quotient)
          ? frac
          : (quotient + frac).simplify(assumptions: assumptions);
    }

    final c0 = constFactors.isEmpty
        ? IntegerNumber.one
        : simplifyMul(constFactors, assumptions: assumptions);
    final totalDegree = polyFactors.fold<int>(
      0,
      (sum, f) => sum + f.multiplicity * f.degree,
    );

    // Build undetermined coefficients linear system A * u = b of size D x D.
    final aRows = List.generate(
      totalDegree,
      (_) => List<Expr>.filled(totalDegree, IntegerNumber.zero),
    );
    var colIdx = 0;

    for (var i = 0; i < polyFactors.length; i++) {
      final fI = polyFactors[i];
      for (var k = 1; k <= fI.multiplicity; k++) {
        // Cofactor C_{i,k}(x) = prod_{j != i} F_j^{e_j} * F_i^{e_i - k}
        final cofactorParts = <Expr>[];
        for (var j = 0; j < polyFactors.length; j++) {
          final fJ = polyFactors[j];
          final exp = j == i ? fI.multiplicity - k : fJ.multiplicity;
          if (exp == 1) {
            cofactorParts.add(fJ.base);
          } else if (exp > 1) {
            cofactorParts.add(Pow.of(fJ.base, IntegerNumber.of(exp)));
          }
        }
        final cofactorExpr = cofactorParts.isEmpty
            ? IntegerNumber.one
            : simplifyMul(cofactorParts, assumptions: assumptions)
                  .expand(assumptions: assumptions)
                  .simplify(assumptions: assumptions);
        final cofactorCoeffs = extractPolynomialCoefficients(
          cofactorExpr,
          variable,
        );
        if (cofactorCoeffs == null) return cancelled;

        for (var m = 0; m < fI.degree; m++) {
          for (final MapEntry(key: deg, value: coeff)
              in cofactorCoeffs.entries) {
            final targetDeg = deg + m;
            if (targetDeg < totalDegree) {
              aRows[targetDeg][colIdx] = coeff;
            }
          }
          colIdx++;
        }
      }
    }

    final scaledRemainder = simplifyDiv(
      remainder,
      c0,
      assumptions: assumptions,
    );
    final remCoeffs = extractPolynomialCoefficients(scaledRemainder, variable);
    if (remCoeffs == null) return cancelled;

    final bRows = List.generate(
      totalDegree,
      (deg) => [remCoeffs[deg] ?? IntegerNumber.zero],
    );

    final aMat = Matrix<Expr>.fromRows(aRows, type: ExprDataType.instance);
    final bMat = Matrix<Expr>.fromRows(bRows, type: ExprDataType.instance);
    final uMat = const BareissEngine().solveBounded(
      aMat,
      bMat,
      assumptions: assumptions,
    );
    if (uMat == null) {
      return cancelled;
    }

    final pfTerms = <Expr>[if (!field.isZero(quotient)) quotient];
    final xVar = Variable(variable);
    var uIdx = 0;

    for (var i = 0; i < polyFactors.length; i++) {
      final fI = polyFactors[i];
      for (var k = 1; k <= fI.multiplicity; k++) {
        final numTerms = <Expr>[];
        for (var m = 0; m < fI.degree; m++) {
          final coeff = uMat
              .getUnchecked(uIdx++, 0)
              .simplify(assumptions: assumptions);
          if (!field.isZero(coeff)) {
            final xPow = m == 0
                ? IntegerNumber.one
                : m == 1
                ? xVar
                : Pow.of(xVar, IntegerNumber.of(m));
            numTerms.add(
              m == 0
                  ? coeff
                  : (coeff * xPow).simplify(assumptions: assumptions),
            );
          }
        }
        if (numTerms.isNotEmpty) {
          final numPoly = numTerms.length == 1
              ? numTerms.first
              : Add.of(numTerms).simplify(assumptions: assumptions);
          final denPow = k == 1
              ? fI.base
              : Pow.of(fI.base, IntegerNumber.of(k));
          pfTerms.add(
            cancelFactoredFraction(
              _factorPolynomial(numPoly, assumptions),
              denPow,
            ).simplify(assumptions: assumptions),
          );
        }
      }
    }

    return switch (pfTerms) {
      [] => IntegerNumber.zero,
      [final single] => single,
      _ => Add.of(pfTerms).simplify(assumptions: assumptions),
    };
  }
}

Expr _factorPolynomial(Expr expr, Assumptions assumptions) =>
    expr is Number ? expr : expr.factor(assumptions: assumptions);

Expr _togetherExpr(Expr expr, Assumptions assumptions) {
  final mapped = expr.mapChildren((c) => _togetherExpr(c, assumptions));
  return switch (mapped) {
    Add(:final terms) => _togetherAdd(terms, assumptions),
    Mul(:final factors) => _togetherMul(factors, assumptions),
    Pow(:final base, :final exponent) => _togetherPow(
      base,
      exponent,
      assumptions,
    ),
    _ => mapped.simplify(assumptions: assumptions),
  };
}

Expr _togetherMul(List<Expr> factors, Assumptions assumptions) {
  final numParts = <Expr>[];
  final denParts = <Expr>[];
  for (final f in factors) {
    final (n, d) = splitNumeratorDenominator(f);
    if (n != IntegerNumber.one) numParts.add(n);
    if (d != IntegerNumber.one) denParts.add(d);
  }
  if (denParts.isEmpty) {
    return simplifyMul(factors, assumptions: assumptions);
  }
  final numExpr = numParts.isEmpty
      ? IntegerNumber.one
      : simplifyMul(numParts, assumptions: assumptions);
  final denExpr = simplifyMul(denParts, assumptions: assumptions);
  return cancelFactoredFraction(
    _factorPolynomial(numExpr, assumptions),
    _factorPolynomial(denExpr, assumptions),
  ).simplify(assumptions: assumptions);
}

Expr _togetherPow(Expr base, Expr exponent, Assumptions assumptions) {
  final (n, d) = splitNumeratorDenominator(base);
  if (d == IntegerNumber.one) {
    return simplifyPow(base, exponent, assumptions: assumptions);
  }
  if (exponent case IntegerNumber(asInt: final exp?)) {
    if (exp < 0) {
      final posExp = IntegerNumber.of(-exp);
      return simplifyDiv(
        simplifyPow(d, posExp, assumptions: assumptions),
        simplifyPow(n, posExp, assumptions: assumptions),
        assumptions: assumptions,
      );
    }
    if (exp > 0) {
      return simplifyDiv(
        simplifyPow(n, exponent, assumptions: assumptions),
        simplifyPow(d, exponent, assumptions: assumptions),
        assumptions: assumptions,
      );
    }
  }
  return simplifyPow(base, exponent, assumptions: assumptions);
}

Expr _togetherAdd(List<Expr> terms, Assumptions assumptions) {
  final decomposed = <({Expr num, BigInt denScalar, Map<Expr, int> denMap})>[];
  var hasDenominator = false;

  for (final term in terms) {
    final (rawNum, rawDen) = splitNumeratorDenominator(term);
    if (rawDen != IntegerNumber.one) {
      hasDenominator = true;
    }
    final factoredDen = exceedsNodeBudget(rawDen, 1000)
        ? rawDen
        : _factorPolynomial(rawDen, assumptions);
    final denMap = <Expr, int>{};
    RationalNumber scalar = IntegerNumber.one;
    flattenFactored(factoredDen, denMap, (s) {
      scalar = scalar.mulRational(s);
    });

    var adjNum = rawNum;
    if (scalar.isNegative) {
      adjNum = simplifyNeg(adjNum, assumptions: assumptions);
      scalar = scalar.neg();
    }
    final q = scalar.denominator;
    if (q != BigInt.one) {
      // coverage:ignore-start
      adjNum = simplifyMul([
        IntegerNumber(q),
        adjNum,
      ], assumptions: assumptions);
      // coverage:ignore-end
    }
    final p = scalar.numerator;
    decomposed.add((num: adjNum, denScalar: p, denMap: denMap));
  }

  if (!hasDenominator) {
    return simplifyAdd(terms, assumptions: assumptions);
  }

  // Compute LCM of denominator scalars and symbolic factor exponents.
  var lcmScalar = BigInt.one;
  final lcmFactors = <Expr, int>{};
  for (final item in decomposed) {
    if (item.denScalar == BigInt.zero) {
      return Constant.undefined;
    }
    final g = lcmScalar.gcd(item.denScalar);
    lcmScalar = (lcmScalar ~/ g) * item.denScalar;
    for (final MapEntry(:key, :value) in item.denMap.entries) {
      final existing = lcmFactors[key] ?? 0;
      if (value > existing) {
        lcmFactors[key] = value;
      }
    }
  }

  final scaledNumerators = <Expr>[];
  for (final item in decomposed) {
    final multScalar = IntegerNumber(lcmScalar ~/ item.denScalar);
    final diffFactors = <Expr, int>{};
    for (final MapEntry(:key, :value) in lcmFactors.entries) {
      final remExp = value - (item.denMap[key] ?? 0);
      if (remExp > 0) {
        diffFactors[key] = remExp;
      }
    }
    final multiplier = buildFactoredExpr(
      scalar: multScalar,
      factors: diffFactors,
    );
    final prod = item.num * multiplier;
    scaledNumerators.add(
      exceedsNodeBudget(prod, 1000)
          ? prod.simplify(assumptions: assumptions)
          : prod
                .expand(assumptions: assumptions)
                .simplify(assumptions: assumptions),
    );
  }

  final sumNum = Add.of(scaledNumerators);
  final totalNum = exceedsNodeBudget(sumNum, 1000)
      ? sumNum.simplify(assumptions: assumptions)
      : sumNum
            .expand(assumptions: assumptions)
            .simplify(assumptions: assumptions);
  final totalDen = buildFactoredExpr(
    scalar: IntegerNumber(lcmScalar),
    factors: lcmFactors,
  );
  if (exceedsNodeBudget(totalNum, 1000) || exceedsNodeBudget(totalDen, 1000)) {
    return (totalNum / totalDen).simplify(assumptions: assumptions);
  }
  return cancelFactoredFraction(
    _factorPolynomial(totalNum, assumptions),
    totalDen,
  ).simplify(assumptions: assumptions);
}

Expr _collectAdditive(Expr expr, String variable, Assumptions assumptions) {
  final expanded = expr
      .expand(assumptions: assumptions)
      .simplify(assumptions: assumptions);
  if (!expanded.dependsOn(variable)) return expanded;

  final rawTerms = <Expr>[];
  MonomialAccumulator.collectTerms(expanded, rawTerms);

  final groups = <Expr, List<Expr>>{};
  for (final term in rawTerms) {
    final (:varPart, :coeffPart) = _splitByVariable(
      term,
      variable,
      assumptions,
    );
    groups.putIfAbsent(varPart, () => []).add(coeffPart);
  }

  final sortedVarParts = groups.keys.toList()..sort(compareStructural);
  final collectedTerms = <Expr>[];
  for (final varPart in sortedVarParts) {
    final coeffs = groups[varPart]!;
    final sumCoeff = coeffs.length == 1
        ? coeffs.first
        : Add.of(coeffs)
              .expand(assumptions: assumptions)
              .simplify(assumptions: assumptions);
    if (sumCoeff is Number && sumCoeff.isZero) continue;
    if (varPart == IntegerNumber.one) {
      collectedTerms.add(sumCoeff);
    } else if (sumCoeff == IntegerNumber.one) {
      collectedTerms.add(varPart);
    } else if (sumCoeff == IntegerNumber.negativeOne) {
      collectedTerms.add(MonomialAccumulator.negateMonomial(varPart));
    } else {
      final factors = <Expr>[
        if (sumCoeff case Mul(factors: final cf)) ...cf else sumCoeff,
        if (varPart case Mul(factors: final vf)) ...vf else varPart,
      ];
      collectedTerms.add(simplifyMul(factors, assumptions: assumptions));
    }
  }

  return switch (collectedTerms) {
    [] => IntegerNumber.zero,
    [final single] => single,
    _ => simplifyAdd(collectedTerms, assumptions: assumptions),
  };
}

({Expr varPart, Expr coeffPart}) _splitByVariable(
  Expr term,
  String variable,
  Assumptions assumptions,
) {
  if (!term.dependsOn(variable)) {
    return (varPart: IntegerNumber.one, coeffPart: term);
  }
  if (term case Mul(:final factors)) {
    final varFactors = <Expr>[];
    final coeffFactors = <Expr>[];
    for (final f in factors) {
      if (f.dependsOn(variable)) {
        varFactors.add(f);
      } else {
        coeffFactors.add(f);
      }
    }
    final varPart = switch (varFactors) {
      [] => IntegerNumber.one,
      [final single] => single,
      _ => simplifyMul(varFactors, assumptions: assumptions),
    };
    final coeffPart = switch (coeffFactors) {
      [] => IntegerNumber.one,
      [final single] => single,
      _ => simplifyMul(coeffFactors, assumptions: assumptions),
    };
    return (varPart: varPart, coeffPart: coeffPart);
  }
  return (varPart: term, coeffPart: IntegerNumber.one);
}
