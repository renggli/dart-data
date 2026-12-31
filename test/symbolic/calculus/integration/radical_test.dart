import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/radical.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import 'test_utils.dart';

void main() {
  group('Parametric and completed-square quadratic radicals', () {
    void verifyParametric(
      String source, {
      Map<String, double> params = const {'a': 2.3, 'b': 1.7, 'c': 3.1},
      List<double> points = const [0.3, 0.7, 1.1],
    }) => verifyAntiderivative(
      Expr.parse(source),
      params: params,
      points: points,
    );

    test('integrates parametric quadratic denominators and radicals', () {
      verifyParametric('1 / (a^2 + x^2)');
      verifyParametric('1 / (a + b * x^2)');
      verifyParametric('1 / (a * x^2 + b * x + c)');
      verifyParametric('1 / sqrt(a^2 - x^2)');
      verifyParametric('(a^2 - x^2)^(5/2)');
    });

    test(
      'integrates completed-square and higher-half-power quadratic radicals',
      () {
        verifyAntiderivative(
          Expr.parse('1 / sqrt(-x^2 - 2 * x + 1)'),
          points: const [-0.5, 0.0, 0.2],
        );
        verifyAntiderivative(
          Expr.parse('(x^2 + 1)^(-3/2)'),
          points: const [0.2, 0.7, 1.5],
        );
        verifyAntiderivative(
          Expr.parse('(4 * x^2 - 25)^(-3/2)'),
          points: const [3.0, 4.0, 5.0],
        );
        verifyAntiderivative(
          Expr.parse('(2 * x + 3) / sqrt(x^2 + 4 * x + 5)'),
          points: const [0.2, 0.7, 1.5],
        );
      },
    );
  });

  group('Affine radical and binomial substitutions', () {
    test('integrates affine radical products and quotients', () {
      verifyAntiderivative(
        Expr.parse('x * sqrt(3 * x + 1)'),
        points: const [0.3, 1.0, 2.0],
      );
      verifyAntiderivative(
        Expr.parse('x^2 * sqrt(x + 1)'),
        points: const [0.3, 1.0, 2.0],
      );
      verifyAntiderivative(
        Expr.parse('x / sqrt(2 - 3 * x)'),
        points: const [-1.0, -0.5, 0.2],
      );
      verifyAntiderivative(
        Expr.parse('x * (x - 1)^(1/3)'),
        points: const [1.5, 2.0, 3.0],
      );
      verifyAntiderivative(
        Expr.parse('(3 * x - 5)^2 / (2 * x - 1)^(7/2)'),
        points: const [1.0, 1.5, 2.5],
      );
    });

    test(
      'integrates Chebyshev binomials and transcendental affine radicals',
      () {
        verifyAntiderivative(
          Expr.parse('x^5 / sqrt(x^2 + 5)'),
          points: const [0.4, 1.0, 2.0],
        );
        verifyAntiderivative(
          Expr.parse('exp(sqrt(x))'),
          points: const [0.4, 1.0, 2.0],
        );
        verifyAntiderivative(
          Expr.parse('sin((x - 1)^(1/4))'),
          points: const [1.5, 2.0, 3.0],
        );
        verifyAntiderivative(
          Expr.parse('1 / (x * sqrt(x^4 - 1))'),
          points: const [1.2, 1.6, 2.2],
        );
        verifyAntiderivative(
          Expr.parse('sqrt(tan(x))'),
          points: const [0.2, 0.6, 1.0],
        );
        verifyAntiderivative(
          Expr.parse('sqrt(1 + 1 / x)'),
          points: const [0.5, 1.0, 2.0],
        );
        verifyAntiderivative(
          Expr.parse('1 / (5 + 4 * sqrt(x) + x)'),
          points: const [0.5, 1.0, 2.0],
        );
        verifyAntiderivative(
          Expr.parse('x / (sqrt(x - 1) + sqrt(x + 1))'),
          points: const [1.5, 2.0, 3.0],
        );
        verifyAntiderivative(
          Expr.parse('sqrt(1 + sin(x))'),
          points: const [0.2, 0.6, 1.0],
        );
        verifyAntiderivative(
          Expr.parse('x^(13/2) * sqrt(1 + x^(5/2))'),
          points: const [0.5, 0.8, 1.2],
        );
      },
    );

    test(
      'factors monomials and perfect squares out of fractional-power radicands',
      () {
        check(Expr.parse('sqrt(x) * sqrt(a * x + b * x^3)').integrate('x'))
            .isNotA<Integral>();
        check(Expr.parse('(a * x^3 + b * x^6)^(5/3)').integrate('x'))
            .isNotA<Integral>();
        check(
          Expr.parse('(a^2 + 2 * a * b * x^2 + b^2 * x^4)^(3/4)')
              .integrate('x'),
        ).isNotA<Integral>();

        verifyAntiderivative(
          Expr.parse('sqrt(x) * sqrt(2 * x + 3 * x^3)'),
          points: const [0.5, 1.0, 1.5],
        );
        verifyAntiderivative(
          Expr.parse('(2 * x^3 + 3 * x^6)^(5/3)'),
          points: const [0.5, 0.8, 1.1],
        );
        verifyAntiderivative(
          Expr.parse('(4 + 12 * x^2 + 9 * x^4)^(3/4)'),
          points: const [0.3, 0.7, 1.2],
        );
      },
    );

    test(
      'integrates sqrt(A*x^2 + B*x) / x^k and P(x) / (x^k * sqrt(Q(x)))',
      () {
        verifyAntiderivative(
          Expr.parse('sqrt(x^2 + x) / x'),
          points: const [0.5, 1.0, 2.0],
        );
        verifyAntiderivative(
          Expr.parse('sqrt(x^2 + 1) / x'),
          points: const [0.5, 1.0, 2.0],
        );
        verifyAntiderivative(
          Expr.parse('(2 + 3 * x)^2 / (x^5 * sqrt(4 - 9 * x^2))'),
          points: const [0.2, 0.35, 0.5],
        );
        check(
          Expr.parse('(d + e * x)^2 / (x^5 * sqrt(d^2 - e^2 * x^2))')
              .integrate('x'),
        ).isNotA<Integral>();
      },
    );

    test(
      'integrates half-integer powers of (a +/- a*sin(u)) and (a +/- a*cos(u))',
      () {
        verifyAntiderivative(
          Expr.parse('(2 + 2 * sin(1 + 3 * x))^(3/2)'),
          points: const [0.1, 0.4, 0.7],
        );
        verifyAntiderivative(
          Expr.parse('(2 + 2 * sin(1 + 3 * x))^(-3/2)'),
          points: const [0.1, 0.4, 0.7],
        );
        verifyAntiderivative(
          Expr.parse('(2 - 2 * cos(1 + 3 * x))^(5/2)'),
          points: const [0.2, 0.5, 0.8],
        );
        for (final expr in const [
          '(a + a * sin(c + d * x))^(3/2)',
          '(a + a * sin(c + d * x))^(-3/2)',
          '(a - a * cos(c + d * x))^(5/2)',
        ]) {
          check(Expr.parse(expr).integrate('x')).isNotA<Integral>();
        }
      },
    );

    test('integrates higher-degree polynomial-weighted quadratic radicals', () {
      check(Expr.parse('x^2 * sqrt(a + b * x^2)').integrate('x'))
          .isNotA<Integral>();
      verifyAntiderivative(
        Expr.parse('x^2 * sqrt(3 + 2 * x^2)'),
        points: const [0.3, 0.7, 1.2],
      );
      verifyAntiderivative(
        Expr.parse('x^3 * (1 - x^2)^(3/2)'),
        points: const [0.2, 0.5, 0.8],
      );
      verifyAntiderivative(
        Expr.parse('x^2 / (1 + x^2)^(3/2)'),
        points: const [0.3, 0.8, 1.5],
      );
    });

    test('rewrites products of linear square roots and trig radicals', () {
      verifyAntiderivative(
        Expr.parse('sqrt(x - 1) * sqrt(2 - x)'),
        points: const [1.2, 1.5, 1.8],
      );
      verifyAntiderivative(
        Expr.parse('sqrt(1 / sin(x) - sin(x))'),
        points: const [0.2, 0.6, 1.0, 2.0, 2.5],
      );
      verifyAntiderivative(
        Expr.parse('sin(x) * sqrt(1 + tan(x)^2)'),
        points: const [0.2, 0.6, 1.0, 2.0, 2.5],
      );
    });

    test('integrates scaled tangent half-integer powers', () {
      check(Expr.parse('(b * tan(c + d * x))^(5/2)').integrate('x'))
          .isNotA<Integral>();
      check(Expr.parse('(b * tan(c + d * x))^(-5/2)').integrate('x'))
          .isNotA<Integral>();

      verifyAntiderivative(
        Expr.parse('(3 * tan(1 + 2 * x))^(5/2)'),
        points: const [0.1, 0.2, 0.25],
      );
      verifyAntiderivative(
        Expr.parse('(3 * tan(1 + 2 * x))^(-5/2)'),
        points: const [0.1, 0.2, 0.25],
      );
    });

    test('extracts locally-constant scale from (a * f(x)^2)^(k/2)', () {
      verifyAntiderivative(
        Expr.parse('(a * sin(x)^2)^(3/2)'),
        points: const [0.3, 0.8, 4.0],
        params: const {'a': 2.5},
      );
      verifyAntiderivative(
        Expr.parse('(a * sin(x)^2)^(-3/2)'),
        points: const [0.3, 0.8, 4.0],
        params: const {'a': 2.5},
      );

      verifyAntiderivative(
        Expr.parse('(4 * sin(x)^2)^(3/2)'),
        points: const [0.3, 0.8, 2.0, 4.0],
      );
      verifyAntiderivative(
        Expr.parse('(4 * sin(x)^2)^(-3/2)'),
        points: const [0.3, 0.8, 2.0, 4.0],
      );
      verifyAntiderivative(
        Expr.parse('(4 / cos(x)^2)^(3/2)'),
        points: const [0.3, 0.8, 2.0, 4.0],
      );
      verifyAntiderivative(
        Expr.parse('(1 / sin(x)^2)^(3/2)'),
        points: const [0.3, 0.8, 2.0, 4.0],
      );
      verifyAntiderivative(
        Expr.parse('(sinh(x)^2)^(3/2)'),
        points: const [-0.8, 0.3, 0.8],
      );
      verifyAntiderivative(
        Expr.parse('(sinh(x)^2)^(-3/2)'),
        points: const [-0.8, 0.3, 0.8],
      );
      verifyAntiderivative(
        Expr.parse('(cosh(x)^2)^(3/2)'),
        points: const [-0.8, 0.3, 0.8],
      );
      verifyAntiderivative(
        Expr.parse('(cosh(x)^2)^(-3/2)'),
        points: const [-0.8, 0.3, 0.8],
      );

      // Definite integral stays exact on sign-constant intervals and preserves
      // symmetry across sign changes.
      final defPos = Expr.parse('(sin(x)^2)^(3/2)')
          .integrate('x', from: Expr.parse('1/5'), to: Expr.parse('1'));
      final defNeg = Expr.parse('(sin(x)^2)^(3/2)')
          .integrate('x', from: Expr.parse('-1'), to: Expr.parse('-1/5'));
      check(defPos.anyNode((n) => n is Integral)).isFalse;
      check(defNeg.anyNode((n) => n is Integral)).isFalse;
      check(defPos.evaluate()).isCloseTo(defNeg.evaluate(), 1e-12);

      final defCosh = Expr.parse('(cosh(x)^2)^(3/2)')
          .integrate('x', from: Expr.parse('-1'), to: Expr.parse('1'));
      check(defCosh.anyNode((n) => n is Integral)).isFalse;
      check(defCosh.evaluate()).isCloseTo(
        Expr.parse('4/3 * sinh(1) + 2/3 * sinh(1) * cosh(1)^2').evaluate(),
        1e-12,
      );
    });

    test('pulls branch-exact monomial powers (c * x^r)^p cleanly', () {
      verifyAntiderivative(
        Expr.parse('(2 * x^3)^(1/2) * (1 + x)^2'),
        points: const [0.3, 0.8, 1.5],
      );
      verifyAntiderivative(
        Expr.parse('(3 * x^2)^(1/3) / (1 + x)'),
        points: const [0.4, 1.1, 2.0],
      );
      check(Expr.parse('(c * x^2)^p * (a + b * x)').integrate('x'))
          .isNotA<Integral>();
    });

    test(
      'integrates fractional variable powers via rational-power substitution',
      () {
        verifyAntiderivative(
          Expr.parse('x^(13/2) * sqrt(1 + x^(5/2))'),
          points: const [0.2, 0.6, 1.2],
        );
        verifyAntiderivative(
          Expr.parse('1 / ((1 + sqrt(x)) * sqrt(x - x^2))'),
          points: const [0.1, 0.4, 0.8],
        );
        verifyAntiderivative(
          Expr.parse('1 / (x^(41/25) + x^(9/25))'),
          points: const [0.2, 0.7, 1.5],
        );
        verifyAntiderivative(
          Expr.parse('1 / sqrt(x^(3/2) - x^2)'),
          points: const [0.1, 0.4, 0.8],
        );
      },
    );

    test('integrates degree-9 polynomials over quadratic radicals', () {
      verifyAntiderivative(
        Expr.parse('((x^3 - 3 * x)^3 - 3 * x^3 + 9 * x) / sqrt(x^2 - 4)'),
        points: const [2.5, 3.0, 4.0],
      );
    });

    test(
      'omits Abs inside Ln for negative-discriminant quadratic radicals',
      () {
        final res = Expr.parse('1 / sqrt(x^2 - 1)').integrate('x');
        check(res.anyNode((n) => n is Call && n.id == FunctionId.abs)).isFalse;
        verifyAntiderivative(
          Expr.parse('1 / sqrt(x^2 - 1)'),
          points: const [1.5, 2.0, 3.0],
        );
        verifyAntiderivative(
          Expr.parse('1 / sqrt(2 * x^2 - 5 * x + 2)'),
          points: const [2.5, 3.0, 4.0],
        );
      },
    );

    test('preserves signs and branch cuts across radical & complex cases', () {
      final prodRad = Expr.parse('sqrt(a + b * x) * sqrt(c + d * x)')
          .integrate('x');
      final diffProd =
          (prodRad.derivative('x') -
                  Expr.parse('sqrt(a + b * x) * sqrt(c + d * x)'))
              .simplify();
      check(
        diffProd.evaluate(
          context: {'a': 1.37, 'b': 1.78, 'c': 2.19, 'd': 2.60, 'x': 0.5},
        ),
      ).isCloseTo(0.0, 1e-9);

      final linDenom = Expr.parse(
        '(A + B * x) / ((d + e * x) * sqrt(b * x + c * x^2))',
      ).integrate('x');
      final diffLin =
          (linDenom.derivative('x') -
                  Expr.parse(
                    '(A + B * x) / ((d + e * x) * sqrt(b * x + c * x^2))',
                  ))
              .simplify();
      check(
        diffLin.evaluate(
          context: {
            'A': 1.1,
            'B': 1.5,
            'b': 1.3,
            'c': 1.7,
            'd': 2.1,
            'e': 2.5,
            'x': 0.7,
          },
        ),
      ).isCloseTo(0.0, 1e-9);

      verifyAntiderivative(
        Expr.parse('1 / (sqrt(4 * x^2) * (2 + 3 * x))'),
        points: const [0.3, 0.8, 1.5],
      );

      verifyAntiderivative(
        Expr.parse('sqrt(-2 * sin(1 + 2 * x)^2 + 2) * tan(1 + 2 * x)^3'),
        points: const [0.3, 0.7, 1.2, 2.0],
      );

      final oppRad = Expr.parse('1 / (sqrt(-3 * x - 2) * sqrt(3 * x + 2))')
          .integrate('x');
      check(oppRad).isNotA<Integral>();
      final diffOpp =
          (oppRad.derivative('x') -
                  Expr.parse('1 / (sqrt(-3 * x - 2) * sqrt(3 * x + 2))'))
              .simplify();
      check(
        diffOpp
            .evaluateComplex(context: {'x': const Complex(0.37, 0.29)})
            .abs(),
      ).isCloseTo(0.0, 1e-9);

      final complexTrig = Expr.parse(
        '(i * a * tan(c + d * x) + a) * cot(c + d * x)^2',
      ).integrate('x');
      check(complexTrig.anyNode((n) => n is Call && n.id == FunctionId.abs))
          .isFalse;

      final nestedLn = Expr.parse('1 / (x * ln(-x))').integrate('x');
      check(nestedLn.anyNode((n) => n is Call && n.id == FunctionId.abs))
          .isFalse;
    });

    test(
      'integrates Chebyshev case 3 negative-power binomial differentials',
      () {
        verifyAntiderivative(
          Expr.parse('1 / (x^2 * sqrt(1 + x^2))'),
          points: const [0.4, 0.9, 1.7],
        );
        verifyAntiderivative(
          Expr.parse('1 / (x^4 * sqrt(1 + x^2))'),
          points: const [0.4, 0.9, 1.7],
        );
        verifyAntiderivative(
          Expr.parse('x^(-3) * (1 + x^2)^(-1/2)'),
          points: const [0.5, 1.1, 1.8],
        );
      },
    );

    test('integrates extended Chebyshev negative powers, equal-slope linear roots, and non-Sign complex branches', () {
      // Chebyshev case 1 with k = -7 (< -6 bound) and positive scalar env
      final chebExt = Expr.parse('(2 + 3 * x^2)^(9/2) / x^15').integrate('x');
      check(chebExt.anyNode((n) => n is Integral)).isFalse;
      check(chebExt.anyNode((n) => n is Call && n.id == FunctionId.sign))
          .isFalse;
      final integrand = Expr.parse('(2 + 3 * x^2)^(9/2) / x^15');
      for (final px in const [0.4, 0.9, 1.5]) {
        final env = {'x': px};
        final expected = integrand.evaluate(context: env);
        check(
          chebExt.derivative('x').evaluate(context: env) - expected,
        ).isCloseTo(0.0, 1e-12 * (expected.abs() > 1.0 ? expected.abs() : 1.0));
      }

      // Equal-slope linear radical product: 1 / (sqrt(b*x - 3) * sqrt(b*x + 1))
      final eqSlope = Expr.parse('1 / (sqrt(2 * x - 3) * sqrt(2 * x + 1))')
          .integrate('x');
      check(eqSlope.anyNode((n) => n is Integral)).isFalse;
      verifyAntiderivative(
        Expr.parse('1 / (sqrt(2 * x - 3) * sqrt(2 * x + 1))'),
        points: const [2.1, 3.0, 4.5],
      );

      // Negative quadratic perfect square: sqrt(-9*x^2 + 12*x - 4)
      final negSq = Expr.parse('sqrt(-9 * x^2 + 12 * x - 4)').integrate('x');
      check(negSq.anyNode((n) => n is Integral)).isFalse;
      final cEnv = {'x': const Complex(0.7, 0.4)};
      check(
        (negSq.derivative('x').evaluateComplex(context: cEnv) -
                Expr.parse('sqrt(-9 * x^2 + 12 * x - 4)')
                    .evaluateComplex(context: cEnv))
            .abs(),
      ).isCloseTo(0.0, 1e-11);

      // Quadratic without Sign(x) in Case 3: 1 / (x * sqrt(-x^4 + x^2 - 1))
      final biquad = Expr.parse('1 / (x * sqrt(-x^4 + x^2 - 1))')
          .integrate('x');
      check(biquad.anyNode((n) => n is Call && n.id == FunctionId.sign))
          .isFalse;
      if (!biquad.anyNode((n) => n is Integral)) {
        for (final pt in const [
          Complex(0.3, 0.2),
          Complex(-0.4, 0.3),
          Complex(1.3, 0.1),
        ]) {
          final env = {'x': pt};
          check(
            (biquad.derivative('x').evaluateComplex(context: env) -
                    Expr.parse('1 / (x * sqrt(-x^4 + x^2 - 1))')
                        .evaluateComplex(context: env))
                .abs(),
          ).isCloseTo(0.0, 1e-11);
        }
      }

      // Real-valued biquadratic Case 3 without Sign(x): 1 / (x * sqrt(1 + x^2 - x^4))
      verifyAntiderivative(
        Expr.parse('1 / (x * sqrt(1 + x^2 - x^4))'),
        points: const [-0.8, 0.3, 0.7],
      );

      // Quadratic radical with symbolic coefficient prefers holomorphic log
      final symQuad = Expr.parse('1 / sqrt(a * x^2 + b * x + c)')
          .integrate('x');
      check(symQuad.anyNode((n) => n is Integral)).isFalse;
      final envSym = {
        'a': const Complex(1.3, 0.2),
        'b': const Complex(-0.8, 0.3),
        'c': const Complex(2.1, -0.1),
        'x': const Complex(0.6, 0.5),
      };
      check(
        (symQuad.derivative('x').evaluateComplex(context: envSym) -
                Expr.parse('1 / sqrt(a * x^2 + b * x + c)')
                    .evaluateComplex(context: envSym))
            .abs(),
      ).isCloseTo(0.0, 1e-11);

      // Chebyshev Case 2 without Sign(x): 1 / (x^4 * (x^2 - 8)^(3/2))
      final cheb2 = Expr.parse('1 / (x^4 * (x^2 - 8)^(3/2))').integrate('x');
      check(cheb2.anyNode((n) => n is Integral)).isFalse;
      check(cheb2.anyNode((n) => n is Call && n.id == FunctionId.sign)).isFalse;
      verifyAntiderivative(
        Expr.parse('1 / (x^4 * (x^2 - 8)^(3/2))'),
        points: const [-4.5, 4.5],
      );

      // Scaled qT in Case 3: x^3 / ((x^4 - 1) * sqrt(2*x^8 + 1))
      final scaledQT = Expr.parse('x^3 / ((x^4 - 1) * sqrt(2 * x^8 + 1))')
          .integrate('x');
      check(scaledQT.anyNode((n) => n is Integral)).isFalse;
      verifyAntiderivative(
        Expr.parse('x^3 / ((x^4 - 1) * sqrt(2 * x^8 + 1))'),
        points: const [-1.4, -0.6, 0.6, 1.4],
      );

      // Symbolic negative-square discriminants yield real Asin antiderivatives
      final linPair = Expr.parse('1 / (sqrt(-b * x + 3) * sqrt(b * x + 2))')
          .integrate('x');
      check(linPair.anyNode((n) => n is Call && n.id == FunctionId.asin))
          .isTrue;
      for (final env in const [
        {'b': 1.7, 'x': 0.7},
        {'b': -1.7, 'x': 0.7},
      ]) {
        check(
          linPair.derivative('x').evaluate(context: env) -
              Expr.parse('1 / (sqrt(-b * x + 3) * sqrt(b * x + 2))')
                  .evaluate(context: env),
        ).isCloseTo(0.0, 1e-11);
      }

      final unitPair = Expr.parse(
        '(a * x + 1) / (sqrt(a * x) * sqrt(-a * x + 1))',
      ).integrate('x');
      check(unitPair.anyNode((n) => n is Call && n.id == FunctionId.asin))
          .isTrue;
      for (final env in const [
        {'a': 1.4, 'x': 0.35},
        {'a': -1.4, 'x': -0.35},
      ]) {
        check(
          unitPair.derivative('x').evaluate(context: env) -
              Expr.parse('(a * x + 1) / (sqrt(a * x) * sqrt(-a * x + 1))')
                  .evaluate(context: env),
        ).isCloseTo(0.0, 1e-11);
      }
      final complexUnitEnv = {
        'a': const Complex(0.63, 0.19),
        'x': const Complex(0.37, 0.29),
      };
      check(
        (unitPair.derivative('x').evaluateComplex(context: complexUnitEnv) -
                Expr.parse('(a * x + 1) / (sqrt(a * x) * sqrt(-a * x + 1))')
                    .evaluateComplex(context: complexUnitEnv))
            .abs(),
      ).isCloseTo(0.0, 1e-11);
    });
  });

  group('Laurent radicands and collision-free fresh variables', () {
    test(
      'integrates inverse cube-root completed-square radicands accurately',
      () {
        for (final source in const [
          '1 / sqrt(a^2 + 2 * a * b / x^(1/3) + b^2 / x^(2/3))',
          '1 / sqrt(a^2 - 2 * a * b / x^(1/3) + b^2 / x^(2/3))',
        ]) {
          final integrand = Expr.parse(source);
          final antideriv = integrand.integrate('x');
          check(antideriv.anyNode((n) => n is Integral)).isFalse;
          check(antideriv == Expr.parse('x')).isFalse;
          final env = {'x': 8.0, 'a': 3.5, 'b': 1.2};
          check(
            (antideriv.derivative('x').evaluate(context: env) -
                    integrand.evaluate(context: env))
                .abs(),
          ).isCloseTo(0.0, 1e-9);
        }
      },
    );

    test('integrating over _u0 avoids dummy variable collision', () {
      final integrand = Expr.parse(
        '1 / sqrt(a^2 + 2 * a * b / _u0^(1/3) + b^2 / _u0^(2/3))',
      );
      final antideriv = integrand.integrate('_u0');
      check(antideriv.anyNode((n) => n is Integral)).isFalse;
      check(antideriv == Expr.parse('_u0')).isFalse;
      final env = {'_u0': 8.0, 'a': 3.5, 'b': 1.2};
      check(
        (antideriv.derivative('_u0').evaluate(context: env) -
                integrand.evaluate(context: env))
            .abs(),
      ).isCloseTo(0.0, 1e-9);
    });

    test('pulls out power from binomial and trinomial radicands', () {
      for (final (source, env) in const [
        ('(a * x^2 + b * x^3)^(3/2) / x^6', {'x': 1.4, 'a': 1.8, 'b': 0.9}),
        (
          '(A + B * x^2) * sqrt(b * x^2 + c * x^4) / x^5',
          {'x': 1.2, 'A': 1.3, 'B': 0.7, 'b': 2.1, 'c': 1.1},
        ),
        ('1 / (x^(11/2) * (a + b / x)^(3/2))', {'x': 1.5, 'a': 2.2, 'b': 1.1}),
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

    test('integrates half-angle trig and secant radicals with cofactors', () {
      for (final (source, env) in const [
        (
          'cos(c + d * x)^3 * sqrt(a + a * cos(c + d * x))',
          {'x': 0.3, 'a': 1.8, 'c': 0.2, 'd': 0.7},
        ),
        (
          'sin(c + d * x)^2 * sqrt(a + a * sin(c + d * x))',
          {'x': 0.3, 'a': 1.8, 'c': 0.2, 'd': 0.7},
        ),
        (
          '(A + C * cos(c + d * x)^2) * sqrt(a + a * cos(c + d * x)) * cos(c + d * x)',
          {'x': 0.3, 'a': 1.8, 'A': 1.2, 'C': 0.7, 'c': 0.2, 'd': 0.7},
        ),
        (
          'sqrt(a + a / cos(c + d * x)) / cos(c + d * x)^3',
          {'x': 0.3, 'a': 1.8, 'c': 0.2, 'd': 0.7},
        ),
        (
          'sqrt(a - a / cos(c + d * x)) / cos(c + d * x)^2',
          {'x': 0.3, 'a': -1.8, 'c': 0.2, 'd': 0.7},
        ),
        ('sqrt(1 + cos(x)) * sin(x) * tan(x)', {'x': 0.4}),
        ('2 * sqrt(1 + cos(x)) / sin(x)', {'x': 0.4}),
        ('1 / (sqrt(1 + 1 / cos(x)) * cos(x)^2)', {'x': 0.4}),
        ('1 / (sqrt(1 + 1 / sin(x)) * sin(x)^2)', {'x': 0.4}),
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

    test('integrates real-domain trig, negative-quadratic, and decimal-half radicals', () {
      const realAssumptions = Assumptions(domains: {'x': VariableDomain.real});
      for (final (source, pt) in const [
        ('sqrt(2 * tan(x)^2) / cos(x)^2', 0.4),
        ('sqrt(2 * sinh(x)^2) * cosh(x)', 0.4),
        ('x * sqrt(2 * cosh(x)^2)', 0.4),
        ('sqrt(2 * tanh(x)^2) / cosh(x)^2', 0.4),
        ('x * sqrt(x^2 - 2 * x + 1)', 1.5),
      ]) {
        final expr = Expr.parse(source);
        final anti = expr.integrate(
          'x',
          assumptions: source.contains('sqrt(2 *')
              ? Assumptions.positive
              : realAssumptions,
        );
        check(anti.anyNode((n) => n is Integral)).isFalse;
        check(
          (anti.derivative('x').evaluate(context: {'x': pt}) -
                  expr.evaluate(context: {'x': pt}))
              .abs(),
        ).isCloseTo(0.0, 1e-8);
      }

      for (final source in const [
        'sqrt(-x^2 + 2 * x - 1)',
        '(-4 * x^2 + 4 * x - 1)^(3/2)',
      ]) {
        final expr = Expr.parse(source);
        final anti = expr.integrate('x');
        check(anti.anyNode((n) => n is Integral)).isFalse;
        final cEnv = {'x': const Complex(0.3, 0.4)};
        check(
          (anti.derivative('x').evaluateComplex(context: cEnv) -
                  expr.evaluateComplex(context: cEnv))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }

      final realHalf = Expr.parse('x * (x + 1)^0.5').integrate('x');
      check(realHalf.anyNode((n) => n is Integral)).isFalse;
      check(
        (realHalf.derivative('x').evaluate(context: const {'x': 1.2}) -
                Expr.parse('x * (x + 1)^0.5')
                    .evaluate(context: const {'x': 1.2}))
            .abs(),
      ).isCloseTo(0.0, 1e-8);

      check(fractionalExponent(const RealNumber(0.5))).equals((p: 1, q: 2));
      check(fractionalExponent(const RealNumber(-0.5))).equals((p: -1, q: 2));

      for (final s in const [
        'sqrt(2 * tan(x)^2) / cos(x)^2',
        'sqrt(2 * sinh(x)^2) * cosh(x)',
        'x * sqrt(2 * cosh(x)^2)',
        'sqrt(2 * tanh(x)^2) / cosh(x)^2',
        '(-4 * x^2 + 4 * x - 1)^(3/2)',
        '(-4 * x^2 - 4 * x - 1)^(3/2)',
        'sqrt(1 + 1 / x)',
      ]) {
        check(
          tryFactorRadicandPower(
            Expr.parse(s),
            'x',
            assumptions: Assumptions.positive,
          ),
        ).isNotNull();
      }

      check(
        tryHalfAngleTrigRadical(
          Expr.parse('2 * sqrt(1 + cos(x))'),
          'x',
          assumptions: Assumptions.none,
        ),
      ).isNotNull();
      check(
        tryHalfAngleTrigRadical(
          Pow.of(
            Add.of([Fn.cos(const Variable('x')), IntegerNumber.one]),
            FractionNumber.half,
          ),
          'x',
          assumptions: Assumptions.none,
        ),
      ).isNotNull();
      check(
        tryHalfAngleTrigRadical(
          Expr.parse('sqrt(1 + 1 / cos(x)) * sin(x) * cos(x)'),
          'x',
          assumptions: Assumptions.none,
        ),
      ).isNull;
      check(
        tryHalfAngleTrigRadical(
          Expr.parse('sqrt(1 + 1 / cos(x)) * tan(x)'),
          'x',
          assumptions: Assumptions.none,
        ),
      ).isNull;
      final sinRecipRad = tryHalfAngleTrigRadical(
        Expr.parse('sqrt(1 + 1 / sin(x))'),
        'x',
        assumptions: Assumptions.none,
      );
      check(sinRecipRad).isNotNull();
      check(
        (sinRecipRad!.derivative('x').evaluate(context: const {'x': 1.0}) -
                Expr.parse('sqrt(1 + 1 / sin(x))')
                    .evaluate(context: const {'x': 1.0}))
            .abs(),
      ).isCloseTo(0.0, 1e-10);
      final cosRecipRad = tryHalfAngleTrigRadical(
        Expr.parse('sqrt(1 + 1 / cos(x))'),
        'x',
        assumptions: Assumptions.none,
      );
      check(cosRecipRad).isNotNull();
      check(
        (cosRecipRad!.derivative('x').evaluate(context: const {'x': 0.7}) -
                Expr.parse('sqrt(1 + 1 / cos(x))')
                    .evaluate(context: const {'x': 0.7}))
            .abs(),
      ).isCloseTo(0.0, 1e-10);
    });
  });
}
