import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/definite.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  const x = Variable('x');
  const y = Variable('y');

  group('Definite integration helper utilities', () {
    test('isInfiniteBound identifies infinities', () {
      check(isInfiniteBound(Constant.infinity)).isTrue;
      check(isInfiniteBound(-Constant.infinity)).isTrue;
      check(isInfiniteBound(IntegerNumber.zero)).isFalse;
      check(isInfiniteBound(x)).isFalse;
    });

    test('isPositiveConstant and isNegativeConstant', () {
      check(isPositiveConstant(IntegerNumber.of(5))).isTrue;
      check(isPositiveConstant(FractionNumber.half)).isTrue;
      check(isPositiveConstant(const RealNumber(2.5))).isTrue;
      check(isPositiveConstant(Constant.pi)).isTrue;
      check(isPositiveConstant(IntegerNumber.zero)).isFalse;
      check(isPositiveConstant(IntegerNumber.of(-1))).isFalse;
      check(isPositiveConstant(x)).isFalse;

      check(isNegativeConstant(IntegerNumber.of(-5))).isTrue;
      check(isNegativeConstant(IntegerNumber.of(5))).isFalse;
    });

    test('findDenominatorRoots locates denominator singularities', () {
      final roots1 = findDenominatorRoots(Expr.parse('1 / (x - 3)'), 'x');
      check(roots1).unorderedEquals([3.0]);

      final roots2 = findDenominatorRoots(Expr.parse('1 / (x^2 - 4)'), 'x');
      check(roots2).unorderedEquals([-2.0, 2.0]);

      final roots3 = findDenominatorRoots(Expr.parse('1 / (x^2 - 2)'), 'x');
      check(roots3.length).equals(2);
      check(roots3.any((r) => (r - math.sqrt2).abs() < 1e-12)).isTrue;
      check(roots3.any((r) => (r + math.sqrt2).abs() < 1e-12)).isTrue;
    });

    test('isOddIntegrandWithoutInteriorPoles checks symmetry and poles', () {
      check(
        isOddIntegrandWithoutInteriorPoles(
          Expr.parse('x^3'),
          'x',
          IntegerNumber.of(-1),
          IntegerNumber.one,
          assumptions: Assumptions.none,
        ),
      ).isTrue;

      check(
        isOddIntegrandWithoutInteriorPoles(
          Expr.parse('x^3 / (y^2 + 1)'),
          'x',
          -const Variable('a'),
          const Variable('a'),
          assumptions: Assumptions.none,
        ),
      ).isTrue;

      check(
        isOddIntegrandWithoutInteriorPoles(
          Expr.parse('1 / sin(x)'),
          'x',
          IntegerNumber.of(-1),
          IntegerNumber.one,
          assumptions: Assumptions.none,
        ),
      ).isFalse;

      check(
        isOddIntegrandWithoutInteriorPoles(
          Expr.parse('1 / sin(ln(x))'),
          'x',
          IntegerNumber.of(-1),
          IntegerNumber.one,
          assumptions: Assumptions.none,
        ),
      ).isFalse;

      // Even function is not odd
      check(
        isOddIntegrandWithoutInteriorPoles(
          Expr.parse('x^2'),
          'x',
          IntegerNumber.of(-1),
          IntegerNumber.one,
          assumptions: Assumptions.none,
        ),
      ).isFalse;

      // Odd function with pole in interval
      check(
        isOddIntegrandWithoutInteriorPoles(
          Expr.parse('1 / x'),
          'x',
          IntegerNumber.of(-1),
          IntegerNumber.one,
          assumptions: Assumptions.none,
        ),
      ).isFalse;
    });
  });

  group('Definite integration and bounds handling', () {
    test('validates bounds and handles equal, symbolic, and float bounds', () {
      check(() => x.integrate('x', from: 0)).throws<ArgumentError>();
      check(() => x.integrate('x', to: 1)).throws<ArgumentError>();
      check(x.integrate('x', from: 2, to: 2)).equals(IntegerNumber.zero);

      check(Expr.parse('x^2').integrate('x', from: 0, to: 3))
          .equals(IntegerNumber.of(9));
      check(
        x.integrate(
          'x',
          from: const RealNumber(0.0),
          to: const RealNumber(2.0),
        ),
      ).equals(const RealNumber(2.0));
      check(x.integrate('x', from: 0.0, to: 0.5))
          .equals(const RealNumber(0.125));
      check(x.integrate('x', from: 0.0, to: 0.1234567).evaluate())
          .isCloseTo(0.5 * 0.1234567 * 0.1234567, 1e-12);
      check(x.integrate('x', from: 0.0, to: double.nan).evaluate().isNaN)
          .isTrue;

      final paramDef = (y * x).integrate('x', from: 0, to: 2);
      check(paramDef).equals((IntegerNumber.two * y).simplify());

      final symConstDef = Pow.of(Constant.e, x).integrate('x', from: 0, to: 1);
      check(symConstDef)
          .equals((IntegerNumber.negativeOne + Constant.e).simplify());

      check(Fn.sin(x).integrate('x', from: 0, to: Constant.pi))
          .equals(IntegerNumber.two);
      check(
        Expr.parse('1/(2 + cos(x))')
            .integrate('x', from: 0, to: IntegerNumber.two * Constant.pi),
      ).equals(Expr.parse('2*pi/sqrt(3)').simplify());
      check(
        Expr.parse('1/(1 + sin(x)^2)').integrate('x', from: 0, to: Constant.pi),
      ).equals(Expr.parse('pi/sqrt(2)').simplify());
      check(
        x.integrate('x', from: const Variable('a'), to: const Variable('b')),
      ).equals(
        (FractionNumber.half * Pow.of(const Variable('b'), IntegerNumber.two) -
                FractionNumber.half *
                    Pow.of(const Variable('a'), IntegerNumber.two))
            .simplify(),
      );
      check(x.integrate('x', from: BigInt.zero, to: BigInt.two))
          .equals(IntegerNumber.two);
      check(() => x.integrate('x', from: 0, to: '??? invalid'))
          .throws<ArgumentError>();
    });

    test('evaluates improper infinite bounds and unevaluated fallbacks', () {
      final expDecay = Expr.parse('exp(-x)')
          .integrate('x', from: 0, to: double.infinity);
      check(expDecay).equals(IntegerNumber.one);

      final symInfDecay = Expr.parse('exp(-x)')
          .integrate('x', from: 0, to: Constant.infinity);
      check(symInfDecay).equals(IntegerNumber.one);

      final symNegInf = Expr.parse('exp(x)')
          .integrate('x', from: -Constant.infinity, to: 0);
      check(symNegInf).equals(IntegerNumber.one);

      final expGrowthLeft = Expr.parse('exp(x)')
          .integrate('x', from: double.negativeInfinity, to: 0);
      check(expGrowthLeft).equals(IntegerNumber.one);

      final revInfinite = Expr.parse('exp(-x)')
          .integrate('x', from: double.infinity, to: 0);
      check(revInfinite).equals(IntegerNumber.negativeOne);

      final revNegInfinite = Expr.parse('exp(x)')
          .integrate('x', from: 0, to: double.negativeInfinity);
      check(revNegInfinite).equals(IntegerNumber.negativeOne);

      final lorentz = Expr.parse('1 / (1 + x^2)')
          .integrate('x', from: double.negativeInfinity, to: double.infinity);
      check(lorentz).equals(Constant.pi);

      final fresnel = Expr.parse('sin(x^2)').integrate('x', from: 0, to: 1);
      check(fresnel).isNotA<Integral>();
      check(fresnel.evaluate()).isCloseTo(0.3102683017233811, 1e-12);

      final unevaluated = Expr.parse('sin(x^3)').integrate('x', from: 0, to: 1);
      check(unevaluated).isA<Integral>();

      final oscImproper = Fn.cos(x)
          .integrate('x', from: 0, to: double.infinity);
      check(oscImproper).isA<Integral>();

      // Interior singularity pole detection:
      final divergentPole = Expr.parse('1/x^2').integrate('x', from: -1, to: 1);
      check(divergentPole).equals(Constant.infinity);

      final divergentInfPole = Expr.parse('1/x^2')
          .integrate('x', from: -Constant.infinity, to: Constant.infinity);
      check(divergentInfPole).equals(Constant.infinity);

      final divergentSemiInfPole = Expr.parse('1/x^2')
          .integrate('x', from: -1, to: Constant.infinity);
      check(divergentSemiInfPole).equals(Constant.infinity);

      final divergentLeftSemiInfPole = Expr.parse('1/x^2')
          .integrate('x', from: -Constant.infinity, to: 1);
      check(divergentLeftSemiInfPole).equals(Constant.infinity);

      final shiftedPole = Expr.parse('1/(x - 1)^2')
          .integrate('x', from: 0, to: 2);
      check(shiftedPole).equals(Constant.infinity);

      // Interior singularity pole detection for Tan(u) and Ln(u):
      final tanSquarePole = Pow.of(
        Fn.tan(x),
        IntegerNumber.two,
      ).integrate('x', from: IntegerNumber.zero, to: Constant.pi);
      check(tanSquarePole).equals(Constant.infinity);

      final tanSquareNoPole = Pow.of(Fn.tan(x), IntegerNumber.two).integrate(
        'x',
        from: IntegerNumber.zero,
        to: (Constant.pi / IntegerNumber.of(4)).simplify(),
      );
      check(tanSquareNoPole).equals(
        (IntegerNumber.one - Constant.pi / IntegerNumber.of(4)).simplify(),
      );

      final lnCrossingZero = Fn.ln(x).integrate('x', from: -1, to: 1);
      check(lnCrossingZero).isA<Integral>();

      // Non-overlapping interval with pole outside [1, 2] evaluates cleanly:
      final outsidePole = Expr.parse('1/x^2').integrate('x', from: 1, to: 2);
      check(outsidePole).equals(RationalNumber(1, 2));

      // Negative bounds for logarithmic antiderivatives:
      final negBoundsLog = Expr.parse('1/x').integrate('x', from: -2, to: -1);
      check(negBoundsLog).equals(-Fn.ln(IntegerNumber.two));

      // Domain assumptions preserved during antiderivative construction:
      const posAssumptions = Assumptions(
        domains: {'x': VariableDomain.positive},
      );
      final sqrtSqInt = Expr.parse('sqrt(x^2)')
          .integrate('x', assumptions: posAssumptions);
      check(sqrtSqInt)
          .equals(FractionNumber.half * Pow.of(x, IntegerNumber.two));

      final posDefInt = (IntegerNumber.one / x).integrate(
        'x',
        from: 1,
        to: 2,
        assumptions: posAssumptions,
      );
      check(posDefInt).equals(Fn.ln(IntegerNumber.two));
    });
  });

  group('Famous definite and improper integrals', () {
    test('evaluates Gaussian, Dirichlet, Fresnel, Gamma, Bose-Einstein, Euler log-sine, and Wallis integrals', () {
      // Gaussian integrals:
      check(
        Expr.parse('exp(-x^2)')
            .integrate('x', from: -Constant.infinity, to: Constant.infinity),
      ).equals(Expr.parse('sqrt(pi)').simplify());
      check(
        Expr.parse('exp(-x^2)').integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('sqrt(pi) / 2').simplify());
      check(
        Expr.parse('x^2 * exp(-x^2)')
            .integrate('x', from: -Constant.infinity, to: Constant.infinity),
      ).equals(Expr.parse('sqrt(pi) / 2').simplify());

      // Dirichlet integrals:
      check(
        Expr.parse('sin(x) / x').integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('pi / 2').simplify());
      check(
        Expr.parse('sin(x) / x')
            .integrate('x', from: -Constant.infinity, to: Constant.infinity),
      ).equals(Constant.pi);
      check(
        Expr.parse('sin(x)^2 / x^2')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('pi / 2').simplify());

      // Fresnel integrals:
      check(
        Expr.parse('sin(x^2)').integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('sqrt(2 * pi) / 4').simplify());
      check(
        Expr.parse('cos(x^2)').integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('sqrt(2 * pi) / 4').simplify());

      // Gamma and fractional moments:
      check(
        Expr.parse('x^(-1/2) * exp(-x)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('sqrt(pi)').simplify());
      check(
        Expr.parse('x^(1/2) * exp(-x)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('sqrt(pi) / 2').simplify());

      // Bose-Einstein & Fermi-Dirac integrals:
      check(
        Expr.parse('x / (exp(x) - 1)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('pi^2 / 6').simplify());
      check(
        Expr.parse('x^3 / (exp(x) - 1)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('pi^4 / 15').simplify());
      check(
        Expr.parse('x / (exp(x) + 1)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('pi^2 / 12').simplify());

      // Euler log-sine and log-cosine integrals:
      check(
        Expr.parse('ln(sin(x))')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(Expr.parse('-pi / 2 * ln(2)').simplify());
      check(
        Expr.parse('ln(cos(x))')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(Expr.parse('-pi / 2 * ln(2)').simplify());
      check(Expr.parse('ln(sin(x))').integrate('x', from: 0, to: Constant.pi))
          .equals(Expr.parse('-pi * ln(2)').simplify());

      // Logarithmic unit-interval integrals:
      check(Expr.parse('ln(x)').integrate('x', from: 0, to: 1))
          .equals(IntegerNumber.negativeOne);
      check(Expr.parse('ln(x) / (1 - x)').integrate('x', from: 0, to: 1))
          .equals(Expr.parse('-pi^2 / 6').simplify());
      check(Expr.parse('ln(x) / (1 + x)').integrate('x', from: 0, to: 1))
          .equals(Expr.parse('-pi^2 / 12').simplify());
      check(Expr.parse('ln(1 + x) / x').integrate('x', from: 0, to: 1))
          .equals(Expr.parse('pi^2 / 12').simplify());

      // Wallis / Beta integrals on [0, pi/2]:
      check(
        Expr.parse('sin(x)^4 * cos(x)^2')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(Expr.parse('pi / 32').simplify());

      // Odd function symmetry on [-a, a]:
      check(
        Expr.parse('x^3 * cos(x) * exp(-x^2)').integrate('x', from: -2, to: 2),
      ).equals(IntegerNumber.zero);

      // Reversed bounds, constant scaling, Euler Beta, and symbolic Gamma on [0, infty)
      check(
        Expr.parse('exp(-x^2)').integrate('x', from: Constant.infinity, to: 0),
      ).equals(Expr.parse('-sqrt(pi) / 2').simplify());
      check(
        Expr.parse('3 * sin(x) / x')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('3 * pi / 2').simplify());
      check(
        Expr.parse('x^s * exp(-a * x)').integrate(
          'x',
          from: 0,
          to: Constant.infinity,
          assumptions: Assumptions.positive,
        ),
      ).equals(Expr.parse('gamma(s + 1) / a^(s + 1)').simplify());
      check(
        Expr.parse('sin(x) * cos(x)')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(FractionNumber.half);
      check(Expr.parse('ln(1 - x) / x').integrate('x', from: 0, to: 1))
          .equals(Expr.parse('-pi^2 / 6').simplify());
      check(Expr.parse('x * (1 - x)').integrate('x', from: 0, to: 1))
          .equals(RationalNumber.of(BigInt.from(1), BigInt.from(6)));
      check(Expr.parse('x^2 * (1 - x)^3').integrate('x', from: 0, to: 1))
          .equals(RationalNumber.of(BigInt.from(1), BigInt.from(60)));

      // Non-elementary Beta/Wallis integrals and odd integrand pole checks
      check(
        Expr.parse('x^(1/2) * (1 - x)^(1/2)').integrate('x', from: 0, to: 1),
      ).equals(Expr.parse('pi / 8').simplify());
      check(Expr.parse('x * (1 - x)^(1/3)').integrate('x', from: 0, to: 1))
          .isNotNull();
      check(Expr.parse('x^(1/3) * (1 - x)').integrate('x', from: 0, to: 1))
          .isNotNull();
      check(
        Expr.parse('sin(x) * cos(x)^(1/2)')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).isNotNull();
      check(
        Expr.parse('sin(x)^(1/2) * cos(x)')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).isNotNull();
      check(Expr.parse('sin(x^3) / (x^2 - 4)').integrate('x', from: -1, to: 1))
          .equals(IntegerNumber.zero);
      check(Expr.parse('sin(x^3) / x').integrate('x', from: -1, to: 1))
          .equals((RationalNumber(2, 3) * Fn.si(IntegerNumber.one)).simplify());
      check(Expr.parse('1 / (x - 1)^2').integrate('x', from: 0, to: 2))
          .equals(Constant.infinity);
      check(Expr.parse('((x - 1)^2)^(-1/3)').integrate('x', from: 0, to: 2))
          .equals(IntegerNumber.of(6));
      check(Expr.parse('1 / (x - 1)').integrate('x', from: 0, to: 2))
          .isA<Integral>();
      check(
        Expr.parse('sin(x^3) / (x^2 - 4)')
            .integrate('x', from: -Constant.infinity, to: Constant.infinity),
      ).isA<Integral>();
      check(Expr.parse('1 / (x^2 - 2)').integrate('x', from: 0, to: 2))
          .isA<Integral>();

      // Even-power fractional singularity with reversed bounds:
      check(Expr.parse('((x - 1)^2)^(-1/3)').integrate('x', from: 2, to: 0))
          .equals(IntegerNumber.of(-6));

      // Fractional Wallis Beta integral:
      check(
        Expr.parse('sin(x)^(1/2) * cos(x)^(1/3)')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(Expr.parse('beta(3/4, 2/3) / 2').simplify());

      // King's property reflection symmetry:
      check(
        Expr.parse('sqrt(x) / (sqrt(x) + sqrt(10 - x))')
            .integrate('x', from: 1, to: 9),
      ).equals(IntegerNumber.of(4));
      check(
        Expr.parse('1 / (1 + tan(x)^2017)')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(Expr.parse('pi / 4').simplify());
    });

    test(
      'handles removable rational poles, radical limits, and divergent poles',
      () {
        // Rational GCD cancellation: (x^3 - 1) / (x^2 - 1) on [0, 2]
        check(
          Expr.parse('(x^3 - 1) / (x^2 - 1)').integrate('x', from: 0, to: 2),
        ).equals(Expr.parse('2 + ln(3)').simplify());

        // Radical conjugate indefinite + definite integral on [0, 5]
        final radIndef = Expr.parse('(sqrt(x + 4) - 2) / x').integrate('x');
        check(radIndef).equals(
          Expr.parse('2 * sqrt(4 + x) - 4 * ln(abs(2 + sqrt(4 + x)))')
              .simplify(),
        );
        final radInt = Expr.parse('(sqrt(x + 4) - 2) / x')
            .integrate('x', from: 0, to: 5);
        check(radInt.anyNode((n) => n is Integral)).isFalse;
        check(radInt.evaluate())
            .isCloseTo(Expr.parse('2 + 4 * ln(4 / 5)').evaluate(), 1e-12);
        check(
          Expr.parse('(sqrt(x + 4) - 2) / x')
              .integrate('x', from: 0, to: Constant.infinity),
        ).equals(Constant.infinity);

        // Divergent interior poles on (-inf, inf) short-circuits cleanly
        final divInt = Expr.parse('1 / (x * (x + 1))')
            .integrate('x', from: -Constant.infinity, to: Constant.infinity);
        check(divInt).isA<Integral>();

        // Cyclic IBP and arithmetico-geometric improper integrals
        check(
          Expr.parse('exp(-x) * sin(2 * x)')
              .integrate('x', from: 0, to: Constant.infinity),
        ).equals(RationalNumber(2, 5));
        check(
          Expr.parse('x / 2^x').integrate('x', from: 0, to: Constant.infinity),
        ).equals(Expr.parse('1 / ln(2)^2').simplify());
      },
    );

    test(
      'handles equal infinite bounds and even-power interior singularities',
      () {
        const x = Variable('x');
        check(x.integrate('x', from: Constant.infinity, to: Constant.infinity))
            .equals(Constant.undefined);
        check(
          x.integrate('x', from: -Constant.infinity, to: -Constant.infinity),
        ).equals(Constant.undefined);

        // Divergent endpoint under King's symmetry stays unevaluated
        final divSym = Expr.parse('1 / x - 1 / (1 - x)')
            .integrate('x', from: 0, to: 1);
        check(divSym).isA<Integral>();

        // Even-power fractional interior singularity at x = 1 splits across [0, 2]
        final split = Pow.of(
          Pow.of(x - IntegerNumber.one, IntegerNumber.two),
          RationalNumber(-1, 3),
        ).integrate('x', from: 0, to: 2);
        check(split).equals(IntegerNumber.of(6));
      },
    );

    test('handles descending pole bounds, interior abs splits, and Gaussian tables', () {
      check(Expr.parse('1 / x^2').integrate('x', from: 1, to: -1))
          .equals(-Constant.infinity);
      check(Expr.parse('-1 / x^2').integrate('x', from: 1, to: -1))
          .equals(Constant.infinity);
      check(
        Expr.parse('exp(-x)').integrate('x', from: Constant.infinity, to: 0),
      ).equals(IntegerNumber.negativeOne);

      // Even-power radical interval splitting
      check(Fn.abs(x).integrate('x', from: -2, to: 3))
          .equals(RationalNumber(13, 2));
      check(Fn.abs(x - IntegerNumber.one).integrate('x', from: 0, to: 3))
          .equals(RationalNumber(5, 2));
      check(
        Pow.of(
          Pow.of(x, IntegerNumber.two),
          RationalNumber(-1, 3),
        ).integrate('x', from: -1, to: 8),
      ).equals(IntegerNumber.of(9));

      // Half-line Gaussian/Gamma table cases
      check(
        Expr.parse('x^3 * exp(-2 * x^2)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(RationalNumber(1, 8));
      check(
        Expr.parse('x^2 * exp(-3 * x)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(RationalNumber(2, 27));
      check(
        Expr.parse('5 * exp(-x^2)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(RationalNumber(5, 2) * Pow.of(Constant.pi, FractionNumber.half));

      // Euler Beta [0, 1] table case and non-linear Weierstrass argument
      const s = Variable('s');
      const t = Variable('t');
      final eulerBeta = (Pow.of(x, s) * Pow.of(IntegerNumber.one - x, t))
          .integrate(
            'x',
            from: 0,
            to: 1,
            assumptions: const Assumptions(
              domains: {
                's': VariableDomain.positive,
                't': VariableDomain.positive,
              },
            ),
          );
      check(eulerBeta)
          .isA<Call>()
          .has('id', (Call c) => c.id)
          .equals(FunctionId.beta);
      final nonLinTan = Expr.parse('1 / (2 + cos(x^2))')
          .integrate('x', from: 0, to: 1);
      check(nonLinTan).isNotNull();

      // Generalized Frullani / log-quotient on [0, 1]
      check(Expr.parse('(x^7 - 1) / ln(x)').integrate('x', from: 0, to: 1))
          .equals(IntegerNumber.of(3) * Fn.ln(IntegerNumber.two));
      check(Expr.parse('(x^3 - x) / ln(x)').integrate('x', from: 0, to: 1))
          .equals(Fn.ln(IntegerNumber.two));

      // Piecewise floor / ceil definite integral via periodic unit summation
      final floorDef = (Expr.parse('x') - Fn.floor(Expr.parse('x')))
          .pow(2)
          .integrate('x', from: 0, to: 256);
      check(floorDef).equals(RationalNumber(256, 3));
      // Unintegrable non-monotone floor keeps unevaluated Integral
      final nonMonFloor = Fn.floor(Fn.sin(Expr.parse('x^2')))
          .integrate('x', from: 0, to: 2);
      check(nonMonFloor.anyNode((n) => n is Integral)).isTrue;

      // Euler Beta II on [0, oo)
      check(
        Expr.parse('x^2 / (1 + x)^6')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(RationalNumber(1, 30));
      check(
        Expr.parse('x^1010 / (1 + x)^2022')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('1010!^2 / 2021!').simplify());
    });

    test(
      'completes rapidly on high-degree and large-constant definite integrals',
      () {
        final sw1 = Stopwatch()..start();
        final res1 = Expr.parse('x^2024 * ln(x) / ln(2024)')
            .integrate('x', from: 0, to: 2024);
        sw1.stop();
        check(res1).isNotA<Integral>();
        check(sw1.elapsedMilliseconds).isLessThan(5000);

        final sw2 = Stopwatch()..start();
        final res2 = Expr.parse(
          '(1 + ((2026 + 2*x - x^2)^2 - 2)*(2026 + 4*x - 4*x^2)^2) / '
          '((2025 + 2*x - x^2)*(2027 + 2*x - x^2)*(2025 + 4*x - 4*x^2)*(2027 + 4*x - 4*x^2))',
        ).integrate('x', from: 0, to: 1);
        sw2.stop();
        check(res2).isNotNull();
        check(sw2.elapsedMilliseconds).isLessThan(5000);
      },
    );

    test('handles King shifts, half-period anti-symmetry, reciprocal symmetry, piecewise abs/floor, and Laplace-Dirichlet tables', () {
      check(
        Expr.parse('1 / (1 + tan(x)^(2 * sqrt(505)))')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(Expr.parse('pi / 4').simplify());
      check(
        Expr.parse('tan(cos(x))')
            .integrate('x', from: 0, to: Expr.parse('2 * pi')),
      ).equals(IntegerNumber.zero);
      check(
        Expr.parse('sin(sin(x) - x)')
            .integrate('x', from: 0, to: Expr.parse('2 * pi')),
      ).equals(IntegerNumber.zero);
      check(
        Expr.parse('cos(x + cos(x))').integrate('x', from: 0, to: Constant.pi),
      ).equals(IntegerNumber.zero);
      check(
        Expr.parse('(1 + x^2) / (x^2 + x^2022)')
            .integrate('x', from: RationalNumber(1, 2022), to: 2022),
      ).equals(RationalNumber(2022 * 2022 - 1, 2022));
      check(Expr.parse('exp(abs(x))').integrate('x', from: -1, to: 3))
          .equals(Expr.parse('exp(3) + e - 2').simplify());
      check(Expr.parse('abs(x^3 - x)').integrate('x', from: -4, to: 4))
          .equals(IntegerNumber.of(113));
      check(
        Expr.parse('abs(sin(2018 * x))')
            .integrate('x', from: 0, to: Expr.parse('2018 * pi')),
      ).equals(IntegerNumber.of(4036));
      check(
        Expr.parse('abs(1 + 2 * sin(x))')
            .integrate('x', from: 0, to: Expr.parse('2 * pi')),
      ).equals(Expr.parse('2 * pi / 3 + 4 * sqrt(3)').simplify());
      check(
        (Fn.floor(Expr.parse('x')) * Expr.parse('x') * Fn.ceil(Expr.parse('x')))
            .integrate('x', from: 0, to: 100),
      ).equals(IntegerNumber.of(24997500));
      check(
        Fn.floor(Expr.parse('ln(x) / ln(2)')).integrate('x', from: 50, to: 100),
      ).equals(IntegerNumber.of(286));
      check(
        Expr.parse('exp(-2 * x) * sin(3 * x) / x')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Fn.atan(RationalNumber(3, 2)));
      check(
        Expr.parse('x * (exp(-x) + 1) / (exp(x) - 1)')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Expr.parse('pi^2 / 3 - 1').simplify());
      final wallis2020 = Expr.parse('cos(x)^2020')
          .integrate('x', from: 0, to: Expr.parse('2 * pi'));
      check(wallis2020).equals(Expr.parse('2 * beta(1/2, 2021/2)').simplify());
      check(wallis2020.evaluate()).isCloseTo(0.11152969018919087, 1e-12);
      final wallis20 = Expr.parse('cos(x)^20')
          .integrate('x', from: 0, to: Expr.parse('2 * pi'));
      check(
        wallis20.evaluate(),
      ).isCloseTo(Expr.parse('pi * binomial(20, 10) / 2^19').evaluate(), 1e-10);

      check(Expr.parse('abs(x - 2)').integrate('x', from: 2, to: 5))
          .equals(RationalNumber(9, 2));
      check(Expr.parse('abs(x - 5)').integrate('x', from: 1, to: 3))
          .equals(IntegerNumber.of(6));

      // Trig Frullani, Fourier/damped, flipped bounds, and reversed-limit special cases
      check(
        Expr.parse('(atan(3*x) - atan(x)) / x')
            .integrate('x', from: 0, to: Constant.infinity)
            .evaluate(),
      ).isCloseTo(math.pi / 2 * math.log(3), 1e-12);
      check(
        Expr.parse('(exp(-x) - exp(-3*x)) / x')
            .integrate('x', from: Constant.infinity, to: 0)
            .evaluate(),
      ).isCloseTo(-math.log(3), 1e-12);
      check(
        Expr.parse('exp(-x) * cos(2*x) / x^0')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(RationalNumber(1, 5));
      check(
        Expr.parse('sin(x)^2 / (x^2 + 1) + cos(x)^2 / (x^2 + 1)')
            .integrate('x', from: -Constant.infinity, to: Constant.infinity),
      ).equals(Constant.pi);
      check(
        Expr.parse('x * cos(x) / (x^2 + 1)').integrate('x', from: -1, to: 1),
      ).equals(IntegerNumber.zero);

      // Frullani exp / atan integrals and Fourier product ordering variants
      check(
        Expr.parse('(exp(-2*x) - exp(-5*x)) / x')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(Fn.ln(RationalNumber(5, 2)));
      check(
        Expr.parse('(atan(3*x) - atan(2*x)) / x')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(
        ((Constant.pi / IntegerNumber.two) * Fn.ln(RationalNumber(3, 2)))
            .simplify(),
      );
      check(
        Expr.parse('-(exp(-2*x) * sin(3*x))')
            .integrate('x', from: 0, to: Constant.infinity),
      ).equals(RationalNumber(-3, 13));

      // Piecewise min/max and trig abs zero-splitting definite integrals
      check(Expr.parse('min(x, 1 - x)').integrate('x', from: 0, to: 1))
          .equals(RationalNumber(1, 4));
      check(Expr.parse('max(x, 1 - x)').integrate('x', from: 0, to: 1))
          .equals(RationalNumber(3, 4));
      final absCosVal = Expr.parse('abs(2 * cos(x) - 1)')
          .integrate('x', from: 0, to: Constant.pi);
      check(absCosVal.evaluate())
          .isCloseTo(2.0 * math.sqrt(3.0) + math.pi / 3.0, 1e-9);
      final absSinDiffVal = Expr.parse('abs(sin(x) - sin(2 * x))')
          .integrate('x', from: 0, to: Constant.pi);
      check(absSinDiffVal.evaluate()).isCloseTo(2.5, 1e-9);
    });

    test('covers negative poles, descending jumps, King trig canonicalization, and piecewise floor/abs variants', () {
      // Negative infinity interior pole
      check(Expr.parse('-1 / x^2').integrate('x', from: -1, to: 1))
          .equals(-Constant.infinity);

      // Antiderivative jump with descending bounds
      check(
        Expr.parse('1 / (2 + cos(x))')
            .integrate('x', from: Expr.parse('2 * pi'), to: 0),
      ).equals(Expr.parse('-2 * pi / sqrt(3)').simplify());

      // Interior sin(x)^2 pole at pi in [1, 4]
      check(Expr.parse('1 / sin(x)^2').integrate('x', from: 1, to: 4))
          .equals(Constant.infinity);

      // Antiderivative non-linear tan jump
      final nonLinJump = Expr.parse('2 * x / (2 + cos(x^2))')
          .integrate('x', from: 0, to: 3);
      check(nonLinJump).isNotA<Integral>();
      check(nonLinJump.evaluate()).isCloseTo(
        2.0 * math.pi / math.sqrt(3.0) +
            2.0 / math.sqrt(3.0) * math.atan(math.tan(4.5) / math.sqrt(3.0)),
        1e-9,
      );

      // Antiderivative sign(x - 1) jump: sqrt(x^2 - 2*x + 1) with real domain on [0, 3]
      final signJump = Expr.parse('sqrt(x^2 - 2 * x + 1)').integrate(
        'x',
        from: 0,
        to: 3,
        assumptions: const Assumptions(domains: {'x': VariableDomain.real}),
      );
      check(signJump).equals(RationalNumber(5, 2));

      // Endpoint limit with ln(num / den) expansion
      final lnQuotLim = Expr.parse('1 / (x * sqrt(x^2 + 1))')
          .integrate('x', from: 1, to: Constant.infinity);
      check(lnQuotLim.evaluate())
          .isCloseTo(math.log(1.0 + math.sqrt(2.0)), 1e-10);

      // Fallback even-power fractional singularity when raw antiderivative fails
      final fallbackEven = Expr.parse(
        '((x - 1)^2)^(-1/3) / (1 + ((x - 1)^2)^(1/3))',
      ).integrate('x', from: 0, to: 2);
      check(fallbackEven).isNotA<Integral>();
      check(fallbackEven.evaluate()).isCloseTo(3.0 * math.pi / 2.0, 1e-8);

      final fallbackEvenRev = Expr.parse(
        '((x - 1)^2)^(-1/3) / (1 + ((x - 1)^2)^(1/3))',
      ).integrate('x', from: 2, to: 0);
      check(fallbackEvenRev.evaluate()).isCloseTo(-3.0 * math.pi / 2.0, 1e-8);

      // King's property with Mul negative power and odd/even trig/hyp canonicalization
      check(
        Expr.parse('1 / (2 + 2 * tan(x)^2)')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(Expr.parse('pi / 8').simplify());
      check(
        Expr.parse('tan(x - 1) * cosh(x - 1)').integrate('x', from: 0, to: 2),
      ).equals(IntegerNumber.zero);
      check(
        Expr.parse('sinh(x - 1) * cos(x - 1)').integrate('x', from: 0, to: 2),
      ).equals(IntegerNumber.zero);
      check(
        Expr.parse('tanh(x - 1) * cos(x - 1)').integrate('x', from: 0, to: 2),
      ).equals(IntegerNumber.zero);
      check(
        Expr.parse('sin(x - 1) * cosh(x - 1)').integrate('x', from: 0, to: 2),
      ).equals(IntegerNumber.zero);

      // Half-period anti-symmetry with bounded tan(c * cos(x))
      check(
        Expr.parse('tan(1/2 * cos(x))')
            .integrate('x', from: 0, to: Expr.parse('2 * pi')),
      ).equals(IntegerNumber.zero);

      // Reciprocal symmetry with non-polynomial / high-power denominators
      final recSqrt = Expr.parse('1 / (x * (1 + sqrt(x)))')
          .integrate('x', from: RationalNumber(1, 4), to: 4);
      check(recSqrt.evaluate()).isCloseTo(math.log(4.0), 1e-10);
      check(
        Expr.parse('1 / (x + x^2021)')
            .integrate('x', from: FractionNumber.half, to: 2),
      ).equals(Fn.ln(IntegerNumber.two));
      check(
        Expr.parse('1 / (x * (1 + x^14))')
            .integrate('x', from: FractionNumber.half, to: 2)
            .evaluate(),
      ).isCloseTo(math.log(2.0), 1e-10);

      // Floor / ceil descending, small ceil, multiple floor+ceil, nested floor
      check(Fn.floor(x).integrate('x', from: 3, to: 0))
          .equals(IntegerNumber.of(-3));
      check(Fn.ceil(x).integrate('x', from: 0, to: 4))
          .equals(IntegerNumber.of(10));
      check(
        (Fn.floor(Expr.parse('2 * x')) + Fn.ceil(Expr.parse('3 * x')))
            .integrate('x', from: 0, to: 2),
      ).equals(IntegerNumber.of(10));
      check(Fn.floor(x + Fn.floor(x)).integrate('x', from: 0, to: 2))
          .equals(IntegerNumber.two);

      // Descending abs, scaled |sin|, |cos|, odd-pi |sin|, unit-coeff |c0 + sin|
      check(Fn.abs(x).integrate('x', from: 3, to: -2))
          .equals(RationalNumber(-13, 2));
      check(
        (IntegerNumber.two * Fn.abs(Fn.sin(x))).integrate(
          'x',
          from: 0,
          to: Expr.parse('2 * pi'),
        ),
      ).equals(IntegerNumber.of(8));
      check(Fn.abs(Fn.cos(x)).integrate('x', from: 0, to: Expr.parse('2 * pi')))
          .equals(IntegerNumber.of(4));
      check(
        Fn.abs(Fn.sin(x))
            .integrate('x', from: Constant.pi, to: Expr.parse('2 * pi')),
      ).equals(IntegerNumber.two);
      final unitSinAbs = Expr.parse('abs(1/2 + sin(x))')
          .integrate('x', from: 0, to: Expr.parse('2 * pi'));
      check(unitSinAbs.evaluate())
          .isCloseTo(4.0 * math.cos(math.pi / 6.0) + math.pi / 3.0, 1e-8);

      // Interior sin(x) pole splitting, ln(|num/den|) endpoint expansion, and reciprocal common-factor cancel
      check(Expr.parse('1 / sin(x)').integrate('x', from: 1, to: 4))
          .isA<Integral>();
      check(
        Expr.parse('1 / cos(x)')
            .integrate('x', from: 0, to: Expr.parse('pi / 2')),
      ).equals(Constant.infinity);
      check(
        Expr.parse('1 / (x^2 - 3)')
            .integrate('x', from: 2, to: Constant.infinity)
            .evaluate(),
      ).isCloseTo(
        math.log((2.0 + math.sqrt(3.0)) / (2.0 - math.sqrt(3.0))) /
            (2.0 * math.sqrt(3.0)),
        1e-12,
      );
      check(
        Expr.parse('(1 + x^14) / ((1 + x^14) * (x + x^16))')
            .integrate('x', from: FractionNumber.half, to: 2)
            .evaluate(),
      ).isCloseTo(
        Expr.parse('1 / (x + x^16)')
            .integrate('x', from: FractionNumber.half, to: 2)
            .evaluate(),
        1e-10,
      );
    });
  });
}
