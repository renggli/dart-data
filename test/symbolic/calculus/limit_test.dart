import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/limit.dart';
import 'package:data/src/symbolic/calculus/limit_asymptotic.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  const x = Variable('x');

  group('Finite and directional limits', () {
    test('evaluates continuous and classic indeterminate limits', () {
      check(IntegerNumber.of(5).limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.of(5));
      check(
        (Pow.of(x, IntegerNumber.two) +
                Fn.sinh(x) +
                Fn.cosh(x) +
                Pow.of(Constant.e, x))
            .limit('x', IntegerNumber.zero),
      ).equals(IntegerNumber.two);

      check(Expr.parse('sin(x) / x').limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.one);
      check(Expr.parse('(1 - cos(x)) / x').limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.zero);
      check(Expr.parse('(1 - cos(x)) / x^2').limit('x', IntegerNumber.zero))
          .equals(FractionNumber.half);
      check(Expr.parse('(exp(x) - 1 - x) / x^2').limit('x', IntegerNumber.zero))
          .equals(FractionNumber.half);
      check(Expr.parse('(x^2 - 4) / (x - 2)').limit('x', IntegerNumber.two))
          .equals(IntegerNumber.of(4));
      check(Expr.parse('(sqrt(x + 1) - 1) / x').limit('x', IntegerNumber.zero))
          .equals(FractionNumber.half);
    });

    test('evaluates higher-order Laurent expansions (order > 6)', () {
      final highQuot = Expr.parse('(sin(x) - x + x^3 / 6 - x^5 / 120) / x^7');
      check(highQuot.limit('x', IntegerNumber.zero))
          .equals(RationalNumber(-1, 5040));

      final highNonQuot = Expr.parse('tan(x) - x - x^3 / 3 - 2 * x^5 / 15');
      check(highNonQuot.limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.zero);

      final veryHigh = Pow.of(x, IntegerNumber.of(20)) * Fn.tan(x);
      check(veryHigh.limit('x', IntegerNumber.zero)).equals(IntegerNumber.zero);
    });

    test('evaluates poles and directional limits', () {
      check(
        (IntegerNumber.one / x).limit(
          'x',
          IntegerNumber.zero,
          direction: LimitDirection.fromAbove,
        ),
      ).equals(Constant.infinity);
      check(
        (IntegerNumber.one / x).limit(
          'x',
          IntegerNumber.zero,
          direction: LimitDirection.fromBelow,
        ),
      ).equals(-Constant.infinity);
      check(
        (-IntegerNumber.one / x).limit(
          'x',
          IntegerNumber.zero,
          direction: LimitDirection.fromAbove,
        ),
      ).equals(-Constant.infinity);
      check(
        (-IntegerNumber.one / x).limit(
          'x',
          IntegerNumber.zero,
          direction: LimitDirection.fromBelow,
        ),
      ).equals(Constant.infinity);
      check(() => (IntegerNumber.one / x).limit('x', IntegerNumber.zero))
          .throws<UnsupportedError>();

      check(
        (IntegerNumber.one / Pow.of(x, IntegerNumber.two)).limit(
          'x',
          IntegerNumber.zero,
        ),
      ).equals(Constant.infinity);
      check(
        (-Constant.pi / Pow.of(x, IntegerNumber.two)).limit(
          'x',
          IntegerNumber.zero,
        ),
      ).equals(-Constant.infinity);
      check(
        ((-IntegerNumber.two * Constant.pi * Constant.e) /
                Pow.of(x, IntegerNumber.two))
            .limit('x', IntegerNumber.zero),
      ).equals(-Constant.infinity);
      check(
        (Constant.pi / Pow.of(x, IntegerNumber.two)).limit(
          'x',
          IntegerNumber.zero,
        ),
      ).equals(Constant.infinity);
    });

    test(
      'evaluates non-analytic finite limits via reciprocal transformation',
      () {
        check(
          (x * Fn.ln(x)).limit(
            'x',
            IntegerNumber.zero,
            direction: LimitDirection.fromAbove,
          ),
        ).equals(IntegerNumber.zero);
        check(
          (x * Fn.ln(-x)).limit(
            'x',
            IntegerNumber.zero,
            direction: LimitDirection.fromBelow,
          ),
        ).equals(IntegerNumber.zero);
        check(Fn.abs(x).limit('x', IntegerNumber.zero))
            .equals(IntegerNumber.zero);
        check(() => (Fn.abs(x) / x).limit('x', IntegerNumber.zero))
            .throws<UnsupportedError>();
        check(
          () => Pow.of(
            Constant.e,
            IntegerNumber.one / x,
          ).limit('x', IntegerNumber.zero),
        ).throws<UnsupportedError>();
      },
    );
  });

  group('Limits of elementary functions at finite and infinite points', () {
    test('evaluates exponential, power, and logarithmic limits', () {
      check(Expr.parse('(1 + 1 / x)^x').limit('x', Constant.infinity))
          .equals(Constant.e);
      check(Expr.parse('(-2 + x)^(3 + x)').limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.of(-8));
      check(
        Expr.parse('((x + _h + _t)^2 - (_h + _t)^2) / x')
            .limit('x', IntegerNumber.zero),
      ).equals(
        (IntegerNumber.two * const Variable('_h') +
                IntegerNumber.two * const Variable('_t'))
            .simplify(),
      );
      check(Pow.of(x, x).limit('x', Constant.infinity))
          .equals(Constant.infinity);
      check(Pow.of(x, -x).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);

      check(Pow.of(Constant.e, x).limit('x', IntegerNumber.one))
          .equals(Constant.e);
      check(Pow.of(Constant.e, x).limit('x', Constant.infinity))
          .equals(Constant.infinity);
      check(Pow.of(Constant.e, -x).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);

      check(Fn.ln(x).limit('x', Constant.infinity)).equals(Constant.infinity);
      check(
        Fn.ln(
          x,
        ).limit('x', IntegerNumber.zero, direction: LimitDirection.fromAbove),
      ).equals(-Constant.infinity);
      check(
        () => Fn.ln(
          x,
        ).limit('x', IntegerNumber.zero, direction: LimitDirection.fromBelow),
      ).throws<UnsupportedError>();
      check(() => Fn.ln(x).limit('x', IntegerNumber.zero))
          .throws<UnsupportedError>();
      check(Fn.ln(Pow.of(x, IntegerNumber.two)).limit('x', IntegerNumber.zero))
          .equals(-Constant.infinity);
      check(Fn.ln(x).limit('x', IntegerNumber.one)).equals(IntegerNumber.zero);

      // Unevaluated Limit fall-through in Pow / exp
      final pwExp = Pow.of(
        Constant.e,
        Piecewise([
          (
            relation: Relational.lessThan(
              const Variable('y'),
              IntegerNumber.zero,
            ),
            expr: x,
          ),
        ]),
      );
      final limPw = pwExp.limit('x', Constant.infinity);
      check(limPw).isA<Limit>();
      check(
        limPw.anyNode(
          (n) => n is Pow && n.base == Constant.e && n.exponent is Limit,
        ),
      ).isFalse;
    });

    test('evaluates Sin, Cos, Atan, and Tanh limits', () {
      check(Fn.sin(x).limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.zero);
      check(Fn.cos(x).limit('x', IntegerNumber.zero)).equals(IntegerNumber.one);
      check(Fn.atan(x).limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.zero);
      check(Fn.tanh(x).limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.zero);
      check(Fn.sin(const RealNumber(0.5) * x).limit('x', IntegerNumber.two))
          .equals(Fn.sin(const RealNumber(1.0)).simplify());
      check(Fn.sin(Constant.pi * x).limit('x', IntegerNumber.one))
          .equals(Fn.sin(Constant.pi).simplify());
      check(Fn.atan(Fn.ln(IntegerNumber.two) * x).limit('x', IntegerNumber.one))
          .equals(Fn.atan(Fn.ln(IntegerNumber.two)).simplify());

      check(Fn.atan(x).limit('x', Constant.infinity))
          .equals((Constant.pi / IntegerNumber.two).simplify());
      check(Fn.atan(x).limit('x', -Constant.infinity))
          .equals((-(Constant.pi / IntegerNumber.two)).simplify());
      check(Fn.tanh(x).limit('x', Constant.infinity)).equals(IntegerNumber.one);
      check(Fn.tanh(x).limit('x', -Constant.infinity))
          .equals(IntegerNumber.negativeOne);
      check(Fn.sinh(x).limit('x', Constant.infinity)).equals(Constant.infinity);
      check(Fn.sinh(x).limit('x', -Constant.infinity))
          .equals(-Constant.infinity);
      check(Fn.cosh(x).limit('x', Constant.infinity)).equals(Constant.infinity);
      check(Fn.cosh(x).limit('x', -Constant.infinity))
          .equals(Constant.infinity);
      check(Fn.asinh(x).limit('x', Constant.infinity))
          .equals(Constant.infinity);
      check(Fn.asinh(x).limit('x', -Constant.infinity))
          .equals(-Constant.infinity);
      check(Fn.acosh(x).limit('x', Constant.infinity))
          .equals(Constant.infinity);
      check(Fn.acosh(x).limit('x', -Constant.infinity))
          .equals(Constant.undefined);

      check(() => Fn.sin(x).limit('x', Constant.infinity))
          .throws<UnsupportedError>();
      check(() => Fn.cos(x).limit('x', Constant.infinity))
          .throws<UnsupportedError>();
    });
  });

  group('Asymptotic limits at infinity (rational, Gruntz MRV, and Squeeze)', () {
    test('evaluates rational functions at plus and minus infinity', () {
      check(Expr.parse('(x + 1) / (x^2 + 1)').limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check(Expr.parse('(3*x^2 + 1) / (x^2 - 5)').limit('x', Constant.infinity))
          .equals(IntegerNumber.of(3));
      check(Expr.parse('(x^3 + 1) / (x^2 + 1)').limit('x', Constant.infinity))
          .equals(Constant.infinity);
      check(Expr.parse('(-x^3 + 1) / (x^2 + 1)').limit('x', Constant.infinity))
          .equals(-Constant.infinity);
      check(Expr.parse('(x^3 + 1) / (x^2 + 1)').limit('x', -Constant.infinity))
          .equals(-Constant.infinity);
      check(
        (IntegerNumber.one / x).limit(
          'x',
          Mul.of([Constant.infinity, IntegerNumber.negativeOne]),
        ),
      ).equals(IntegerNumber.zero);
      check(Expr.parse('(3*x^2 + 1) / (x^2 - 5)').limit('x', Constant.infinity))
          .equals(IntegerNumber.of(3));
    });

    test('resolves Abs and Piecewise asymptotically at infinity', () {
      check((Fn.abs(x) / x).limit('x', Constant.infinity))
          .equals(IntegerNumber.one);
      check((Fn.abs(x) / x).limit('x', -Constant.infinity))
          .equals(IntegerNumber.negativeOne);
      check((Fn.abs(-x) / x).limit('x', Constant.infinity))
          .equals(IntegerNumber.one);

      final pw1 = Piecewise([
        (
          relation: Relational.greaterThan(x, IntegerNumber.zero),
          expr: IntegerNumber.of(7),
        ),
      ], otherwise: IntegerNumber.of(-7));
      check(pw1.limit('x', Constant.infinity)).equals(IntegerNumber.of(7));
      check(pw1.limit('x', -Constant.infinity)).equals(IntegerNumber.of(-7));
    });

    test('evaluates algebraic radicals and logarithmic limits at infinity', () {
      check(Expr.parse('sqrt(x^2 + x) - x').limit('x', Constant.infinity))
          .equals(FractionNumber.half);
      check(Expr.parse('sqrt(x^2 + 1) - x').limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check(Expr.parse('sqrt(x^4 + 1) - x').limit('x', Constant.infinity))
          .equals(Constant.infinity);
      check(Expr.parse('x - sqrt(x^4 + 1)').limit('x', Constant.infinity))
          .equals(-Constant.infinity);
      check(Expr.parse('sqrt(x^3 + 1) - x').limit('x', Constant.infinity))
          .equals(Constant.infinity);
      final undetAlg = Expr.parse('f(x)').limit('x', Constant.infinity);
      check(undetAlg).isA<Limit>();
      check(Expr.parse(undetAlg.toString())).equals(undetAlg);

      check((Fn.ln(x) / x).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check(
        (Fn.ln(IntegerNumber.one + Pow.of(Constant.e, x)) / x).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.one);
      check(
        (Fn.ln(Pow.of(Constant.e, x) + x) / x).limit('x', Constant.infinity),
      ).equals(IntegerNumber.one);
      check(
        (Fn.ln(Pow.of(Constant.e, x) + Fn.ln(x)) / x).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.one);

      check(Expr.parse('abs(ln(x) - 5)/ln(x)').limit('x', Constant.infinity))
          .equals(IntegerNumber.one);
      check(Expr.parse('1/(ln(x) - 5)').limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check(Expr.parse('5 - ln(x)').limit('x', Constant.infinity))
          .equals(-Constant.infinity);
      check(() => Expr.parse('(-1 + 1/x)^x').limit('x', Constant.infinity))
          .throws<UnsupportedError>();
      check(Expr.parse('atan(x) + erf(x)').limit('x', 1))
          .equals(Expr.parse('pi/4 + erf(1)').simplify());
    });

    test('evaluates exponential hierarchy (Gruntz MRV) and Squeeze theorem', () {
      check(
        (Pow.of(x, IntegerNumber.of(5)) / Pow.of(Constant.e, x)).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.zero);
      check(
        (Pow.of(Constant.e, x) / Pow.of(x, IntegerNumber.of(5))).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(Constant.infinity);
      check(
        (-Pow.of(Constant.e, x) / Pow.of(x, IntegerNumber.of(5))).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(-Constant.infinity);
      check(
        ((-IntegerNumber.two * Constant.pi * Pow.of(Constant.e, x)) /
                Pow.of(x, IntegerNumber.of(5)))
            .limit('x', Constant.infinity),
      ).equals(-Constant.infinity);
      check(
        (Pow.of(x - IntegerNumber.of(100), FractionNumber.half) *
                Pow.of(Constant.e, x))
            .limit('x', Constant.infinity),
      ).equals(Constant.infinity);

      final multiExp = Expr.parse(
        '(3 * exp(2 * x + 1) + exp(x)) / (exp(2 * x) - exp(x))',
      );
      check(multiExp.limit('x', Constant.infinity))
          .equals((IntegerNumber.of(3) * Constant.e).simplify());

      final mixedDegExp =
          (Pow.of(Constant.e, Pow.of(x, IntegerNumber.two) + x) +
              Pow.of(Constant.e, x)) /
          Pow.of(Constant.e, Pow.of(x, IntegerNumber.two) + x);
      check(mixedDegExp.limit('x', Constant.infinity))
          .equals(IntegerNumber.one);

      check(Expr.parse('exp(x - exp(x))').limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check(
        Expr.parse(
          'exp(x) * (exp(1/x + exp(-x) + exp(-x^2)) - exp(1/x - exp(-exp(x))))',
        ).limit('x', Constant.infinity),
      ).equals(IntegerNumber.one);
      check(
        Expr.parse('exp(exp(x - exp(-x)) / (1 - 1/x)) - exp(exp(x))')
            .limit('x', Constant.infinity),
      ).equals(Constant.infinity);

      final realExp =
          (Pow.of(Constant.e, const RealNumber(0.5) * x) + IntegerNumber.one) /
          Pow.of(Constant.e, x);
      check(realExp.limit('x', Constant.infinity)).equals(IntegerNumber.zero);

      check(
        (Pow.of(IntegerNumber.two, x) / Pow.of(IntegerNumber.of(3), x)).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.zero);
      check(
        (Pow.of(IntegerNumber.of(3), x) / Pow.of(IntegerNumber.two, x)).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(Constant.infinity);
      check(
        (Pow.of(IntegerNumber.two, x + IntegerNumber.one) /
                Pow.of(IntegerNumber.two, x))
            .limit('x', Constant.infinity),
      ).equals(IntegerNumber.two);
      check(
        ((x + IntegerNumber.one) * Pow.of(IntegerNumber.two, -x)).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.zero);
      check(
        ((Pow.of(x, IntegerNumber.two) + x) * Pow.of(FractionNumber.half, x))
            .limit('x', Constant.infinity),
      ).equals(IntegerNumber.zero);
      check((Fn.sinh(x) / Fn.cosh(x)).limit('x', Constant.infinity))
          .equals(IntegerNumber.one);
      check((Fn.sinh(x) - Fn.cosh(x)).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);

      check((Fn.sin(x) / x).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check((Fn.sin(x) / (x * Fn.ln(x))).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check(
        (Pow.of(Fn.cos(x), IntegerNumber.two) / x).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.zero);

      // Unexpanded polynomial exponents and terms in Gruntz and rational limits
      check(
        Expr.parse('exp((x + 1)^2) / exp(x^2 + 2 * x)')
            .limit('x', Constant.infinity),
      ).equals(Constant.e);
      check(Expr.parse('exp(x * (x + 1) - x^2)').limit('x', Constant.infinity))
          .equals(Constant.infinity);
      check(
        Expr.parse('((x + 1)^2 - x^2) / (2 * x + 5)')
            .limit('x', Constant.infinity),
      ).equals(IntegerNumber.one);
      check(() => (x * Fn.sin(x)).limit('x', Constant.infinity))
          .throws<UnsupportedError>();

      final unsupportedMrv =
          Piecewise([
            (
              relation: Relational.lessThan(
                const Variable('y'),
                IntegerNumber.zero,
              ),
              expr: Pow.of(Constant.e, x),
            ),
          ]) +
          Integral(
            Pow.of(Constant.e, x),
            't',
            lower: IntegerNumber.zero,
            upper: IntegerNumber.one,
          );
      final limNode = unsupportedMrv.limit('x', Constant.infinity);
      check(limNode).isA<Limit>();
      check(Expr.parse(limNode.toString())).equals(limNode);
      check(limNode.toLatex()).contains(r'\lim_{x \to \infty}');
      check(limNode.toMathMl(root: false))
          .contains('<munder><mo movablelimits="false">lim</mo>');

      final limAbove = Expr.parse('limit(f(x), x, 0, 1)');
      check(limAbove).equals(
        Limit(
          Expr.parse('f(x)'),
          'x',
          IntegerNumber.zero,
          direction: LimitDirection.fromAbove,
        ),
      );
      check(Expr.parse(limAbove.toString())).equals(limAbove);
      check(limAbove.toLatex()).equals(r'\lim_{x \to 0^+} f(x)');
      check(limAbove.toMathMl(root: false)).equals(
        '<mrow><munder><mo movablelimits="false">lim</mo><mrow><mi>x</mi><mo>&#x2192;</mo><msup><mn>0</mn><mo>+</mo></msup></mrow></munder><mrow><mi>f</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></mrow>',
      );

      final limBelow = Expr.parse('limit(f(x), x, 0, -1)');
      check(Expr.parse(limBelow.toString())).equals(limBelow);
      check(limBelow.toLatex()).equals(r'\lim_{x \to 0^-} f(x)');

      check((Fn.sin(x) / x).limit('x', 0)).equals(IntegerNumber.one);
      check((x + IntegerNumber.one).limit('x', BigInt.two))
          .equals(IntegerNumber.of(3));
      check((x + IntegerNumber.one).limit('x', 1.5))
          .equals(const RealNumber(2.5));
      check((IntegerNumber.one / x).limit('x', double.infinity))
          .equals(IntegerNumber.zero);
      check((IntegerNumber.one / x).limit('x', double.negativeInfinity))
          .equals(IntegerNumber.zero);
      check(Fn.sin(x).limit('x', Constant.pi / IntegerNumber.two))
          .equals(IntegerNumber.one);
      check(() => x.limit('x', '??? invalid')).throws<ArgumentError>();

      // Exponential limits at infinity
      check(Pow.of(IntegerNumber.two, x).limit('x', Constant.infinity))
          .equals(Constant.infinity);
      check(Pow.of(FractionNumber.half, x).limit('x', -Constant.infinity))
          .equals(Constant.infinity);

      // Bounded oscillation with multiple non-oscillating factors
      final multiFactorOsc =
          (Mul.of([IntegerNumber.two, x, Fn.sin(x)])) /
          (Pow.of(x, IntegerNumber.two) + IntegerNumber.one);
      check(multiFactorOsc.limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);

      // Asymptotic degree analysis scanning composite AST nodes
      final compositeExpr = Add.of([
        Derivative(x, 'x'),
        Limit(x, 't', IntegerNumber.zero),
        Sum(x, 'k', IntegerNumber.one, IntegerNumber.of(5)),
        Product(x, 'k', IntegerNumber.one, IntegerNumber.of(5)),
        Call.symbolic('f', [x]),
      ]);
      check(compositeExpr.limit('x', Constant.infinity)).isNotNull();

      // Assumptions propagation in limit
      check(
        Expr.parse('sqrt(x^2) / x')
            .limit('x', IntegerNumber.zero, assumptions: Assumptions.positive),
      ).equals(IntegerNumber.one);

      // Erfc at +infinity and -infinity, fresh limit variable collision, and power bounded factor
      check(Fn.erfc(x).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check(Fn.erfc(x).limit('x', -Constant.infinity))
          .equals(IntegerNumber.two);
      const hVar = Variable('_h');
      const h1Var = Variable('_h_1');
      check((x + hVar + h1Var).limit('x', IntegerNumber.one))
          .equals((IntegerNumber.one + hVar + h1Var).simplify());
      final expComposite = Add.of([
        Pow.of(Constant.e, x),
        Limit(Pow.of(Constant.e, x), 't', IntegerNumber.zero),
        Sum(Pow.of(Constant.e, x), 'k', IntegerNumber.one, IntegerNumber.two),
      ]);
      check(expComposite.limit('x', Constant.infinity))
          .equals(Constant.infinity);

      // LambertW limits
      check(
        Fn.lambertW(
          x,
          IntegerNumber.negativeOne,
        ).limit('x', IntegerNumber.zero, direction: LimitDirection.fromBelow),
      ).equals(-Constant.infinity);
      check(
        () => Fn.lambertW(
          x,
          IntegerNumber.negativeOne,
        ).limit('x', IntegerNumber.zero, direction: LimitDirection.fromAbove),
      ).throws<UnsupportedError>();
      check(Fn.lambertW(x).limit('x', Constant.infinity))
          .equals(Constant.infinity);
    });

    test('limits involving special integral functions', () {
      const x = Variable('x');
      check(
        ((Fn.si(x) - x) / x.pow(IntegerNumber.of(3))).limit(
          'x',
          IntegerNumber.zero,
        ),
      ).equals(Expr.parse('-1/18').simplify());
      check((Fn.erfi(x) / x).limit('x', IntegerNumber.zero))
          .equals(Expr.parse('2/sqrt(pi)').simplify());
      check(
        (Fn.fresnelS(x) / x.pow(IntegerNumber.of(3))).limit(
          'x',
          IntegerNumber.zero,
        ),
      ).equals(Expr.parse('pi/6').simplify());
    });

    test('soundness for cancelling poles, unknown parameter signs, and oscillating bases', () {
      const x = Variable('x');
      const a = Variable('a');
      check(
        (IntegerNumber.one / x - IntegerNumber.one / Fn.sin(x)).limit('x', 0),
      ).equals(IntegerNumber.zero);

      check((a / Pow.of(x, IntegerNumber.two)).limit('x', 0)).isA<Limit>();
      check(
        (a / Pow.of(x, IntegerNumber.two)).limit(
          'x',
          0,
          assumptions: const Assumptions(
            domains: {'a': VariableDomain.positive},
          ),
        ),
      ).equals(Constant.infinity);
      check(
        ((-a) / Pow.of(x, IntegerNumber.two)).limit(
          'x',
          0,
          assumptions: const Assumptions(
            domains: {'a': VariableDomain.positive},
          ),
        ),
      ).equals(-Constant.infinity);
      check(
        () =>
            (Pow.of(IntegerNumber.of(-2), x) * x).limit('x', Constant.infinity),
      ).throws<UnsupportedError>();
    });

    test('evaluates hyperbolic and inverse hyperbolic limits at infinity', () {
      check(
        Expr.parse('(1 - tanh(x)) * exp(2 * x)').limit('x', Constant.infinity),
      ).equals(IntegerNumber.two);
      check(Expr.parse('asinh(x) - ln(2 * x)').limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check(Expr.parse('x * atanh(1 / x)').limit('x', Constant.infinity))
          .equals(IntegerNumber.one);
    });

    test('evaluates Stirling asymptotic limits for Factorial and Gamma', () {
      check(
        Expr.parse('x! / (sqrt(2*pi*x) * (x / e)^x)')
            .limit('x', Constant.infinity),
      ).equals(IntegerNumber.one);
      check(
        Expr.parse('gamma(x) / (sqrt(2*pi/x) * (x / e)^x)')
            .limit('x', Constant.infinity),
      ).equals(IntegerNumber.one);
      check(
        Expr.parse('(2*x)! / (x!^2 * 4^x / sqrt(pi*x))')
            .limit('x', Constant.infinity),
      ).equals(IntegerNumber.one);
    });

    test('combines logarithmic terms in infinity - infinity forms', () {
      check(
        Expr.parse(
          '-2 * ln(abs(x)) + 2 * ln(abs(2 * sqrt(4 + x) - 4) / abs(2 * sqrt(4 + x) + 4))',
        ).limit('x', IntegerNumber.zero, direction: LimitDirection.fromAbove),
      ).equals(Expr.parse('-8 * ln(2)').simplify());

      check(
        Expr.parse(
          '-1/2 * ln(abs(2 * x - 2) / abs(2 * x + 2)) + 1/2 * ln(x^2 - 1)',
        ).limit('x', IntegerNumber.one, direction: LimitDirection.fromAbove),
      ).equals(Expr.parse('ln(2)').simplify());

      check(
        Expr.parse('sqrt(75) * x^2 - sqrt(12) * x^2 + sqrt(27) * x')
            .limit('x', -Constant.infinity),
      ).equals(Constant.infinity);

      check(Expr.parse('x * x!').limit('x', Constant.infinity))
          .equals(Constant.infinity);

      // Log-vs-power dominance and GCD-factored logarithmic combination
      const radicalAntideriv =
          '-2 * ln(abs(x)) + 2 * ln(abs(-4 + 2 * sqrt(4 + x)) / abs(4 + 2 * sqrt(4 + x))) + 2 * sqrt(4 + x)';
      check(
        Expr.parse(
          radicalAntideriv,
        ).limit('x', IntegerNumber.zero, direction: LimitDirection.fromAbove),
      ).equals(Expr.parse('4 - 8 * ln(2)').simplify());
      check(Expr.parse(radicalAntideriv).limit('x', Constant.infinity))
          .equals(Constant.infinity);

      // Abs composition at ±infinity propagates real-domain errors immediately
      check(
        Expr.parse('-4 * ln(abs(2 + sqrt(4 + x))) + 2 * sqrt(4 + x)')
            .limit('x', Constant.infinity),
      ).equals(Constant.infinity);
      check(
        () =>
            Expr.parse('-4 * ln(abs(2 + sqrt(4 + x))) + 2 * sqrt(4 + x)')
                .limit('x', -Constant.infinity),
      ).throws<UnsupportedError>();
    });

    test('guards negative base powers, 0^(-infinity), and complex bounded trig limits', () {
      const x = Variable('x');
      check(
        () =>
            Pow.of(IntegerNumber.negativeOne, x).limit('x', Constant.infinity),
      ).throws<UnsupportedError>();
      check(() => Pow.of(IntegerNumber.zero, x).limit('x', -Constant.infinity))
          .throws<UnsupportedError>();
      check(
        () => Pow.of(
          x,
          FractionNumber.half,
        ).limit('x', 0, direction: LimitDirection.fromBelow),
      ).throws<UnsupportedError>();
      check((Fn.sin(x * ComplexNumber.i) / x).limit('x', Constant.infinity))
          .isA<Limit>();
      check(
        Piecewise([
          (
            relation: Relational.greaterEqual(x, IntegerNumber.of(5)),
            expr: IntegerNumber.of(9),
          ),
        ], otherwise: IntegerNumber.zero).limit('x', Constant.infinity),
      ).equals(IntegerNumber.of(9));
    });

    test('handles oscillating, LambertW, unknown-sign, Factorial/Gamma, bounded product, and Piecewise limits', () {
      const x = Variable('x');
      check(() => Pow.of(IntegerNumber.of(-2), x).limit('x', Constant.infinity))
          .throws<UnsupportedError>();
      check(() => Fn.sin(x).limit('x', Constant.infinity))
          .throws<UnsupportedError>();
      check(Fn.lambertW(x).limit('x', IntegerNumber.zero))
          .equals(IntegerNumber.zero);
      check(
        Fn.lambertW(
          x,
          IntegerNumber.negativeOne,
        ).limit('x', RationalNumber(-1, 4)).evaluate(),
      ).isCloseTo(
        Fn.lambertW(
          RationalNumber(-1, 4),
          IntegerNumber.negativeOne,
        ).evaluate(),
        1e-12,
      );

      check((const Variable('a') * x).limit('x', Constant.infinity))
          .isA<Limit>();
      check(
        (Fn.factorial(x + IntegerNumber.one) / Fn.factorial(x)).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(Constant.infinity);
      check(
        (Fn.gamma(x + IntegerNumber.one) / (x * Fn.gamma(x))).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.one);

      check((Fn.sin(x) * Pow.of(Constant.e, -x)).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);
      check((Fn.cos(x) / x).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);

      check(
        Piecewise([
          (
            relation: Relational.lessThan(x, IntegerNumber.zero),
            expr: IntegerNumber.one,
          ),
          (
            relation: Relational.lessEqual(x, IntegerNumber.two),
            expr: IntegerNumber.two,
          ),
          (
            relation: Relational.equal(x, IntegerNumber.of(3)),
            expr: IntegerNumber.of(3),
          ),
          (
            relation: Relational.greaterThan(x * x, IntegerNumber.of(10)),
            expr: IntegerNumber.of(7),
          ),
        ], otherwise: IntegerNumber.zero).limit('x', Constant.infinity),
      ).equals(IntegerNumber.of(7));
      check(
        Piecewise([
          (
            relation: Relational.notEqual(x, IntegerNumber.zero),
            expr: IntegerNumber.of(4),
          ),
        ], otherwise: IntegerNumber.zero).limit('x', Constant.infinity),
      ).equals(IntegerNumber.of(4));

      const a = Variable('a');
      final symFinite =
          (a +
              Fn.sin(a) +
              Fn.cos(a) +
              Fn.sinh(a) +
              Fn.cosh(a) +
              Fn.atan(a) +
              Fn.tanh(a) +
              Fn.asinh(a) +
              Fn.erf(a) +
              Fn.erfc(a) +
              Fn.abs(a) +
              Pow.of(Constant.e, a) +
              Pow.of(a, IntegerNumber.two)) /
          x;
      check(symFinite.limit('x', Constant.infinity)).equals(IntegerNumber.zero);
      check((Fn.tan(a) / x).limit('x', Constant.infinity))
          .equals(IntegerNumber.zero);

      // Bounded factors (sin(x), base^exponent) multiplied by 0 at infinity
      check(
        (Fn.sin(x) * Pow.of(IntegerNumber.two, -x)).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.zero);
      check(
        (Fn.cos(x) * Pow.of(FractionNumber.half, x)).limit(
          'x',
          Constant.infinity,
        ),
      ).equals(IntegerNumber.zero);
      check(
        Piecewise([
          (relation: Relational.greaterEqual(x, x), expr: IntegerNumber.of(5)),
        ], otherwise: IntegerNumber.zero).limit('x', Constant.infinity),
      ).equals(IntegerNumber.of(5));
      check(
        Piecewise([
          (relation: Relational.greaterThan(x, x), expr: IntegerNumber.of(5)),
        ], otherwise: IntegerNumber.of(9)).limit('x', Constant.infinity),
      ).equals(IntegerNumber.of(9));
    });

    test(
      'covers edge cases in finite, directional, asymptotic, and Gruntz limits',
      () {
        const a = Variable('a');

        // Add with Constant.undefined term + resolved term
        check(
          (Fn.acosh(-x) + IntegerNumber.one / x).limit('x', Constant.infinity),
        ).isA<Limit>();

        // Pow with oscillating base
        check(() => Pow.of(Fn.sin(x), x).limit('x', Constant.infinity))
            .throws<UnsupportedError>();

        // Pow logForm -oo (x^(1/x) at 0+) and negative finite base with real power
        check(
          Pow.of(
            x,
            IntegerNumber.one / x,
          ).limit('x', IntegerNumber.zero, direction: LimitDirection.fromAbove),
        ).equals(IntegerNumber.zero);
        check(
          Pow.of(
            Fn.ln(x) - IntegerNumber.two,
            IntegerNumber.two,
          ).limit('x', IntegerNumber.one),
        ).equals(IntegerNumber.of(4));

        // Tiny positive constant (< 1e-12) resolved via tryEvaluateReal in exponent/getSign
        final tinyW = Fn.lambertW(RationalNumber(1, 1000000000000000));
        check(Pow.of(x, tinyW).limit('x', Constant.infinity))
            .equals(Constant.infinity);
        check((tinyW / (x * x)).limit('x', IntegerNumber.zero))
            .equals(Constant.infinity);
        check(
          asymptoticSignAtInfinity(
            IntegerNumber.two * Fn.ln(x) * (x + IntegerNumber.one),
            'x',
          ),
        ).equals(1);
        // Pow logForm throws UnsupportedError (0 from below inside ln, or oscillating ln arg)
        check(
          Pow.of(
            Fn.sin(x) / x - IntegerNumber.one,
            x,
          ).limit('x', IntegerNumber.zero),
        ).isA<Limit>();
        check(
          () => Pow.of(
            x * Fn.sin(IntegerNumber.one / x),
            x,
          ).limit('x', IntegerNumber.zero),
        ).throws<UnsupportedError>();

        // Constant exponent sign via negative assumption and constant real evaluation
        check(
          Pow.of(x, a).limit(
            'x',
            Constant.infinity,
            assumptions: Assumptions.none.withNegative('a'),
          ),
        ).equals(IntegerNumber.zero);
        check(
          Pow.of(
            x,
            Fn.sin(IntegerNumber.one) - IntegerNumber.two,
          ).limit('x', Constant.infinity),
        ).equals(IntegerNumber.zero);

        // Negative base real numeric with -oo exponent
        check(
          () => Pow.of(RationalNumber(-1, 2), x).limit('x', -Constant.infinity),
        ).throws<UnsupportedError>();
        check(
          () => Pow.of(
            IntegerNumber.negativeOne,
            x,
          ).limit('x', -Constant.infinity),
        ).throws<UnsupportedError>();

        // Factorial of oscillating inner
        check(() => Fn.factorial(Fn.sin(x)).limit('x', Constant.infinity))
            .throws<UnsupportedError>();

        // Laurent unknown-sign leading coeff
        check(
          (IntegerNumber.one / (a * x * x + x * x * x)).limit(
            'x',
            IntegerNumber.zero,
          ),
        ).isA<Limit>();

        // _isSymbolicFinite across elementary functions (via unsplit Mul)
        final symFiniteExpr =
            a +
            Fn.sin(a) +
            Fn.cos(a) +
            Fn.sinh(a) +
            Fn.cosh(a) +
            Fn.atan(a) +
            Fn.tanh(a) +
            Fn.asinh(a) +
            Fn.erf(a) +
            Fn.erfc(a) +
            Fn.abs(a) +
            const RealNumber(1.5) +
            Constant.pi +
            Pow.of(Constant.e, a) +
            Pow.of(a, IntegerNumber.two);
        check(
          ((x + IntegerNumber.one) * (x + symFiniteExpr)).limit(
            'x',
            IntegerNumber.zero,
          ),
        ).equals(symFiniteExpr.simplify());

        // getSign on Mul(2 * a * b), constant lambertW difference, -oo unknown sign, finiteSum + restLim
        check(
          ((IntegerNumber.two * a * const Variable('b')) / (x * x)).limit(
            'x',
            IntegerNumber.zero,
          ),
        ).isA<Limit>();
        check(
          ((Fn.lambertW(IntegerNumber.one) - FractionNumber.half) / (x * x))
              .limit('x', IntegerNumber.zero),
        ).equals(Constant.infinity);
        check(
          (a / x).limit(
            'x',
            IntegerNumber.zero,
            direction: LimitDirection.fromBelow,
          ),
        ).isA<Limit>();
        check(
          (IntegerNumber.of(3) / (IntegerNumber.one + IntegerNumber.one / x) +
                  Pow.of(x + IntegerNumber.one, FractionNumber.half) -
                  Pow.of(x, FractionNumber.half))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.of(3));
        check(
          Pow.of(
            x + IntegerNumber.two,
            FractionNumber.half,
          ).limit('x', IntegerNumber.two),
        ).equals(IntegerNumber.two);

        // asymptoticSignAtInfinity for real-assumed e^x, 2 * ln(x), and finite non-zero limit
        check(
          asymptoticSignAtInfinity(
            Pow.of(Constant.e, x),
            'x',
            null,
            const Assumptions(domains: {'x': VariableDomain.real}),
          ),
        ).equals(1);
        check(asymptoticSignAtInfinity(IntegerNumber.two * Fn.ln(x), 'x'))
            .equals(1);
        check(
          asymptoticSignAtInfinity(
            Fn.lambertW(IntegerNumber.one) + IntegerNumber.one / x,
            'x',
          ),
        ).equals(1);

        // freshLimitVar collision past _h_1 to _h_2
        check(
          ((x + const Variable('_h') + const Variable('_h_1')) * Fn.sin(x) / x)
              .limit('x', IntegerNumber.zero),
        ).equals((const Variable('_h') + const Variable('_h_1')).simplify());

        // Asymptotic numeric power combine inside Pow
        check(
          Pow.of(
            Constant.e,
            Pow.of(IntegerNumber.two, x) * Pow.of(IntegerNumber.of(3), x) -
                Pow.of(IntegerNumber.of(6), x),
          ).limit('x', Constant.infinity),
        ).equals(IntegerNumber.one);

        // Piecewise relation sampling disagreement & NaN at infinity
        check(
          () => Piecewise([
            (
              relation: Relational.greaterThan(
                Fn.sin(IntegerNumber.two * x),
                IntegerNumber.zero,
              ),
              expr: IntegerNumber.one,
            ),
          ], otherwise: IntegerNumber.zero).limit('x', Constant.infinity),
        ).throws<UnsupportedError>();
        check(
          Piecewise([
            (
              relation: Relational.greaterThan(
                Pow.of(-x, FractionNumber.half),
                IntegerNumber.zero,
              ),
              expr: IntegerNumber.one,
            ),
          ], otherwise: IntegerNumber.zero).limit('x', Constant.infinity),
        ).isA<Limit>();

        // Rational, exponential-polynomial, Stirling, negative Mul, abs, and poly degree edge cases
        check(
          ((IntegerNumber.one - x) * Fn.ln(x)).limit('x', Constant.infinity),
        ).equals(-Constant.infinity);
        check(
          ((Fn.factorial(IntegerNumber.one + IntegerNumber.one / x) -
                      IntegerNumber.one) *
                  x)
              .limit('x', Constant.infinity),
        ).equals(Fn.digamma(IntegerNumber.two).simplify());
        check(
          ((Fn.gamma(IntegerNumber.two + IntegerNumber.one / x) -
                      IntegerNumber.one) *
                  x)
              .limit('x', Constant.infinity),
        ).equals(Fn.digamma(IntegerNumber.two).simplify());
        check((Fn.abs(IntegerNumber.one - x) / x).limit('x', Constant.infinity))
            .equals(IntegerNumber.one);
        check(
          ((a * x * x + x) / (x + IntegerNumber.one)).limit(
            'x',
            Constant.infinity,
          ),
        ).isA<Limit>();
        check(
          (x * Pow.of(IntegerNumber.two, FractionNumber.half * x)).limit(
            'x',
            Constant.infinity,
          ),
        ).equals(Constant.infinity);
        check(
          ((a * x + IntegerNumber.one) * Pow.of(IntegerNumber.two, x)).limit(
            'x',
            Constant.infinity,
          ),
        ).isA<Limit>();
        check(
          ((a * x + const Variable('b') * x) / (x + IntegerNumber.one)).limit(
            'x',
            Constant.infinity,
          ),
        ).equals((a + const Variable('b')).simplify());

        // acosh at +infinity
        check(
          (Fn.acosh(x) - Fn.ln(IntegerNumber.two * x)).limit(
            'x',
            Constant.infinity,
          ),
        ).equals(IntegerNumber.zero);

        // Bounded factors atan, sin(x)*atan(x), sin(x)^2, multi-nonOscNum squeezed at infinity
        check(
          ((Fn.sin(x) * Fn.atan(x) + IntegerNumber.one) / x).limit(
            'x',
            Constant.infinity,
          ),
        ).equals(IntegerNumber.zero);
        check(
          ((Pow.of(Fn.sin(x), IntegerNumber.two) + Fn.sin(x)) / x).limit(
            'x',
            Constant.infinity,
          ),
        ).equals(IntegerNumber.zero);
        check(
          ((x + IntegerNumber.one) *
                  (x + IntegerNumber.two) *
                  Fn.sin(x) /
                  Pow.of(x, IntegerNumber.of(3)))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.zero);

        // Subdominant exponential with multi-const/multi-var delta, +inf delta (u before v), and log vs poly dominance
        check(
          ((Pow.of(
                        Constant.e,
                        x +
                            a *
                                const Variable('b') *
                                x *
                                Pow.of(Constant.e, -x),
                      ) -
                      Pow.of(Constant.e, x)) /
                  Pow.of(Constant.e, x))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.zero);
        check(
          (Pow.of(Constant.e, x * x) /
                  (Pow.of(Constant.e, x * x) -
                      Pow.of(Constant.e, x + Fn.atan(x))))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.one);
        check(
          computeInfiniteLimit(
            Fn.ln(x) - x - x * x + const Variable('c'),
            'x',
            isPositive: true,
            assumptions: Assumptions.none,
          ),
        ).equals(-Constant.infinity);

        // tryFiniteAddLimit with multi-const and multi-var Mul
        check(
          (a * const Variable('b') * x * Pow.of(Constant.e, -x) +
                  IntegerNumber.one)
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.one);

        // Log combining with coeff 1, outerCoeff 1, and multiple otherTerms -> -oo
        check(
          (Fn.ln(x + IntegerNumber.one) +
                  Fn.ln(x + IntegerNumber.two) -
                  IntegerNumber.two * Fn.ln(x))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.zero);
        check(
          (Fn.ln(x + IntegerNumber.one) - Fn.ln(x) - x - x * x).limit(
            'x',
            Constant.infinity,
          ),
        ).equals(-Constant.infinity);

        // Subdominant exponential expansion with multi-const coeff, +inf delta, finite delta
        check(
          (a * Constant.pi * Pow.of(Constant.e, x + IntegerNumber.one / x) -
                  a * Constant.pi * Pow.of(Constant.e, x))
              .limit('x', Constant.infinity),
        ).isA<Limit>();
        check(
          (Pow.of(Constant.e, x + Pow.of(x, FractionNumber.half)) /
                  (Pow.of(Constant.e, x + Pow.of(x, FractionNumber.half)) -
                      Pow.of(Constant.e, x)))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.one);
        check(
          ((Pow.of(Constant.e, x + Fn.atan(x)) - Pow.of(Constant.e, x)) /
                  Pow.of(Constant.e, x))
              .limit('x', Constant.infinity),
        ).equals(
          (Pow.of(Constant.e, Constant.pi / IntegerNumber.two) -
                  IntegerNumber.one)
              .simplify(),
        );

        // Gruntz RealNumber exp scale, unmatched exp fallback, poly remainder, mixed poly+nonpoly exp arg
        check(
          ((Pow.of(Constant.e, const RealNumber(1.0) * x) +
                      Pow.of(Constant.e, const RealNumber(2.0) * x) +
                      x) /
                  (Pow.of(Constant.e, const RealNumber(2.0) * x) + x))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.one);
        check(
          ((Pow.of(Constant.e, const RealNumber(2.0) * x) + x) /
                  (Pow.of(Constant.e, const RealNumber(1.0) * x) +
                      Pow.of(Constant.e, const RealNumber(2.0) * x)))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.one);
        check(
          ((Pow.of(Constant.e, x * x + x) + x) /
                  (Pow.of(Constant.e, x * x + x) + IntegerNumber.one))
              .limit('x', Constant.infinity),
        ).equals(IntegerNumber.one);
        check(
          (Fn.ln(Pow.of(Constant.e, x) + x + IntegerNumber.one) / x).limit(
            'x',
            Constant.infinity,
          ),
        ).equals(IntegerNumber.one);
        check(
          ((Pow.of(
                        Constant.e,
                        x + IntegerNumber.one + Fn.sin(IntegerNumber.one / x),
                      ) +
                      x) /
                  (Pow.of(Constant.e, x) + x))
              .limit('x', Constant.infinity),
        ).equals(Constant.e);

        // Node budget guards in gruntzLimit (direct, after log expand, after subdominant exp expand)
        final huge =
            Pow.of(Constant.e, x) /
            (Add.of([
                  for (var i = 1; i <= 1100; i++)
                    Fn.atan(x + IntegerNumber.of(i)),
                ]) +
                Pow.of(Constant.e, x));
        check(huge.limit('x', Constant.infinity)).isA<Limit>();

        final nearBudgetForLog =
            Pow.of(Constant.e, x) /
            (Add.of([
                  for (var i = 1; i <= 996; i++)
                    Fn.atan(x + IntegerNumber.of(i)),
                ]) +
                Fn.ln(Pow.of(Constant.e, x) + IntegerNumber.one));
        check(nearBudgetForLog.limit('x', Constant.infinity)).isA<Limit>();

        final nearBudgetForExp =
            (Pow.of(Constant.e, Fn.sin(IntegerNumber.one / x)) -
                Pow.of(
                  Constant.e,
                  Fn.cos(IntegerNumber.one / x) - IntegerNumber.one,
                )) /
            Add.of([
              for (var i = 1; i <= 994; i++) Fn.atan(x + IntegerNumber.of(i)),
            ]);
        check(nearBudgetForExp.limit('x', Constant.infinity)).isA<Limit>();
      },
    );
  });
}
