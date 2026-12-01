import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/definite_tables.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Definite integral tables', () {
    test('evaluates Laplace-Dirichlet and Frullani integrals with symbolic and swapped terms', () {
      final lapSym = Expr.parse('sin(b * x) * exp(-a * x) / x').integrate(
        'x',
        from: 0,
        to: Constant.infinity,
        assumptions: Assumptions.positive,
      );
      check(lapSym).equals(Fn.atan(Expr.parse('b / a').simplify()));

      final frullaniExp = Expr.parse('(exp(-5 * x) - exp(-2 * x)) / x')
          .integrate('x', from: 0, to: Constant.infinity);
      check(frullaniExp.evaluate()).isCloseTo(math.log(2.0 / 5.0), 1e-12);

      final frullaniAtan = Expr.parse('(atan(2 * x) - atan(3 * x)) / x')
          .integrate('x', from: 0, to: Constant.infinity);
      check(frullaniAtan.evaluate())
          .isCloseTo(math.pi / 2.0 * math.log(2.0 / 3.0), 1e-12);

      final frullaniExpSym = Expr.parse('(exp(-a * x) - exp(-b * x)) / x')
          .integrate(
            'x',
            from: 0,
            to: Constant.infinity,
            assumptions: Assumptions.positive,
          );
      check(frullaniExpSym).equals(Fn.ln(Expr.parse('b / a').simplify()));

      final frullaniAtanSym = Expr.parse('(atan(a * x) - atan(b * x)) / x')
          .integrate(
            'x',
            from: 0,
            to: Constant.infinity,
            assumptions: Assumptions.positive,
          );
      check(frullaniAtanSym)
          .equals(Expr.parse('pi / 2 * ln(a / b)').simplify());
    });

    test('evaluates Euler Beta II with scaled and symbolic denominators', () {
      final scaledBeta2 = Expr.parse('x / (a * (1 + x)^4)').integrate(
        'x',
        from: 0,
        to: Constant.infinity,
        assumptions: Assumptions.positive,
      );
      check(scaledBeta2).equals(Expr.parse('1 / (6 * a)').simplify());

      final directDenScale = definiteIntegralZeroToInfinity(
        Expr.parse('x / (a * (1 + x)^4)'),
        'x',
        assumptions: Assumptions.positive,
      );
      check(directDenScale).equals(Expr.parse('1 / (6 * a)').simplify());

      final symBeta2 = Expr.parse('x / (b * x + c)^4').integrate(
        'x',
        from: 0,
        to: Constant.infinity,
        assumptions: Assumptions.positive,
      );
      check(symBeta2).isNotA<Integral>();
      check(symBeta2.evaluate(context: {'b': 2.0, 'c': 3.0}))
          .isCloseTo(1.0 / (2.0 * 2.0 * 3.0 * 3.0 * 6.0), 1e-12);
    });

    test('evaluates trig domain x*cot(x) and Wallis zero/even-power cases', () {
      final xCot = Expr.parse('x * cos(x) / sin(x)')
          .integrate('x', from: 0, to: Expr.parse('pi / 2'));
      check(xCot).equals(Expr.parse('pi / 2 * ln(2)').simplify());

      // Direct trig domain helper coverage for Wallis [0, pi] and [0, 2*pi]
      final wallisOddPi = definiteIntegralTrigDomain(
        Expr.parse('sin(x)^2 * cos(x)'),
        'x',
        Constant.pi,
        assumptions: Assumptions.none,
      );
      check(wallisOddPi).equals(IntegerNumber.zero);

      final wallisOddTwoPi = definiteIntegralTrigDomain(
        Expr.parse('sin(x)^3 * cos(x)^2'),
        'x',
        Expr.parse('2 * pi'),
        assumptions: Assumptions.none,
      );
      check(wallisOddTwoPi).equals(IntegerNumber.zero);

      // Wallis on [0, 2*pi] with both even powers
      final wallisEvenTwoPi = Expr.parse('sin(x)^22 * cos(x)^2')
          .integrate('x', from: 0, to: Expr.parse('2 * pi'));
      check(wallisEvenTwoPi).isNotA<Integral>();
      check(wallisEvenTwoPi.evaluate())
          .isCloseTo(2.0 * Expr.parse('beta(23/2, 3/2)').evaluate(), 1e-12);
    });

    test('evaluates generalized Frullani log-quotients on [0, 1]', () {
      // Multi-factor constant coefficients (constFactors.length >= 2)
      final scaledFrullani = definiteIntegralUnitInterval(
        Expr.parse('(2 * a * x^3 - 2 * a * x) / ln(x)'),
        'x',
        assumptions: Assumptions.positive,
      );
      check(scaledFrullani).equals(Expr.parse('2 * a * ln(2)').simplify());

      // Three-term Frullani log-quotient on [0, 1]
      final threeTerm = Expr.parse('(x^3 - 2 * x + 1) / ln(x)')
          .integrate('x', from: 0, to: 1);
      check(threeTerm).equals(Expr.parse('ln(4) - 2 * ln(2)').simplify());

      // Divergent exponent <= -1 returns null from table helper
      final divUnit = definiteIntegralUnitInterval(
        Expr.parse('(x^(-2) - 1) / ln(x)'),
        'x',
        assumptions: Assumptions.none,
      );
      check(divUnit).isNull;
    });
  });
}
