import 'package:checks/checks.dart';
import 'package:data/src/symbolic/algebra/expand.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Polynomial and multivariate product expansion', () {
    test('distributes products over sums and expands integer powers', () {
      final e1 = Expr.parse('(x + 1)^3').expand();
      check(e1.toString()).equals('1 + 3 * x + 3 * x ^ 2 + x ^ 3');

      final e2 = Expr.parse('(x - y) * (x + y)').expand();
      check(e2.toString()).equals('x ^ 2 - y ^ 2');

      final e3 = Expr.parse('(x + y + 1)^2').expand();
      check(e3.evaluate(context: {'x': 2.0, 'y': 3.0})).equals(36.0);

      final e4 = Expr.parse('(x + 1)^5').expand();
      check(e4.toString())
          .equals('1 + 5 * x + 10 * x ^ 2 + 10 * x ^ 3 + 5 * x ^ 4 + x ^ 5');
    });

    test(
      'merges multivariate monomial factors and handles unsorted variables',
      () {
        // Unsorted variable factors in Mul and multi-variable merging
        const x = Variable('x');
        const y = Variable('y');
        const z = Variable('z');
        final unsortedLeft = Add.of([
          Mul.of([IntegerNumber.two, y, x]),
          IntegerNumber.of(3),
        ]);
        final unsortedRight = Add.of([
          Mul.of([z, Pow.of(x, IntegerNumber.two)]),
          Mul.of([y, z]),
          IntegerNumber.of(4),
        ]);
        final expanded = Mul.of([unsortedLeft, unsortedRight]).expand();
        check(expanded.evaluate(context: {'x': 2.0, 'y': 3.0, 'z': 5.0}))
            .equals((2 * 3 * 2 + 3) * (5 * 4 + 3 * 5 + 4));

        // Merging opposite exponents in polynomial expansion: x * x^(-1) -> 1
        // and x^2 * x^(-1) -> x
        final laurent = Mul.of([
          Add.of([x, Pow.of(x, IntegerNumber.two)]),
          Add.of([Pow.of(x, IntegerNumber.negativeOne), IntegerNumber.one]),
        ]).expand();
        check(laurent.toString()).equals('1 + 2 * x + x ^ 2');
      },
    );

    test(
      'expands empty products, single-term products, and non-polynomial terms',
      () {
        check(Mul.of(const []).expand()).equals(IntegerNumber.one);
        check(
          Mul.of([const Variable('x'), const Variable('y')])
              .expand()
              .toString(),
        ).equals('x * y');

        // Non-polynomial factors in _parsePolyMonomial (functions, fractional powers)
        final nonPoly = Expr.parse(
          '(sin(x) + sqrt(x) + 2 * x * cos(x)) * (x + 1)',
        ).expand();
        check(nonPoly.evaluate(context: {'x': 1.0})).isCloseTo(
          (1.0 + 2.0 * 0.5403023058681398 + 0.8414709848078965) * 2.0,
          1e-12,
        );
      },
    );
  });

  group('Power and nested function expansion', () {
    test('handles zero, unit, negative, and RealNumber integer exponents', () {
      final base = Expr.parse('x + 1');
      check(Pow.of(base, IntegerNumber.zero).expand())
          .equals(IntegerNumber.one);
      check(Pow.of(base, IntegerNumber.one).expand().toString())
          .equals('1 + x');
      check(Pow.of(base, const RealNumber(2.0)).expand().toString())
          .equals('(1 + x) ^ 2.0');

      final negPow = Expr.parse('(x + 1)^(-2)').expand();
      check(negPow.evaluate(context: {'x': 1.0})).equals(0.25);

      final fracPow = Expr.parse('((x + 1)^2)^(1/2)').expand();
      check(fracPow.evaluate(context: {'x': 3.0})).equals(4.0);

      check(Pow.of(IntegerNumber.zero, IntegerNumber.negativeOne).expand())
          .equals(Constant.undefined);
      check(Expr.parse('(x - x)^(-1)').expand()).equals(Constant.undefined);
    });

    test('recursively expands inside sums and function arguments', () {
      final sumExpanded = Expr.parse('(x + 1)^2 + (x - 1)^2').expand();
      check(sumExpanded.toString()).equals('2 + 2 * x ^ 2');

      final trig = Expr.parse('sin((x + 1)^2)').expand();
      check(trig.toString()).equals('sin(1 + 2 * x + x ^ 2)');
    });

    test('handles unsimplified monomials without duplicating factors', () {
      const x = Variable('x');
      const y = Variable('y');
      check(
        ((y * x + IntegerNumber.one) * (x * y + IntegerNumber.one)).expand(),
      ).equals(Expr.parse('1 + 2*x*y + x^2*y^2').simplify());
    });

    test('caps additive base expansion at high exponents while expanding small powers', () {
      check(Expr.parse('(1 + x)^4').expand().toString())
          .equals('1 + 4 * x + 6 * x ^ 2 + 4 * x ^ 3 + x ^ 4');
      final high = Expr.parse('(1 + x)^65').expand();
      check(high).isA<Pow>();
      check(
        Expr.parse('(1.0 + x)^2')
            .expand(assumptions: Assumptions.positive)
            .toString(),
      ).contains('x ^ 2');
      check(Pow.of(Constant.infinity, IntegerNumber.zero).expand())
          .equals(Constant.undefined);
      check(Pow.raw(Constant.infinity, IntegerNumber.zero).expand())
          .equals(Constant.undefined);
      check(
        Pow.raw(
          Add.of([const Variable('x'), const RealNumber(1.0)]),
          IntegerNumber.zero,
        ).expand(),
      ).equals(const RealNumber(1.0));
      check(
        Pow.raw(
          Add.of([const Variable('x'), IntegerNumber.one]),
          IntegerNumber.zero,
        ).expand(),
      ).equals(IntegerNumber.one);
    });

    test(
      'expands polynomial differences via expandMulDiff dense and sparse paths',
      () {
        const x = Variable('x');
        const y = Variable('y');

        // Packed dense path with and without assumptions
        check(expandMulDiff(x + IntegerNumber.one, x + IntegerNumber.two, x, x))
            .equals(Expr.parse('2 + 3*x').simplify());
        check(
          expandMulDiff(
            x + IntegerNumber.one,
            x + IntegerNumber.two,
            x,
            x,
            assumptions: Assumptions.real,
          ),
        ).equals(Expr.parse('2 + 3*x').simplify());

        // Non-packable fallback path with and without assumptions
        check(
          expandMulDiff(
            Fn.sin(x) + IntegerNumber.one,
            Fn.sin(x) - IntegerNumber.one,
            Fn.sin(x),
            Fn.sin(x),
          ),
        ).equals(IntegerNumber.negativeOne);
        check(
          expandMulDiff(
            Fn.sin(x) + IntegerNumber.one,
            Fn.sin(x) - IntegerNumber.one,
            Fn.sin(x),
            Fn.sin(x),
            assumptions: Assumptions.real,
          ),
        ).equals(IntegerNumber.negativeOne);

        // Sparse packed path (totalSize > 8192) with full and partial cancellation
        check(
          expandMulDiff(
            Expr.parse('x^5000 + y'),
            Expr.parse('x^5000 - y'),
            Expr.parse('x^5000'),
            Expr.parse('x^5000'),
          ),
        ).equals((-Pow.of(y, IntegerNumber.two)).simplify());
        check(
          expandMulDiff(
            Expr.parse('x^5000 + 1'),
            Expr.parse('x^5000 + 2'),
            Expr.parse('x^5000 + 3'),
            Expr.parse('x^5000 + 4'),
          ),
        ).equals(Expr.parse('-10 - 4*x^5000').simplify());

        // Large BigInt exponents exceeding 2^52 - 1 in _mergePolyFactors
        final hugeExp = IntegerNumber(BigInt.one << 53);
        final hugeProd = Mul.of([
          Add.of([Pow.of(x, hugeExp), y]),
          Add.of([x, y]),
        ]).expand();
        check(
          hugeProd.anyNode(
            (n) => n == IntegerNumber((BigInt.one << 53) + BigInt.one),
          ),
        ).isTrue;

        // Packed materialization with RealNumber promotion on non-zero rational constant
        final realConstProd = Mul.of([
          Add.of([x, IntegerNumber.one]),
          Add.of([
            Mul.of([const RealNumber(2.0), x]),
            IntegerNumber.two,
          ]),
        ]).expand();
        check(realConstProd.toString()).contains('2.0');

        final realDiffConst = expandMulDiff(
          x + IntegerNumber.one,
          x + IntegerNumber.one,
          const RealNumber(2.0) * x,
          x,
        );
        check(realDiffConst.toString()).contains('1.0');
      },
    );
  });
}
