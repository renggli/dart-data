import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  void verifyAntiderivative(
    Expr f, {
    List<double> points = const [0.4, 0.7, 1.3],
  }) {
    final antideriv = f.integrate('x');
    check(antideriv).isNotA<Integral>();
    final diff = antideriv.derivative('x');
    for (final pt in points) {
      check(diff.evaluate(context: {'x': pt}))
          .isCloseTo(f.evaluate(context: {'x': pt}), 1e-8);
    }
  }

  group('Repeated quadratic and cyclotomic rational integration', () {
    test('integrates repeated irreducible quadratic denominators', () {
      verifyAntiderivative(
        Expr.parse('1 / (x^2 + 1)^2'),
        points: const [0.2, 0.7, 1.3],
      );
      verifyAntiderivative(
        Expr.parse('x^2 / (x^2 + 1)^2'),
        points: const [0.2, 0.7, 1.3],
      );
      verifyAntiderivative(
        Expr.parse('1 / (x^2 + 2 * x + 5)^2'),
        points: const [0.2, 0.7, 1.3],
      );
    });

    test(
      'integrates cyclotomic cubic/quartic denominators and guards high degree',
      () {
        verifyAntiderivative(
          Expr.parse('x / (x^3 + 1)'),
          points: const [0.2, 0.7, 1.3],
        );
        verifyAntiderivative(
          Expr.parse('1 / (x^4 + 1)'),
          points: const [0.2, 0.7, 1.3],
        );

        verifyAntiderivative(
          Expr.parse('1 / (x^4 + 2 * x^2 + 1)'),
          points: const [0.2, 0.7, 1.3],
        );
        verifyAntiderivative(
          Expr.parse('1 / (x + 1 / x)^2'),
          points: const [0.4, 0.7, 1.3],
        );
        verifyAntiderivative(
          Expr.parse('x^9 / (x^20 - 48 * x^10 + 575)'),
          points: const [0.4, 0.7, 0.9],
        );
        verifyAntiderivative(
          Expr.parse('(2 * x^2022 + 1) / (x^2023 + x)'),
          points: const [1.0, 1.01, 1.02],
        );

        final highDeg = Expr.parse('1 / (x^2023 + x + 1)');
        check(highDeg.integrate('x').toString()).contains('integrate(');
      },
    );

    test(
      'handles irrational discriminants and zero-discriminant biquadratics',
      () {
        verifyAntiderivative(
          Expr.parse('1 / (x^4 + 3 * x^2 - 1)'),
          points: const [0.3, 0.8, 1.4],
        );

        final repQuad = Expr.parse('sqrt(c + d * x) / (a + b * x)^2')
            .integrate('x');
        check(repQuad).isNotA<Integral>();
        check(repQuad.anyNode((n) => n == Constant.undefined)).isFalse;

        final symQuad = Expr.parse('1 / (x^2 + a)').integrate('x');
        check(symQuad).isNotA<Integral>();
        check(symQuad.anyNode((n) => n is Call && n.id == FunctionId.abs))
            .isFalse;
      },
    );

    test('integrates high-degree Laurent polynomials P(x) / (c * x^n)', () {
      final res1 = Expr.parse('(a + b * x^2)^3 / x^13').integrate('x');
      check(res1).isNotA<Integral>();
      final diff1 =
          (res1.derivative('x') - Expr.parse('(a + b * x^2)^3 / x^13'))
              .expand()
              .simplify();
      check(diff1).equals(IntegerNumber.zero);

      final res2 = Expr.parse('(A + B * x^3) * (a + b * x^3)^5 / x^19')
          .integrate('x');
      check(res2).isNotA<Integral>();
      final diff2 =
          (res2.derivative('x') -
                  Expr.parse('(A + B * x^3) * (a + b * x^3)^5 / x^19'))
              .expand()
              .simplify(assumptions: Assumptions.positive);
      check(diff2).equals(IntegerNumber.zero);
    });

    test('integrates high-degree linear-power denominators quickly', () {
      final res = Expr.parse('(c + d * x)^7 / (a + b * x)^8').integrate('x');
      check(res).isNotA<Integral>();
      verifyAntiderivative(
        Expr.parse('(2 + 3 * x)^7 / (1 + 2 * x)^8'),
        points: const [0.3, 0.7, 1.2],
      );
    });

    test('integrates x^n / ln(c * x)^k for scaled logs and negative n', () {
      for (final expr in const [
        'x^3 / ln(c * x)',
        '1 / (x^2 * ln(c * x))',
        'x^3 / ln(c * x)^2',
        '1 / (x * ln(c * x)^2)',
      ]) {
        check(Expr.parse(expr).integrate('x')).isNotA<Integral>();
      }

      verifyAntiderivative(
        Expr.parse('x^3 / ln(2 * x)'),
        points: const [1.2, 2.0, 3.0],
      );
      verifyAntiderivative(
        Expr.parse('1 / (x^2 * ln(2 * x))'),
        points: const [1.2, 2.0, 3.0],
      );
      verifyAntiderivative(
        Expr.parse('x^3 / ln(2 * x)^2'),
        points: const [1.2, 2.0, 3.0],
      );
    });

    test('integrates shifted trig/hyperbolic over linear powers and sinh/cosh powers', () {
      for (final expr in const [
        '(c + d * x)^4 * sinh(a + b * x)^2',
        'sinh(a + b * x) / (c + d * x)^2',
        'cosh(a + b * x) / (c + d * x)',
        'sinh(a + b * x)^2 / (c + d * x)^2',
        'sin(a + b * x) / (c + d * x)^2',
      ]) {
        check(Expr.parse(expr).integrate('x')).isNotA<Integral>();
      }

      verifyAntiderivative(
        Expr.parse('(1 + 2 * x)^4 * sinh(1 + 3 * x)^2'),
        points: const [0.2, 0.5, 0.8],
      );
      verifyAntiderivative(
        Expr.parse('sinh(1 + 2 * x) / (1 + 3 * x)^2'),
        points: const [0.2, 0.5, 0.8],
      );
      verifyAntiderivative(
        Expr.parse('sin(1 + 2 * x) / (1 + 3 * x)^2'),
        points: const [0.2, 0.5, 0.8],
      );
    });

    test(
      'integrates shifted exponentials over linear powers and polynomials',
      () {
        check(Expr.parse('exp(a + b * x) / (c + d * x)^2').integrate('x'))
            .isNotA<Integral>();
        verifyAntiderivative(
          Expr.parse('exp(2 * x) / (x^2 - 3 * x + 2)'),
          points: const [2.5, 3.0, 4.0],
        );
        verifyAntiderivative(
          Expr.parse('exp(1 + 2 * x) / (1 + 3 * x)^2'),
          points: const [0.2, 0.5, 0.8],
        );
      },
    );

    test('integrates products of two and three linear powers via fast partial fractions', () {
      check(Expr.parse('1 / (x^3 * (a + b * x)^10)').integrate('x'))
          .isNotA<Integral>();
      check(Expr.parse('1 / ((a + b * x)^3 * (c + d * x)^3)').integrate('x'))
          .isNotA<Integral>();
      check(Expr.parse('1 / (x^2 * (a + b * x) * (c + d * x))').integrate('x'))
          .isNotA<Integral>();

      verifyAntiderivative(
        Expr.parse('1 / ((1 + 2 * x)^3 * (3 + 5 * x)^2)'),
        points: const [0.2, 0.6, 1.1],
      );
      verifyAntiderivative(
        Expr.parse('(x^2 + 1) / ((1 + 2 * x)^3 * (3 + 5 * x)^2)'),
        points: const [0.2, 0.6, 1.1],
      );
      verifyAntiderivative(
        Expr.parse('1 / (x^2 * (1 + 2 * x) * (3 + 5 * x))'),
        points: const [0.2, 0.6, 1.1],
      );
    });

    test('applies Ostrogradsky reduction to x^k / (a + b*x^n)^m', () {
      // Pure rational case: k + 1 == n * (m - 1)
      final exact = Expr.parse('x^2 / (a + b*x^3)^2').integrate('x');
      check(exact).isNotA<Integral>();

      // Reduced case with symbolic n
      final sym = Expr.parse('x^k / (a + b*x^n)^2').integrate('x');
      check(sym).isA<Add>();
      final diff = (sym.derivative('x') - Expr.parse('x^k / (a + b*x^n)^2'))
          .simplify();
      check(
        diff.evaluate(
          context: {'a': 2.0, 'b': 3.0, 'k': 1.5, 'n': 2.5, 'x': 0.7},
        ),
      ).isCloseTo(0.0, 1e-12);

      verifyAntiderivative(
        Expr.parse('x / (1 + 2 * x^3)^2'),
        points: const [0.3, 0.7, 1.2],
      );
    });

    test('integrates high-power linear product denominators', () {
      final res1 = Expr.parse('1 / ((a + b*x) * (c + d*x)^8)').integrate('x');
      final deriv1 = res1.derivative('x');
      final diff1 = (deriv1 - Expr.parse('1 / ((a + b*x) * (c + d*x)^8)'))
          .simplify();
      check(
        diff1.evaluate(
          context: {'a': 1.0, 'b': 1.0, 'c': 1.0, 'd': 2.0, 'x': 1.0},
        ),
      ).isCloseTo(0.0, 1e-6);

      final res2 = Expr.parse('1 / (x^2 * (a + b*x)^3 * (c + d*x)^3)')
          .integrate('x');
      final diff2 =
          (res2.derivative('x') -
                  Expr.parse('1 / (x^2 * (a + b*x)^3 * (c + d*x)^3)'))
              .simplify();
      check(
        diff2.evaluate(
          context: {'a': 1.0, 'b': 1.0, 'c': 1.0, 'd': 2.0, 'x': 1.0},
        ),
      ).isCloseTo(0.0, 1e-6);
    });

    test('integrates linear log, atan, and atanh quotients via Polylog', () {
      for (final (source, env) in const [
        (
          'ln(a + b * x) / (c + d * x)',
          {'x': 0.4, 'a': 2.3, 'b': 0.7, 'c': 3.1, 'd': 1.2},
        ),
        ('ln(a + b * x) / x', {'x': 0.4, 'a': 2.3, 'b': 0.7}),
        ('atan(c * x) / x', {'x': 0.5, 'c': 0.8}),
        ('atan(1 / (a * x)) / x', {'x': 1.5, 'a': 2.0}),
        ('atanh(c * x) / x', {'x': 0.5, 'c': 0.8}),
        ('atanh(1 / (a * x)) / x', {'x': 1.5, 'a': 2.0}),
      ]) {
        final integrand = Expr.parse(source);
        final antideriv = integrand.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        check(
          (antideriv.derivative('x').evaluate(context: env) -
                  integrand.evaluate(context: env))
              .abs(),
        ).isCloseTo(0.0, 1e-8);
      }

      final cIntegrand = Expr.parse('ln(a + b * x) / (c + d * x)');
      final cAnti = cIntegrand.integrate('x');
      final cEnv = {
        'x': const Complex(0.35, 0.2),
        'a': const Complex(2.3, 0.15),
        'b': const Complex(0.7, 0.1),
        'c': const Complex(3.1, 0.2),
        'd': const Complex(1.2, 0.1),
      };
      check(
        (cAnti.derivative('x').evaluateComplex(context: cEnv) -
                cIntegrand.evaluateComplex(context: cEnv))
            .abs(),
      ).isCloseTo(0.0, 1e-8);

      // Higher-power trig/hyperbolic reciprocals: sec^4, csc^4, csch^4
      for (final src in [
        '1 / cos(2*x)^4',
        '1 / sin(2*x)^4',
        '1 / sinh(2*x)^4',
        '(x + 1) / (2*x + 3)^7',
        'sinh(2*x + 1) / x',
        'cosh(2*x + 1) / x',
      ]) {
        final integrand = Expr.parse(src);
        final anti = integrand.integrate('x');
        check(anti.anyNode((n) => n is Integral)).isFalse;
        check(
          (anti.derivative('x').evaluate(context: {'x': 0.4}) -
                  integrand.evaluate(context: {'x': 0.4}))
              .abs(),
        ).isLessThan(1e-8);
      }
    });

    test('covers scaled trig/hyp reciprocals, linear-log, atanh, polylog, exp, and Hermite fallbacks', () {
      for (final (src, env) in [
        ('2 / cos(3*x + 1)^3', {'x': 0.2}),
        ('2 / sin(3*x + 1)^3', {'x': 0.2}),
        ('5 / (3 + 2 * ln(4*x + 1))', {'x': 1.5}),
        ('5 / (3 + ln(4*x + 1))', {'x': 1.5}),
        ('atanh(2*x + 1) / (3*x + 4)', {'x': -0.3}),
        ('polylog(2, x) / x', {'x': 0.4}),
        ('polylog(2, x^2) / x', {'x': 0.4}),
        ('polylog(2, 2*x) / x', {'x': 0.25}),
        ('polylog(2, 2*x^2) / x', {'x': 0.3}),
        ('exp(2*x + 1) / (3*x + 4)^7', {'x': 0.5}),
        ('2 * cos(3*x + 1) / (x + 2)', {'x': 0.5}),
        ('2 * sinh(3*x + 1) / (x + 2)', {'x': 0.5}),
        ('2 * cosh(3*x + 1) / (x + 2)', {'x': 0.5}),
        ('2 * sin(3*x + 1) * exp(2*x) / (x + 2)', {'x': 0.5}),
        ('2 * a * cos(3*x + 1) * exp(2*x) / (x + 2)', {'x': 0.5, 'a': 1.5}),
        ('3 / (x * sqrt(4*x^2 - 9))', {'x': 2.0}),
        (
          'cos(x) / sqrt(sin(x)^2 - 4)',
          {'x': 0.4},
        ), // checks derivative even on complex-valued branch
        ('cos(x) / (a + sin(x)^2)', {'x': 0.4, 'a': 2.0}),
        ('(cos(x) + 1) / (sin(x) + x)', {'x': 0.4}),
        ('(-cos(x) - 1) / (sin(x) + x)', {'x': 0.4}),
        ('(cos(x) + 1) / (sin(x) + x)^2', {'x': 0.4}),
        ('(-3*x^2 - 2*x - 1) / ((x^2 + 1)^2 * (x + 1)^2)', {'x': 0.4}),
        ('(x + 1) / (x^4 + 2*x^2 + 3)^2', {'x': 0.4}),
        ('1 / (x^2 - a^2)', {'x': 2.0, 'a': 1.3}),
        ('1 / (x^3 + 3*a*x^2 + 3*a^2*x + a^3)', {'x': 0.4, 'a': 1.3}),
        ('(sin(x)^2 + cos(x)^2 + cos(x)) / (x + sin(x) + 1)', {'x': 0.4}),
        ('(sin(x)^2 + cos(x)^2 + cos(x)) / (x + sin(x) + 1)^2', {'x': 0.4}),
        ('(1 + 2*sinh(x)^2) / (sinh(x)*cosh(x))', {'x': 0.4}),
        ('(1 + 2*sinh(x)^2) / (sinh(x)*cosh(x) + 1)^2', {'x': 0.4}),
        (
          'x / (a + b * exp(c + d * x))',
          {'x': 0.7, 'a': 2.0, 'b': 1.5, 'c': 0.3, 'd': 1.1},
        ),
        (
          'x^2 / (a + b * exp(c + d * x))',
          {'x': 0.7, 'a': 2.0, 'b': 1.5, 'c': 0.3, 'd': 1.1},
        ),
        ('x * exp(x) / (1 - exp(2 * x))', {'x': 1.3}),
        ('x^2 * exp(x) / (1 - exp(2 * x))', {'x': 1.3}),
        ('1 / (1 + x^5)', {'x': 0.6}),
        ('x^2 / (1 - x^5)', {'x': 0.6}),
        ('(x + 1) / (1 + x^6)', {'x': 0.6}),
        ('1 / (1 + x^8)', {'x': 0.6}),
        ('x / (1 - x^10)', {'x': 0.6}),
        ('x^2 / (1 + x^12)', {'x': 0.6}),
        ('1 / (x^2 + 1)^8', {'x': 0.4}),
      ]) {
        final integrand = Expr.parse(src);
        final anti = integrand.integrate('x');
        check(anti.anyNode((n) => n is Integral)).isFalse;
        final cEnv = {for (final e in env.entries) e.key: Complex(e.value)};
        check(
          (anti.derivative('x').evaluateComplex(context: cEnv) -
                  integrand.evaluateComplex(context: cEnv))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }

      // Dense multivariate rational denominator guard stays unevaluated cleanly
      check(
        Expr.parse('1 / (a*x^6 + b*x^5 + c*x^4 + d*x^3 + e*x + f)')
            .integrate('x'),
      ).isA<Integral>();
      // Expanded repeated irreducible cubic denominator with parametric numerator
      check(
        Expr.parse('(3*x^2 + a) / (x^6 + 2*x^4 + 2*x^3 + x^2 + 2*x + 1)')
            .integrate('x'),
      ).isA<Integral>();
    });

    test('guards degenerate exponential base in c / (a + b * B^(k*x))', () {
      // Unsimplified 1 / (2 + 1^x) must not divide by ln(1) = 0.
      final raw =
          IntegerNumber.one /
          (IntegerNumber.two + Pow.of(IntegerNumber.one, const Variable('x')));
      final anti = raw.integrate('x');
      check(anti)
          .equals((const Variable('x') / IntegerNumber.of(3)).simplify());
    });
  });
}
