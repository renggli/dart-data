import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/hermite.dart';
import 'package:data/src/symbolic/poly/bridge.dart';
import 'package:data/src/symbolic/poly/univariate.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Hermite reduction', () {
    test(
      'separates rational antiderivative from repeated quadratic denominators',
      () {
        final numQ = PolyQ([IntegerNumber.one]); // 1
        final denQ = PolyQ([
          IntegerNumber.one,
          IntegerNumber.zero,
          IntegerNumber.one,
        ]); // x^2 + 1
        final res = hermiteReduce(numQ, denQ * denQ, 'x');

        check(res.den).equals(denQ);
        final recomposed =
            (res.rationalPart.derivative('x') +
                    polyQToExpr(res.num, 'x') / polyQToExpr(res.den, 'x'))
                .cancel();
        check((recomposed - Expr.parse('1 / (x^2 + 1)^2')).cancel())
            .equals(IntegerNumber.zero);
      },
    );

    test(
      'integrates high-multiplicity mixed rational functions via hermiteReduce',
      () {
        final expr = Expr.parse('(x^3 + 2) / ((x - 1)^2 * (x^2 + 1)^2)');
        final antideriv = expr.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        final residual = (antideriv.derivative('x') - expr).cancel();
        check(residual).equals(IntegerNumber.zero);
      },
    );

    test('integrates square-free cubic and quartic rational denominators', () {
      for (final source in [
        '(3*x^2 + 1) / (x^3 + x + 1)',
        '1 / ((x^2 + 1) * (x^2 + 2))',
        '(2*x + 5) / (x^2 - 2)',
      ]) {
        final expr = Expr.parse(source);
        final antideriv = expr.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        final diff = (antideriv.derivative('x') - expr).cancel();
        check(diff).equals(IntegerNumber.zero);
      }
    });
  });

  group('Mixed transcendental, Chebyshev trig, and damped Ei integrals', () {
    test(
      'integrates Chebyshev shift-angle trig products without expansion',
      () {
        final expr = Expr.parse('sin(101*x) * sin(x)^99');
        final antideriv = expr.integrate('x');
        check(antideriv.anyNode((n) => n is Integral)).isFalse;
        final numericCheck = (antideriv.derivative('x') - expr).evaluate(
          context: {'x': 0.37},
        );
        check(numericCheck.abs()).isLessThan(1e-10);
      },
    );

    test('integrates exp(x) times mixed transcendental sums', () {
      final expr = Expr.parse('exp(x) * (ln(1 + x^2) - 2*atan(x)*(1 + x))');
      final antideriv = expr.integrate('x');
      check(antideriv.anyNode((n) => n is Integral)).isFalse;
      final residual = (antideriv.derivative('x') - expr).expand().simplify();
      check(residual).equals(IntegerNumber.zero);
    });

    test(
      'integrates trig sum-to-product and (cos - sin) / F(sin(2x)) forms',
      () {
        final sumDiff = Expr.parse('sin(x + sin(x)) - sin(x - sin(x))');
        final sumDiffInt = sumDiff.integrate('x');
        check(sumDiffInt.anyNode((n) => n is Integral)).isFalse;
        check(
          (sumDiffInt.derivative('x') - sumDiff)
              .evaluate(context: {'x': 0.45})
              .abs(),
        ).isLessThan(1e-10);

        final sin2x = Expr.parse('(cos(x) - sin(x)) / (2 + sin(2*x))');
        final sin2xInt = sin2x.integrate('x');
        check(sin2xInt.anyNode((n) => n is Integral)).isFalse;
        check(
          (sin2xInt.derivative('x') - sin2x)
              .evaluate(context: {'x': 0.45})
              .abs(),
        ).isLessThan(1e-10);
      },
    );

    test('integrates damped trig-over-x into complex Ei form', () {
      final expr = Expr.parse('sin(3*x) * exp(-2*x) / x');
      final antideriv = expr.integrate('x');
      check(antideriv.anyNode((n) => n is Integral)).isFalse;
      final dv = antideriv
          .derivative('x')
          .evaluateComplex(context: {'x': const Complex(0.7, 0)});
      final target = expr.evaluateComplex(
        context: {'x': const Complex(0.7, 0)},
      );
      check((dv.a - target.a).abs()).isLessThan(1e-10);
      check((dv.b - target.b).abs()).isLessThan(1e-10);
    });

    test('handles degenerate, quotient, and error cases in hermiteReduce', () {
      check(() => hermiteReduce(PolyQ.one, PolyQ.zero, 'x'))
          .throws<ArgumentError>();
      final zeroNum = hermiteReduce(
        PolyQ.zero,
        PolyQ([IntegerNumber.one, IntegerNumber.one]),
        'x',
      );
      check(zeroNum.rationalPart).equals(IntegerNumber.zero);
      check(zeroNum.num).equals(PolyQ.zero);
      check(zeroNum.den).equals(PolyQ.one);

      final exactDiv = hermiteReduce(
        PolyQ([
          IntegerNumber.negativeOne,
          IntegerNumber.zero,
          IntegerNumber.one,
        ]),
        PolyQ([IntegerNumber.negativeOne, IntegerNumber.one]),
        'x',
      );
      check(exactDiv.num).equals(PolyQ.zero);
      check(
        (exactDiv.rationalPart.derivative('x') - Expr.parse('x + 1')).cancel(),
      ).equals(IntegerNumber.zero);

      check(() => integrateSquareFreeRational(PolyQ.one, PolyQ.zero, 'x'))
          .throws<ArgumentError>();
      final polyOnly = integrateSquareFreeRational(
        PolyQ([IntegerNumber.zero, IntegerNumber.two]),
        PolyQ.one,
        'x',
      );
      check(polyOnly).equals(Pow.of(const Variable('x'), IntegerNumber.two));

      final logLin = integrateSquareFreeRational(
        PolyQ([IntegerNumber.of(3)]),
        PolyQ([IntegerNumber.two, IntegerNumber.one]),
        'x',
      );
      check(logLin).isNotNull();

      final rothstein = integrateSquareFreeRational(
        PolyQ([IntegerNumber.of(4), IntegerNumber.zero, IntegerNumber.of(2)]),
        PolyQ([
          IntegerNumber.negativeOne,
          IntegerNumber.zero,
          IntegerNumber.zero,
          IntegerNumber.one,
        ]),
        'x',
      );
      check(rothstein).isNotNull();
      final badDisc = integrateSquareFreeRational(
        PolyQ([IntegerNumber.one]),
        PolyQ([IntegerNumber.one, IntegerNumber.zero, IntegerNumber.one]),
        'x',
      );
      check(badDisc).isNotNull();

      // Multi-factor Hermite reduction with quotient remainder, irrational
      // quadratic discriminant, and degree-3 constant-ratio logarithmic case.
      final multiFactor = Expr.parse('(x^5 + 1) / ((x - 1)^2 * (x + 1)^3)')
          .integrate('x');
      check(multiFactor.anyNode((n) => n is Integral)).isFalse;
      check(
        (multiFactor.derivative('x').evaluate(context: const {'x': 2.0}) -
                33.0 / 27.0)
            .abs(),
      ).isLessThan(1e-10);

      final irratQuad = integrateSquareFreeRational(
        PolyQ([IntegerNumber.one]),
        PolyQ([IntegerNumber.of(-2), IntegerNumber.zero, IntegerNumber.one]),
        'x',
      );
      check(irratQuad).isNotNull();

      final logDer = integrateSquareFreeRational(
        PolyQ([IntegerNumber.zero, IntegerNumber.zero, IntegerNumber.of(6)]),
        PolyQ([
          IntegerNumber.of(-2),
          IntegerNumber.zero,
          IntegerNumber.zero,
          IntegerNumber.one,
        ]),
        'x',
      );
      check(logDer).isNotNull();
    });

    test('handles mixed-multiplicity factors, post-reduction quotients, and Rothstein-Trager degree-4 splits', () {
      // Two distinct factors with multiplicities 2 and 3 (triggers _polyQPow with exp=3).
      final lin = PolyQ([IntegerNumber.negativeOne, IntegerNumber.one]);
      final quad = PolyQ([
        IntegerNumber.one,
        IntegerNumber.zero,
        IntegerNumber.one,
      ]);
      final denMixed = lin * lin * quad * quad * quad;
      final mixedRes = hermiteReduce(
        PolyQ([IntegerNumber.one, IntegerNumber.zero, IntegerNumber.one]),
        denMixed,
        'x',
      );
      final mixedDeriv =
          (mixedRes.rationalPart.derivative('x') +
                  polyQToExpr(mixedRes.num, 'x') /
                      polyQToExpr(mixedRes.den, 'x'))
              .cancel();
      check(
        (mixedDeriv - Expr.parse('(x^2 + 1) / ((x - 1)^2 * (x^2 + 1)^3)'))
            .cancel(),
      ).equals(IntegerNumber.zero);

      // curNum degree >= squareFreeDen.degree after Hermite step: x^3 / (x^2 + 1)^2
      final degStepRes = hermiteReduce(
        PolyQ([
          IntegerNumber.zero,
          IntegerNumber.zero,
          IntegerNumber.zero,
          IntegerNumber.one,
        ]),
        quad * quad,
        'x',
      );
      final degStepDeriv =
          (degStepRes.rationalPart.derivative('x') +
                  polyQToExpr(degStepRes.num, 'x') /
                      polyQToExpr(degStepRes.den, 'x'))
              .cancel();
      check((degStepDeriv - Expr.parse('x^3 / (x^2 + 1)^2')).cancel())
          .equals(IntegerNumber.zero);

      // Degree-4 unsplit product (x^2 + x + 1)(x^2 + 2x + 2) resolved by Rothstein-Trager.
      final rtNum = PolyQ([
        IntegerNumber.of(6),
        IntegerNumber.of(14),
        IntegerNumber.of(13),
        IntegerNumber.of(6),
      ]);
      final rtDen = PolyQ([
        IntegerNumber.of(2),
        IntegerNumber.of(4),
        IntegerNumber.of(5),
        IntegerNumber.of(3),
        IntegerNumber.one,
      ]);
      final rtRes = integrateSquareFreeRational(rtNum, rtDen, 'x');
      check(rtRes).isNotNull();
      final rtDiff =
          (rtRes!.derivative('x') -
                  Expr.parse(
                    '(6*x^3 + 13*x^2 + 14*x + 6) / (x^4 + 3*x^3 + 5*x^2 + 4*x + 2)',
                  ))
              .cancel();
      check(rtDiff).equals(IntegerNumber.zero);
    });

    test('reduces parametric and transcendental-constant repeated denominators via hermiteReduceExpr', () {
      for (final (source, env) in const [
        (
          'ln(2) * (-120 * x^2 + 240 * x^3 - 40 * x^4 + e * (24 - 24 * x^2 - 16 * x^3)) / (225 * x^2 - 150 * x^3 + 25 * x^4 + e * (-30 * x - 20 * x^2 + 10 * x^3) + exp(2) * (1 + 2 * x + x^2))',
          {'x': 1.4},
        ),
        (
          '(10602576 - 29160 * x + 23328 * ln(ln(12)) - 2916 * x^2 + 2916 * ln(ln(12))^2) / (1 - 1454 * x + 528531 * x^2 - 1454 * x^3 + x^4 + ln(ln(12))^4 + ln(ln(12)) * (-4 + 2904 * x + 2904 * x^2 - 4 * x^3) + ln(ln(12))^2 * (6 - 1446 * x + 6 * x^2) + ln(ln(12))^3 * (-4 - 4 * x))',
          {'x': 1.7},
        ),
        ('(a * x^2 - a * b^2) / (x^2 + b^2)^2', {'x': 1.2, 'a': 3.0, 'b': 2.0}),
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

    test('returns null promptly in hermiteReduceExpr for square-free parametric denominators', () {
      final numExpr = Expr.parse(
        '(147*x^4-504*x^3+432*x^2+12)*exp(4)^2+(-392*x^5+1344*x^4-1152*x^3)*exp(4)+245*x^6-840*x^5+720*x^4',
      );
      final denExpr = Expr.parse(
        '(49*x^5-168*x^4+144*x^3-7*x^2+12*x)*exp(4)^2+(-98*x^6+336*x^5-288*x^4)*exp(4)+49*x^7-168*x^6+144*x^5',
      );
      check(hermiteReduceExpr(numExpr, denExpr, 'x')).isNull;
    });
  });
}
