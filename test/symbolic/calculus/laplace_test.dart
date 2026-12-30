import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  void checkEquivalent(Expr actual, Expr expected, {String? variable}) {
    final diff = (actual - expected).simplify();
    if (diff == IntegerNumber.zero) return;
    if (variable != null) {
      final fActual = actual.toFunction1D(variable);
      final fExpected = expected.toFunction1D(variable);
      for (final x in [1.7, 2.3, 3.1, 4.5]) {
        final a = fActual(x);
        final e = fExpected(x);
        if (a.isFinite && e.isFinite) {
          check(
            a,
            because: 'actual=$actual, expected=$expected at $variable=$x',
          ).isCloseTo(e, 1e-8 * (e.abs() > 1.0 ? e.abs() : 1.0));
        }
      }
      return;
    }
    check(diff).equals(IntegerNumber.zero);
  }

  group('laplaceTransform', () {
    test('transforms constants, integer and fractional powers', () {
      checkEquivalent(
        Expr.parse('5').laplaceTransform('t', 's'),
        Expr.parse('5 / s'),
      );
      checkEquivalent(
        Expr.parse('t').laplaceTransform('t', 's'),
        Expr.parse('1 / s^2'),
      );
      checkEquivalent(
        Expr.parse('t^3').laplaceTransform('t', 's'),
        Expr.parse('6 / s^4'),
      );
      checkEquivalent(
        Expr.parse('t^(1/2)').laplaceTransform('t', 's'),
        Expr.parse('gamma(3/2) / s^(3/2)'),
        variable: 's',
      );
    });

    test(
      'transforms exponentials, trigonometric, and hyperbolic functions',
      () {
        checkEquivalent(
          Expr.parse('exp(2 * t)').laplaceTransform('t', 's'),
          Expr.parse('1 / (s - 2)'),
          variable: 's',
        );
        checkEquivalent(
          Expr.parse('sin(3 * t)').laplaceTransform('t', 's'),
          Expr.parse('3 / (s^2 + 9)'),
          variable: 's',
        );
        checkEquivalent(
          Expr.parse('cos(3 * t)').laplaceTransform('t', 's'),
          Expr.parse('s / (s^2 + 9)'),
          variable: 's',
        );
        checkEquivalent(
          Expr.parse('sinh(2 * t)').laplaceTransform('t', 's'),
          Expr.parse('2 / (s^2 - 4)'),
          variable: 's',
        );
        checkEquivalent(
          Expr.parse('cosh(2 * t)').laplaceTransform('t', 's'),
          Expr.parse('s / (s^2 - 4)'),
          variable: 's',
        );
      },
    );

    test(
      'applies linearity, frequency shift, and frequency differentiation',
      () {
        checkEquivalent(
          Expr.parse('3 * t + 2 * exp(-t)').laplaceTransform('t', 's'),
          Expr.parse('3 / s^2 + 2 / (s + 1)'),
          variable: 's',
        );
        checkEquivalent(
          Expr.parse('exp(-2 * t) * sin(3 * t)').laplaceTransform('t', 's'),
          Expr.parse('3 / ((s + 2)^2 + 9)'),
          variable: 's',
        );
        checkEquivalent(
          Expr.parse('t * exp(a * t)').laplaceTransform('t', 's'),
          Expr.parse('1 / (s - a)^2'),
        );
        checkEquivalent(
          Expr.parse('t^2 * sin(2 * t)').laplaceTransform('t', 's'),
          Expr.parse('4 * (3 * s^2 - 4) / (s^2 + 4)^3'),
          variable: 's',
        );
      },
    );

    test('returns unevaluated Integral when no closed form exists and validates vars', () {
      final res = Expr.parse('sin(t^3)').laplaceTransform('t', 's');
      check(res).isA<Integral>();
      check(() => Expr.parse('t').laplaceTransform('t', 't'))
          .throws<ArgumentError>();
    });
  });

  group('inverseLaplaceTransform', () {
    test('inverts powers and linear poles', () {
      checkEquivalent(
        Expr.parse('1 / s').inverseLaplaceTransform('s', 't'),
        IntegerNumber.one,
      );
      checkEquivalent(
        Expr.parse('6 / s^4').inverseLaplaceTransform('s', 't'),
        Expr.parse('t^3'),
      );
      checkEquivalent(
        Expr.parse('1 / (s - 2)').inverseLaplaceTransform('s', 't'),
        Expr.parse('exp(2 * t)'),
      );
      checkEquivalent(
        Expr.parse('1 / (s + 3)^3').inverseLaplaceTransform('s', 't'),
        Expr.parse('t^2 * exp(-3 * t) / 2'),
      );
    });

    test('inverts quadratic, damped, and repeated quadratic denominators', () {
      checkEquivalent(
        Expr.parse('3 / (s^2 + 9)').inverseLaplaceTransform('s', 't'),
        Expr.parse('sin(3 * t)'),
        variable: 't',
      );
      checkEquivalent(
        Expr.parse('s / (s^2 + 9)').inverseLaplaceTransform('s', 't'),
        Expr.parse('cos(3 * t)'),
        variable: 't',
      );
      checkEquivalent(
        Expr.parse('(s + 1) / ((s + 1)^2 + 4)')
            .inverseLaplaceTransform('s', 't'),
        Expr.parse('exp(-t) * cos(2 * t)'),
        variable: 't',
      );
      checkEquivalent(
        Expr.parse('1 / (s^2 + 1)^2').inverseLaplaceTransform('s', 't'),
        Expr.parse('(sin(t) - t * cos(t)) / 2'),
        variable: 't',
      );
    });

    test(
      'inverts partial-fraction rational expressions and time-shifted terms',
      () {
        checkEquivalent(
          Expr.parse('1 / ((s - 1) * (s + 2))')
              .inverseLaplaceTransform('s', 't'),
          Expr.parse('(exp(t) - exp(-2 * t)) / 3'),
          variable: 't',
        );
        checkEquivalent(
          Expr.parse('(2 * s + 3) / (s^2 + 3 * s + 2)')
              .inverseLaplaceTransform('s', 't'),
          Expr.parse('exp(-t) + exp(-2 * t)'),
          variable: 't',
        );

        final shifted = Expr.parse('exp(-2 * s) / s')
            .inverseLaplaceTransform('s', 't');
        check(shifted).isA<Piecewise>();
        final pw = shifted as Piecewise;
        check(pw.branches.length).equals(1);
        check(pw.branches.first.relation).equals(
          Relational.greaterEqual(const Variable('t'), IntegerNumber.two),
        );
        check(pw.branches.first.expr).equals(IntegerNumber.one);
        check(pw.otherwise).equals(IntegerNumber.zero);
      },
    );

    test('round-trips forward and inverse transforms and validates errors', () {
      final original = Expr.parse('2 * exp(-t) + 3 * cos(2 * t)');
      final freq = original.laplaceTransform('t', 's');
      final recovered = freq.inverseLaplaceTransform('s', 't');
      checkEquivalent(recovered, original, variable: 't');

      check(() => Expr.parse('1 / s').inverseLaplaceTransform('s', 's'))
          .throws<ArgumentError>();
      check(() => Expr.parse('sin(s)').inverseLaplaceTransform('s', 't'))
          .throws<UnsupportedError>();
    });
  });
}
