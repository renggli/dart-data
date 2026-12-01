import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/integration_power_mul.dart';
import 'package:data/src/symbolic/calculus/integration/parts.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  const x = Variable('x');

  void verifyIndefinite(
    Expr expr, {
    Map<String, double> env = const {'x': 0.5},
    Assumptions assumptions = Assumptions.none,
    double tol = 1e-7,
  }) {
    final anti = expr.integrate('x', assumptions: assumptions);
    check(anti.anyNode((n) => n is Integral)).isFalse;
    check(
      (anti.derivative('x').evaluate(context: env) -
              expr.evaluate(context: env))
          .abs(),
    ).isCloseTo(0.0, tol);
  }

  group('Power and product integration', () {
    test('integrates squared scaled trig and higher tanh powers', () {
      verifyIndefinite(Expr.parse('sin(x^2)^2'), env: const {'x': 0.7});
      verifyIndefinite(Expr.parse('cos(x^2)^2'), env: const {'x': 0.7});
      verifyIndefinite(Expr.parse('tanh(x)^3'), env: const {'x': 0.6});
      verifyIndefinite(Expr.parse('tanh(2 * x + 1)^4'), env: const {'x': 0.4});
    });

    test('integrates additive product rules and linear-exp elimination', () {
      verifyIndefinite(
        Expr.parse('3 * x^2 * exp(x^3 + x) + exp(x^3 + x)'),
        env: const {'x': 0.5},
      );

      for (final (source, env) in const [
        ('exp(x) * (asin(x) + 1 / sqrt(1 - x^2))', {'x': 0.4}),
        ('exp(x) * (acos(x) - 1 / sqrt(1 - x^2))', {'x': 0.4}),
        ('exp(x) * (asinh(x) + 1 / sqrt(x^2 + 1))', {'x': 0.4}),
        ('exp(x) * (acosh(x) + 1 / (sqrt(x - 1) * sqrt(x + 1)))', {'x': 1.5}),
        ('exp(x) * (atanh(x) + 1 / (1 - x^2))', {'x': 0.4}),
      ]) {
        verifyIndefinite(Expr.parse(source), env: env);
      }

      // 8-step elimination finishing on step 8 with remaining == 0.
      final step8 = Expr.parse(
        'exp(x) * (x^7 * atan(x) + '
        '(x^7 - 7*x^6 + 42*x^5 - 210*x^4 + 840*x^3 - 2520*x^2 + 5040*x - 5040) / (1 + x^2))',
      );
      verifyIndefinite(step8, env: const {'x': 0.4}, tol: 1e-6);
    });

    test('rewrites power-log identities and exp of inverse trig/hyp', () {
      verifyIndefinite(
        Expr.parse('sin(sqrt(2 * x^2))'),
        env: const {'x': 0.7},
        assumptions: Assumptions.positive,
      );

      for (final (source, env) in const [
        ('exp(1 + 2 * atanh(x))', {'x': 0.4}),
        ('exp(2 * atanh(x^2))', {'x': 0.4}),
        ('exp(asinh(x))', {'x': 0.5}),
        ('exp(acosh(x))', {'x': 1.5}),
      ]) {
        verifyIndefinite(Expr.parse(source), env: env);
      }

      final expAtanNL = Expr.parse('exp(2 * i * atan(x^2))');
      final antiAtanNL = expAtanNL.integrate('x');
      check(antiAtanNL.anyNode((n) => n is Integral)).isFalse;
      final cEnv = {'x': const Complex(0.4, 0.2)};
      check(
        (antiAtanNL.derivative('x').evaluateComplex(context: cEnv) -
                expAtanNL.evaluateComplex(context: cEnv))
            .abs(),
      ).isCloseTo(0.0, 1e-7);

      check(
        tryRewriteExpInverseTrigHyp(
          Expr.parse('exp(2 * a * i * atan(x^2))'),
          'x',
          assumptions: Assumptions.none,
        ),
      ).isNull;

      for (final (source, env) in const [
        ('exp(2 * atanh(x^2))', {'x': 0.4}),
        ('exp(asinh(x))', {'x': 0.5}),
        ('exp(acosh(x))', {'x': 1.5}),
      ]) {
        final expr = Expr.parse(source);
        final res = tryRewriteExpInverseTrigHyp(
          expr,
          'x',
          assumptions: Assumptions.none,
        );
        check(res).isNotNull();
        check(
          (res!.derivative('x').evaluate(context: env) -
                  expr.evaluate(context: env))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }

      final rw = rewritePowerLogIdentities(
        Expr.parse('sin((2 * x^2)^k)'),
        'x',
        assumptions: Assumptions.positive,
      );
      check(rw).equals(Expr.parse('sin(2^k * x^(2 * k))').simplify());
    });

    test('integrates scaled linear-power times affine-log powers', () {
      for (final (source, env) in const [
        ('(2 * x + 2)^2 * ln(x + 1)', {'x': 0.7}),
        ('1 / ((x + 1) * (1 + 2 * ln(x + 1)))', {'x': 0.7}),
        ('(1 + 2 * ln(x + 1))^2 / (x + 1)', {'x': 0.7}),
      ]) {
        verifyIndefinite(Expr.parse(source), env: env);
      }

      for (final (source, env) in const [
        (
          '(x + 1)^(-1) * (1 + 2 * ln(3 * (x + 1)^n))^(-1)',
          {'x': 0.7, 'n': 1.5},
        ),
        ('(x + 1)^(-1) * (1 + 2 * ln(3 * (x + 1)^n))^2', {'x': 0.7, 'n': 1.5}),
      ]) {
        final expr = Expr.parse(source);
        final anti = expr.integrate('x');
        check(anti.anyNode((n) => n is Integral)).isFalse;
        check(
          (anti.derivative('x').evaluate(context: env) -
                  expr.evaluate(context: env))
              .abs(),
        ).isCloseTo(0.0, 1e-7);
      }
    });

    test(
      'handles direct antiDerivMul and tryIntegrationByParts edge cases',
      () {
        final mulExp = antiDerivMul(
          Mul.raw([
            Pow.of(Constant.e, x),
            Pow.of(Constant.e, -IntegerNumber.two * x),
          ]),
          'x',
          assumptions: Assumptions.none,
        );
        check(mulExp).isA<Integral>();

        final ibpSymPowLn = tryIntegrationByParts(
          Pow.of(x, const Variable('k')),
          Fn.ln(IntegerNumber.two * x),
          'x',
          assumptions: Assumptions.none,
        );
        check(ibpSymPowLn).isNotNull();
        final env = {'x': 1.5, 'k': 2.5};
        check(
          (ibpSymPowLn!.derivative('x').evaluate(context: env) -
                  Expr.parse('x^k * ln(2 * x)').evaluate(context: env))
              .abs(),
        ).isCloseTo(0.0, 1e-8);
      },
    );
  });
}
