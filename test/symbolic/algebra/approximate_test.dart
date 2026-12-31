import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Numeric approximation of numbers and constants', () {
    test('converts RationalNumber and preserves RealNumber', () {
      check(IntegerNumber.of(5).approximate()).equals(const RealNumber(5.0));
      check(FractionNumber.half.approximate()).equals(const RealNumber(0.5));
      check(const RealNumber(1.25).approximate())
          .equals(const RealNumber(1.25));
    });

    test('converts ComplexNumber components to RealNumber', () {
      final c = ComplexNumber.of(
        IntegerNumber.of(3),
        RationalNumber.of(BigInt.one, BigInt.from(4)),
      );
      final approx = c.approximate();
      check(approx).isA<ComplexNumber>();
      final ac = approx as ComplexNumber;
      check(ac.real).equals(const RealNumber(3.0));
      check(ac.imaginary).equals(const RealNumber(0.25));
    });

    test(
      'evaluates mathematical constants and preserves special constants',
      () {
        check((Constant.pi.approximate() as RealNumber).value)
            .isCloseTo(math.pi, 1e-15);
        check((Constant.e.approximate() as RealNumber).value)
            .isCloseTo(math.e, 1e-15);
        check(Constant.infinity.approximate()).equals(Constant.infinity);
        check(Constant.undefined.approximate()).equals(Constant.undefined);

        const nanConst = Constant('nan', Complex.nan);
        check(nanConst.approximate()).equals(Constant.undefined);

        const infComplexConst = Constant(
          'inf_c',
          Complex(1.0, double.infinity),
        );
        check(infComplexConst.approximate()).equals(Constant.undefined);

        const complexConst = Constant('omega', Complex(1.5, 2.5));
        check(complexConst.approximate()).equals(
          ComplexNumber.of(const RealNumber(1.5), const RealNumber(2.5)),
        );
      },
    );

    test('substitutes bindings before approximation', () {
      final expr = Expr.parse('pi * x + y / 4');
      final approx = expr.approximate(
        bindings: {'x': IntegerNumber.two, 'y': IntegerNumber.of(3)},
      );
      check(approx).isA<RealNumber>();
      check((approx as RealNumber).value).isCloseTo(2 * math.pi + 0.75, 1e-12);
    });
  });

  group(
    'Numeric approximation of composite and transcendental expressions',
    () {
      test('folds closed expressions with unary functions', () {
        check((Expr.parse('sin(1)').approximate() as RealNumber).value)
            .isCloseTo(math.sin(1.0), 1e-12);
        check((Expr.parse('cos(1)').approximate() as RealNumber).value)
            .isCloseTo(math.cos(1.0), 1e-12);
        check((Expr.parse('tan(1)').approximate() as RealNumber).value)
            .isCloseTo(math.tan(1.0), 1e-12);
        check((Expr.parse('asin(1/2)').approximate() as RealNumber).value)
            .isCloseTo(math.asin(0.5), 1e-12);
        check((Expr.parse('acos(1/2)').approximate() as RealNumber).value)
            .isCloseTo(math.acos(0.5), 1e-12);
        check((Expr.parse('atan(1)').approximate() as RealNumber).value)
            .isCloseTo(math.atan(1.0), 1e-12);
        check((Expr.parse('sinh(1)').approximate() as RealNumber).value)
            .isCloseTo((math.exp(1.0) - math.exp(-1.0)) / 2, 1e-12);
        check((Expr.parse('cosh(1)').approximate() as RealNumber).value)
            .isCloseTo((math.exp(1.0) + math.exp(-1.0)) / 2, 1e-12);
        check(
          (Expr.parse('tanh(1)').approximate() as RealNumber).value,
        ).isCloseTo(
          (math.exp(1.0) - math.exp(-1.0)) / (math.exp(1.0) + math.exp(-1.0)),
          1e-12,
        );
        check((Fn.asinh(IntegerNumber.one).approximate() as RealNumber).value)
            .isCloseTo(math.log(1.0 + math.sqrt(2.0)), 1e-12);
        check((Fn.acosh(IntegerNumber.two).approximate() as RealNumber).value)
            .isCloseTo(math.log(2.0 + math.sqrt(3.0)), 1e-12);
        check((Fn.atanh(FractionNumber.half).approximate() as RealNumber).value)
            .isCloseTo(0.5 * math.log(3.0), 1e-12);
        check((Fn.ln(IntegerNumber.two).approximate() as RealNumber).value)
            .isCloseTo(math.ln2, 1e-12);
        check((Fn.erf(IntegerNumber.one).approximate() as RealNumber).value)
            .isCloseTo(0.8427007929497149, 1e-7);
        check((Fn.erfc(IntegerNumber.one).approximate() as RealNumber).value)
            .isCloseTo(1.0 - 0.8427007929497149, 1e-7);
        check((Fn.gamma(FractionNumber.half).approximate() as RealNumber).value)
            .isCloseTo(math.sqrt(math.pi), 1e-12);
        check(
          (Fn.lambertW(IntegerNumber.one).approximate() as RealNumber).value,
        ).isCloseTo(0.5671432904097838, 1e-12);
        final symW = Fn.lambertW(
          const Variable('x'),
          IntegerNumber.negativeOne,
        ).approximate();
        check(
          symW,
        ).equals(Fn.lambertW(const Variable('x'), IntegerNumber.negativeOne));
        check(Expr.parse(symW.toString())).equals(symW);
      });

      test('evaluates complex-valued unary and power expressions', () {
        // Negative base with fractional exponent in _approximatePow
        final negPow = Pow.of(
          IntegerNumber.of(-2),
          FractionNumber.third,
        ).approximate();
        check(negPow).isA<ComplexNumber>();
        final np = negPow as ComplexNumber;
        check(np.real.toDouble())
            .isCloseTo(math.pow(2, 1 / 3) * math.cos(math.pi / 3), 1e-12);
        check(np.imaginary.toDouble())
            .isCloseTo(math.pow(2, 1 / 3) * math.sin(math.pi / 3), 1e-12);

        // Overflow in negative base fractional power returns Constant.undefined
        final overflowPow = Pow.of(
          const RealNumber(-1e200),
          const RealNumber(200.5),
        ).approximate();
        check(overflowPow).equals(Constant.undefined);
        check(
          Pow.of(IntegerNumber.zero, IntegerNumber.negativeOne).approximate(),
        ).equals(Constant.undefined);

        // Unary function where real evaluation is NaN but complex evaluation succeeds
        final lnNeg1 = Fn.ln(IntegerNumber.negativeOne).approximate();
        check(lnNeg1).isA<ComplexNumber>();
        check((lnNeg1 as ComplexNumber).imaginary.toDouble())
            .isCloseTo(math.pi, 1e-12);

        // Unary function on ComplexNumber producing ComplexNumber
        final sinComplex = Fn.sin(
          ComplexNumber.of(IntegerNumber.one, IntegerNumber.one),
        ).approximate();
        check(sinComplex).isA<ComplexNumber>();

        // Unary function on ComplexNumber producing real result (im == 0)
        final absComplex = Fn.abs(
          ComplexNumber.of(IntegerNumber.of(3), IntegerNumber.of(4)),
        ).approximate();
        check(absComplex).equals(const RealNumber(5.0));

        // Unary function where complex evaluation is NaN or infinite
        final badUnary = Fn.gamma(
          ComplexNumber.of(IntegerNumber.negativeOne, IntegerNumber.zero),
        ).approximate();
        check(badUnary).equals(Constant.undefined);

        final infUnary = Fn.sinh(
          ComplexNumber.of(const RealNumber(1000.0), IntegerNumber.one),
        ).approximate();
        check(infUnary).equals(Constant.undefined);
      });

      test('evaluates BinaryExpr (Beta) for real and symbolic inputs', () {
        final realBeta = Fn.beta(
          FractionNumber.half,
          FractionNumber.half,
        ).approximate();
        check(realBeta).isA<RealNumber>();
        check((realBeta as RealNumber).value).isCloseTo(math.pi, 1e-10);

        final nanBeta = Fn.beta(
          IntegerNumber.zero,
          IntegerNumber.one,
        ).approximate();
        check(nanBeta).equals(Constant.undefined);

        final symBeta = Fn.beta(const Variable('x'), Constant.pi).approximate();
        check(symBeta)
            .isA<Call>()
            .has('id', (Call c) => c.id)
            .equals(FunctionId.beta);
        check((symBeta as Call).args[0]).isA<RealNumber>();
      });

      test(
        'approximates Piecewise, RelationalExpr, Integral, and OrderTerm',
        () {
          final rel = Relational.lessThan(
            Constant.pi,
            IntegerNumber.of(4),
          ).approximate();
          check(rel).equals(IntegerNumber.one);

          final pw = Piecewise([
            (
              relation: Relational.lessThan(const Variable('x'), Constant.pi),
              expr: FractionNumber.half,
            ),
          ], otherwise: Constant.e).approximate();
          check(pw).isA<Piecewise>();

          final defInt = Integral(
            const Variable('x'),
            'x',
            lower: IntegerNumber.zero,
            upper: IntegerNumber.two,
          ).approximate();
          check(defInt).isA<RealNumber>();
          check((defInt as RealNumber).value).isCloseTo(2.0, 1e-10);

          final symInt = Integral(
            const Variable('x') * Constant.pi,
            'x',
          ).approximate();
          check(symInt).isA<Integral>();

          final symPow = Pow.of(const Variable('x'), Constant.pi).approximate();
          check(symPow).isA<Pow>();

          final symUnary = Fn.sin(const Variable('x')).approximate();
          check(symUnary)
              .isA<Call>()
              .has('id', (Call c) => c.id)
              .equals(FunctionId.sin);

          final ord = OrderTerm('x', 3);
          check(ord.approximate()).equals(ord);

          final largeGammaRatio = Expr.parse('gamma(1000.5) / gamma(999.2)')
              .approximate();
          check(largeGammaRatio).isA<RealNumber>();
          check((largeGammaRatio as RealNumber).value)
              .isCloseTo(7936.570631156124, 1e-9);

          check(Expr.parse('gamma(10000) / gamma(9999)').approximate())
              .equals(const RealNumber(9999.0));
        },
      );
    },
  );

  group('Rationalization via continued fractions', () {
    test('recovers exact fractions from RealNumber and ComplexNumber', () {
      check(const RealNumber(0.0).rationalize()).equals(IntegerNumber.zero);
      check(const RealNumber(-0.75).rationalize())
          .equals(RationalNumber(-3, 4));
      check(const RealNumber(0.3333333333333333).rationalize())
          .equals(FractionNumber.third);
      check(const RealNumber(3.5).rationalize(tolerance: 0.0))
          .equals(RationalNumber(7, 2));

      // Respects maxDenominator bound
      check(const RealNumber(math.pi).rationalize(maxDenominator: 10))
          .equals(RationalNumber(22, 7));

      // ComplexNumber with both RealNumber and RationalNumber components
      final c1 = ComplexNumber.of(
        const RealNumber(0.5),
        const RealNumber(-0.25),
      ).rationalize();
      check(c1).equals(
        ComplexNumber.of(
          FractionNumber.half,
          RationalNumber.of(-BigInt.one, BigInt.from(4)),
        ),
      );

      final c2 = ComplexNumber.of(
        FractionNumber.half,
        const RealNumber(0.25),
      ).rationalize();
      check(
        c2,
      ).equals(ComplexNumber.of(FractionNumber.half, FractionNumber.quarter));
    });

    test(
      'rationalizes composite expressions and leaves symbolic leaves intact',
      () {
        final expr = Add.of([
          Mul.of([const RealNumber(0.5), const Variable('x')]),
          const RealNumber(0.125),
          Constant.pi,
          OrderTerm('x', 4),
        ]);
        final rat = expr.rationalize();
        check(rat.anyNode((n) => n is RealNumber)).isFalse;
        check(rat.anyNode((n) => n == FractionNumber.half)).isTrue;
        check(rat.anyNode((n) => n == RationalNumber(1, 8))).isTrue;
      },
    );

    test('approximates binary special functions with complex operands', () {
      final z = ComplexNumber(const RealNumber(1.5), const RealNumber(0.5));
      const w = RealNumber(0.5);

      check(Fn.beta(z, w).approximate()).isA<ComplexNumber>();
      check(Fn.binomial(z, w).approximate()).isA<ComplexNumber>();
      check(Fn.upperGamma(w, z).approximate()).isA<ComplexNumber>();

      // Multi-variable substitution on non-Add/Mul/Pow/Call nodes
      const x = Variable('x');
      const y = Variable('y');
      check(
        Relational.lessThan(x, y).approximate(
          bindings: const {'x': RealNumber(1.0), 'y': RealNumber(2.0)},
        ),
      ).equals(IntegerNumber.one);

      // Pow with rational base and fractional exponent
      check(Pow.raw(IntegerNumber.of(4), FractionNumber.half).approximate())
          .equals(const RealNumber(2.0));

      // RootSum yielding complex value and RootSum with free variables
      final complexRootSum = RootSum(
        x * x + IntegerNumber.one,
        'x',
        x + ComplexNumber.i,
      ).approximate();
      check(complexRootSum).isA<ComplexNumber>();
      final symRootSum = RootSum(
        x * x - const Variable('a'),
        'x',
        x,
      ).approximate();
      check(symRootSum).isA<RootSum>();

      // Log-space approximation of large factorial and binomial products
      final factProd = (Fn.factorial(IntegerNumber.of(150)) * Constant.pi)
          .approximate();
      check(factProd).isA<RealNumber>();
      final binomProd =
          (Fn.binomial(IntegerNumber.of(2002), IntegerNumber.of(1001)) /
                  Fn.gamma(IntegerNumber.of(300)))
              .approximate();
      check(binomProd).isA<RealNumber>();
      check(Fn.ellipticF(z, w).approximate()).isA<ComplexNumber>();

      // Domain-crossed real binary special function falls back to ComplexNumber
      check(
        Fn.ellipticF(
          const RealNumber(1.0),
          const RealNumber(2.0),
        ).approximate(),
      ).isA<ComplexNumber>();
    });

    test('simplifies special functions with floating-point complex inputs', () {
      final z = ComplexNumber(const RealNumber(0.5), const RealNumber(0.25));
      const w = RealNumber(0.5);

      check(Fn.erf(z).simplify()).isA<ComplexNumber>();
      check(Fn.gamma(z).simplify()).isA<ComplexNumber>();
      check(Fn.besselJ(w, z).simplify()).isA<ComplexNumber>();
      check(Fn.beta(z, w).simplify()).isA<ComplexNumber>();
      check(Fn.ellipticF(z, w).simplify()).isA<ComplexNumber>();
      check(Fn.lambertW(z).simplify()).isA<ComplexNumber>();
    });

    test(
      'parses, formats, simplifies, and approximates EllipticPi and Atan2',
      () {
        final piParsed = Expr.parse('ellipticPi(0, x, k)');
        check(piParsed.simplify()).equals(Expr.parse('ellipticF(x, k)'));
        check(Expr.parse('ellipticPi(n, 0, k)').simplify())
            .equals(IntegerNumber.zero);

        final piFull = Expr.parse('ellipticPi(0.3, 0.8, 0.5)');
        check(piFull.approximate()).isA<RealNumber>();
        check(piFull.toString()).equals('ellipticPi(0.3, 0.8, 0.5)');
        check(piFull.toLatex()).contains('\\Pi(');
        check(piFull.toMathMl()).contains('<mi>Π</mi>');

        check(Expr.parse('atan2(1, 1)').simplify())
            .equals((Constant.pi / IntegerNumber.of(4)).simplify());
        check(Expr.parse('atan2(0, -1)').simplify()).equals(Constant.pi);
        check(Expr.parse('atan2(1, 0)').simplify())
            .equals((Constant.pi / IntegerNumber.two).simplify());
        final a2 = Expr.parse('atan2(y, x)');
        check(a2.toString()).equals('atan2(y, x)');
        check(a2.toLatex()).contains('\\operatorname{atan2}');
        check(a2.toMathMl()).contains('<mi>atan2</mi>');
      },
    );

    test(
      'approximates Min, Max, EllipticE, and symbolic powers accurately',
      () {
        final eMin = Fn.min([Constant.pi, IntegerNumber.of(4)]);
        final eMax = Fn.max([Constant.e, IntegerNumber.two]);
        check((eMin.approximate() as RealNumber).value)
            .isCloseTo(math.pi, 1e-12);
        check((eMax.approximate() as RealNumber).value)
            .isCloseTo(math.e, 1e-12);
        check(
          (Fn.ellipticE(const RealNumber(0.5)).approximate() as RealNumber)
              .value,
        ).isCloseTo(1.467462209339427, 1e-12);
        check(
          Pow.of(
            const Variable('x'),
            IntegerNumber.two,
          ).approximate(bindings: {'x': Constant.pi}),
        ).isA<RealNumber>();
        const x = Variable('x');
        check(
          Fn.binomial(
            const RealNumber(5.2),
            const RealNumber(2.1),
          ).approximate(),
        ).isA<RealNumber>();
        check(Fn.factorial(const RealNumber(4.5)).approximate())
            .isA<RealNumber>();
        check(Fn.min([x, Constant.pi]).approximate())
            .isA<Call>()
            .has('id', (Call c) => c.id)
            .equals(FunctionId.min);
        check(Fn.max([x, Constant.pi]).approximate())
            .isA<Call>()
            .has('id', (Call c) => c.id)
            .equals(FunctionId.max);
        check(Fn.gcd([x, Constant.pi]).approximate())
            .isA<Call>()
            .has('id', (Call c) => c.id)
            .equals(FunctionId.gcd);
        check(Fn.lcm([x, Constant.pi]).approximate())
            .isA<Call>()
            .has('id', (Call c) => c.id)
            .equals(FunctionId.lcm);
        check(Fn.tuple([x, Constant.pi]).approximate())
            .isA<Call>()
            .has('id', (Call c) => c.id)
            .equals(FunctionId.tuple);

        // Log-space factorial/binomial ratios, complex sqrt approximation, & errors
        check(() => x.rationalize(maxDenominator: 0)).throws<ArgumentError>();
        check(() => x.rationalize(tolerance: -1.0)).throws<ArgumentError>();
        check(
          (Fn.factorial(IntegerNumber.of(200)) /
                  Fn.factorial(IntegerNumber.of(198)))
              .approximate()
              .evaluate(),
        ).isCloseTo(39800.0, 1e-6);
        check(
          (Fn.binomial(IntegerNumber.of(200), IntegerNumber.of(2)) /
                  Fn.binomial(IntegerNumber.of(200), IntegerNumber.one))
              .approximate()
              .evaluate(),
        ).isCloseTo(99.5, 1e-6);
        check(
          Pow.of(
            IntegerNumber.negativeOne,
            FractionNumber.half,
          ).approximate().evaluateComplex(),
        ).equals(Complex.i);
      },
    );
  });
}
