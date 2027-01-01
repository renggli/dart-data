import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('FourierTransformExtension.fourierTransform', () {
    test('transforms Gaussians and shifted Gaussians', () {
      final f1 = Expr.parse('exp(-t^2)');
      final fw1 = f1.fourierTransform('t', 'w');
      check((fw1 - Expr.parse('sqrt(pi) * exp(-w^2 / 4)')).simplify())
          .equals(IntegerNumber.zero);

      const posA = Assumptions(domains: {'a': VariableDomain.positive});
      final f2 = Expr.parse('exp(-a * t^2)');
      final fw2 = f2.fourierTransform('t', 'w', assumptions: posA);
      check(
        (fw2 - Expr.parse('sqrt(pi / a) * exp(-w^2 / (4 * a))')).simplify(
          assumptions: posA,
        ),
      ).equals(IntegerNumber.zero);
    });

    test('transforms bilateral decaying exponentials and Lorentzians', () {
      const posA = Assumptions(domains: {'a': VariableDomain.positive});

      final expAbs = Expr.parse('exp(-a * abs(t))');
      final fExpAbs = expAbs.fourierTransform('t', 'w', assumptions: posA);
      check(
        (fExpAbs - Expr.parse('2 * a / (a^2 + w^2)')).simplify(
          assumptions: posA,
        ),
      ).equals(IntegerNumber.zero);

      final lorentz = Expr.parse('1 / (a^2 + t^2)');
      final fLorentz = lorentz.fourierTransform('t', 'w', assumptions: posA);
      check(
        (fLorentz - Expr.parse('pi / a * exp(-a * abs(w))')).simplify(
          assumptions: posA,
        ),
      ).equals(IntegerNumber.zero);
    });

    test(
      'handles frequency modulation, cosine modulation, and t^n weighting',
      () {
        final modulated = Expr.parse('exp(i * 3 * t) * exp(-t^2)');
        final fMod = modulated.fourierTransform('t', 'w');
        check(
          (fMod - Expr.parse('sqrt(pi) * exp(-(w - 3)^2 / 4)'))
              .expand()
              .simplify(),
        ).equals(IntegerNumber.zero);

        final cosMod = Expr.parse('cos(2 * t) * exp(-abs(t))');
        final fCos = cosMod.fourierTransform('t', 'w');
        final expectedCos = Expr.parse(
          '1 / (1 + (w - 2)^2) + 1 / (1 + (w + 2)^2)',
        );
        check((fCos - expectedCos).together().simplify())
            .equals(IntegerNumber.zero);

        final tGauss = Expr.parse('t * exp(-t^2)');
        final fTGauss = tGauss.fourierTransform('t', 'w');
        check(
          (fTGauss - Expr.parse('-i * w * sqrt(pi) / 2 * exp(-w^2 / 4)'))
              .simplify(),
        ).equals(IntegerNumber.zero);
      },
    );

    test('transforms rectangular pulse, sinc, and causal exponential', () {
      const t = Variable('t');
      final rect = Piecewise([
        (
          relation: Relational.lessEqual(Fn.abs(t), IntegerNumber.of(2)),
          expr: IntegerNumber.one,
        ),
      ], otherwise: IntegerNumber.zero);
      final fRect = rect.fourierTransform('t', 'w');
      check((fRect - Expr.parse('2 * sin(2 * w) / w')).simplify())
          .equals(IntegerNumber.zero);

      final sinc = Expr.parse('sin(3 * t) / t');
      final fSinc = sinc.fourierTransform('t', 'w');
      check(fSinc).isA<Piecewise>();
      final pw = fSinc as Piecewise;
      check(pw.branches.single.expr).equals(Constant.pi);

      final causal = Piecewise([
        (
          relation: Relational.greaterEqual(t, IntegerNumber.zero),
          expr: Expr.parse('exp(-2 * t)'),
        ),
      ], otherwise: IntegerNumber.zero);
      final fCausal = causal.fourierTransform('t', 'w');
      check((fCausal - Expr.parse('1 / (2 + i * w)')).simplify())
          .equals(IntegerNumber.zero);
    });

    test('returns unevaluated Integral when no closed form is known', () {
      final unknown = Fn.symbolic('g', [const Variable('t')]);
      final res = unknown.fourierTransform('t', 'w');
      check(res).isA<Integral>();
    });

    test('throws ArgumentError when time and frequency variables collide', () {
      check(() => Expr.parse('exp(-t^2)').fourierTransform('t', 't'))
          .throws<ArgumentError>();
      check(() => Expr.parse('exp(-w^2)').inverseFourierTransform('w', 'w'))
          .throws<ArgumentError>();
    });
  });

  group('FourierTransformExtension.inverseFourierTransform', () {
    test('inverts Gaussian, Lorentzian, and causal frequency responses', () {
      final g = Expr.parse('sqrt(pi) * exp(-w^2 / 4)');
      final invG = g.inverseFourierTransform('w', 't');
      check((invG - Expr.parse('exp(-t^2)')).simplify())
          .equals(IntegerNumber.zero);

      const posA = Assumptions(domains: {'a': VariableDomain.positive});
      final lor = Expr.parse('2 * a / (a^2 + w^2)');
      final invLor = lor.inverseFourierTransform('w', 't', assumptions: posA);
      check(
        (invLor - Expr.parse('exp(-a * abs(t))')).simplify(assumptions: posA),
      ).equals(IntegerNumber.zero);

      final onePole = Expr.parse('1 / (2 + i * w)');
      final invOnePole = onePole.inverseFourierTransform('w', 't');
      check(invOnePole).isA<Piecewise>();
      final pw = invOnePole as Piecewise;
      check((pw.branches.single.expr - Expr.parse('exp(-2 * t)')).simplify())
          .equals(IntegerNumber.zero);

      // Round-trip FT -> IFT of 1/(2 - i*t) and 1/(2 + i*t) (scaled Piecewise).
      for (final src in const ['1 / (2 - i * t)', '1 / (2 + i * t)']) {
        final orig = Expr.parse(src);
        final ft = orig.fourierTransform('t', 'w');
        final rt = ft.inverseFourierTransform('w', 't');
        check((rt - orig).simplify(), because: src).equals(IntegerNumber.zero);
      }
    });

    test('handles zero, linearity, sine/exp modulation, higher t^n, shifted exponentials, partial fractions, quadratic poles, and unevaluated IFT', () {
      // Zero and additive linearity.
      check(IntegerNumber.zero.fourierTransform('t', 'w'))
          .equals(IntegerNumber.zero);
      final sumFt = Expr.parse('exp(-t^2) + exp(-abs(t))')
          .fourierTransform('t', 'w');
      check(
        (sumFt - Expr.parse('sqrt(pi) * exp(-w^2 / 4) + 2 / (1 + w^2)'))
            .simplify(),
      ).equals(IntegerNumber.zero);

      // Phase-shifted frequency modulation exp(i*3*t + 1) / (1 + t^2) (stays Mul)
      // and additive product expansion (1 + t) * exp(-t^2).
      final phaseMod = Expr.parse('exp(i * 3 * t + 1) / (1 + t^2)')
          .fourierTransform('t', 'w');
      check((phaseMod - Expr.parse('e * pi * exp(-abs(w - 3))')).simplify())
          .equals(IntegerNumber.zero);

      final expandedProd = Expr.parse('(1 + t) * exp(-t^2)')
          .fourierTransform('t', 'w');
      check(
        (expandedProd -
                Expr.parse('sqrt(pi) * exp(-w^2 / 4) * (1 - i * w / 2)'))
            .expand()
            .simplify(),
      ).equals(IntegerNumber.zero);

      // Sine modulation sin(2*t) * exp(-abs(t)) and higher power t^2 * exp(-t^2).
      final sinMod = Expr.parse('sin(2 * t) * exp(-abs(t))')
          .fourierTransform('t', 'w');
      check(sinMod.anyNode((n) => n is Integral)).isFalse;
      final t2Gauss = Expr.parse('t^2 * exp(-t^2)').fourierTransform('t', 'w');
      check(
        (t2Gauss - Expr.parse('sqrt(pi) / 4 * (2 - w^2) * exp(-w^2 / 4)'))
            .expand()
            .simplify(),
      ).equals(IntegerNumber.zero);

      // Shifted bilateral exponential exp(-2 * abs(t - 3) + 1).
      final shiftedBi = Expr.parse('exp(-2 * abs(t - 3) + 1)')
          .fourierTransform('t', 'w');
      check(
        (shiftedBi - Expr.parse('4 * e * exp(-3 * i * w) / (4 + w^2)'))
            .simplify(),
      ).equals(IntegerNumber.zero);

      // Causal and anti-causal exponentials with constant offset b != 0.
      const t = Variable('t');
      final causalShift = Piecewise([
        (
          relation: Relational.greaterThan(t, IntegerNumber.zero),
          expr: Expr.parse('exp(-2 * t + 1)'),
        ),
      ], otherwise: IntegerNumber.zero);
      check(
        (causalShift.fourierTransform('t', 'w') - Expr.parse('e / (2 + i * w)'))
            .simplify(),
      ).equals(IntegerNumber.zero);

      final antiCausal = Piecewise([
        (
          relation: Relational.lessThan(t, IntegerNumber.zero),
          expr: Expr.parse('exp(2 * t + 1)'),
        ),
      ], otherwise: IntegerNumber.zero);
      check(
        (antiCausal.fourierTransform('t', 'w') - Expr.parse('e / (2 - i * w)'))
            .simplify(),
      ).equals(IntegerNumber.zero);

      // Partial fractions for 1 / ((t^2 + 1) * (t^2 + 4)).
      final pf = Expr.parse('1 / ((t^2 + 1) * (t^2 + 4))')
          .fourierTransform('t', 'w');
      check(
        (pf - Expr.parse('pi / 3 * exp(-abs(w)) - pi / 6 * exp(-2 * abs(w))'))
            .simplify(),
      ).equals(IntegerNumber.zero);

      // Quadratic pole with negative leading coeff and linear numerator (t + 1) / (-t^2 - 2*t - 5).
      final negQuad = Expr.parse('(t + 1) / (-t^2 - 2 * t - 5)')
          .fourierTransform('t', 'w');
      check(negQuad.anyNode((n) => n is Integral)).isFalse;

      // Inverse FT of Piecewise with strict < / > relations and unevaluated fallback.
      const w = Variable('w');
      final strictPw = Piecewise([
        (
          relation: Relational.lessThan(w, IntegerNumber.zero),
          expr: Expr.parse('exp(2 * w)'),
        ),
      ], otherwise: IntegerNumber.zero);
      final strictIft = strictPw.inverseFourierTransform('w', 't');
      check(strictIft.anyNode((n) => n is Integral)).isFalse;

      final strictGtPw = Piecewise([
        (
          relation: Relational.greaterThan(w, IntegerNumber.zero),
          expr: Expr.parse('exp(-2 * w)'),
        ),
      ], otherwise: IntegerNumber.zero);
      check(
        strictGtPw
            .inverseFourierTransform('w', 't')
            .anyNode((n) => n is Integral),
      ).isFalse;

      final unknownIft = Fn.symbolic('H', [
        w,
      ]).inverseFourierTransform('w', 't');
      check(unknownIft.anyNode((n) => n is Integral)).isTrue;

      // Inverse FT of sinc simplifies negated Piecewise relation abs(-t) -> abs(t).
      final sincIft = Expr.parse('sin(2 * w) / w')
          .inverseFourierTransform('w', 't');
      check(sincIft).isA<Piecewise>();
      final sincPw = sincIft as Piecewise;
      check(sincPw.branches.first.relation.toString()).equals('abs(t) < 2');
      check(sincPw.branches.first.expr).equals(FractionNumber.half);
    });
  });
}
