import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('MathML root, display, numbers, and complex literals', () {
    test('renders valid MathML with display and root options', () {
      const x = Variable('x');
      check(x.toMathMl()).equals('<math><mi>x</mi></math>');
      check(x.toMathMl(display: true))
          .equals('<math display="block"><mi>x</mi></math>');
      check(x.toMathMl(root: false)).equals('<mi>x</mi>');
      check(const Variable('a<b&c>"\'').toMathMl(root: false))
          .equals('<mi>a&lt;b&amp;c&gt;&quot;&apos;</mi>');
    });

    test(
      'renders integers, reals, fractions, and complex numbers to MathML',
      () {
        check(RationalNumber(2, 5).toMathMl())
            .equals('<math><mfrac><mn>2</mn><mn>5</mn></mfrac></math>');
        check(RationalNumber(-2, 5).toMathMl()).equals(
          '<math><mrow><mo form="prefix">&#x2212;</mo><mfrac><mn>2</mn><mn>5</mn></mfrac></mrow></math>',
        );
        check(const RealNumber(1.5).toMathMl(root: false))
            .equals('<mn>1.5</mn>');
        check(const RealNumber(-1.5).toMathMl(root: false))
            .equals('<mrow><mo form="prefix">&#x2212;</mo><mn>1.5</mn></mrow>');
        check(const RealNumber(1.875).toMathMl(root: false))
            .equals('<mn>1.875</mn>');
        check(const RealNumber(1.0530000000000002).toMathMl(root: false))
            .equals('<mn>1.053</mn>');
        check(
          const RealNumber(1.0530000000000002)
              .toMathMl(root: false, decimalPlaces: 2),
        ).equals('<mn>1.05</mn>');
        check(Constant.pi.toMathMl()).equals('<math><mi>π</mi></math>');

        check(ComplexNumber.i.toMathMl(root: false)).equals('<mi>i</mi>');
        check(ComplexNumber.negativeI.toMathMl(root: false))
            .equals('<mrow><mo form="prefix">&#x2212;</mo><mi>i</mi></mrow>');
        check(
          ComplexNumber(
            IntegerNumber.zero,
            IntegerNumber.of(-3),
          ).toMathMl(root: false),
        ).equals(
          '<mrow><mo form="prefix">&#x2212;</mo><mn>3</mn><mi>i</mi></mrow>',
        );
        check(
          ComplexNumber(
            IntegerNumber.zero,
            IntegerNumber.of(3),
          ).toMathMl(root: false),
        ).equals('<mrow><mn>3</mn><mi>i</mi></mrow>');
        check(
          ComplexNumber(
            IntegerNumber.two,
            IntegerNumber.one,
          ).toMathMl(root: false),
        ).equals('<mrow><mn>2</mn><mo>+</mo><mi>i</mi></mrow>');
        check(
          ComplexNumber(
            IntegerNumber.two,
            IntegerNumber.negativeOne,
          ).toMathMl(root: false),
        ).equals('<mrow><mn>2</mn><mo>&#x2212;</mo><mi>i</mi></mrow>');
        check(
          ComplexNumber(
            IntegerNumber.two,
            IntegerNumber.of(-3),
          ).toMathMl(root: false),
        ).equals(
          '<mrow><mn>2</mn><mo>&#x2212;</mo><mrow><mn>3</mn><mi>i</mi></mrow></mrow>',
        );
        check(
          ComplexNumber(
            IntegerNumber.two,
            IntegerNumber.of(3),
          ).toMathMl(root: false),
        ).equals(
          '<mrow><mn>2</mn><mo>+</mo><mrow><mn>3</mn><mi>i</mi></mrow></mrow>',
        );
      },
    );
  });

  group('MathML operators, functions, OrderTerm, Piecewise, and Integral', () {
    test(
      'renders roots, sums, products, and all elementary and special functions',
      () {
        const x = Variable('x');
        const y = Variable('y');

        check(Add.of(const []).toMathMl(root: false)).equals('<mn>0</mn>');
        check(Add.of([x]).toMathMl(root: false)).equals('<mi>x</mi>');
        check(Mul.of(const []).toMathMl(root: false)).equals('<mn>1</mn>');
        check(Mul.of([x]).toMathMl(root: false)).equals('<mi>x</mi>');
        check(Mul.of([IntegerNumber.of(-2), x]).toMathMl(root: false)).equals(
          '<mrow><mo form="prefix">&#x2212;</mo><mn>2</mn><mi>x</mi></mrow>',
        );
        check(Mul.of([IntegerNumber.negativeOne, x + y]).toMathMl(root: false))
            .equals(
              '<mrow><mo form="prefix">&#x2212;</mo><mrow><mo>(</mo><mrow><mi>x</mi><mo>+</mo><mi>y</mi></mrow><mo>)</mo></mrow></mrow>',
            );

        check(Expr.parse('sqrt(x)').toMathMl())
            .equals('<math><msqrt><mrow><mi>x</mi></mrow></msqrt></math>');
        check(Expr.parse('1/6 * (2 + 2 * sqrt(13))').toMathMl()).equals(
          '<math><mfrac><mrow><mn>2</mn><mo>+</mo><mrow><mn>2</mn><msqrt><mrow><mn>13</mn></mrow></msqrt></mrow></mrow><mn>6</mn></mfrac></math>',
        );
        check(Expr.parse('x^(1/3)').toMathMl()).equals(
          '<math><mroot><mrow><mi>x</mi></mrow><mn>3</mn></mroot></math>',
        );
        check(Pow.of(Constant.e, x).toMathMl(root: false))
            .equals('<msup><mi>e</mi><mi>x</mi></msup>');
        check(Pow.of(x, IntegerNumber.negativeOne).toMathMl(root: false))
            .equals('<mfrac><mn>1</mn><mi>x</mi></mfrac>');
        check(Pow.of(x + y, IntegerNumber.two).toMathMl(root: false)).equals(
          '<msup><mrow><mo>(</mo><mrow><mi>x</mi><mo>+</mo><mi>y</mi></mrow><mo>)</mo></mrow><mn>2</mn></msup>',
        );

        check(Fn.sin(x).toMathMl(root: false))
            .equals('<mrow><mi>sin</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.cos(x).toMathMl(root: false))
            .equals('<mrow><mi>cos</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.tan(x).toMathMl(root: false))
            .equals('<mrow><mi>tan</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(
          Fn.asin(x).toMathMl(root: false),
        ).equals('<mrow><mi>arcsin</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(
          Fn.acos(x).toMathMl(root: false),
        ).equals('<mrow><mi>arccos</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(
          Fn.atan(x).toMathMl(root: false),
        ).equals('<mrow><mi>arctan</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.sinh(x).toMathMl(root: false))
            .equals('<mrow><mi>sinh</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.cosh(x).toMathMl(root: false))
            .equals('<mrow><mi>cosh</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.tanh(x).toMathMl(root: false))
            .equals('<mrow><mi>tanh</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(
          Fn.asinh(x).toMathMl(root: false),
        ).equals('<mrow><mi>arsinh</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(
          Fn.acosh(x).toMathMl(root: false),
        ).equals('<mrow><mi>arcosh</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(
          Fn.atanh(x).toMathMl(root: false),
        ).equals('<mrow><mi>artanh</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.abs(x).toMathMl(root: false))
            .equals('<mrow><mo>|</mo><mi>x</mi><mo>|</mo></mrow>');
        check(Fn.ln(x).toMathMl(root: false))
            .equals('<mrow><mi>ln</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.lambertW(x).toMathMl(root: false))
            .equals('<mrow><mi>W</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.lambertW(x, IntegerNumber.negativeOne).toMathMl(root: false))
            .contains('<msub><mi>W</mi>');
        check(Fn.erf(x).toMathMl(root: false))
            .equals('<mrow><mi>erf</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.erfc(x).toMathMl(root: false))
            .equals('<mrow><mi>erfc</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.gamma(x).toMathMl(root: false))
            .equals('<mrow><mi>Γ</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.zeta(x).toMathMl(root: false))
            .equals('<mrow><mi>ζ</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.digamma(x).toMathMl(root: false))
            .equals('<mrow><mi>ψ</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.polygamma(IntegerNumber.one, x).toMathMl(root: false)).equals(
          '<mrow><msup><mi>ψ</mi><mrow><mo>(</mo><mn>1</mn><mo>)</mo></mrow></msup><mo>(</mo><mi>x</mi><mo>)</mo></mrow>',
        );
        check(Fn.besselJ(IntegerNumber.zero, x).toMathMl(root: false)).equals(
          '<mrow><msub><mi>J</mi><mn>0</mn></msub><mo>(</mo><mi>x</mi><mo>)</mo></mrow>',
        );
        check(Fn.ellipticK(x).toMathMl(root: false))
            .equals('<mrow><mi>K</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.beta(x, y).toMathMl(root: false)).equals(
          '<mrow><mi>B</mi><mo>(</mo><mi>x</mi><mo>,</mo><mi>y</mi><mo>)</mo></mrow>',
        );
        check(Fn.binomial(x, y).toMathMl(root: false)).equals(
          '<mrow><mo>(</mo><mfrac linethickness="0"><mi>x</mi><mi>y</mi></mfrac><mo>)</mo></mrow>',
        );
        check(
          Fn.floor(x).toMathMl(root: false),
        ).equals('<mrow><mo>&#x230A;</mo><mi>x</mi><mo>&#x230B;</mo></mrow>');
        check(
          Fn.ceil(x).toMathMl(root: false),
        ).equals('<mrow><mo>&#x2308;</mo><mi>x</mi><mo>&#x2309;</mo></mrow>');
        check(
          Fn.round(x).toMathMl(root: false),
        ).equals('<mrow><mi>round</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.sign(x).toMathMl(root: false))
            .equals('<mrow><mi>sgn</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.mod(x, y).toMathMl(root: false))
            .equals('<mrow><mi>x</mi><mo>mod</mo><mi>y</mi></mrow>');
        check(Fn.mod(x + y, y).toMathMl(root: false)).equals(
          '<mrow><mrow><mo>(</mo><mrow><mi>x</mi><mo>+</mo><mi>y</mi></mrow><mo>)</mo></mrow><mo>mod</mo><mi>y</mi></mrow>',
        );
        check((Fn.mod(x, y) + IntegerNumber.one).toMathMl(root: false)).equals(
          '<mrow><mn>1</mn><mo>+</mo><mrow><mo>(</mo><mrow><mi>x</mi><mo>mod</mo><mi>y</mi></mrow><mo>)</mo></mrow></mrow>',
        );
        check(
          (Relational.lessThan(x, y) + IntegerNumber.one).toMathMl(root: false),
        ).equals(
          '<mrow><mn>1</mn><mo>+</mo><mrow><mo>(</mo><mrow><mi>x</mi><mo>&lt;</mo><mi>y</mi></mrow><mo>)</mo></mrow></mrow>',
        );
        check(
          Add.of([
            x,
            Mul.of([
              IntegerNumber.negativeOne,
              ComplexNumber(IntegerNumber.one, IntegerNumber.two),
            ]),
          ]).toMathMl(root: false),
        ).equals(
          '<mrow><mrow><mrow><mo form="prefix">&#x2212;</mo><mn>1</mn></mrow><mo>&#x2212;</mo><mrow><mn>2</mn><mi>i</mi></mrow></mrow><mo>+</mo><mi>x</mi></mrow>',
        );
        check(Fn.re(x).toMathMl(root: false))
            .equals('<mrow><mi>Re</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.im(x).toMathMl(root: false))
            .equals('<mrow><mi>Im</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
        check(Fn.arg(x).toMathMl(root: false))
            .equals('<mrow><mi>arg</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
      },
    );

    test('renders OrderTerm, Relational, Piecewise, Integral, Derivative, Limit, and multiplication spacing', () {
      const x = Variable('x');
      check(OrderTerm('x', 0).toMathMl(root: false))
          .equals('<mrow><mi>O</mi><mo>(</mo><mn>1</mn><mo>)</mo></mrow>');
      check(OrderTerm('x', 0, point: IntegerNumber.one).toMathMl(root: false))
          .equals('<mrow><mi>O</mi><mo>(</mo><mn>1</mn><mo>)</mo></mrow>');
      check(OrderTerm('x', 1).toMathMl(root: false))
          .equals('<mrow><mi>O</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
      check(OrderTerm('x', 4).toMathMl()).contains('<mi>O</mi>');
      check(OrderTerm('x', 1, point: IntegerNumber.one).toMathMl(root: false))
          .contains('<mo>&#x2212;</mo>');
      check(OrderTerm('x', 3, point: IntegerNumber.one).toMathMl(root: false))
          .contains('<msup>');

      check(Relational.lessThan(x, IntegerNumber.zero).toMathMl(root: false))
          .equals('<mrow><mi>x</mi><mo>&lt;</mo><mn>0</mn></mrow>');
      check(Relational.lessEqual(x, IntegerNumber.zero).toMathMl(root: false))
          .equals('<mrow><mi>x</mi><mo>&#x2264;</mo><mn>0</mn></mrow>');
      check(Relational.greaterThan(x, IntegerNumber.zero).toMathMl(root: false))
          .equals('<mrow><mi>x</mi><mo>&gt;</mo><mn>0</mn></mrow>');
      check(
        Relational.greaterEqual(x, IntegerNumber.zero).toMathMl(root: false),
      ).equals('<mrow><mi>x</mi><mo>&#x2265;</mo><mn>0</mn></mrow>');
      check(Relational.equal(x, IntegerNumber.zero).toMathMl(root: false))
          .equals('<mrow><mi>x</mi><mo>=</mo><mn>0</mn></mrow>');
      check(Relational.notEqual(x, IntegerNumber.zero).toMathMl(root: false))
          .equals('<mrow><mi>x</mi><mo>&#x2260;</mo><mn>0</mn></mrow>');
      check(Derivative(x, 'x').toMathMl(root: false)).contains('<mfrac>');
      check(Derivative(x, 'x', order: 2).toMathMl(root: false))
          .contains('<msup><mi>d</mi><mn>2</mn></msup>');
      check(Limit(x, 'x', IntegerNumber.zero).toMathMl(root: false))
          .contains('<munder><mo movablelimits="false">lim</mo>');
      check(
        Limit(
          x,
          'x',
          IntegerNumber.zero,
          direction: LimitDirection.fromAbove,
        ).toMathMl(root: false),
      ).contains('<mo>+</mo>');
      check(
        Limit(
          x,
          'x',
          IntegerNumber.zero,
          direction: LimitDirection.fromBelow,
        ).toMathMl(root: false),
      ).contains('<mo>&#x2212;</mo>');
      check(Expr.parse('sum(2 * abs(x), x, 1, n)').toMathMl()).equals(
        '<math><mrow><munderover><mo movablelimits="false">&#x2211;</mo><mrow><mi>x</mi><mo>=</mo><mn>1</mn></mrow><mi>n</mi></munderover><mrow><mn>2</mn><mrow><mo>|</mo><mi>x</mi><mo>|</mo></mrow></mrow></mrow></math>',
      );
      check(Expr.parse('product(2 * abs(x), x, 1, n)').toMathMl()).equals(
        '<math><mrow><munderover><mo movablelimits="false">&#x220F;</mo><mrow><mi>x</mi><mo>=</mo><mn>1</mn></mrow><mi>n</mi></munderover><mrow><mn>2</mn><mrow><mo>|</mo><mi>x</mi><mo>|</mo></mrow></mrow></mrow></math>',
      );

      check(Expr.parse('piecewise(x < 0, -x, x)').toMathMl(root: false))
          .contains('<mtable>');
      check(
        Piecewise([
          (relation: Relational.lessThan(x, IntegerNumber.zero), expr: -x),
        ]).toMathMl(root: false),
      ).contains('<mtable>');

      check(Expr.parse('sin(x)^2').toMathMl()).equals(
        '<math><mrow><msup><mi>sin</mi><mn>2</mn></msup><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Expr.parse('(1 / 2) * x').simplify().toMathMl())
          .equals('<math><mfrac><mi>x</mi><mn>2</mn></mfrac></math>');
      check(Mul.of([Pow.of(x, IntegerNumber.of(-2))]).toMathMl(root: false))
          .equals(
            '<msup><mi>x</mi><mrow><mo form="prefix">&#x2212;</mo><mn>2</mn></mrow></msup>',
          );
      check(
        Mul.of([IntegerNumber.two, Pow.of(x, IntegerNumber.of(-2))])
            .toMathMl(root: false),
      ).equals('<mfrac><mn>2</mn><msup><mi>x</mi><mn>2</mn></msup></mfrac>');

      check(Integral(x, 'x').toMathMl()).equals(
        '<math><mrow><mo>&#x222B;</mo><mi>x</mi><mspace width="thinmathspace"/><mi>d</mi><mi>x</mi></mrow></math>',
      );
      check(Integral(x + IntegerNumber.one, 'x').toMathMl(root: false))
          .contains(
            '<mo>(</mo><mrow><mn>1</mn><mo>+</mo><mi>x</mi></mrow><mo>)</mo>',
          );
      check(
        Integral(
          const Variable('t'),
          't',
          lower: IntegerNumber.zero,
          upper: IntegerNumber.one,
        ).toMathMl(),
      ).equals(
        '<math><mrow><msubsup><mo>&#x222B;</mo><mn>0</mn><mn>1</mn></msubsup><mi>t</mi><mspace width="thinmathspace"/><mi>d</mi><mi>t</mi></mrow></math>',
      );

      check(Expr.parse('2 * x').toMathMl())
          .equals('<math><mrow><mn>2</mn><mi>x</mi></mrow></math>');
      check(Mul.of([FractionNumber.negativeHalf, x]).toMathMl()).equals(
        '<math><mrow><mo form="prefix">&#x2212;</mo><mfrac><mi>x</mi><mn>2</mn></mfrac></mrow></math>',
      );
      check(
        Add.of([
          const Variable('z'),
          Mul.of([IntegerNumber.negativeOne, x + const Variable('y')]),
        ]).toMathMl(root: false),
      ).equals(
        '<mrow><mi>z</mi><mo>&#x2212;</mo><mrow><mo>(</mo><mrow><mi>x</mi><mo>+</mo><mi>y</mi></mrow><mo>)</mo></mrow></mrow>',
      );
      check(Expr.parse('2 * x * y').toMathMl())
          .equals('<math><mrow><mn>2</mn><mi>x</mi><mi>y</mi></mrow></math>');
      check(Expr.parse('ab * c').toMathMl())
          .equals('<math><mrow><mi>ab</mi><mi>c</mi></mrow></math>');
      check(
        Mul.of([Pow.of(IntegerNumber.two, x), Pow.of(IntegerNumber.of(3), x)])
            .toMathMl(),
      ).equals(
        '<math><mrow><msup><mn>2</mn><mi>x</mi></msup><mo>&#x22c5;</mo><msup><mn>3</mn><mi>x</mi></msup></mrow></math>',
      );
      check(Expr.parse('(x - 1) * (x + 1)').toMathMl()).equals(
        '<math><mrow><mrow><mo>(</mo><mrow><mrow><mo form="prefix">&#x2212;</mo><mn>1</mn></mrow><mo>+</mo><mi>x</mi></mrow><mo>)</mo></mrow><mrow><mo>(</mo><mrow><mn>1</mn><mo>+</mo><mi>x</mi></mrow><mo>)</mo></mrow></mrow></math>',
      );
      check(
        Mul.of([IntegerNumber.negativeOne, x, const Variable('y')]).toMathMl(),
      ).equals(
        '<math><mrow><mo form="prefix">&#x2212;</mo><mrow><mi>x</mi><mi>y</mi></mrow></mrow></math>',
      );
    });

    test('formats special integral and polylogarithm functions to MathML', () {
      const x = Variable('x');
      const k = Variable('k');
      check(Fn.erfi(x).toMathMl()).equals(
        '<math><mrow><mi>erfi</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.fresnelS(x).toMathMl()).equals(
        '<math><mrow><mi>S</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.fresnelC(x).toMathMl()).equals(
        '<math><mrow><mi>C</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.ei(x).toMathMl()).equals(
        '<math><mrow><mi>Ei</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.li(x).toMathMl()).equals(
        '<math><mrow><mi>li</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.si(x).toMathMl()).equals(
        '<math><mrow><mi>Si</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.ci(x).toMathMl()).equals(
        '<math><mrow><mi>Ci</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.shi(x).toMathMl()).equals(
        '<math><mrow><mi>Shi</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.chi(x).toMathMl()).equals(
        '<math><mrow><mi>Chi</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.upperGamma(IntegerNumber.two, x).toMathMl()).equals(
        '<math><mrow><mi>Γ</mi><mo>(</mo><mn>2</mn><mo>,</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.lowerGamma(IntegerNumber.two, x).toMathMl()).equals(
        '<math><mrow><mi>γ</mi><mo>(</mo><mn>2</mn><mo>,</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.polylog(IntegerNumber.two, x).toMathMl()).equals(
        '<math><mrow><msub><mi>Li</mi><mn>2</mn></msub><mo>(</mo><mi>x</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.ellipticF(x, k).toMathMl()).equals(
        '<math><mrow><mi>F</mi><mo>(</mo><mi>x</mi><mo>,</mo><mi>k</mi><mo>)</mo></mrow></math>',
      );
      check(Fn.ellipticE(x, k).toMathMl()).equals(
        '<math><mrow><mi>E</mi><mo>(</mo><mi>x</mi><mo>,</mo><mi>k</mi><mo>)</mo></mrow></math>',
      );
    });

    test('formats negative-shifted OrderTerm cleanly', () {
      check(
        OrderTerm(
          'x',
          2,
          point: IntegerNumber.negativeOne,
        ).toMathMl(root: false),
      ).equals(
        '<mrow><mi>O</mi><mo>(</mo><msup><mrow><mo>(</mo><mrow><mi>x</mi><mo>+</mo><mn>1</mn></mrow><mo>)</mo></mrow><mn>2</mn></msup><mo>)</mo></mrow>',
      );
      check(
        OrderTerm(
          'x',
          1,
          point: IntegerNumber.negativeOne,
        ).toMathMl(root: false),
      ).equals(
        '<mrow><mi>O</mi><mo>(</mo><mrow><mi>x</mi><mo>+</mo><mn>1</mn></mrow><mo>)</mo></mrow>',
      );
    });

    test(
      'formats Greek and subscripted variables symmetrically with LaTeX',
      () {
        check(const Variable('x_1').toMathMl(root: false))
            .equals('<msub><mi>x</mi><mn>1</mn></msub>');
        check(const Variable('alpha_0').toMathMl(root: false))
            .equals('<msub><mi>α</mi><mn>0</mn></msub>');
        check(const Variable('beta_i').toMathMl(root: false))
            .equals('<msub><mi>β</mi><mi>i</mi></msub>');
        check(const Variable('Omega').toMathMl(root: false))
            .equals('<mi>Ω</mi>');
        check(const Variable('nabla').toMathMl(root: false))
            .equals('<mi>∇</mi>');
        check(OrderTerm('x_1', 2).toMathMl(root: false)).equals(
          '<mrow><mi>O</mi><mo>(</mo><msup><msub><mi>x</mi><mn>1</mn></msub><mn>2</mn></msup><mo>)</mo></mrow>',
        );
        check(Expr.parse('S_N(x)').toMathMl(root: false)).equals(
          '<mrow><msub><mi>S</mi><mi>N</mi></msub><mo>(</mo><mi>x</mi><mo>)</mo></mrow>',
        );
        check(Expr.parse('f_1(x)').toMathMl(root: false)).equals(
          '<mrow><msub><mi>f</mi><mn>1</mn></msub><mo>(</mo><mi>x</mi><mo>)</mo></mrow>',
        );
        check(Expr.parse('phi(x)').toMathMl(root: false))
            .equals('<mrow><mi>φ</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow>');
      },
    );

    test('formats PowerSeries via toMathMl', () {
      final s = Expr.parse('sin(x)').toPowerSeries('x', order: 4);
      final ml = s.toMathMl();
      check(ml).contains('<math>');
      check(ml).contains('<mi>O</mi>');
      check(s.toMathMl(includeOrder: false).contains('<mi>O</mi>')).isFalse;
      check(Mul.raw([const Variable('x')]).toMathMl(root: false))
          .equals('<mi>x</mi>');
      check(
        Derivative(
          const Variable('x'),
          'x',
          point: IntegerNumber.one,
        ).toMathMl(root: false),
      ).contains('<msub>');
    });
  });
}
