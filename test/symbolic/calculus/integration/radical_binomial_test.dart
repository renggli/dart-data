import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/radical_binomial.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  void verifyNoIntegralAndDerivative(
    String source, {
    required Map<String, double> realEnv,
    Map<String, Complex>? complexEnv,
    double tolerance = 1e-7,
  }) {
    final integrand = Expr.parse(source);
    final antideriv = integrand.integrate('x');
    check(antideriv.anyNode((n) => n is Integral)).isFalse;
    final deriv = antideriv.derivative('x');
    check(
      (deriv.evaluate(context: realEnv) - integrand.evaluate(context: realEnv))
          .abs(),
    ).isCloseTo(0.0, tolerance);
    if (complexEnv != null) {
      check(
        (deriv.evaluateComplex(context: complexEnv) -
                integrand.evaluateComplex(context: complexEnv))
            .abs(),
      ).isCloseTo(0.0, tolerance);
    }
  }

  group('Quadratic radicals with negative integer powers', () {
    test('integrates sqrt(b*x + c*x^2) / x^6', () {
      verifyNoIntegralAndDerivative(
        'sqrt(b * x + c * x^2) / x^6',
        realEnv: {'x': 1.3, 'b': 2.1, 'c': 0.9},
        complexEnv: {
          'x': const Complex(1.3, 0.35),
          'b': const Complex(2.1, 0.2),
          'c': const Complex(0.9, 0.15),
        },
      );
    });

    test('integrates (A + B*x) * sqrt(b*x + c*x^2) / x^5', () {
      verifyNoIntegralAndDerivative(
        '(A + B * x) * sqrt(b * x + c * x^2) / x^5',
        realEnv: {'x': 1.25, 'A': 1.4, 'B': -0.6, 'b': 1.9, 'c': 1.1},
        complexEnv: {
          'x': const Complex(1.25, 0.3),
          'A': const Complex(1.4, 0.1),
          'B': const Complex(-0.6, 0.2),
          'b': const Complex(1.9, 0.15),
          'c': const Complex(1.1, 0.25),
        },
      );
    });
  });

  group('Fractional-linear and special binomial products', () {
    test('integrates fractional-linear product (A + B*x) / ((d + e*x)^(7/2) * (b*x + c*x^2))', () {
      verifyNoIntegralAndDerivative(
        '(A + B * x) / ((d + e * x)^(7/2) * (b * x + c * x^2))',
        realEnv: {
          'x': 0.75,
          'A': 1.1,
          'B': 0.7,
          'b': 1.8,
          'c': 1.3,
          'd': 2.2,
          'e': 0.9,
        },
        tolerance: 1e-6,
      );
    });

    test(
      'handles proportional linear factors in fractional-linear substitution',
      () {
        verifyNoIntegralAndDerivative(
          'sqrt(a + b * x) / (2 * a + 2 * b * x)^(3/2)',
          realEnv: {'x': 0.8, 'a': 1.5, 'b': 1.1},
        );
      },
    );

    test('integrates two-factor Chebyshev ratio with Hypergeometric', () {
      final integrand = Expr.parse('(a + b * x)^(1/3) / (c + d * x)^(7/3)');
      final antideriv = integrand.integrate('x');
      check(antideriv.anyNode((n) => n is Integral)).isFalse;
      final env = {'x': 0.45, 'a': 1.9, 'b': 0.7, 'c': 2.3, 'd': 0.6};
      check(
        (antideriv.derivative('x').evaluate(context: env) -
                integrand.evaluate(context: env))
            .abs(),
      ).isCloseTo(0.0, 1e-7);
    });

    test('integrates three-factor symbolic binomial product via AppellF1', () {
      final integrand = Expr.parse('(b * x)^m * (c + d * x)^n * (e + f * x)^p');
      final antideriv = integrand.integrate('x');
      check(antideriv.anyNode((n) => n is Integral)).isFalse;
      check(antideriv.anyNode((n) => n is Call && n.id == FunctionId.appellF1))
          .isTrue;
    });

    test('integrates degenerate quadratic radical product without factor fallthrough', () {
      const source = 'sqrt(c * x^2) * (a + b * x) / x';
      final integrand = Expr.parse(source);
      final antideriv = integrand.integrate('x');
      check(antideriv.anyNode((n) => n is Integral)).isFalse;
      check(antideriv == Expr.parse('sqrt(c * x^2) * (a + b * x)')).isFalse;
      verifyNoIntegralAndDerivative(
        source,
        realEnv: {'x': 1.2, 'a': 1.7, 'b': 0.9, 'c': 2.3},
        complexEnv: {
          'x': const Complex(0.37, 0.29),
          'a': const Complex(1.7, 0.21),
          'b': const Complex(0.83, 0.17),
          'c': const Complex(2.3, 0.13),
        },
      );
    });

    test('integrates two-factor Chebyshev linear radicals elementarily', () {
      const s1 = 'sqrt(c + d * x) / (a + b * x)^(3/2)';
      final a1 = Expr.parse(s1).integrate('x');
      check(a1.anyNode((n) => n is Integral)).isFalse;
      check(a1.anyNode((n) => n is Call && n.id == FunctionId.hypergeometric))
          .isFalse;
      verifyNoIntegralAndDerivative(
        s1,
        realEnv: {'x': 0.7, 'a': 1.7, 'b': 0.83, 'c': 2.3, 'd': 1.9},
        complexEnv: {
          'x': const Complex(0.37, 0.29),
          'a': const Complex(1.7, 0.21),
          'b': const Complex(0.83, 0.17),
          'c': const Complex(2.3, 0.13),
          'd': const Complex(1.9, 0.23),
        },
      );

      final s2 = Expr.parse('(a - i * a * x)^(1/4) / (a + i * a * x)^(1/4)');
      final a2 = s2.integrate('x');
      check(a2.anyNode((n) => n is Integral)).isFalse;
      check(a2.anyNode((n) => n is Call && n.id == FunctionId.hypergeometric))
          .isFalse;
      final cEnv = {
        'x': const Complex(0.37, 0.29),
        'a': const Complex(1.7, 0.21),
      };
      check(
        (a2.derivative('x').evaluateComplex(context: cEnv) -
                s2.evaluateComplex(context: cEnv))
            .abs(),
      ).isCloseTo(0.0, 1e-8);

      // Zero-determinant linear-fractional radical and Chebyshev backward sub
      final zeroDet = Expr.parse('((2 * x + 4) / (x + 2))^(1/2)')
          .integrate('x');
      check(zeroDet.anyNode((n) => n is Integral)).isFalse;
      check(
        (zeroDet.derivative('x').evaluate(context: const {'x': 1.0}) -
                math.sqrt(2.0))
            .abs(),
      ).isCloseTo(0.0, 1e-10);

      final backCheb = Expr.parse('(1 + x^2)^(1/2) / x^2').integrate('x');
      check(backCheb.anyNode((n) => n is Integral)).isFalse;
      check(
        (backCheb.derivative('x').evaluate(context: const {'x': 2.0}) -
                Expr.parse('(1 + x^2)^(1/2) / x^2')
                    .evaluate(context: const {'x': 2.0}))
            .abs(),
      ).isCloseTo(0.0, 1e-10);
    });

    test('integrates degenerate linear-fractional, tan Laurent, and 2F1 binomial forms', () {
      final zeroDetSym = Expr.parse('((a * x + a) / (b * x + b))^(1/2)')
          .integrate('x');
      check(zeroDetSym.anyNode((n) => n is Integral)).isFalse;
      final zdDirect = tryFractionalLinearRadical(
        Expr.parse('x * ((a * x + a) / (b * x + b))^(1/2)'),
        'x',
        assumptions: Assumptions.none,
      );
      check(zdDirect).isNotNull();
      final zdEnv = {'x': 0.8, 'a': 3.2, 'b': 1.7};
      check(
        (zdDirect!.derivative('x').evaluate(context: zdEnv) -
                Expr.parse('x * ((a * x + a) / (b * x + b))^(1/2)')
                    .evaluate(context: zdEnv))
            .abs(),
      ).isCloseTo(0.0, 1e-8);

      for (final (source, env) in const [
        ('(1 + x + x^3) * sqrt(c * x^2) / x', {'x': 1.2, 'c': 2.3}),
        ('tan(x)^(-1/2)', {'x': 0.5}),
        ('tan(x)^(-3/2)', {'x': 0.5}),
      ]) {
        final expr = Expr.parse(source);
        final anti = expr.integrate('x');
        check(anti.anyNode((n) => n is Integral)).isFalse;
        check(
          (anti.derivative('x').evaluate(context: env) -
                  expr.evaluate(context: env))
              .abs(),
        ).isCloseTo(0.0, 1e-8);
      }

      final f21Sym = Expr.parse('(1 + x)^n * (2 + 3 * x)^m').integrate('x');
      check(f21Sym.anyNode((n) => n is Integral)).isFalse;
      check(
        f21Sym.anyNode((n) => n is Call && n.id == FunctionId.hypergeometric),
      ).isTrue;

      final f21IntFirst = Expr.parse('(1 + x)^2 * (2 + 3 * x)^n')
          .integrate('x');
      check(f21IntFirst.anyNode((n) => n is Integral)).isFalse;

      final f21IntSecond = tryLinearBinomialProductSpecial(
        Mul.raw([
          Pow.of(IntegerNumber.one + const Variable('x'), IntegerNumber.two),
          Pow.of(
            IntegerNumber.two + IntegerNumber.of(3) * const Variable('x'),
            const Variable('n'),
          ),
        ]),
        'x',
        assumptions: Assumptions.none,
      );
      check(f21IntSecond).isNotNull();

      final realBadExp =
          (Pow.of(
                    IntegerNumber.one + const Variable('x'),
                    const RealNumber(-2.0),
                  ) *
                  Pow.of(
                    IntegerNumber.two +
                        IntegerNumber.of(3) * const Variable('x'),
                    const Variable('n'),
                  ))
              .integrate('x');
      check(realBadExp.anyNode((n) => n is Integral)).isFalse;
    });

    test('rejects RealNumber non-positive integer gamma poles in tryHypergeometricBinomial', () {
      final integrand = Expr.parse('x^(-1.5) * (1 + x^0.5)^(-0.5)');
      check(
        tryHypergeometricBinomial(
          integrand,
          'x',
          assumptions: Assumptions.none,
        ),
      ).isNull;
      final antideriv = integrand.integrate('x');
      if (!antideriv.anyNode((n) => n is Integral)) {
        final val = antideriv.evaluate(context: {'x': 2.0});
        check(val.isFinite).isTrue;
      }
    });

    test(
      'orders Form 2 elliptic factors so Legendre modulus satisfies k <= 1',
      () {
        for (final src in const [
          '1 / sqrt((2 - x^2) * (3 - 5*x^2))',
          '1 / sqrt((3 - 5*x^2) * (2 - x^2))',
        ]) {
          final integrand = Expr.parse(src);
          final antideriv = integrand.integrate('x');
          check(antideriv.anyNode((n) => n is Integral)).isFalse;
          Call? ellipticCall;
          antideriv.anyNode((n) {
            if (n is Call && n.id == FunctionId.ellipticF) {
              ellipticCall = n;
              return true;
            }
            return false;
          });
          check(ellipticCall).isNotNull();
          final kVal = ellipticCall!.args[1].evaluate();
          check(kVal).isGreaterThan(0.0);
          check(kVal).isLessOrEqual(1.0);
          final pt = {'x': 0.4};
          check(
            (antideriv.derivative('x').evaluate(context: pt) -
                    integrand.evaluate(context: pt))
                .abs(),
          ).isCloseTo(0.0, 1e-8);
        }
      },
    );
  });
}
