import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:more/number.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Algebraic rational-part antiderivatives', () {
    test('integrates algebraic rational parts via exact ansatz', () {
      for (final (source, pt) in const [
        ('(-1 + x^8) / (sqrt(-1 + x^4) * (1 - 2 * x^4 + x^8))', 1.5),
        ('(3 + x) / ((-1 + x)^2 * (-1 + x^2)^(1/3))', 1.7),
        ('(1 + x + x^2) / ((-1 + x)^2 * sqrt(-1 + x^4))', 1.5),
        ('(-2 - 2 * x + x^2) / (sqrt(-1 + x^3) * (1 + x + x^2))', 1.5),
        ('(-2 + x^6) / (x^4 * (1 + x^4 + x^6)^(1/4))', 1.2),
        ('(-1 - 2 * x^2 + 2 * x^4) / (x^2 * sqrt(1 + x^6) * (1 + x^2))', 1.3),
        ('(-1 + x^4 - x^5)^(1/4) * (-4 + x^5) / x^6', 1.4),
        ('sqrt(-1 - 2 * x^4 + x^8) * (1 + x^8) / x^7', 1.6),
      ]) {
        final integrand = Expr.parse(source);
        final antideriv = integrand.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        final ctx = {'x': Complex(pt)};
        check(
          (antideriv.derivative('x').evaluateComplex(context: ctx) -
                  integrand.evaluateComplex(context: ctx))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }
    });

    test('integrates expanded perfect-power polynomial radicands', () {
      for (final (source, pt) in const [
        ('x / (1 - 4 * x + 6 * x^2 - 4 * x^3 + x^4)^(1/5)', 1.8),
        ('(-5 + 2 * x) / (4 - 4 * x + x^2)^(1/4)', 2.7),
      ]) {
        final integrand = Expr.parse(source);
        final antideriv = integrand.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        final ctx = {'x': Complex(pt)};
        check(
          (antideriv.derivative('x').evaluateComplex(context: ctx) -
                  integrand.evaluateComplex(context: ctx))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }
    });
  });

  group('Pseudo-elliptic atan and atanh antiderivatives', () {
    test('integrates high-degree square-root pseudo-elliptic forms', () {
      for (final (source, env) in const [
        ('(2 + 5 * x^3) / (sqrt(1 + x^3) * (1 + x^2 + x^5))', {'x': 1.2}),
        ('(-1 + 2 * x^6) / (sqrt(1 + x^6) * (1 - x^2 + x^6))', {'x': 0.8}),
        ('(1 + 2 * x^6) / (sqrt(-1 + x^6) * (-1 + x^2 + x^6))', {'x': 1.3}),
        (
          '(-2 * b + 3 * a * x^5) / (sqrt(b + a * x^5) * (b + x^2 + a * x^5))',
          {'x': 0.9, 'a': 1.4, 'b': 2.1},
        ),
        ('(-1 + x^2) / (sqrt(1 + x^2 + x^4) * (1 + x^2))', {'x': 0.7}),
        (
          '(-1 - 2 * x + 2 * x^2) / (sqrt(x + x^4) * (1 + 2 * x^2))',
          {'x': 1.1},
        ),
        ('(-2 - 2 * x + x^2) / (sqrt(-1 + x^3) * (2 + x^2))', {'x': 1.4}),
        ('(-2 - 2 * x + x^2) / (sqrt(-1 + x^3) * (2 * x + x^2))', {'x': 1.4}),
        (
          'x^2 * sqrt(1 + x^3) * (-2 + x^3) / (4 + 12 * x^3 + 13 * x^6 + 4 * x^9)',
          {'x': 0.9},
        ),
      ]) {
        final integrand = Expr.parse(source);
        final antideriv = integrand.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        final cEnv = {
          for (final MapEntry(:key, :value) in env.entries) key: Complex(value),
        };
        check(
          (antideriv.derivative('x').evaluateComplex(context: cEnv) -
                  integrand.evaluateComplex(context: cEnv))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }
    });
  });

  group('Euler rationalization for nested square roots', () {
    test('integrates nested quadratic radicals via Euler substitution', () {
      for (final (source, env) in const [
        ('sqrt(1 + sqrt(1 + x^2)) / sqrt(1 + x^2)', {'x': 0.8}),
        ('sqrt(1 + sqrt(1 + x^2)) / (1 + x^2)', {'x': 0.8}),
        (
          'sqrt(b + sqrt(b^2 + a * x^2)) / sqrt(b^2 + a * x^2)',
          {'x': 0.7, 'a': 1.5, 'b': 1.2},
        ),
        ('1 / (1 + sqrt(x + sqrt(1 + x^2)))', {'x': 0.6}),
      ]) {
        final integrand = Expr.parse(source);
        final antideriv = integrand.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        check(
          (antideriv.derivative('x').evaluate(context: env) -
                  integrand.evaluate(context: env))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }
    });

    test('preserves branch sign for negative constant in Euler radical', () {
      final integrand = Expr.parse(
        'sqrt(2*x^2 - 99/100 + (1/5)*x + (2*x + 1/5)*sqrt(-1 + x^2))',
      );
      final antideriv = integrand.integrate('x');
      final deriv = antideriv.derivative('x');
      for (final xVal in const [2.0, -2.0]) {
        check(
          (deriv.evaluate(context: {'x': xVal}) -
                  integrand.evaluate(context: {'x': xVal}))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }
    });

    test('preserves branch sign when Euler denominator changes sign on the real axis', () {
      final integrand = Expr.parse('sqrt((1 + sqrt(1 + x^2)) / (x - 10))');
      final antideriv = integrand.integrate('x');
      check(antideriv.anyNode((n) => n is Integral)).isFalse;
      final deriv = antideriv.derivative('x');
      for (final xVal in const [-5.0, 0.5, 5.0, 15.0]) {
        final ctx = {'x': Complex(xVal)};
        final expected = integrand.evaluateComplex(context: ctx);
        final actual = deriv.evaluateComplex(context: ctx);
        check((actual - expected).abs()).isCloseTo(0.0, 1e-6);
      }
    });

    test('handles nested additive Euler radical with sign-changing denominator safely', () {
      final integrand = Expr.parse(
        '1 / (1 + sqrt((1 + sqrt(1 + x^2)) / (x - 10)))',
      );
      final antideriv = integrand.integrate('x');
      if (!antideriv.anyNode((n) => n is Integral)) {
        final deriv = antideriv.derivative('x');
        for (final xVal in const [0.5, 15.0]) {
          final ctx = {'x': Complex(xVal)};
          check(
            (deriv.evaluateComplex(context: ctx) -
                    integrand.evaluateComplex(context: ctx))
                .abs(),
          ).isCloseTo(0.0, 1e-6);
        }
      } else {
        check(antideriv).isA<Integral>();
      }
    });
  });
}
