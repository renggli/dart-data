import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/integration.dart';
import 'package:data/src/symbolic/calculus/integration/integration_elementary.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  const x = Variable('x');

  group('Elementary antiderivative helpers', () {
    test('handles negative scaled-square sine arguments', () {
      final negCoeff =
          IntegerNumber.one - Pow.of(IntegerNumber.of(5), FractionNumber.half);
      final expr = Fn.sin(negCoeff * x * x);
      final anti = expr.integrate('x');
      check(anti.anyNode((n) => n is Integral)).isFalse;
      check(
        (anti.derivative('x').evaluate(context: const {'x': 0.7}) -
                expr.evaluate(context: const {'x': 0.7}))
            .abs(),
      ).isCloseTo(0.0, 1e-8);
    });

    test('factors exponential factors out of logAntiderivative products', () {
      final expOnly = logAntiderivative(
        Mul.raw([
          Pow.of(Constant.e, x),
          Pow.of(Constant.e, IntegerNumber.two * x),
        ]),
        Assumptions.none,
      );
      check(expOnly).equals(IntegerNumber.of(3) * x);

      final withSingleConst = logAntiderivative(
        Mul.raw([IntegerNumber.two, Pow.of(Constant.e, x)]),
        Assumptions.none,
      );
      check(
        (withSingleConst.derivative('x').evaluate(context: const {'x': 0.5}) -
                1.0)
            .abs(),
      ).isCloseTo(0.0, 1e-10);

      final withConst = logAntiderivative(
        Mul.raw([
          IntegerNumber.two,
          IntegerNumber.of(3),
          Pow.of(Constant.e, x),
        ]),
        Assumptions.none,
      );
      check(
        (withConst.derivative('x').evaluate(context: const {'x': 0.5}) - 1.0)
            .abs(),
      ).isCloseTo(0.0, 1e-10);
    });

    test('integrates ln(|a + b * B^x|) and multi-constant log-exp forms', () {
      for (final (source, env) in const [
        ('ln(abs(3 + 2 * 2^x))', {'x': 0.5}),
        ('ln(a + b + exp(x))', {'x': 0.5, 'a': 1.2, 'b': 2.3}),
      ]) {
        final expr = Expr.parse(source);
        final anti = expr.integrate('x');
        check(anti.anyNode((n) => n is Integral)).isFalse;
        check(
          (anti.derivative('x').evaluate(context: env) -
                  expr.evaluate(context: env))
              .abs(),
        ).isCloseTo(0.0, 1e-8);
      }
    });

    test('evaluates Piecewise boundary limits and handles limit errors', () {
      final pwSingular = Piecewise([
        (
          relation: Relational.lessThan(x, IntegerNumber.one),
          expr: IntegerNumber.one / (x - IntegerNumber.one),
        ),
      ], otherwise: x);
      check(pwSingular.integrate('x')).isA<Piecewise>();

      final pwOscillating = Piecewise([
        (
          relation: Relational.lessThan(x, IntegerNumber.zero),
          expr: Fn.cos(IntegerNumber.one / x) / (x * x),
        ),
      ], otherwise: x);
      check(pwOscillating.integrate('x')).isA<Integral>();
    });

    test(
      'supports direct antiDerivative calls without budget and at depth limit',
      () {
        final direct = antiDerivative(
          x * x,
          'x',
          assumptions: Assumptions.none,
        );
        check(direct).equals(
          (Pow.of(x, IntegerNumber.of(3)) / IntegerNumber.of(3)).simplify(),
        );

        final atLimit = antiDerivative(
          x,
          'x',
          assumptions: Assumptions.none,
          depth: 9,
        );
        check(atLimit).isA<Integral>();
      },
    );
  });
}
