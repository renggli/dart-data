import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/limit_asymptotic.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Rational and algebraic infinite limits', () {
    test('evaluates rational functions at +infinity and -infinity', () {
      final expr = Expr.parse('(3*x^2 + 2*x + 1) / (6*x^2 - x + 5)');
      check(
        computeInfiniteLimit(
          expr,
          'x',
          isPositive: true,
          assumptions: Assumptions.none,
        ),
      ).equals(FractionNumber.half);
      check(
        computeInfiniteLimit(
          expr,
          'x',
          isPositive: false,
          assumptions: Assumptions.none,
        ),
      ).equals(FractionNumber.half);
    });

    test('resolves abs and piecewise behavior at +infinity and -infinity', () {
      final absRatio = Expr.parse('abs(x) / x');
      check(
        computeInfiniteLimit(
          absRatio,
          'x',
          isPositive: true,
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.one);
      check(
        computeInfiniteLimit(
          absRatio,
          'x',
          isPositive: false,
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.negativeOne);
    });
  });

  group('Exponential, logarithmic, and Stirling dominance', () {
    test('resolves exponential vs polynomial dominance', () {
      check(
        computeInfiniteLimit(
          Expr.parse('x^5 / exp(x)'),
          'x',
          isPositive: true,
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.zero);
      check(
        computeInfiniteLimit(
          Expr.parse('exp(x) / x^3'),
          'x',
          isPositive: true,
          assumptions: Assumptions.none,
        ),
      ).equals(Constant.infinity);
    });

    test('resolves logarithm vs power dominance', () {
      check(
        computeInfiniteLimit(
          Expr.parse('ln(x)^3 / x'),
          'x',
          isPositive: true,
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.zero);
      check(
        computeInfiniteLimit(
          Expr.parse('x / ln(x)'),
          'x',
          isPositive: true,
          assumptions: Assumptions.none,
        ),
      ).equals(Constant.infinity);
    });

    test('resolves Stirling gamma ratios at +infinity', () {
      final ratio = Expr.parse('gamma(x + 1) / (x * gamma(x))');
      check(
        computeInfiniteLimit(
          ratio,
          'x',
          isPositive: true,
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.one);
    });
  });
}
