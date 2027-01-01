import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/special.dart';
import 'package:more/number.dart' show Complex;
import 'package:test/scaffolding.dart';

void main() {
  group('lambertW', () {
    test('evaluates principal branch W_0 across standard and large inputs', () {
      check(lambertW(0.0)).equals(0.0);
      check(lambertW(math.e)).isCloseTo(1.0, 1e-14);
      check(lambertW(-1.0 / math.e)).equals(-1.0);

      final wVal = lambertW(2.0);
      check(wVal * math.exp(wVal)).isCloseTo(2.0, 1e-14);

      for (final x in [1e300, 1e307]) {
        final wLarge = lambertW(x);
        check(wLarge + math.log(wLarge)).isCloseTo(math.log(x), 1e-12);
      }
    });

    test('evaluates secondary branch W_{-1} including subnormal inputs', () {
      check(lambertW(0.0, branch: -1)).equals(double.negativeInfinity);
      check(lambertW(-1.0 / math.e, branch: -1)).equals(-1.0);

      final wVal = lambertW(-0.1, branch: -1);
      check(wVal * math.exp(wVal)).isCloseTo(-0.1, 1e-14);

      for (final x in [-1e-200, -1e-320]) {
        final wSmall = lambertW(x, branch: -1);
        check(wSmall + math.log(-wSmall)).isCloseTo(math.log(-x), 1e-12);
      }
    });

    test('maintains continuity near branch point and validates domains', () {
      const zNear = -0.35;
      final w0 = lambertW(zNear);
      check(w0).isGreaterThan(-1.0);
      check(w0 * math.exp(w0)).isCloseTo(zNear, 1e-14);

      final w1 = lambertW(zNear, branch: -1);
      check(w1).isLessThan(-1.0);
      check(w1 * math.exp(w1)).isCloseTo(zNear, 1e-14);

      const invE = 1.0 / math.e;
      final wClose = lambertW(-invE + 1e-15);
      check(wClose * math.exp(wClose)).isCloseTo(-invE + 1e-15, 1e-15);

      check(lambertW(-0.5)).isNaN;
      check(lambertW(-invE - 1e-14)).isNaN;
      check(lambertW(1.0, branch: -1)).isNaN;
      check(lambertW(double.infinity)).equals(double.infinity);
      check(() => lambertW(0.0, branch: 1)).throws<ArgumentError>();
    });
  });

  group('lambertWComplex', () {
    test('matches real values and satisfies W*exp(W) == z across branches', () {
      check(lambertWComplex(const Complex(2.0)).a)
          .isCloseTo(lambertW(2.0), 1e-14);
      check(lambertWComplex(const Complex(-0.1), branch: -1).a)
          .isCloseTo(lambertW(-0.1, branch: -1), 1e-14);

      for (final z in const [
        Complex(-1.5, 0.4),
        Complex(0.5, 1.2),
        Complex(10.0, -3.0),
        Complex(-0.35, 0.05),
      ]) {
        final w0 = lambertWComplex(z);
        check((w0 * w0.exp() - z).abs()).isLessThan(1e-12);
      }

      for (final z in const [Complex(-0.2, 0.3), Complex(-0.35, 0.05)]) {
        final w1 = lambertWComplex(z, branch: -1);
        check((w1 * w1.exp() - z).abs()).isLessThan(1e-12);
      }
    });

    test('avoids overflow/underflow for huge and tiny arguments', () {
      const zHuge = Complex(1e150, 1e140);
      final wHuge = lambertWComplex(zHuge);
      check((wHuge + wHuge.log() - zHuge.log()).abs()).isLessThan(1e-12);

      const zTiny = Complex(1e-150, 1e-150);
      final wTiny = lambertWComplex(zTiny, branch: -1);
      check(
        (wTiny +
                wTiny.log() -
                (zTiny.log() - const Complex(0.0, 2.0 * math.pi)))
            .abs(),
      ).isLessThan(1e-12);
    });

    test('handles zero, infinities, NaN, and invalid branches', () {
      check(lambertWComplex(Complex.zero)).equals(Complex.zero);
      check(lambertWComplex(Complex.zero, branch: -1))
          .equals(const Complex(double.negativeInfinity));
      check(lambertWComplex(const Complex(double.infinity)))
          .equals(const Complex(double.infinity));
      check(lambertWComplex(const Complex(double.infinity), branch: -1).isNaN)
          .isTrue;
      check(lambertWComplex(Complex.nan).isNaN).isTrue;
      check(lambertWComplex(const Complex(double.infinity, 1.0)).isNaN).isTrue;
      check(() => lambertWComplex(Complex.one, branch: 2))
          .throws<ArgumentError>();
    });

    test(
      'stays on principal branch W_0 across all quadrants and imaginary axis',
      () {
        const invE = 1.0 / math.e;
        for (var ix = -20; ix <= 20; ix++) {
          for (var iy = -15; iy <= 15; iy++) {
            if (ix == 0 && iy == 0) continue;
            final z = Complex(ix * 0.1, iy * 0.1);
            final w = lambertWComplex(z);
            final scale = math.max(1.0, z.abs());
            check(
              (w * w.exp() - z).abs(),
              because: 'residual at z=$z',
            ).isLessThan(1e-12 * scale);

            final eta = w.b.toDouble();
            check(eta.abs(), because: '|Im(W_0($z))| < pi').isLessThan(math.pi);
            if (z.b > 0) {
              check(eta, because: 'Im(W_0($z)) > 0').isGreaterThan(0.0);
            } else if (z.b < 0) {
              check(eta, because: 'Im(W_0($z)) < 0').isLessThan(0.0);
            } else if (z.a < -invE) {
              check(eta, because: 'Im(W_0($z)) > 0 on cut').isGreaterThan(0.0);
            }
            if (eta.abs() > 1e-12) {
              final bound = -eta / math.tan(eta);
              check(
                w.a.toDouble(),
                because: 'Re(W_0($z)) in principal strip',
              ).isGreaterOrEqual(bound - 1e-9);
            } else {
              check(
                w.a.toDouble(),
                because: 'Re(W_0($z)) >= -1',
              ).isGreaterOrEqual(-1.0 - 1e-12);
            }
          }
        }

        // Specifically spot-check points that previously hit wrong branches.
        for (final z in const [
          Complex(-0.1, 0.5),
          Complex(-0.05, 0.05),
          Complex(-0.2, -0.4),
          Complex(-0.5, 0.2),
        ]) {
          final w = lambertWComplex(z);
          final eta = w.b.toDouble();
          check((w * w.exp() - z).abs()).isLessThan(1e-12);
          check(w.a.toDouble()).isGreaterOrEqual(-eta / math.tan(eta) - 1e-9);
        }

        // Continuous across the imaginary axis.
        for (final y in const [-1.0, -0.5, -0.1, 0.1, 0.5, 1.0]) {
          final diff =
              lambertWComplex(Complex(-1e-6, y)) -
              lambertWComplex(Complex(1e-6, y));
          check(diff.abs(), because: 'continuity at y=$y').isLessThan(1e-5);
        }

        // Conjugate symmetry off the negative real branch cut.
        for (final z in const [
          Complex(-0.1, 0.5),
          Complex(-0.5, 0.2),
          Complex(-1.5, 0.4),
          Complex(0.7, 1.3),
        ]) {
          final w = lambertWComplex(z);
          final wConj = lambertWComplex(z.conjugate());
          check((wConj - w.conjugate()).abs()).isLessThan(1e-12);
        }
      },
    );

    test('matches reference values and branch-cut CCC continuity', () {
      final wNegOne = lambertWComplex(const Complex(-1.0));
      check(wNegOne.a).isCloseTo(-0.31813150520476413, 1e-12);
      check(wNegOne.b).isCloseTo(1.3372357014306895, 1e-12);

      final wI = lambertWComplex(Complex.i);
      check(wI.a).isCloseTo(0.3746990207371175, 1e-12);
      check(wI.b).isCloseTo(0.5764127230314352, 1e-12);
      check((lambertWComplex(-Complex.i) - wI.conjugate()).abs())
          .isLessThan(1e-12);

      // Signed negative zero imaginary part (-Complex.one) normalizes to +0i.
      final wNegOneUnary = lambertWComplex(-Complex.one);
      final wAboveCut = lambertWComplex(const Complex(-1.0, 1e-12));
      check(wNegOneUnary.b.toDouble()).isGreaterThan(0.0);
      check((wNegOneUnary - wNegOne).abs()).isLessThan(1e-12);
      check((wNegOneUnary - wAboveCut).abs()).isLessThan(1e-10);
    });

    test('stays on secondary branch W_{-1} across all quadrants', () {
      const invE = 1.0 / math.e;
      final points = <Complex>[
        const Complex(-0.35, -0.05),
        const Complex(-0.4, -0.1),
        const Complex(-1.0, 0.0),
        const Complex(1.0, 0.0),
        for (var ix = -20; ix <= 20; ix += 4)
          for (var iy = -16; iy <= 16; iy += 4)
            if (ix != 0 || iy != 0) Complex(ix * 0.1, iy * 0.1),
      ];
      for (final z in points) {
        final w = lambertWComplex(z, branch: -1);
        final scale = math.max(1.0, z.abs());
        check(
          (w * w.exp() - z).abs(),
          because: 'W_{-1} residual at z=$z',
        ).isLessThan(1e-12 * scale);

        final xi = w.a.toDouble();
        final eta = w.b.toDouble();
        check(eta, because: 'Im(W_{-1}($z)) <= 0').isLessOrEqual(1e-12);
        check(
          eta,
          because: 'Im(W_{-1}($z)) > -3pi',
        ).isGreaterThan(-3.0 * math.pi);

        if (eta.abs() < 1e-12) {
          check(z.b.toDouble()).equals(0.0);
          check(z.a.toDouble()).isLessThan(0.0);
          check(z.a.toDouble()).isGreaterOrEqual(-invE - 1e-12);
          check(xi).isLessOrEqual(-1.0 + 1e-12);
        } else if (z.b > 0) {
          final bound = -eta / math.tan(eta);
          if (eta > -math.pi && eta < 0) {
            check(
              xi,
              because: 'W_{-1}($z) left of curve',
            ).isLessOrEqual(bound + 1e-8);
          } else if (eta > -2.0 * math.pi && eta < -math.pi) {
            check(
              xi,
              because: 'W_{-1}($z) right of curve',
            ).isGreaterOrEqual(bound - 1e-8);
          }
        } else if (z.b < 0) {
          final bound = -eta / math.tan(eta);
          if (eta > -2.0 * math.pi && eta < -math.pi) {
            check(
              xi,
              because: 'W_{-1}($z) left of curve',
            ).isLessOrEqual(bound + 1e-8);
          } else if (eta > -3.0 * math.pi && eta < -2.0 * math.pi) {
            check(
              xi,
              because: 'W_{-1}($z) right of curve',
            ).isGreaterOrEqual(bound - 1e-8);
          }
        } else if (z.a < -invE) {
          check(eta).isGreaterThan(-math.pi);
          check(eta).isLessThan(0.0);
        }
      }

      // On the upper side of the negative real cut, W_{-1}(-1) = conj(W_0(-1)).
      check(
        (lambertWComplex(const Complex(-1.0), branch: -1) -
                lambertWComplex(const Complex(-1.0)).conjugate())
            .abs(),
      ).isLessThan(1e-12);
    });
  });
}
