import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/summation_infinite.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Classic p-series and alternating series', () {
    test('evaluates Mercator, Gregory-Leibniz, and Basel p-series', () {
      check(
        infiniteSeriesClosedForm(
          Expr.parse('(-1)^(k + 1) / k').simplify(),
          'k',
          IntegerNumber.one,
          assumptions: Assumptions.none,
        ),
      ).equals(Fn.ln(IntegerNumber.two));

      check(
        infiniteSeriesClosedForm(
          Expr.parse('(-1)^k / (2 * k + 1)').simplify(),
          'k',
          IntegerNumber.zero,
          assumptions: Assumptions.none,
        ),
      ).equals((Constant.pi / IntegerNumber.of(4)).simplify());

      check(
        infiniteSeriesClosedForm(
          Expr.parse('1 / k^2').simplify(),
          'k',
          IntegerNumber.one,
          assumptions: Assumptions.none,
        ),
      ).equals(
        (Pow.of(Constant.pi, IntegerNumber.two) / IntegerNumber.of(6))
            .simplify(),
      );
    });

    test('factors out constants and evaluates telescoping rational sums', () {
      final res = infiniteSeriesClosedForm(
        Expr.parse('5 / (k * (k + 1))').simplify(),
        'k',
        IntegerNumber.one,
        assumptions: Assumptions.none,
      );
      check(res).isNotNull();
      check(res!.evaluate()).isCloseTo(5.0, 1e-12);
    });
  });

  group('Exponential, geometric, and boundary validation', () {
    test('evaluates exponential and additive convergent series', () {
      check(
        infiniteSeriesClosedForm(
          Expr.parse('1 / factorial(k)').simplify(),
          'k',
          IntegerNumber.zero,
          assumptions: Assumptions.none,
        ),
      ).equals(Constant.e);

      check(
        infiniteSeriesClosedForm(
          Expr.parse('(1/2)^k + (1/3)^k').simplify(),
          'k',
          IntegerNumber.zero,
          assumptions: Assumptions.none,
        ),
      ).equals(RationalNumber(7, 2));
    });

    test('returns null for non-integer start bounds', () {
      check(
        infiniteSeriesClosedForm(
          Expr.parse('(1/2)^k'),
          'k',
          const Variable('a'),
          assumptions: Assumptions.none,
        ),
      ).isNull;
    });
  });
}
