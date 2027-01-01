import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  Relational rel(String s) => Expr.parse(s) as Relational;

  group('solveInequality', () {
    test('solves constant tautologies and contradictions', () {
      check(rel('2 < 5').solveInequality('x'))
          .deepEquals([VariableBounds.unbounded]);
      check(rel('5 < 2').solveInequality('x')).isEmpty;
      check(rel('3 == 3').solveInequality('x'))
          .deepEquals([VariableBounds.unbounded]);
      check(rel('3 != 3').solveInequality('x')).isEmpty;
    });

    test('solves linear numeric and parametric inequalities', () {
      check(rel('2 * x - 6 < 0').solveInequality('x'))
          .deepEquals([VariableBounds(upper: IntegerNumber.of(3))]);
      check(rel('-2 * x + 6 <= 0').solveInequality('x')).deepEquals([
        VariableBounds(lower: IntegerNumber.of(3), lowerInclusive: true),
      ]);

      final posA = rel(
        'a * x + b > 0',
      ).solveInequality('x', assumptions: Assumptions.none.withPositive('a'));
      check(posA.length).equals(1);
      check(posA.first.lowerInclusive).isFalse;
      check(posA.first.upper).isNull;
      check(posA.first.lower).equals(Expr.parse('-b / a').simplify());

      final negA = rel(
        'a * x + b > 0',
      ).solveInequality('x', assumptions: Assumptions.none.withNegative('a'));
      check(negA.length).equals(1);
      check(negA.first.lower).isNull;
      check(negA.first.upperInclusive).isFalse;
      check(negA.first.upper).equals(Expr.parse('-b / a').simplify());
    });

    test('solves quadratic and cubic polynomial inequalities', () {
      check(rel('x^2 - 4 < 0').solveInequality('x')).deepEquals([
        VariableBounds(lower: IntegerNumber.of(-2), upper: IntegerNumber.of(2)),
      ]);

      check(rel('x^2 - 4 >= 0').solveInequality('x')).deepEquals([
        VariableBounds(upper: IntegerNumber.of(-2), upperInclusive: true),
        VariableBounds(lower: IntegerNumber.of(2), lowerInclusive: true),
      ]);

      check(rel('x^2 + 1 > 0').solveInequality('x'))
          .deepEquals([VariableBounds.unbounded]);

      check(rel('x^2 <= 0').solveInequality('x')).deepEquals([
        VariableBounds(
          lower: IntegerNumber.zero,
          lowerInclusive: true,
          upper: IntegerNumber.zero,
          upperInclusive: true,
        ),
      ]);

      check(rel('x^3 - x > 0').solveInequality('x')).deepEquals([
        VariableBounds(lower: IntegerNumber.of(-1), upper: IntegerNumber.zero),
        VariableBounds(lower: IntegerNumber.one),
      ]);
    });

    test('handles rational inequalities while excluding poles', () {
      check(rel('(x - 1) / (x + 2) >= 0').solveInequality('x')).deepEquals([
        VariableBounds(upper: IntegerNumber.of(-2)),
        VariableBounds(lower: IntegerNumber.one, lowerInclusive: true),
      ]);

      check(rel('1 / x > 0').solveInequality('x'))
          .deepEquals([VariableBounds(lower: IntegerNumber.zero)]);
    });

    test('handles absolute value and even-root domain boundaries', () {
      check(rel('abs(x - 1) <= 3').solveInequality('x')).deepEquals([
        VariableBounds(
          lower: IntegerNumber.of(-2),
          lowerInclusive: true,
          upper: IntegerNumber.of(4),
          upperInclusive: true,
        ),
      ]);

      check(rel('sqrt(x - 2) > 1').solveInequality('x'))
          .deepEquals([VariableBounds(lower: IntegerNumber.of(3))]);
    });

    test('handles equality, not-equal, and intersects assumptions bounds', () {
      check(rel('x^2 == 9').solveInequality('x')).deepEquals([
        VariableBounds(
          lower: IntegerNumber.of(-3),
          lowerInclusive: true,
          upper: IntegerNumber.of(-3),
          upperInclusive: true,
        ),
        VariableBounds(
          lower: IntegerNumber.of(3),
          lowerInclusive: true,
          upper: IntegerNumber.of(3),
          upperInclusive: true,
        ),
      ]);

      check(rel('x != 0').solveInequality('x')).deepEquals([
        VariableBounds(upper: IntegerNumber.zero),
        VariableBounds(lower: IntegerNumber.zero),
      ]);

      final masked = rel('x^2 - 4 <= 0').solveInequality(
        'x',
        assumptions: Assumptions.none.withBounds(
          'x',
          lower: IntegerNumber.zero,
          lowerInclusive: false,
        ),
      );
      check(masked).deepEquals([
        VariableBounds(
          lower: IntegerNumber.zero,
          upper: IntegerNumber.of(2),
          upperInclusive: true,
        ),
      ]);
    });

    test('handles linear equal/notEqual, unknown constant relation, transcendental signs, and full bound intersections', () {
      // Unknown constant relation throws UnsupportedError.
      check(() => rel('a > 0').solveInequality('x')).throws<UnsupportedError>();

      // Linear fast path with == and != and negative leading coefficient.
      check(rel('-2 * x + 6 == 0').solveInequality('x')).deepEquals([
        VariableBounds(
          lower: IntegerNumber.of(3),
          lowerInclusive: true,
          upper: IntegerNumber.of(3),
          upperInclusive: true,
        ),
      ]);
      check(rel('-2 * x + 6 != 0').solveInequality('x')).deepEquals([
        VariableBounds(upper: IntegerNumber.of(3)),
        VariableBounds(lower: IntegerNumber.of(3)),
      ]);

      // Transcendental constant where oracle.signOf is unknown and falls back
      // to _tryRealValue / approximate().
      check(rel('erf(1) - 1/2 > 0').solveInequality('x'))
          .deepEquals([VariableBounds.unbounded]);
      check(rel('erf(1) - 1 > 0').solveInequality('x')).isEmpty;

      // Intersecting two-sided intervals with existing two-sided bounds
      // covering lower > maskLower, lower < maskLower, lower == maskLower,
      // upper < maskUpper, upper > maskUpper, upper == maskUpper, and disjoint.
      check(
        rel('x^2 - 9 <= 0').solveInequality(
          'x',
          assumptions: Assumptions.none.withBounds(
            'x',
            lower: IntegerNumber.of(-5),
            lowerInclusive: true,
            upper: IntegerNumber.of(1),
            upperInclusive: false,
          ),
        ),
      ).deepEquals([
        VariableBounds(
          lower: IntegerNumber.of(-3),
          lowerInclusive: true,
          upper: IntegerNumber.one,
          upperInclusive: false,
        ),
      ]);

      check(
        rel('x^2 - 9 <= 0').solveInequality(
          'x',
          assumptions: Assumptions.none.withBounds(
            'x',
            lower: IntegerNumber.of(-3),
            lowerInclusive: false,
            upper: IntegerNumber.of(3),
            upperInclusive: false,
          ),
        ),
      ).deepEquals([
        VariableBounds(
          lower: IntegerNumber.of(-3),
          lowerInclusive: false,
          upper: IntegerNumber.of(3),
          upperInclusive: false,
        ),
      ]);

      // Disjoint and touch-at-open-endpoint intersections return empty.
      check(
        rel('x^2 - 4 <= 0').solveInequality(
          'x',
          assumptions: Assumptions.none.withBounds(
            'x',
            lower: IntegerNumber.of(2),
            lowerInclusive: false,
            upper: IntegerNumber.of(5),
            upperInclusive: true,
          ),
        ),
      ).isEmpty;
      check(
        rel('x^2 - 4 <= 0').solveInequality(
          'x',
          assumptions: Assumptions.none.withBounds(
            'x',
            lower: IntegerNumber.of(5),
            lowerInclusive: true,
          ),
        ),
      ).isEmpty;

      // Non-compilable expression (uninterpreted symbol) falls back to substitute.
      check(rel('x^2 + f(0) > 0').solveInequality('x')).isEmpty;
    });

    test(
      'enforces sign, domain, non-zero, and relational assumptions on variable',
      () {
        // Positive/negative/non-negative/non-positive assumptions restrict solution intervals.
        check(
          rel('x^2 - 4 <= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withPositive('x'),
          ),
        ).deepEquals([
          VariableBounds(
            lower: IntegerNumber.zero,
            lowerInclusive: false,
            upper: IntegerNumber.two,
            upperInclusive: true,
          ),
        ]);
        check(
          rel('x^2 - 4 <= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withNegative('x'),
          ),
        ).deepEquals([
          VariableBounds(
            lower: IntegerNumber.of(-2),
            lowerInclusive: true,
            upper: IntegerNumber.zero,
            upperInclusive: false,
          ),
        ]);
        check(
          rel('x^2 - 4 <= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withNonNegative('x'),
          ),
        ).deepEquals([
          VariableBounds(
            lower: IntegerNumber.zero,
            lowerInclusive: true,
            upper: IntegerNumber.two,
            upperInclusive: true,
          ),
        ]);
        check(
          rel('x^2 - 4 <= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withNonPositive('x'),
          ),
        ).deepEquals([
          VariableBounds(
            lower: IntegerNumber.of(-2),
            lowerInclusive: true,
            upper: IntegerNumber.zero,
            upperInclusive: true,
          ),
        ]);
        check(
          rel('x^2 - 4 <= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withNonZero('x'),
          ),
        ).deepEquals([
          VariableBounds(
            lower: IntegerNumber.of(-2),
            lowerInclusive: true,
            upper: IntegerNumber.zero,
            upperInclusive: false,
          ),
          VariableBounds(
            lower: IntegerNumber.zero,
            lowerInclusive: false,
            upper: IntegerNumber.two,
            upperInclusive: true,
          ),
        ]);

        // Default positive domain applies to target variable as well.
        check(
          rel('x^2 - 4 <= 0')
              .solveInequality('x', assumptions: Assumptions.positive),
        ).deepEquals([
          VariableBounds(
            lower: IntegerNumber.zero,
            lowerInclusive: false,
            upper: IntegerNumber.two,
            upperInclusive: true,
          ),
        ]);

        // abs(x) - 2 <= 0 with x > 0 simplifies abs(x) -> x and intersects with (0, oo).
        check(
          rel('abs(x) - 2 <= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withPositive('x'),
          ),
        ).deepEquals([
          VariableBounds(
            lower: IntegerNumber.zero,
            lowerInclusive: false,
            upper: IntegerNumber.two,
            upperInclusive: true,
          ),
        ]);

        // Negative root close to zero must not be dropped before interval sampling.
        check(
          rel('x^2 - 1/100 >= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withPositive('x'),
          ),
        ).deepEquals([
          VariableBounds(lower: Expr.parse('1/10'), lowerInclusive: true),
        ]);

        // Relational assumptions on variable restrict solution intervals.
        check(
          rel('x^2 - 4 <= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withRelation(rel('x > 1')),
          ),
        ).deepEquals([
          VariableBounds(
            lower: IntegerNumber.one,
            lowerInclusive: false,
            upper: IntegerNumber.two,
            upperInclusive: true,
          ),
        ]);

        // Constant true relation returns the assumed domain intervals.
        check(
          rel('1 < 2').solveInequality(
            'x',
            assumptions: Assumptions.none.withPositive('x'),
          ),
        ).deepEquals([
          VariableBounds(lower: IntegerNumber.zero, lowerInclusive: false),
        ]);

        // Contradictory assumptions yield no solutions.
        check(
          rel('x^2 - 4 <= 0').solveInequality(
            'x',
            assumptions: Assumptions.none.withPositive('x').withNegative('x'),
          ),
        ).isEmpty;
      },
    );
  });
}
