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
import 'integration/definite.dart';
import 'integration/integration.dart';
import 'linear_form.dart';

/// Extension providing analytical continuous Fourier and inverse Fourier
/// transforms on [Expr].
extension FourierTransformExtension on Expr {
  /// Computes the continuous Fourier transform
  /// `F{f(t)}(w) = ∫_{-∞}^{∞} f(t) * exp(-i * w * t) dt` with respect to
  /// [timeVariable] into angular frequency variable [frequencyVariable].
  ///
  /// Handles linearity, constant factors, Gaussians `exp(-a * t^2 + b * t + c)`
  /// (`a > 0`), bilateral decaying exponentials `exp(-a * |t|)` (`a > 0`),
  /// causal / anti-causal decaying exponentials (`Piecewise`), rectangular
  /// pulses, `sin(a * t) / t`, rational functions `1 / (a^2 + t^2)` and
  /// `1 / (a ± i * t)` via partial fractions, frequency modulation
  /// (`exp(i * w0 * t) * g(t)`, `cos(w0 * t) * g(t)`, `sin(w0 * t) * g(t)`),
  /// affine time shift/scaling `g(a * t + b)`, and polynomial weighting
  /// `t^n * g(t)` (`1 <= n <= 6`). Falls back to definite symbolic integration
  /// and returns an unevaluated [Integral] node when no closed form is found.
  ///
  /// Throws [ArgumentError] if [timeVariable] equals [frequencyVariable].
  ///
  /// ```dart
  /// final f = Expr.parse('exp(-t^2)');
  /// final fw = f.fourierTransform('t', 'w');
  /// // sqrt(pi) * exp(-w^2 / 4)
  /// ```
  Expr fourierTransform(
    String timeVariable,
    String frequencyVariable, {
    Assumptions assumptions = Assumptions.none,
  }) => _fourierTransform(
    this,
    timeVariable,
    frequencyVariable,
    assumptions: assumptions,
  );

  /// Computes the inverse continuous Fourier transform
  /// `F^-1{F(w)}(t) = (1 / (2 * pi)) * ∫_{-∞}^{∞} F(w) * exp(i * w * t) dw`
  /// with respect to [frequencyVariable] into [timeVariable].
  ///
  /// Uses Fourier duality `F^-1{F(w)}(t) = (1 / (2 * pi)) * F{F(w)}(-t)` and
  /// returns an unevaluated [Integral] node when no closed form is found.
  ///
  /// Throws [ArgumentError] if [frequencyVariable] equals [timeVariable].
  Expr inverseFourierTransform(
    String frequencyVariable,
    String timeVariable, {
    Assumptions assumptions = Assumptions.none,
  }) => _inverseFourierTransform(
    this,
    frequencyVariable,
    timeVariable,
    assumptions: assumptions,
  );
}

Expr _fourierTransform(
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
  final realAssumptions = assumptions.withReal(timeVar).withReal(freqVar);
  final node = expr.simplify(assumptions: realAssumptions);
  final direct = _fourierCore(node, timeVar, freqVar, realAssumptions);
  if (direct != null &&
      !hasUnevaluatedIntegral(direct, timeVar, includeDefinite: true)) {
    return direct.simplify(assumptions: realAssumptions);
  }

  final tVar = Variable(timeVar);
  final wVar = Variable(freqVar);
  final kernel = (node * Pow.of(Constant.e, -ComplexNumber.i * wVar * tVar))
      .simplify(assumptions: realAssumptions);
  final integrated = kernel.integrate(
    timeVar,
    from: -Constant.infinity,
    to: Constant.infinity,
    assumptions: realAssumptions,
  );
  if (!hasUnevaluatedIntegral(integrated, timeVar, includeDefinite: true)) {
    return integrated.simplify(assumptions: realAssumptions);
  }
  return Integral(
    kernel,
    timeVar,
    lower: -Constant.infinity,
    upper: Constant.infinity,
  );
}

Expr _inverseFourierTransform(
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
  final realAssumptions = assumptions.withReal(freqVar).withReal(timeVar);
  final node = expr.simplify(assumptions: realAssumptions);
  final tempVar = '__ft_dual_${timeVar}_$freqVar';
  final dualAssumptions = realAssumptions.withReal(tempVar);
  final direct = _fourierCore(node, freqVar, tempVar, dualAssumptions);
  if (direct != null &&
      !hasUnevaluatedIntegral(direct, freqVar, includeDefinite: true)) {
    final tVar = Variable(timeVar);
    final substituted = direct.substitute(tempVar, -tVar);
    final factor = IntegerNumber.one / (IntegerNumber.two * Constant.pi);
    if (substituted case Piecewise(:final branches, :final otherwise)) {
      return Piecewise(
        [
          for (final (:relation, :expr) in branches)
            (
              relation: _normalizeNegatedRelation(
                relation,
                tVar,
                realAssumptions,
              ),
              expr: (expr * factor).simplify(assumptions: realAssumptions),
            ),
        ],
        otherwise: otherwise == null
            ? null
            : (otherwise * factor).simplify(assumptions: realAssumptions),
      );
    }
    return (substituted * factor).simplify(assumptions: realAssumptions);
  }

  final wVar = Variable(freqVar);
  final tVar = Variable(timeVar);
  final kernel = (node * Pow.of(Constant.e, ComplexNumber.i * wVar * tVar))
      .simplify(assumptions: realAssumptions);
  return Integral(
        kernel,
        freqVar,
        lower: -Constant.infinity,
        upper: Constant.infinity,
      ) /
      (IntegerNumber.two * Constant.pi);
}

Expr? _fourierCore(
  Expr node,
  String timeVar,
  String freqVar,
  Assumptions assumptions, {
  int depth = 0,
}) {
  if (depth > 8) return null;
  final oracle = DomainOracle(assumptions);

  if (node is Number && node.isZero) return IntegerNumber.zero;

  // Linearity over Add.
  if (node case Add(:final terms)) {
    return transformAddLinearity(
      terms,
      (term) =>
          _fourierCore(term, timeVar, freqVar, assumptions, depth: depth + 1),
      assumptions: assumptions,
    );
  }

  // Pull out constant factors independent of timeVar.
  if (node case Mul(:final factors)) {
    final (constants: constFactors, dependent: varFactors) =
        splitIndependentFactors(factors, timeVar);
    if (constFactors.isNotEmpty && varFactors.isNotEmpty) {
      final inner = _fourierCore(
        Mul.of(varFactors).simplify(assumptions: assumptions),
        timeVar,
        freqVar,
        assumptions,
        depth: depth + 1,
      );
      if (inner != null) {
        return (Mul.of(constFactors) * inner).simplify(
          assumptions: assumptions,
        );
      }
    }
  }

  // Piecewise support: causal/anti-causal exponentials and rectangular pulses.
  if (node is Piecewise) {
    final pw = _fourierPiecewise(node, timeVar, freqVar, assumptions, oracle);
    if (pw != null) return pw;
  }

  // Exponential forms: Gaussian exp(-a*t^2 + b*t + c) and bilateral exp(-a*|t|).
  if (node case Pow(base: final b, exponent: final exp) when b == Constant.e) {
    final res = _fourierExp(exp, timeVar, freqVar, assumptions, oracle);
    if (res != null) return res;
  }

  // Sinc form: sin(a * t) / t (and constant multiples).
  final sinc = _matchSinc(node, timeVar, freqVar, assumptions, oracle);
  if (sinc != null) return sinc;

  // Product rules: frequency modulation (exp(i*w0*t), cos(w0*t), sin(w0*t)),
  // polynomial weighting t^n * g(t), and rational functions.
  if (node case Mul(:final factors)) {
    // 1. Frequency modulation by exp(i * w0 * t + c) or exp(a * t) where a is
    //    purely imaginary.
    for (var idx = 0; idx < factors.length; idx++) {
      final f = factors[idx];
      if (f case Pow(base: final base, exponent: final exp)
          when base == Constant.e) {
        if (exp.matchLinear(timeVar) case (:final a, :final b)) {
          final w0 = (-ComplexNumber.i * a).simplify(assumptions: assumptions);
          if (!w0.hasComplex && !isZeroExpr(w0, assumptions: assumptions)) {
            final rest = [
              for (var j = 0; j < factors.length; j++)
                if (j != idx) factors[j],
            ];
            final restFt = _fourierCore(
              Mul.of(rest).simplify(assumptions: assumptions),
              timeVar,
              freqVar,
              assumptions,
              depth: depth + 1,
            );
            if (restFt != null) {
              final shifted = restFt.substitute(
                freqVar,
                Variable(freqVar) - w0,
              );
              final phase = b == IntegerNumber.zero
                  ? IntegerNumber.one
                  : Pow.of(Constant.e, b);
              return (phase * shifted).simplify(assumptions: assumptions);
            }
          }
        }
      }
    }

    // 2. Cosine / sine modulation: cos(w0*t) * g(t), sin(w0*t) * g(t).
    for (var idx = 0; idx < factors.length; idx++) {
      final f = factors[idx];
      if (f case Call(
        id: FunctionId.cos || FunctionId.sin,
        args: [final arg],
      )) {
        if (arg.matchLinear(timeVar) case (:final a, :final b)
            when b == IntegerNumber.zero && !a.hasComplex) {
          final rest = [
            for (var j = 0; j < factors.length; j++)
              if (j != idx) factors[j],
          ];
          final restFt = _fourierCore(
            Mul.of(rest).simplify(assumptions: assumptions),
            timeVar,
            freqVar,
            assumptions,
            depth: depth + 1,
          );
          if (restFt != null) {
            final wVar = Variable(freqVar);
            final plus = restFt.substitute(freqVar, wVar - a);
            final minus = restFt.substitute(freqVar, wVar + a);
            if (f.id == FunctionId.cos) {
              return ((plus + minus) / IntegerNumber.two).simplify(
                assumptions: assumptions,
              );
            }
            return ((plus - minus) / (IntegerNumber.two * ComplexNumber.i))
                .simplify(assumptions: assumptions);
          }
        }
      }
    }

    // 3. Polynomial weighting: t^n * g(t) -> i^n * d^n/dw^n F{g}(w).
    for (var idx = 0; idx < factors.length; idx++) {
      final f = factors[idx];
      int? n;
      if (f == Variable(timeVar)) {
        n = 1;
      } else if (f
          case Pow(base: final base, exponent: IntegerNumber(asInt: final k?))
          when base == Variable(timeVar) && k >= 1 && k <= 6) {
        n = k;
      }
      if (n != null) {
        final rest = [
          for (var j = 0; j < factors.length; j++)
            if (j != idx) factors[j],
        ];
        final restFt = _fourierCore(
          Mul.of(rest).simplify(assumptions: assumptions),
          timeVar,
          freqVar,
          assumptions,
          depth: depth + 1,
        );
        if (restFt != null) {
          var deriv = restFt;
          for (var step = 0; step < n; step++) {
            deriv = deriv
                .derivative(freqVar, assumptions: assumptions)
                .simplify(assumptions: assumptions);
          }
          final iPow = Pow.of(ComplexNumber.i, IntegerNumber.of(n));
          return (iPow * deriv).simplify(assumptions: assumptions);
        }
      }
    }
  }

  // Rational functions in timeVar (e.g. 1 / (a^2 + t^2), 1 / (a ± i*t),
  // general proper rational functions via partial fractions).
  final rational = _fourierRational(
    node,
    timeVar,
    freqVar,
    assumptions,
    oracle,
  );
  if (rational != null) return rational;

  // Try expanding additive products (e.g. (1 + t) * exp(-t^2)).
  if (depth < 4) {
    final expanded = node.expand(assumptions: assumptions);
    if (expanded != node && expanded is Add) {
      return _fourierCore(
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

Expr? _fourierExp(
  Expr exponent,
  String timeVar,
  String freqVar,
  Assumptions assumptions,
  DomainOracle oracle,
) {
  final wVar = Variable(freqVar);

  // 1. Bilateral exponential: exp(-a * |t - t0| + c) with a > 0.
  final absMatch = _matchAbsLinear(exponent, timeVar, assumptions);
  if (absMatch != null) {
    final a = (-absMatch.coeff).simplify(assumptions: assumptions);
    if (_isPositive(a, oracle)) {
      final base =
          IntegerNumber.two *
          a /
          (Pow.of(a, IntegerNumber.two) + Pow.of(wVar, IntegerNumber.two));
      final phase = _isZero(absMatch.shift)
          ? IntegerNumber.one
          : Pow.of(Constant.e, -ComplexNumber.i * wVar * absMatch.shift);
      final scale = _isZero(absMatch.constant)
          ? IntegerNumber.one
          : Pow.of(Constant.e, absMatch.constant);
      return (scale * phase * base).simplify(assumptions: assumptions);
    }
  }

  // 2. Gaussian: exp(c2 * t^2 + c1 * t + c0) with a = -c2 > 0.
  final quad = _matchQuadratic(exponent, timeVar, assumptions);
  if (quad != null && !_isZero(quad.a)) {
    final a = (-quad.a).simplify(assumptions: assumptions);
    if (_isPositive(a, oracle)) {
      // int_{-oo}^{oo} exp(-a*t^2 + (b - i*w)*t + c) dt
      // = sqrt(pi / a) * exp(c + (b - i*w)^2 / (4 * a)).
      final shift = (quad.b - ComplexNumber.i * wVar).simplify(
        assumptions: assumptions,
      );
      final arg =
          (quad.c +
                  Pow.of(shift, IntegerNumber.two) / (IntegerNumber.of(4) * a))
              .expand(assumptions: assumptions)
              .simplify(assumptions: assumptions);
      final pre = Pow.of(Constant.pi / a, FractionNumber.half);
      return (pre * Pow.of(Constant.e, arg)).simplify(assumptions: assumptions);
    }
  }

  return null;
}

Expr? _fourierPiecewise(
  Piecewise pw,
  String timeVar,
  String freqVar,
  Assumptions assumptions,
  DomainOracle oracle,
) {
  // Handle single-branch Piecewise with zero fallback.
  if (pw.branches.length != 1) return null;
  if (pw.otherwise != null && !_isZero(pw.otherwise!)) return null;

  final (:relation, :expr) = pw.branches.first;
  final wVar = Variable(freqVar);
  final tVar = Variable(timeVar);

  // Split constant (time-independent) factor from branch expression so scaled
  // causal/anti-causal exponentials (e.g. `2*pi * exp(-a*t)`) match cleanly.
  final (branchConst, branchDep) = _splitConstAndDependent(
    expr,
    timeVar,
    assumptions,
  );

  // Case A: causal t >= 0 or t > 0 with c * exp(-a * t + b) (a > 0).
  if ((relation.op == RelationalOp.greaterEqual ||
          relation.op == RelationalOp.greaterThan) &&
      relation.left == tVar &&
      _isZero(relation.right)) {
    if (branchDep case Pow(base: final b, exponent: final exp)
        when b == Constant.e) {
      if (exp.matchLinear(timeVar) case (:final a, :final b)) {
        final decay = (-a).simplify(assumptions: assumptions);
        if (_isPositive(decay, oracle)) {
          final scale = _isZero(b)
              ? branchConst
              : branchConst * Pow.of(Constant.e, b);
          return (scale / (decay + ComplexNumber.i * wVar)).simplify(
            assumptions: assumptions,
          );
        }
      }
    }
  }

  // Case B: anti-causal t <= 0 or t < 0 with c * exp(a * t + b) (a > 0).
  if ((relation.op == RelationalOp.lessEqual ||
          relation.op == RelationalOp.lessThan) &&
      relation.left == tVar &&
      _isZero(relation.right)) {
    if (branchDep case Pow(base: final b, exponent: final exp)
        when b == Constant.e) {
      if (exp.matchLinear(timeVar) case (:final a, :final b)) {
        if (_isPositive(a, oracle)) {
          final scale = _isZero(b)
              ? branchConst
              : branchConst * Pow.of(Constant.e, b);
          return (scale / (a - ComplexNumber.i * wVar)).simplify(
            assumptions: assumptions,
          );
        }
      }
    }
  }

  // Case C: rectangular pulse |t| <= a or |t| < a with constant height c.
  if ((relation.op == RelationalOp.lessEqual ||
          relation.op == RelationalOp.lessThan) &&
      !expr.dependsOn(timeVar)) {
    if (relation.left case Call(id: FunctionId.abs, args: [final inner])
        when inner == tVar && !relation.right.dependsOn(timeVar)) {
      final halfWidth = relation.right;
      if (_isPositive(halfWidth, oracle)) {
        return (IntegerNumber.two * expr * Fn.sin(halfWidth * wVar) / wVar)
            .simplify(assumptions: assumptions);
      }
    }
  }

  return null;
}

Expr? _matchSinc(
  Expr node,
  String timeVar,
  String freqVar,
  Assumptions assumptions,
  DomainOracle oracle,
) {
  final (numExpr, denExpr) = splitNumeratorDenominator(node);
  if (denExpr != Variable(timeVar)) return null;
  if (numExpr case Call(id: FunctionId.sin, args: [final arg])) {
    if (arg.matchLinear(timeVar) case (:final a, :final b)
        when _isZero(b) && _isPositive(a, oracle)) {
      final wVar = Variable(freqVar);
      return Piecewise([
        (relation: Relational.lessThan(Fn.abs(wVar), a), expr: Constant.pi),
      ], otherwise: IntegerNumber.zero);
    }
  }
  return null;
}

Expr? _fourierRational(
  Expr node,
  String timeVar,
  String freqVar,
  Assumptions assumptions,
  DomainOracle oracle,
) {
  final (numExpr, denExpr) = splitNumeratorDenominator(node);
  if (!denExpr.dependsOn(timeVar)) return null;

  // Direct check for 1 / (a + i*t) and 1 / (a - i*t) with a > 0.
  final directLinear = _fourierSimpleLinearPole(
    numExpr,
    denExpr,
    timeVar,
    freqVar,
    assumptions,
    oracle,
  );
  if (directLinear != null) return directLinear;

  // Direct check for c / (a^2 + t^2) or (c1*t + c0) / (a*t^2 + b*t + c) with
  // positive discriminant b^2 - 4*a*c < 0.
  final directQuad = _fourierQuadraticPole(
    numExpr,
    denExpr,
    timeVar,
    freqVar,
    assumptions,
    oracle,
  );
  if (directQuad != null) return directQuad;

  // Partial fractions for higher-degree rational functions.
  final partial = node.apart(timeVar, assumptions: assumptions);
  if (partial != node && partial is Add) {
    final mapped = <Expr>[];
    for (final term in partial.terms) {
      final ft = _fourierRational(term, timeVar, freqVar, assumptions, oracle);
      if (ft == null) return null;
      mapped.add(ft);
    }
    return Add.of(mapped).simplify(assumptions: assumptions);
  }

  return null;
}

Expr? _fourierSimpleLinearPole(
  Expr numExpr,
  Expr denExpr,
  String timeVar,
  String freqVar,
  Assumptions assumptions,
  DomainOracle oracle,
) {
  if (numExpr.dependsOn(timeVar)) return null;
  if (denExpr.matchLinear(timeVar) case (:final a, :final b)) {
    final wVar = Variable(freqVar);
    // Normalize denominator a*t + b = a * (t + b/a).
    // Check if denominator is (alpha + i*t): a = i, b = alpha > 0.
    // F{1 / (alpha + i*t)}(w) = Piecewise([w <= 0, 2*pi*exp(alpha*w)], 0).
    // Check if denominator is (alpha - i*t): a = -i, b = alpha > 0.
    // F{1 / (alpha - i*t)}(w) = Piecewise([w >= 0, 2*pi*exp(-alpha*w)], 0).
    final ratio = (b / a).simplify(assumptions: assumptions);
    final negIRatio = (-ComplexNumber.i * ratio).simplify(
      assumptions: assumptions,
    );
    // Pole at t0 = -ratio. Let t0 = x0 + i * y0.
    // If ratio = -i * alpha (so t0 = i * alpha, upper half-plane, alpha > 0):
    // 1 / (t - i*alpha): int exp(-i*w*t)/(t - i*alpha) dt
    //   for w < 0 (close UHP): 2*pi*i * exp(-i*w*(i*alpha)) = 2*pi*i * exp(alpha*w).
    //   for w > 0 (close LHP): 0.
    final alphaUhp = (ComplexNumber.i * ratio).simplify(
      assumptions: assumptions,
    );
    if (!alphaUhp.hasComplex && _isPositive(alphaUhp, oracle)) {
      final coeff =
          (numExpr * IntegerNumber.two * Constant.pi * ComplexNumber.i / a)
              .simplify(assumptions: assumptions);
      return Piecewise([
        (
          relation: Relational.lessEqual(wVar, IntegerNumber.zero),
          expr: (coeff * Pow.of(Constant.e, alphaUhp * wVar)).simplify(
            assumptions: assumptions,
          ),
        ),
      ], otherwise: IntegerNumber.zero);
    }
    // If ratio = i * alpha (so t0 = -i * alpha, lower half-plane, alpha > 0):
    // 1 / (t + i*alpha):
    //   for w > 0 (close LHP, clockwise -> -2*pi*i): -2*pi*i * exp(-alpha*w).
    //   for w < 0 (close UHP): 0.
    if (!negIRatio.hasComplex && _isPositive(negIRatio, oracle)) {
      final coeff =
          (-numExpr * IntegerNumber.two * Constant.pi * ComplexNumber.i / a)
              .simplify(assumptions: assumptions);
      return Piecewise([
        (
          relation: Relational.greaterEqual(wVar, IntegerNumber.zero),
          expr: (coeff * Pow.of(Constant.e, -negIRatio * wVar)).simplify(
            assumptions: assumptions,
          ),
        ),
      ], otherwise: IntegerNumber.zero);
    }
  }
  return null;
}

Expr? _fourierQuadraticPole(
  Expr numExpr,
  Expr denExpr,
  String timeVar,
  String freqVar,
  Assumptions assumptions,
  DomainOracle oracle,
) {
  final quad = _matchQuadratic(denExpr, timeVar, assumptions);
  if (quad == null || _isZero(quad.a)) return null;
  // Require real coefficients a, b, c with a > 0 and 4*a*c - b^2 > 0.
  if (quad.a.hasComplex || quad.b.hasComplex || quad.c.hasComplex) return null;

  var qa = quad.a;
  var qb = quad.b;
  var qc = quad.c;
  var num = numExpr;
  if (_isPositive(-qa, oracle)) {
    qa = (-qa).simplify(assumptions: assumptions);
    qb = (-qb).simplify(assumptions: assumptions);
    qc = (-qc).simplify(assumptions: assumptions);
    num = (-num).simplify(assumptions: assumptions);
  }
  if (!_isPositive(qa, oracle)) return null;

  // Complete the square: qa * ((t - t0)^2 + alpha^2)
  // where t0 = -qb / (2*qa), alpha^2 = (4*qa*qc - qb^2) / (4*qa^2).
  final discNeg =
      (IntegerNumber.of(4) * qa * qc - Pow.of(qb, IntegerNumber.two)).simplify(
        assumptions: assumptions,
      );
  if (!_isPositive(discNeg, oracle)) return null;

  final alpha =
      (Pow.of(discNeg, FractionNumber.half) / (IntegerNumber.two * qa))
          .simplify(assumptions: assumptions);
  final t0 = (-qb / (IntegerNumber.two * qa)).simplify(
    assumptions: assumptions,
  );
  final wVar = Variable(freqVar);

  // Numerator must be constant or linear in timeVar:
  // p1 * t + p0 = p1 * (t - t0) + (p0 + p1 * t0).
  Expr? p1;
  Expr? p0;
  if (!num.dependsOn(timeVar)) {
    p1 = IntegerNumber.zero;
    p0 = num;
  } else if (num.matchLinear(timeVar) case (:final a, :final b)) {
    p1 = a;
    p0 = b;
  }
  if (p1 != null && p0 != null) {
    final p0Shifted = (p0 + p1 * t0).simplify(assumptions: assumptions);
    final phase = _isZero(t0)
        ? IntegerNumber.one
        : Pow.of(Constant.e, -ComplexNumber.i * wVar * t0);
    final decay = Pow.of(Constant.e, -alpha * Fn.abs(wVar));

    // F{1 / ((t - t0)^2 + alpha^2)}(w) = (pi / alpha) * exp(-i*w*t0) * exp(-alpha * |w|).
    Expr res = IntegerNumber.zero;
    if (!_isZero(p0Shifted)) {
      res = res + p0Shifted * Constant.pi / alpha * decay;
    }
    if (!_isZero(p1)) {
      // F{(t - t0) / ((t - t0)^2 + alpha^2)}(w) = -i * pi * sign(w) * exp(-i*w*t0) * exp(-alpha*|w|).
      res = res - ComplexNumber.i * p1 * Constant.pi * Fn.sign(wVar) * decay;
    }
    return (phase * res / qa).simplify(assumptions: assumptions);
  }
  return null;
}

({Expr coeff, Expr shift, Expr constant})? _matchAbsLinear(
  Expr expr,
  String variable,
  Assumptions assumptions,
) {
  // Match coeff * |t - shift| + constant (where coeff, shift, constant are
  // independent of variable).
  final expanded = expr.expand(assumptions: assumptions);
  final terms = expanded is Add ? expanded.terms : [expanded];
  Expr? absCoeff;
  Expr? absShift;
  var constPart = IntegerNumber.zero as Expr;
  for (final term in terms) {
    if (!term.dependsOn(variable)) {
      constPart = constPart + term;
      continue;
    }
    final factors = term is Mul ? term.factors : [term];
    Call? absCall;
    final rest = <Expr>[];
    for (final f in factors) {
      if (absCall == null && f is Call && f.id == FunctionId.abs) {
        absCall = f;
      } else {
        if (f.dependsOn(variable)) return null;
        rest.add(f);
      }
    }
    if (absCall == null) return null;
    final inner = absCall.args.first;
    if (inner.matchLinear(variable) case (:final a, :final b)) {
      if (a.hasComplex) return null;
      // |a*t + b| = |a| * |t - (-b/a)|.
      final effCoeff = (Mul.of(rest) * Fn.abs(a)).simplify(
        assumptions: assumptions,
      );
      final effShift = (-b / a).simplify(assumptions: assumptions);
      if (absCoeff != null) return null;
      absCoeff = effCoeff;
      absShift = effShift;
    } else {
      return null;
    }
  }
  if (absCoeff == null || absShift == null) return null;
  return (
    coeff: absCoeff,
    shift: absShift,
    constant: constPart.simplify(assumptions: assumptions),
  );
}

({Expr a, Expr b, Expr c})? _matchQuadratic(
  Expr expr,
  String variable,
  Assumptions assumptions,
) {
  final expanded = expr.expand(assumptions: assumptions);
  final terms = expanded is Add ? expanded.terms : [expanded];
  Expr a = IntegerNumber.zero;
  Expr b = IntegerNumber.zero;
  Expr c = IntegerNumber.zero;
  final v = Variable(variable);
  for (final term in terms) {
    if (!term.dependsOn(variable)) {
      c = c + term;
      continue;
    }
    if (term == v) {
      b = b + IntegerNumber.one;
      continue;
    }
    if (term case Pow(base: final base, exponent: IntegerNumber(asInt: 2))
        when base == v) {
      a = a + IntegerNumber.one;
      continue;
    }
    if (term case Mul(:final factors)) {
      var deg = 0;
      final coeffs = <Expr>[];
      for (final f in factors) {
        if (!f.dependsOn(variable)) {
          coeffs.add(f);
        } else if (f == v) {
          deg += 1;
        } else if (f
            case Pow(base: final base, exponent: IntegerNumber(asInt: final k?))
            when base == v && k >= 1 && k <= 2) {
          deg += k;
        } else {
          return null;
        }
      }
      if (deg > 2) return null;
      final coeff = coeffs.isEmpty ? IntegerNumber.one : Mul.of(coeffs);
      if (deg == 2) {
        a = a + coeff;
      } else if (deg == 1) {
        b = b + coeff;
      } else {
        c = c + coeff;
      }
    } else {
      return null;
    }
  }
  return (
    a: a.simplify(assumptions: assumptions),
    b: b.simplify(assumptions: assumptions),
    c: c.simplify(assumptions: assumptions),
  );
}

(Expr, Expr) _splitConstAndDependent(
  Expr expr,
  String variable,
  Assumptions assumptions,
) {
  if (!expr.dependsOn(variable)) return (expr, IntegerNumber.one);
  if (expr is Mul) {
    final constFactors = <Expr>[];
    final depFactors = <Expr>[];
    for (final f in expr.factors) {
      if (f.dependsOn(variable)) {
        depFactors.add(f);
      } else {
        constFactors.add(f);
      }
    }
    if (constFactors.isNotEmpty) {
      return (
        Mul.of(constFactors).simplify(assumptions: assumptions),
        depFactors.isEmpty
            ? IntegerNumber.one
            : Mul.of(depFactors).simplify(assumptions: assumptions),
      );
    }
  }
  return (IntegerNumber.one, expr);
}

bool _isPositive(Expr expr, DomainOracle oracle) =>
    oracle.signOf(expr) == Sign.positive;

bool _isZero(Expr expr) => expr is Number && expr.isZero;

Relational _normalizeNegatedRelation(
  Relational rel,
  Variable tVar,
  Assumptions assumptions,
) {
  final left = rel.left.simplify(assumptions: assumptions);
  final right = rel.right.simplify(assumptions: assumptions);
  if (left == -tVar) {
    final flipped = switch (rel.op) {
      RelationalOp.lessThan => RelationalOp.greaterThan,
      RelationalOp.lessEqual => RelationalOp.greaterEqual,
      RelationalOp.greaterThan => RelationalOp.lessThan,
      RelationalOp.greaterEqual => RelationalOp.lessEqual,
      RelationalOp.equal => RelationalOp.equal,
      RelationalOp.notEqual => RelationalOp.notEqual,
    };
    return Relational(
      flipped,
      tVar,
      (-right).simplify(assumptions: assumptions),
    );
  }
  return Relational(rel.op, left, right);
}
