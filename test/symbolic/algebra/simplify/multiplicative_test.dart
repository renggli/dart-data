import 'package:checks/checks.dart';
import 'package:data/src/symbolic/algebra/simplify/multiplicative.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Multiplicative canonicalization and radical combination', () {
    test(
      'handles empty products, nested Mul flattening, and zero annihilator',
      () {
        const x = Variable('x');
        check(simplifyMul(const [], assumptions: Assumptions.none))
            .equals(IntegerNumber.one);
        check(simplifyMul([Mul.of(const [])], assumptions: Assumptions.none))
            .equals(IntegerNumber.one);
        check(simplifyMul([x], assumptions: Assumptions.none)).equals(x);
        check(
          simplifyMul([x, IntegerNumber.zero], assumptions: Assumptions.none),
        ).equals(IntegerNumber.zero);
        check(simplifyMul([x, RealNumber.zero], assumptions: Assumptions.none))
            .equals(RealNumber.zero);
        check(simplifyMul([RealNumber.zero, x], assumptions: Assumptions.none))
            .equals(RealNumber.zero);
      },
    );

    test('combines radical bases with positive and negative fractional exponents', () {
      check(Expr.parse('sqrt(x) * sqrt(y)').simplify().toString())
          .equals('sqrt(x) * sqrt(y)');
      check(
        Expr.parse('sqrt(x) * sqrt(y)')
            .simplify(assumptions: Assumptions.positive)
            .toString(),
      ).equals('sqrt(x * y)');
      check(
        Expr.parse('sqrt(x) / sqrt(y)')
            .simplify(assumptions: Assumptions.positive)
            .toString(),
      ).equals('sqrt(x / y)');
      check(
        simplifyMul([
          Pow.of(const Variable('x'), FractionNumber.negativeHalf),
          Pow.of(const Variable('y'), FractionNumber.half),
        ], assumptions: Assumptions.positive).toString(),
      ).equals('sqrt(y / x)');

      // When combinedBase already exists in baseExponents (unflattened via Pow)
      const x = Variable('x');
      const y = Variable('y');
      final xy = Mul.of([x, y]);
      final mergedExisting = simplifyMul([
        Pow.of(xy, IntegerNumber.two),
        Pow.of(x, FractionNumber.half),
        Pow.of(y, FractionNumber.half),
      ], assumptions: Assumptions.positive);
      check(mergedExisting.toString()).equals('(x * y) ^ (5/2)');

      final cancelledExisting = simplifyMul([
        Pow.of(xy, const RealNumber(-0.5)),
        Pow.of(x, FractionNumber.half),
        Pow.of(y, FractionNumber.half),
      ], assumptions: Assumptions.positive);
      check(cancelledExisting).equals(IntegerNumber.one);

      // Radical bases combination requires positive domain for denominator and at most one non-positive numerator
      check(Expr.parse('sqrt(2) / sqrt(y)').simplify().toString())
          .equals('sqrt(2) * y ^ (-1/2)');
      check(
        Expr.parse('sqrt(2) / sqrt(y)')
            .simplify(assumptions: Assumptions.positive)
            .toString(),
      ).equals('sqrt(2 / y)');
      check(Expr.parse('sqrt(2) * sqrt(x) * sqrt(y)').simplify().toString())
          .equals('sqrt(y) * sqrt(2 * x)');
      check(
        Expr.parse('sqrt(2) * sqrt(x) * sqrt(y)')
            .simplify(assumptions: Assumptions.positive)
            .toString(),
      ).equals('sqrt(2 * x * y)');
      check(Expr.parse('x^(1/3) * y^(1/3)').simplify().toString())
          .equals('x ^ (1/3) * y ^ (1/3)');
      check(
        Expr.parse('x^(1/3) * y^(1/3)')
            .simplify(assumptions: Assumptions.positive)
            .toString(),
      ).equals('(x * y) ^ (1/3)');
    });

    test('absorbs rational coefficients into negative integer radicals', () {
      check(Expr.parse('2 / sqrt(2)').simplify().toString()).equals('sqrt(2)');
      check(Expr.parse('6 / sqrt(3)').simplify().toString())
          .equals('2 * sqrt(3)');
      check(
        simplifyMul([
          IntegerNumber.of(4),
          Pow.of(IntegerNumber.two, RationalNumber(-3, 2)),
        ], assumptions: Assumptions.none).toString(),
      ).equals('sqrt(2)');

      // Product where simplifyPow produces a Mul (e.g. 12^(1/2) -> 2 * sqrt(3))
      check(
        simplifyMul([
          const Variable('x'),
          Pow.of(const Variable('x'), IntegerNumber.zero),
          Pow.of(IntegerNumber.of(12), FractionNumber.half),
        ], assumptions: Assumptions.none).toString(),
      ).equals('2 * x * sqrt(3)');

      // Product where radical bases fold to an integer Number
      check(
        simplifyMul([
          Pow.of(IntegerNumber.two, FractionNumber.half),
          Pow.of(IntegerNumber.two, FractionNumber.half),
          const Variable('x'),
        ], assumptions: Assumptions.none).toString(),
      ).equals('2 * x');

      check((Constant.infinity / Constant.infinity).simplify())
          .equals(Constant.undefined);
    });

    test('distributes exact division over additive factors', () {
      check(Expr.parse('(x^2 + x) / x').simplify().toString()).equals('1 + x');
      check(Expr.parse('2 * y * (x^2 + x) / x').simplify().toString())
          .equals('2 * y * (1 + x)');
      // Non-exact division is preserved as product (including Mul term with negative power)
      check(Expr.parse('(x^2 + 1) / x').simplify().toString())
          .equals('(1 + x ^ 2) / x');
      check(Expr.parse('(x^2 + y) / x').simplify().toString())
          .equals('(y + x ^ 2) / x');
      check(
        Expr.parse('(x^2 * sqrt(y^2) + x) / x')
            .simplify(
              assumptions: const Assumptions(
                domains: {'y': VariableDomain.positive},
              ),
            )
            .toString(),
      ).equals('1 + x * y');
    });

    test('simplifies division and sorts symbolic products with same base', () {
      check(
        simplifyDiv(
          const Variable('x'),
          IntegerNumber.zero,
          assumptions: Assumptions.none,
        ),
      ).equals(Constant.undefined);
      check(
        simplifyDiv(
          IntegerNumber.of(6),
          IntegerNumber.two,
          assumptions: Assumptions.none,
        ),
      ).equals(IntegerNumber.of(3));

      const x = Variable('x');
      final sorted = simplifySymbolicProduct(IntegerNumber.one, [
        Pow.of(x, IntegerNumber.of(3)),
        Pow.of(x, IntegerNumber.two),
      ]);
      check(sorted.toString()).equals('x ^ 5');
    });
  });

  group('OrderTerm multiplication rules', () {
    test(
      'absorbs scalars, constants, powers, and merges matching OrderTerms',
      () {
        const x = Variable('x');
        const y = Variable('y');
        const z = Variable('z');
        final ord2 = OrderTerm('x', 2);
        final ord3 = OrderTerm('x', 3);

        check(simplifyMul([ord2, ord3], assumptions: Assumptions.none))
            .equals(OrderTerm('x', 5));
        check(
          simplifyMul([
            IntegerNumber.of(5),
            ord2,
          ], assumptions: Assumptions.none),
        ).equals(ord2);
        check(simplifyMul([Constant.pi, ord2], assumptions: Assumptions.none))
            .equals(ord2);
        check(simplifyMul([x, ord2], assumptions: Assumptions.none))
            .equals(ord3);
        check(
          simplifyMul([
            Pow.of(x, IntegerNumber.of(3)),
            ord2,
          ], assumptions: Assumptions.none),
        ).equals(OrderTerm('x', 5));

        // Shifted point OrderTerm multiplication
        final shiftedOrd = OrderTerm('x', 2, point: IntegerNumber.one);
        final shiftedVar = x - IntegerNumber.one;
        check(
          simplifyMul([shiftedVar, shiftedOrd], assumptions: Assumptions.none),
        ).equals(OrderTerm('x', 3, point: IntegerNumber.one));
        check(
          simplifyMul([
            Pow.of(shiftedVar, IntegerNumber.of(3)),
            shiftedOrd,
          ], assumptions: Assumptions.none),
        ).equals(OrderTerm('x', 5, point: IntegerNumber.one));

        // Distributing OrderTerm over Add (collapsing and non-collapsing)
        check(
          simplifyMul([
            Add.of([IntegerNumber.one, x]),
            ord2,
          ], assumptions: Assumptions.none),
        ).equals(ord2);
        check(
          simplifyMul([
            ord2,
            Add.of([y, z]),
          ], assumptions: Assumptions.none).toString(),
        ).equals('y * O(x^2) + z * O(x^2)');
        check(
          simplifyMul([
            y,
            ord2,
            Add.of([y, z]),
          ], assumptions: Assumptions.none).toString(),
        ).equals('y * (y * O(x^2) + z * O(x^2))');
      },
    );

    test(
      'distributes exact division across multiple Add factors and powers',
      () {
        check(Expr.parse('(x^2 + x) * (y + 1) / x').simplify())
            .equals(Expr.parse('(1 + x) * (1 + y)').simplify());
        check(Expr.parse('(x^2 + 2*x) / (x * y)').simplify())
            .equals(Expr.parse('(2 + x) / y').simplify());
        check(Expr.parse('(x^2 + x) * (x^2 + 2*x) / x^2').simplify())
            .equals(Expr.parse('(1 + x) * (2 + x)').simplify());
      },
    );

    test(
      'cancels Factorial, Gamma, and Binomial ratios with integer shifts',
      () {
        check(Expr.parse('gamma(10000) / gamma(9999)').simplify())
            .equals(IntegerNumber.of(9999));
        check(Expr.parse('10000! / 9999!').simplify())
            .equals(IntegerNumber.of(10000));
        check(Expr.parse('(n + 2)! / n!').simplify())
            .equals(Expr.parse('(1 + n) * (2 + n)').simplify());
        check(Expr.parse('gamma(x + 2) / gamma(x)').simplify())
            .equals(Expr.parse('x * (1 + x)').simplify());
        check(Expr.parse('x! / gamma(x)').simplify())
            .equals(const Variable('x'));
        check(
          Expr.parse('binomial(10000, 2000) / binomial(10000, 1999)')
              .simplify(),
        ).equals(RationalNumber(8001, 2000));
        check(
          (Fn.gamma(IntegerNumber.of(102)) / Fn.gamma(IntegerNumber.of(-102)))
              .simplify(),
        ).not(.it()..equals(IntegerNumber.zero));
        check(
          (Fn.factorial(IntegerNumber.of(102)) /
                  Fn.factorial(IntegerNumber.of(-102)))
              .simplify(),
        ).equals(Constant.undefined);

        // Gamma cancellation with Mul terms, existing baseExponents, and partial power retention
        check(Expr.parse('gamma(2*n + 1) / gamma(2*n)').simplify().toString())
            .equals('2 * n');
        check(Expr.parse('n * gamma(n + 1) / gamma(n)').simplify().toString())
            .equals('n ^ 2');
        check(Expr.parse('gamma(x + 1)^2 / gamma(x)').simplify().toString())
            .equals('x * gamma(1 + x)');

        // RealNumber underflow to zero during factor multiplication & 0^positive simplification
        const x = Variable('x');
        const y = Variable('y');
        check(
          simplifyMul([
            const RealNumber(1e-200),
            const RealNumber(1e-200),
            x,
          ], assumptions: Assumptions.none),
        ).equals(const RealNumber(0.0));
        check(
          simplifyMul([
            const RealNumber(1e-200),
            Pow.raw(const RealNumber(1e200), const RealNumber(-1.0)),
            x,
          ], assumptions: Assumptions.none),
        ).equals(const RealNumber(0.0));
        check(
          simplifyMul([
            y,
            Pow.raw(IntegerNumber.zero, x),
          ], assumptions: Assumptions.positive),
        ).equals(IntegerNumber.zero);
      },
    );
  });
}
