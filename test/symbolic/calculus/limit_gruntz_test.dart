import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/limit_gruntz.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Exponential and hyperbolic towers', () {
    test('evaluates exponential tower limits via dominant scale', () {
      check(
        gruntzLimit(
          Expr.parse('exp(x) * (exp(1/x - exp(-x)) - exp(1/x))'),
          'x',
          Assumptions.none,
        ),
      ).equals(IntegerNumber.negativeOne);
      check(
        gruntzLimit(
          Expr.parse('exp(x + exp(-x)) - exp(x)'),
          'x',
          Assumptions.none,
        ),
      ).equals(IntegerNumber.one);
    });

    test('evaluates hyperbolic limits via exp rewrite', () {
      check(gruntzLimit(Expr.parse('sinh(x) / cosh(x)'), 'x', Assumptions.none))
          .equals(IntegerNumber.one);
    });
  });

  group('Logarithmic towers and oscillatory behavior', () {
    test('evaluates logarithmic towers by substituting x = exp(u)', () {
      check(gruntzLimit(Expr.parse('ln(x + 1) / ln(x)'), 'x', Assumptions.none))
          .equals(IntegerNumber.one);
      check(
        gruntzLimit(
          Expr.parse('(ln(x + 1) - ln(x)) * x'),
          'x',
          Assumptions.none,
        ),
      ).equals(IntegerNumber.one);
    });

    test('handles squeezed and unbounded oscillations', () {
      check(gruntzLimit(Expr.parse('sin(x) / x'), 'x', Assumptions.none))
          .equals(IntegerNumber.zero);
      check(() => gruntzLimit(Expr.parse('sin(x)'), 'x', Assumptions.none))
          .throws<UnsupportedError>();
    });
  });
}
