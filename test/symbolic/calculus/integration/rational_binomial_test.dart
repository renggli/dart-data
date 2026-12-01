import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/rational_binomial.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  void verifyNoIntegralAndDerivative(
    String source, {
    required Map<String, Object> realEnv,
    Map<String, Object>? complexEnv,
    double tolerance = 1e-8,
  }) {
    final integrand = Expr.parse(source);
    final antideriv = integrand.integrate('x');
    check(antideriv.anyNode((n) => n is Integral)).isFalse;
    final deriv = antideriv.derivative('x');
    final realMap = realEnv.map((k, v) => MapEntry(k, (v as num).toDouble()));
    check(
      (deriv.evaluate(context: realMap) - integrand.evaluate(context: realMap))
          .abs(),
    ).isCloseTo(0.0, tolerance);
    if (complexEnv != null) {
      final cMap = complexEnv.map(
        (k, v) =>
            MapEntry(k, v is Complex ? v : Complex((v as num).toDouble())),
      );
      check(
        (deriv.evaluateComplex(context: cMap) -
                integrand.evaluateComplex(context: cMap))
            .abs(),
      ).isCloseTo(0.0, tolerance);
    }
  }

  group('High-degree linear and multi-factor denominators', () {
    test('integrates high-power linear denominator ratio', () {
      verifyNoIntegralAndDerivative(
        'x^12 / (a + b * x)^10',
        realEnv: {'x': 0.7, 'a': 1.9, 'b': 1.3},
        complexEnv: {
          'x': const Complex(0.7, 0.3),
          'a': const Complex(1.9, 0.2),
          'b': const Complex(1.3, 0.4),
        },
        tolerance: 1e-7,
      );
    });

    test('integrates repeated two-factor linear denominator', () {
      verifyNoIntegralAndDerivative(
        'x^5 / ((a + b * x)^3 * (c + d * x)^3)',
        realEnv: {'x': 0.45, 'a': 1.7, 'b': 0.9, 'c': 2.3, 'd': -0.8},
        complexEnv: {
          'x': const Complex(0.45, 0.25),
          'a': const Complex(1.7, 0.15),
          'b': const Complex(0.9, 0.2),
          'c': const Complex(2.3, 0.1),
          'd': const Complex(-0.8, 0.3),
        },
        tolerance: 1e-7,
      );
    });
  });

  group('Factored binomial powers denominators', () {
    test('integrates even-power residue-class binomial denominator', () {
      verifyNoIntegralAndDerivative(
        '(A + B * x^2) / (x^7 * (a + b * x^2)^3)',
        realEnv: {'x': 1.15, 'A': 1.3, 'B': -0.7, 'a': 2.1, 'b': 0.9},
        complexEnv: {
          'x': const Complex(1.15, 0.35),
          'A': const Complex(1.3, 0.2),
          'B': const Complex(-0.7, 0.1),
          'a': const Complex(2.1, 0.25),
          'b': const Complex(0.9, 0.15),
        },
        tolerance: 1e-7,
      );
    });

    test('integrates cubic-power residue-class binomial denominator', () {
      verifyNoIntegralAndDerivative(
        '(A + B * x^3) / (x^7 * (a + b * x^3)^2)',
        realEnv: {'x': 1.1, 'A': 1.5, 'B': 0.8, 'a': 1.9, 'b': 1.2},
        complexEnv: {
          'x': const Complex(1.1, 0.3),
          'A': const Complex(1.5, 0.1),
          'B': const Complex(0.8, 0.2),
          'a': const Complex(1.9, 0.15),
          'b': const Complex(1.2, 0.25),
        },
        tolerance: 1e-7,
      );
    });
  });

  group('Additional rational-binomial edge paths', () {
    test('handles zero numerators, scaled logs, cosh powers, and 3-factor poly parts', () {
      check(
        tryMonomialDenominator(
          IntegerNumber.zero,
          const Variable('x'),
          'x',
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.zero);
      check(
        tryTwoLinearPowersDenominator(
          IntegerNumber.zero,
          Expr.parse('(x + 1) * (x + 2)'),
          'x',
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.zero);
      check(
        tryFactoredBinomialPowersDenominator(
          IntegerNumber.zero,
          Expr.parse('x * (1 + x^2)^2'),
          'x',
          depth: 0,
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.zero);

      // Direct negative-power log in numerator: x^3 * ln(2*x)^(-2)
      final powLogDirect = tryPowerOverLogPower(
        Expr.parse('x^3') *
            Pow.of(Fn.ln(Expr.parse('2*x')), IntegerNumber.of(-2)),
        IntegerNumber.one,
        'x',
        assumptions: Assumptions.none,
      );
      check(powLogDirect).isNotNull();
      check(
        (powLogDirect!.derivative('x').evaluate(context: {'x': 1.5}) -
                Expr.parse('x^3 / ln(2*x)^2').evaluate(context: {'x': 1.5}))
            .abs(),
      ).isLessThan(1e-8);

      // Powered cosh over linear
      verifyNoIntegralAndDerivative(
        'cosh(1 + 2 * x)^2 / (1 + 3 * x)',
        realEnv: {'x': 0.4},
      );

      // Swapped sum-to-product trig quotient ordering
      verifyNoIntegralAndDerivative(
        '(sin(2*x) - sin(x)) / (cos(x) + cos(2*x))',
        realEnv: {'x': 0.35},
      );

      // Nested scaled ln(2*x) split inside numerator
      verifyNoIntegralAndDerivative(
        '(1 + ln(2 * x)) / ln(x)',
        realEnv: {'x': 2.0},
      );

      // Direct matchLinearLog with repeated ln(u) and c*ln(u) terms
      const x = Variable('x');
      check(matchLinearLog(Expr.parse('ln(2*x + 1) + 3'), 'x')).isNotNull();
      check(matchLinearLog(Expr.parse('2 * ln(2*x + 1) + 3'), 'x')).isNotNull();
      check(
        matchLinearLog(Add.of([Fn.ln(x), Fn.ln(x + IntegerNumber.one)]), 'x'),
      ).isNull;
      check(
        matchLinearLog(
          Add.of([Fn.ln(x), IntegerNumber.two * Fn.ln(x + IntegerNumber.one)]),
          'x',
        ),
      ).isNull;

      // 3-factor linear denominator with non-zero polynomial quotient part
      verifyNoIntegralAndDerivative(
        'x^5 / ((x + 1) * (x + 2) * (x + 3))',
        realEnv: {'x': 0.5},
      );
    });

    test('handles exact Ostrogradsky, non-integer Ostrogradsky, and synthetic stripping', () {
      // Exact rational Ostrogradsky (remNum == 0) with m >= 3: x^3 / (1 + 2*x^2)^3
      verifyNoIntegralAndDerivative(
        'x^3 / (1 + 2 * x^2)^3',
        realEnv: {'x': 0.6},
      );
      final exactOstro = tryBinomialPowerOstrogradsky(
        Expr.parse('x^3'),
        Expr.parse('(1 + 2 * x^2)^3'),
        'x',
        depth: 0,
        assumptions: Assumptions.none,
      );
      check(exactOstro).isNotNull();

      // Non-integer exponent Ostrogradsky returning null when remNum != 0
      check(
        tryBinomialPowerOstrogradsky(
          Expr.parse('x^2'),
          Pow.of(Expr.parse('1 + x^2'), FractionNumber.half),
          'x',
          depth: 0,
          assumptions: Assumptions.none,
        ),
      ).isNull;

      // Unintegrable integer Ostrogradsky remainder returning null: 1 / (1 + x^7)^2
      check(
        tryBinomialPowerOstrogradsky(
          IntegerNumber.one,
          Expr.parse('(1 + x^7)^2'),
          'x',
          depth: 0,
          assumptions: Assumptions.none,
        ),
      ).isNull;

      // Synthetic stripping where remNum == 0: (x^2 + 1) / (x * (x^2 + 1))
      final stripExact = tryMonomialTimesPolyDenominator(
        Expr.parse('x^2 + 1'),
        Expr.parse('x * (x^2 + 1)'),
        'x',
        depth: 0,
        assumptions: Assumptions.none,
      );
      check(stripExact).equals(Fn.ln(Fn.abs(const Variable('x'))));

      // Synthetic stripping returning zero for zero numerator
      check(
        tryMonomialTimesPolyDenominator(
          IntegerNumber.zero,
          Expr.parse('x * (x^2 + 1)'),
          'x',
          depth: 0,
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.zero);
    });
  });
}
