import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/trigonometric.dart';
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

  group('Trigonometric powers, quotients, and Weierstrass substitution', () {
    test('integrates tan, cot, csch, and sech powers', () {
      verifyAntiderivative(
        Expr.parse('tan(x)^4'),
        points: const [0.2, 0.5, 0.9],
      );
      verifyAntiderivative(
        Expr.parse('cot(x)^2'),
        points: const [0.3, 0.7, 1.1],
      );
      verifyAntiderivative(
        Expr.parse('cot(x)^4'),
        points: const [0.3, 0.7, 1.1],
      );
      verifyAntiderivative(
        Expr.parse('csch(x)'),
        points: const [0.4, 0.9, 1.5],
      );
      verifyAntiderivative(
        Expr.parse('cosh(x)^(-5)'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('sin(x)^3 * cos(x)^2'),
        points: const [0.2, 0.6, 1.0],
      );
    });

    test(
      'integrates linear trig denominators via Weierstrass substitution',
      () {
        verifyAntiderivative(
          Expr.parse('1 / (sin(x) + cos(x))'),
          points: const [0.2, 0.6, 1.0],
        );
        verifyAntiderivative(
          Expr.parse('1 / (4 * sin(x) + 3 * cos(x) + 3)'),
          points: const [0.2, 0.6, 1.0],
        );
        verifyAntiderivative(
          Expr.parse('3 / (5 - 4 * cos(x))'),
          points: const [0.2, 0.6, 1.0],
        );

        final paramTrig = Expr.parse('1 / (a + b * cos(x))');
        final paramTrigInt = paramTrig.integrate('x');
        check(paramTrigInt).isNotA<Integral>();
        final paramTrigDiff = paramTrigInt.derivative('x');
        for (final pt in const [0.2, 0.6, 1.0]) {
          final env = {'a': 3.0, 'b': 1.5, 'x': pt};
          check(paramTrigDiff.evaluate(context: env))
              .isCloseTo(paramTrig.evaluate(context: env), 1e-8);
        }
      },
    );

    test('integrates multi-factor trigonometric products', () {
      verifyAntiderivative(
        Expr.parse('sin(x) * sin(2 * x) * sin(3 * x)'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('cos(x) * cos(3 * x) * cos(5 * x)'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('sin(4 * x) / sin(x)'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('sin(23 * x) / sin(x)'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('cos(x) / (1 - cos(2 * x))'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('tanh(x) / exp(x)'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('sin(x)^2 / cos(x)^2'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('sin(x)^2 * cos(x)^3'),
        points: const [0.2, 0.6, 1.0],
      );
      verifyAntiderivative(
        Expr.parse('1 / (sin(x)^2 * cos(x)^2)'),
        points: const [0.2, 0.6, 1.0],
      );
    });

    test('integrates polynomials times higher trig powers', () {
      for (final expr in const [
        'x * sin(x)^3',
        'x * cos(x)^3',
        'x * sin(x)^4',
        'x * cos(x)^4',
        'x * sin(x)^5',
        'x * cos(x)^5',
        'x * sin(x)^6',
        'x * cos(x)^6',
      ]) {
        verifyAntiderivative(Expr.parse(expr), points: const [0.3, 0.8]);
      }
    });

    test('integrates powered trig binomials times trig powers', () {
      verifyAntiderivative(
        Expr.parse('1 / cos(1 + 3 * x)^7'),
        points: const [0.1, 0.3],
      );
      verifyAntiderivative(
        Expr.parse('sin(1 + 3 * x)^2 / cos(1 + 3 * x)^7'),
        points: const [0.1, 0.3],
      );
      verifyAntiderivative(
        Expr.parse('(2 + 2 * sin(1 + 3 * x))^2 * cos(1 + 3 * x)^6'),
        points: const [0.1, 0.4],
      );
      verifyAntiderivative(
        Expr.parse('(2 + 2 * sin(1 + 3 * x))^2 / cos(1 + 3 * x)^7'),
        points: const [0.1, 0.3],
      );
      check(
        Expr.parse('(a + a * sin(c + d * x))^2 * cos(c + d * x)^6')
            .integrate('x'),
      ).isNotA<Integral>();
      check(
        Expr.parse('(a + a * sin(c + d * x))^2 / cos(c + d * x)^7')
            .integrate('x'),
      ).isNotA<Integral>();
    });

    test('integrates sec/tan products, sum-to-product quotients, and trig(k * atan)', () {
      verifyAntiderivative(
        Expr.parse('tan(x)^3 / cos(x)^5'),
        points: const [0.2, 0.5, 0.9],
      );
      verifyAntiderivative(
        Expr.parse('exp(sin(x)) / (tan(x) / sin(x))'),
        points: const [0.3, 0.7, 1.1],
      );
      verifyAntiderivative(
        Expr.parse('(sin(20 * x) + sin(19 * x)) / (cos(20 * x) + cos(19 * x))'),
        points: const [0.02, 0.04],
      );
      verifyAntiderivative(
        Expr.parse('(sin(5 * x) - sin(3 * x)) / (cos(5 * x) - cos(3 * x))'),
        points: const [0.1, 0.2],
      );
      verifyAntiderivative(
        Expr.parse('sin(4 * atan(x))'),
        points: const [0.2, 0.6, 1.2],
      );
      verifyAntiderivative(
        Expr.parse('cos(3 * atan(x))'),
        points: const [0.2, 0.6, 1.2],
      );
    });

    test('strips Abs inside ln for complex-valued integrands and simplifies ln(|e^x|)', () {
      final tanComplex = Expr.parse('i * a * tan(c + d * x) + a')
          .integrate('x');
      check(tanComplex).isNotA<Integral>();
      check(tanComplex.anyNode((n) => n is Call && n.id == FunctionId.abs))
          .equals(false);

      final sinhComplex = Expr.parse('sinh(x)^4 / (sinh(x) + i)')
          .integrate('x');
      check(sinhComplex).isNotA<Integral>();
      check(sinhComplex.anyNode((n) => n is Call && n.id == FunctionId.abs))
          .equals(false);

      const realAssumptions = Assumptions(domains: {'x': VariableDomain.real});
      check(
        Fn.ln(Fn.abs(Pow.of(Constant.e, const Variable('x'))))
            .simplify(assumptions: realAssumptions),
      ).equals(const Variable('x'));
    });

    test('integrates rational trig powers via trig polynomial division', () {
      check(
        Expr.parse('cos(c + d * x)^5 / (a + b * cos(c + d * x))')
            .integrate('x'),
      ).isNotA<Integral>();
      check(
        Expr.parse(
          '(A + C / cos(c + d * x)^2) / (cos(c + d * x)^2 * (a + b / cos(c + d * x)))',
        ).integrate('x'),
      ).isNotA<Integral>();

      verifyAntiderivative(
        Expr.parse('cos(1 + 2 * x)^5 / (3 + cos(1 + 2 * x))'),
        points: const [0.1, 0.4, 0.8],
      );
      verifyAntiderivative(
        Expr.parse('sin(x)^3 / (2 + sin(x))'),
        points: const [0.2, 0.6, 1.0],
      );
    });

    test(
      'integrates symbolic-exponent trig and hyperbolic odd-power products',
      () {
        check(
          Expr.parse('sinh(a + b * x)^n * cosh(a + b * x)^3').integrate('x'),
        ).isNotA<Integral>();
        check(
          Expr.parse('cosh(a + b * x)^n * sinh(a + b * x)^5').integrate('x'),
        ).isNotA<Integral>();
        check(Expr.parse('sin(a + b * x)^n * cos(a + b * x)^3').integrate('x'))
            .isNotA<Integral>();
        check(Expr.parse('cos(a + b * x)^n * sin(a + b * x)^3').integrate('x'))
            .isNotA<Integral>();

        verifyAntiderivative(
          Expr.parse('sinh(1 + 2 * x)^(3/2) * cosh(1 + 2 * x)^3'),
          points: const [0.2, 0.5, 0.8],
        );
        verifyAntiderivative(
          Expr.parse('cosh(1 + 2 * x)^(-1) * sinh(1 + 2 * x)^3'),
          points: const [0.2, 0.5, 0.8],
        );
        verifyAntiderivative(
          Expr.parse('sin(1 + 2 * x)^(1/3) * cos(1 + 2 * x)^3'),
          points: const [0.1, 0.3, 0.5],
        );

        for (final source in [
          'cosh(x)^2',
          'cosh(x)^3',
          'cosh(x)^4',
          'sinh(x)^2',
        ]) {
          verifyAntiderivative(
            Expr.parse(source),
            points: const [0.2, 0.7, 1.3],
          );
        }
      },
    );

    test('integrates tangent radicals, odd cofactors, and high-degree trig binomials', () {
      for (final (source, env) in const [
        (
          '(a + a * sin(c + d * x))^8 * cos(c + d * x)^5',
          {'x': 0.35, 'a': 1.3, 'c': 0.2, 'd': 0.7},
        ),
        (
          '(a + a * sin(c + d * x))^8 * cos(c + d * x)^2',
          {'x': 0.35, 'a': 1.3, 'c': 0.2, 'd': 0.7},
        ),
        (
          '1 / (sin(a + b * x)^2 * cos(a + b * x)^5)',
          {'x': 0.4, 'a': 0.3, 'b': 0.8},
        ),
        (
          '1 / (sin(a + b * x)^3 * cos(a + b * x)^4)',
          {'x': 0.4, 'a': 0.3, 'b': 0.8},
        ),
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

      for (final source in const [
        'cos(c + d * x)^3 / (sin(c + d * x)^3 * (a + i * a * tan(c + d * x))^2)',
        '(A + B * tan(c + d * x)) * cos(c + d * x) / (sin(c + d * x) * (a + i * a * tan(c + d * x))^3)',
        'sqrt(a + i * a * tan(c + d * x)) * tan(c + d * x)',
      ]) {
        final integrand = Expr.parse(source);
        final antideriv = integrand.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        final cEnv = {
          'x': const Complex(0.35, 0.2),
          'a': const Complex(1.4, 0.25),
          'c': const Complex(0.2, 0.1),
          'd': const Complex(0.7, 0.15),
          'A': const Complex(1.1, 0.1),
          'B': const Complex(0.8, 0.2),
        };
        check(
          (antideriv.derivative('x').evaluateComplex(context: cEnv) -
                  integrand.evaluateComplex(context: cEnv))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }
    });

    test('integrates hyperbolic power quotients, tanh forms, and polynomial over sinh', () {
      for (final (source, env) in const [
        (
          '1 / (sinh(a + b * x)^2 * cosh(a + b * x)^5)',
          {'x': 0.4, 'a': 0.3, 'b': 0.8},
        ),
        (
          '1 / (sinh(a + b * x)^3 * cosh(a + b * x)^4)',
          {'x': 0.4, 'a': 0.3, 'b': 0.8},
        ),
        (
          '1 / (sinh(a + b * x)^3 * cosh(a + b * x)^5)',
          {'x': 0.4, 'a': 0.3, 'b': 0.8},
        ),
        (
          'sinh(c + d * x)^4 / (a + b * sinh(c + d * x)^2)^2',
          {'x': 0.35, 'a': 2.1, 'b': 0.7, 'c': 0.2, 'd': 0.6},
        ),
        (
          '1 / (sinh(c + d * x)^5 * (a + b * sinh(c + d * x)^2))',
          {'x': 0.45, 'a': 2.1, 'b': 0.7, 'c': 0.2, 'd': 0.6},
        ),
        (
          '(c + d * x)^2 / sinh(a + b * x)',
          {'x': -0.8, 'a': -0.3, 'b': 0.7, 'c': 0.5, 'd': 0.9},
        ),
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

      // Even/odd numerator-denominator reduction, sum-to-product, and Chebyshev shift
      for (final (source, pt) in const [
        ('sin(x)^2 / cos(x)^3', 0.4),
        ('cos(x)^2 / sin(x)^3', 0.7),
        ('(sin(3*x) + sin(x)) / cos(x)', 0.4),
        ('(cos(3*x) + cos(x)) / cos(2*x)', 0.3),
        ('(cos(x) - cos(3*x)) / sin(x)', 0.5),
        ('cos(x) / sin(x - 1)^2', 0.3),
        ('cos(x) / cos(x - 1)^2', 0.3),
        ('sin(x) / cos(x - 1)^2', 0.3),
      ]) {
        final expr = Expr.parse(source);
        final anti = expr.integrate('x');
        check(anti.anyNode((n) => n is Integral)).isFalse;
        check(
          (anti.derivative('x').evaluate(context: {'x': pt}) -
                  expr.evaluate(context: {'x': pt}))
              .abs(),
        ).isCloseTo(0.0, 1e-8);
      }
    });

    test(
      'integrates trig sum-to-product, shift-angle, and hyperbolic products',
      () {
        for (final (source, pt) in const [
          ('sin(x^2 + 1) + sin(x^2 - 1)', 0.5),
          ('(cos(x) - sin(x)) / (1 + sin(2 * x))', 0.3),
          ('2 * sin(x^2 + 1) - 2 * sin(x^2 - 1)', 0.5),
          ('2 * cos(x^2 + 1) - 2 * cos(x^2 - 1)', 0.5),
          ('2 * sin(x^2 + 1) + 2 * sin(x^2 - 1)', 0.5),
          ('2 * cos(x^2 + 1) + 2 * cos(x^2 - 1)', 0.5),
          ('(cos(x) + sin(x)) / (1 + sin(2 * x))', 0.3),
          ('cos(5 * x / 2) * sqrt(sin(x))', 0.4),
          ('cos(5 * x / 2) * sqrt(cos(x))', 0.4),
          ('sin(5 * x / 2) * sqrt(cos(x))', 0.4),
          ('x * sin(x)^2 * cos(2 * x)', 0.4),
          ('x * sin(2 * x) * cos(3 * x)', 0.4),
          ('x * exp(x) * sin(2 * x) * cos(3 * x)', 0.4),
          ('x * sinh(x)^3', 0.4),
          ('x * cosh(x)^2', 0.4),
          ('x * cosh(x)^3', 0.4),
          ('x * cosh(x)^4', 0.4),
          ('sinh(x)^2 * cosh(x)^3', 0.4),
          ('sinh(x) * cosh(x)^2', 0.4),
          ('cosh(x) * sinh(x)^2', 0.4),
          ('1 / (1 + sinh(x)^2)', 0.4),
          ('1 / (1 + cosh(x)^2)', 0.4),
          ('(sinh(x) * cosh(x)) / (1 + cosh(x)^2)', 0.4),
          ('cosh(x) / (sinh(x) * (1 + sinh(x)^2))', 0.4),
          ('exp(x + 1) / (exp(x) + sinh(x))', 0.4),
          ('1 / (tan(x) + sin(x))', 0.3),
          ('(sin(x) + cos(x))^2 * sin(x) * cos(x)', 0.4),
        ]) {
          final expr = Expr.parse(source);
          final anti = expr.integrate('x');
          check(anti.anyNode((n) => n is Integral)).isFalse;
          check(
            (anti.derivative('x').evaluate(context: {'x': pt}) -
                    expr.evaluate(context: {'x': pt}))
                .abs(),
          ).isCloseTo(0.0, 1e-8);
        }

        final sumSym = Expr.parse('2 * a * sin(x^2 + 1) - 2 * a * sin(x^2 - 1)')
            .integrate('x');
        check(sumSym.anyNode((n) => n is Integral)).isFalse;

        final symDirichlet = Expr.parse(
          'sin(a + b * x)^(-1.0) * cos(a + b * x)^3',
        ).integrate('x');
        check(symDirichlet.anyNode((n) => n is Integral)).isFalse;
        final dEnv = {'x': 0.4, 'a': 0.3, 'b': 0.8};
        check(
          (symDirichlet.derivative('x').evaluate(context: dEnv) -
                  Expr.parse('sin(a + b * x)^(-1.0) * cos(a + b * x)^3')
                      .evaluate(context: dEnv))
              .abs(),
        ).isCloseTo(0.0, 1e-8);

        const x = Variable('x');
        final tp1 = tryTrigPowerProduct(
          Fn.sin(x),
          Pow.of(Fn.cos(x), IntegerNumber.two),
          'x',
        );
        check(tp1).isNotNull();
        final tp2 = tryTrigPowerProduct(
          Fn.cos(x),
          Pow.of(Fn.sin(x), IntegerNumber.two),
          'x',
        );
        check(tp2).isNotNull();
        final tp3 = tryTrigPowerProduct(
          Pow.of(Fn.sin(x), IntegerNumber.of(4)),
          Pow.of(Fn.cos(x), IntegerNumber.of(9)),
          'x',
        );
        check(tp3).isNotNull();
        final tp4 = tryTrigPowerProduct(
          Pow.of(Fn.cos(x), IntegerNumber.of(4)),
          Pow.of(Fn.sin(x), IntegerNumber.of(9)),
          'x',
        );
        check(tp4).isNotNull();
        final hp1 = tryHypPowerProduct(
          Fn.sinh(x),
          Pow.of(Fn.cosh(x), IntegerNumber.two),
          'x',
          assumptions: Assumptions.none,
        );
        check(hp1).isNotNull();
        final hp2 = tryHypPowerProduct(
          Fn.cosh(x),
          Pow.of(Fn.sinh(x), IntegerNumber.two),
          'x',
          assumptions: Assumptions.none,
        );
        check(hp2).isNotNull();
        final polySinCos = tryPolyTrigPowerReduction([
          x,
          Fn.sin(IntegerNumber.two * x),
          Fn.cos(IntegerNumber.of(3) * x),
        ], 'x');
        check(polySinCos).isNotNull();

        check(
          Expr.parse('sin(x^3) + cos(x^5)')
              .integrate('x')
              .anyNode((n) => n is Integral),
        ).isTrue;
      },
    );
  });
}
