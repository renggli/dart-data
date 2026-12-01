import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/trigonometric_helpers.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  const x = Variable('x');

  group('Trigonometric helper routines', () {
    test('applies symbolic trig power product with constant scale', () {
      final expr =
          (IntegerNumber.two *
                  Pow.of(Fn.sin(x), const Variable('n')) *
                  Pow.of(Fn.cos(x), IntegerNumber.of(3)))
              .simplify();
      final res = trySymbolicTrigPowerProduct(
        expr,
        'x',
        assumptions: Assumptions.none,
      );
      check(res).isNotNull();
      final env = {'x': 0.4, 'n': 1.5};
      check(
        (res!.derivative('x').evaluate(context: env) -
                expr.evaluate(context: env))
            .abs(),
      ).isCloseTo(0.0, 1e-8);
    });

    test('replaces tan in Weierstrass substitution helper', () {
      const tVar = Variable('_wt');
      final replaced = replaceTrigWithWeierstrass(Fn.tan(x), x, tVar);
      check(replaced.simplify()).equals(
        ((IntegerNumber.two * tVar) / (IntegerNumber.one - tVar * tVar))
            .simplify(),
      );
    });

    test('replaces hyperbolic squares and shifts in helper routines', () {
      const tVar = Variable('_ht');
      final replaced = replaceHypWithTanh(
        Fn.sinh(x) * Fn.cosh(x) +
            Pow.of(Fn.sinh(x), IntegerNumber.two) +
            Pow.of(Fn.cosh(x), IntegerNumber.two),
        x,
        tVar,
      );
      check(replaced.anyNode((n) => n == x)).isFalse;

      final expReplaced = replaceHypWithExp(
        Pow.of(Constant.e, x + IntegerNumber.one) * Fn.sinh(x),
        x,
        const Variable('_w'),
      );
      check(expReplaced.anyNode((n) => n == x)).isFalse;

      final tanhZeroReplaced = replaceHypWithTanh(
        Fn.cosh(x) * Pow.of(Fn.sinh(x), IntegerNumber.negativeOne),
        x,
        tVar,
      );
      check(tanhZeroReplaced.anyNode((n) => n == x)).isFalse;

      final zeroExpTrig = trySymbolicTrigPowerProduct(
        Expr.parse('sin(a + b * x)^(-1.0) * cos(a + b * x)^3'),
        'x',
        assumptions: Assumptions.none,
      );
      check(zeroExpTrig).isNotNull();
      final zEnv = {'x': 0.4, 'a': 0.3, 'b': 0.8};
      check(
        (zeroExpTrig!.derivative('x').evaluate(context: zEnv) -
                Expr.parse('sin(a + b * x)^(-1.0) * cos(a + b * x)^3')
                    .evaluate(context: zEnv))
            .abs(),
      ).isCloseTo(0.0, 1e-8);
    });
  });
}
