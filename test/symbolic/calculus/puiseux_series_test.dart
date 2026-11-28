import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/puiseux_series.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('PuiseuxSeries algebra', () {
    const x = Variable('x');

    test('computes leadingTerm, valuation, poleOrder, and arithmetic', () {
      final a = Expr.parse('x^(1/2) + x').toPuiseuxSeries('x', order: 2);
      final b = Expr.parse('x^(1/2) - x^(3/2)').toPuiseuxSeries('x', order: 2);

      check(a.valuation).equals(FractionNumber.half);
      check(a.poleOrder).equals(IntegerNumber.zero);
      check((a + b).toExpr(includeOrder: false))
          .equals(Expr.parse('2*sqrt(x) + x - x^(3/2)').simplify());
      check((a * b).toExpr(includeOrder: false))
          .equals(Expr.parse('x + x^(3/2) - x^2').simplify());
    });

    test('computes reciprocals, divisions, derivatives, and integrals', () {
      final s = Expr.parse('x^(1/2) + x^(3/2)').toPuiseuxSeries('x', order: 3);
      final inv = s.reciprocal();

      check(inv.valuation).equals(RationalNumber(-1, 2));
      check(inv.poleOrder).equals(FractionNumber.half);
      check(inv.coefficients[RationalNumber(-1, 2)]).equals(IntegerNumber.one);
      check(inv.coefficients[FractionNumber.half])
          .equals(IntegerNumber.negativeOne);

      final deriv = s.derivative();
      check(deriv.coefficients[RationalNumber(-1, 2)])
          .equals(FractionNumber.half);
      final integ = deriv.integrate();
      check(integ.coefficients[FractionNumber.half]).equals(IntegerNumber.one);

      final zero = PuiseuxSeries(
        'x',
        IntegerNumber.zero,
        const {},
        IntegerNumber.of(2),
      );
      check(() => zero.valuation).throws<StateError>();
      check(zero.reciprocal).throws<UnsupportedError>();
      check(
        () =>
            (IntegerNumber.one / x).toPuiseuxSeries('x', order: 2).integrate(),
      ).throws<UnsupportedError>();
    });
  });

  group('PuiseuxSeries expansion', () {
    test('expands fractional powers of analytic functions', () {
      final sqrtSin = Expr.parse('sqrt(sin(x))').toPuiseuxSeries('x', order: 3);
      check(sqrtSin.coefficients[FractionNumber.half])
          .equals(IntegerNumber.one);
      check(sqrtSin.coefficients[RationalNumber(5, 2)])
          .equals(RationalNumber(-1, 12));

      final invSqrtSin = Expr.parse('sin(x)^(-1/2)')
          .toPuiseuxSeries('x', order: 2);
      check(invSqrtSin.coefficients[RationalNumber(-1, 2)])
          .equals(IntegerNumber.one);
      check(invSqrtSin.coefficients[RationalNumber(3, 2)])
          .equals(RationalNumber(1, 12));
    });

    test('expands transcendental compositions with fractional series', () {
      final sinSqrt = Expr.parse('sin(sqrt(x))').toPuiseuxSeries('x', order: 2);
      check(sinSqrt.coefficients[FractionNumber.half])
          .equals(IntegerNumber.one);
      check(sinSqrt.coefficients[RationalNumber(3, 2)])
          .equals(RationalNumber(-1, 6));

      final expSqrt = Expr.parse('exp(sqrt(x))').toPuiseuxSeries('x', order: 2);
      check(expSqrt.coefficients[IntegerNumber.zero]).equals(IntegerNumber.one);
      check(expSqrt.coefficients[FractionNumber.half])
          .equals(IntegerNumber.one);
      check(expSqrt.coefficients[IntegerNumber.one])
          .equals(FractionNumber.half);
      check(expSqrt.coefficients[RationalNumber(3, 2)])
          .equals(RationalNumber(1, 6));

      final lnOnePlusSqrt = Expr.parse('ln(1 + sqrt(x))')
          .toPuiseuxSeries('x', order: 2);
      check(lnOnePlusSqrt.coefficients[FractionNumber.half])
          .equals(IntegerNumber.one);
      check(lnOnePlusSqrt.coefficients[IntegerNumber.one])
          .equals(RationalNumber(-1, 2));
      check(lnOnePlusSqrt.coefficients[RationalNumber(3, 2)])
          .equals(RationalNumber(1, 3));
    });

    test('handles variable fractional powers and rational cancellations', () {
      final varPow = Expr.parse('(1 + sqrt(x))^(1 / sqrt(x))')
          .toPuiseuxSeries('x', order: 1);
      check(varPow.coefficients[IntegerNumber.zero]).equals(Constant.e);
      check(varPow.coefficients[FractionNumber.half])
          .equals(-(Constant.e * FractionNumber.half).simplify());
    });
  });

  group('PuiseuxSeries limit integration', () {
    test('resolves fractional branch-point limits cleanly', () {
      check(
        Expr.parse('(sqrt(x + x^2) - sqrt(x)) / x^(3/2)')
            .limit('x', 0, direction: LimitDirection.fromAbove),
      ).equals(FractionNumber.half);

      check(
        Expr.parse('sin(sqrt(x)) / sqrt(x)')
            .limit('x', 0, direction: LimitDirection.fromAbove),
      ).equals(IntegerNumber.one);

      check(
        Expr.parse('(1 + sqrt(x))^(1 / sqrt(x))')
            .limit('x', 0, direction: LimitDirection.fromAbove),
      ).equals(Constant.e);

      check(
        Expr.parse('1 / sqrt(x)')
            .limit('x', 0, direction: LimitDirection.fromAbove),
      ).equals(Constant.infinity);
    });

    test('supports subtraction, unary negation, division, zero powers, and odd denominator check', () {
      final s1 = Expr.parse('sqrt(x) + x').toPuiseuxSeries('x', order: 2);
      final s2 = Expr.parse('x + x^(3/2)').toPuiseuxSeries('x', order: 2);
      check((-s1).coefficients[FractionNumber.half])
          .equals(IntegerNumber.negativeOne);
      check((s1 - s2).coefficients[RationalNumber(3, 2)])
          .equals(IntegerNumber.negativeOne);
      check((s1 / s1).coefficients[IntegerNumber.zero])
          .equals(IntegerNumber.one);
      check(s1.hasOnlyOddDenominators).isFalse;
      check(
        Expr.parse('x^(1/3)')
            .toPuiseuxSeries('x', order: 2)
            .hasOnlyOddDenominators,
      ).isTrue;

      final zeroS = PuiseuxSeries(
        'x',
        IntegerNumber.zero,
        const {},
        RationalNumber(2, 1),
      );
      check(
        zeroS.powRational(IntegerNumber.zero).coefficients[IntegerNumber.zero],
      ).equals(IntegerNumber.one);
      check(() => zeroS.powRational(IntegerNumber.negativeOne))
          .throws<UnsupportedError>();
      check(zeroS.powRational(FractionNumber.half).coefficients.isEmpty).isTrue;
      check(s1.scale(IntegerNumber.zero).coefficients.isEmpty).isTrue;
      check(zeroS.pow(const Variable('a')).coefficients.isEmpty).isTrue;
      check(() => zeroS.pow(const RealNumber(-1.0))).throws<UnsupportedError>();
      check(() => s1.pow(const Variable('a'))).throws<UnsupportedError>();
      final unitS = Expr.parse('1 + x^(1/2)').toPuiseuxSeries('x', order: 2);
      check(
        unitS
            .pow(const Variable('a'))
            .coefficients[FractionNumber.half]!
            .expand()
            .simplify(),
      ).equals(const Variable('a'));
      check(
        Pow.of(
          const Variable('x') - const Variable('x'),
          const Variable('a'),
        ).toPuiseuxSeries('x', order: 2).coefficients[IntegerNumber.zero],
      ).isNotNull();
    });

    test(
      'avoids collision when expanding around a parameter named _puiseux_y',
      () {
        const x = Variable('x');
        const p = Variable('_puiseux_y');
        final series = Fn.sin(p + Pow.of(x, FractionNumber.half))
            .toPuiseuxSeries('x', order: 1);
        check(series.coefficients[IntegerNumber.zero]).equals(Fn.sin(p));
        check(series.coefficients[FractionNumber.half]).equals(Fn.cos(p));
      },
    );

    test('handles zero-series products, non-positive orders, shifts, and compatibility checks', () {
      const x = Variable('x');
      final s1 = Expr.parse('sqrt(x) + x').toPuiseuxSeries('x', order: 2);
      final zeroSmall = PuiseuxSeries(
        'x',
        IntegerNumber.zero,
        const {},
        RationalNumber(1, 2),
      );
      final zeroOrder = PuiseuxSeries(
        'x',
        IntegerNumber.zero,
        const {},
        IntegerNumber.zero,
      );

      check((zeroSmall * s1).order).equals(RationalNumber(1, 2));
      check((s1 * zeroSmall).order).equals(RationalNumber(1, 2));
      check(() => zeroSmall.powRational(FractionNumber.negativeHalf))
          .throws<UnsupportedError>();
      check(zeroOrder.powRational(FractionNumber.half).order)
          .equals(IntegerNumber.zero);
      check(s1.pow(FractionNumber.half).valuation).equals(RationalNumber(1, 4));
      check(zeroOrder.derivative().order).equals(IntegerNumber.zero);
      check(s1.integrate(constant: IntegerNumber.of(5)).constantTerm)
          .equals(IntegerNumber.of(5));

      final shifted = (x - IntegerNumber.one)
          .pow(FractionNumber.half)
          .toPuiseuxSeries('x', point: IntegerNumber.one, order: 2);
      check(shifted.toExpr(includeOrder: false))
          .equals(Pow.of(x - IntegerNumber.one, FractionNumber.half));

      check(
        () =>
            s1 +
            PuiseuxSeries('y', IntegerNumber.zero, const {}, IntegerNumber.two),
      ).throws<ArgumentError>();
      check(
        () =>
            s1 +
            PuiseuxSeries('x', IntegerNumber.one, const {}, IntegerNumber.two),
      ).throws<ArgumentError>();
    });

    test('handles zero-base, non-rational, and composition edge cases', () {
      const x = Variable('x');
      check(
        () => expandSeriesForLimit(
          Pow.of(x, FractionNumber.half),
          'x',
          2,
          Assumptions.none,
          requireOddDenominators: true,
        ),
      ).throws<UnsupportedError>();

      final zeroProd =
          (Pow.of(x, IntegerNumber.of(5)) *
                  Fn.sin(Pow.of(x, FractionNumber.half)))
              .toPuiseuxSeries('x', order: 2);
      check(zeroProd.isZero).isTrue;

      final zeroDiffProd =
          ((Fn.sin(Pow.of(x, FractionNumber.half)) -
                      Pow.of(x, FractionNumber.half)) *
                  Fn.cos(Pow.of(x, FractionNumber.half)))
              .toPuiseuxSeries('x', order: 1);
      check(zeroDiffProd.isZero).isTrue;

      check(() => Pow.of(IntegerNumber.zero, x).toPuiseuxSeries('x', order: 2))
          .throws<UnsupportedError>();

      final highZeroPow = Pow.of(
        Pow.of(x, IntegerNumber.of(30)) + Pow.of(x, IntegerNumber.of(31)),
        FractionNumber.half,
      ).toPuiseuxSeries('x', order: 2);
      check(highZeroPow.isZero).isTrue;

      final irrationalPow = Pow.of(
        IntegerNumber.one + Pow.of(x, FractionNumber.half),
        Constant.pi,
      ).toPuiseuxSeries('x', order: 2);
      check(
        irrationalPow.coefficients[FractionNumber.half]!.expand().simplify(),
      ).equals(Constant.pi);

      final posVarPow = Expr.parse('(1 + sqrt(x))^sqrt(x)')
          .toPuiseuxSeries('x', order: 2);
      check(posVarPow.coefficients[IntegerNumber.zero])
          .equals(IntegerNumber.one);
      check(posVarPow.coefficients[IntegerNumber.one])
          .equals(IntegerNumber.one);

      final lnMulti = Fn.ln(
        IntegerNumber.one + Pow.of(x, FractionNumber.half) + x,
      ).toPuiseuxSeries('x', order: 2);
      check(lnMulti.coefficients[IntegerNumber.one])
          .equals(FractionNumber.half);

      final nonIntOrdConst = expandToPuiseuxSeries(
        Fn.sin(IntegerNumber.one + Pow.of(x, IntegerNumber.of(5))),
        'x',
        IntegerNumber.zero,
        RationalNumber(3, 2),
      );
      check(nonIntOrdConst.coefficients[IntegerNumber.zero])
          .equals(Fn.sin(IntegerNumber.one));

      check(
        () => Fn.tan(
          Constant.pi / IntegerNumber.two + Pow.of(x, FractionNumber.half),
        ).toPuiseuxSeries('x', order: 2),
      ).throws<UnsupportedError>();

      final zeroOuter = Fn.floor(
        FractionNumber.half + Pow.of(x, FractionNumber.half),
      ).toPuiseuxSeries('x', order: 2);
      check(zeroOuter.isZero).isTrue;

      final withConst = (IntegerNumber.one + Pow.of(x, FractionNumber.half))
          .toPuiseuxSeries('x', order: 2);
      check(withConst.toExpr()).equals(
        (IntegerNumber.one + Pow.of(x, FractionNumber.half) + OrderTerm('x', 2))
            .simplify(),
      );

      check(
        () => Fn.besselJ(
          IntegerNumber.two,
          Pow.of(x, FractionNumber.half),
        ).toPuiseuxSeries('x', order: 2),
      ).throws<UnsupportedError>();
    });
  });
}
