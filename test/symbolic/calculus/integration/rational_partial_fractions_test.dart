import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/rational_partial_fractions.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Rational partial fractions helpers', () {
    test('handles unexpanded numerator degree in distinct linear partial fractions', () {
      final left = Expr.parse('(x + 1)^2 - x^2');
      final right = Expr.parse('(x - 1) * (x - 2)');
      final res = tryDistinctLinearPartialFractions(left, right, 'x');
      check(res).isNotNull();
      check(
        (res!.derivative('x').evaluate(context: {'x': 0.5}) -
                (left / right).evaluate(context: {'x': 0.5}))
            .abs(),
      ).isLessThan(1e-10);
    });

    test('computes square-free factorization for rational and symbolic polynomials', () {
      final ratSqFree = squareFreeFactorization(
        Expr.parse('x^3 - x^2 - x + 1'),
        'x',
      );
      check(ratSqFree).isNotNull();
      check(ratSqFree!.length).equals(2);

      final symSqFree = squareFreeFactorization(
        Expr.parse('x^2 + 2 * a * x + a^2'),
        'x',
      );
      check(symSqFree).isNotNull();
      check(symSqFree!.any((e) => e.mult == 2)).isTrue;
    });

    test('rationalizes conjugate radical denominators with 0.5 exponent', () {
      final left = IntegerNumber.one;
      final t1 = Expr.parse('sqrt(x)');
      final t2 = Pow.of(const Variable('y'), const RealNumber(0.5));
      final res = tryConjugateRadicalDenominator(
        left,
        t1,
        t2,
        'x',
        depth: 0,
        assumptions: Assumptions.none,
      );
      check(res).isNotNull();
      check(
        (res!.derivative('x').evaluate(context: {'x': 1.2, 'y': 2.5}) -
                (left / (t1 + t2)).evaluate(context: {'x': 1.2, 'y': 2.5}))
            .abs(),
      ).isLessThan(1e-9);
    });

    test('identifies positive-coefficient monomials', () {
      check(isPositiveCoeffMonomial(IntegerNumber.of(3))).isTrue;
      check(isPositiveCoeffMonomial(const Variable('a'))).isTrue;
      check(isPositiveCoeffMonomial(Expr.parse('a^2'))).isTrue;
      check(isPositiveCoeffMonomial(Expr.parse('2 * a * b^3'))).isTrue;
      check(isPositiveCoeffMonomial(Expr.parse('-2 * a'))).isFalse;
      check(isPositiveCoeffMonomial(Expr.parse('a + b'))).isFalse;
    });
  });
}
