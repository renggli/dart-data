import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/src/shared/math.dart';
import 'package:more/number.dart' show Complex;
import 'package:test/scaffolding.dart';

void main() {
  group('hypot', () {
    test('computes Euclidean hypotenuse accurately', () {
      check(hypot(3.0, 4.0)).isCloseTo(5.0, 1e-12);
      check(hypot(-3.0, -4.0)).isCloseTo(5.0, 1e-12);
      check(hypot(0.0, 0.0)).equals(0.0);
      check(hypot(0.0, -7.0)).equals(7.0);
      check(hypot(-7.0, 0.0)).equals(7.0);
    });

    test('avoids overflow and underflow for extreme magnitudes', () {
      check(hypot(3e200, 4e200)).isCloseTo(5e200, 1e188);
      check(hypot(3e-200, 4e-200)).isCloseTo(5e-200, 1e-212);
    });

    test('handles infinity and NaN per IEEE-754', () {
      check(hypot(double.infinity, 1.0)).equals(double.infinity);
      check(hypot(double.negativeInfinity, double.nan)).equals(double.infinity);
      check(hypot(double.nan, 1.0).isNaN).isTrue;
    });
  });

  group('givensRotation', () {
    test('annihilates the second component', () {
      final g = givensRotation(3.0, 4.0);
      check(g.cs).isCloseTo(0.6, 1e-12);
      check(g.sn).isCloseTo(0.8, 1e-12);
      check(g.cs * 3.0 + g.sn * 4.0).isCloseTo(5.0, 1e-12);
      check(-g.sn * 3.0 + g.cs * 4.0).isCloseTo(0.0, 1e-12);
    });

    test('handles zero entries without division by zero', () {
      final zeroB = givensRotation(5.0, 0.0);
      check(zeroB.cs).equals(1.0);
      check(zeroB.sn).equals(0.0);

      final zeroAPosB = givensRotation(0.0, 5.0);
      check(zeroAPosB.cs).equals(0.0);
      check(zeroAPosB.sn).equals(1.0);

      final zeroANegB = givensRotation(0.0, -5.0);
      check(zeroANegB.cs).equals(0.0);
      check(zeroANegB.sn).equals(-1.0);
      check(math.pow(zeroANegB.cs, 2) + math.pow(zeroANegB.sn, 2)).equals(1.0);
    });

    test(
      'remains orthogonal for extreme magnitudes without overflow or underflow',
      () {
        final huge = givensRotation(1.5e308, 1.5e308);
        check(huge.cs).isCloseTo(math.sqrt1_2, 1e-12);
        check(huge.sn).isCloseTo(math.sqrt1_2, 1e-12);

        final tiny = givensRotation(-3e-320, 4e-320);
        check(tiny.cs).isCloseTo(-0.6, 1e-4);
        check(tiny.sn).isCloseTo(0.8, 1e-4);
      },
    );
  });

  group('intGcd', () {
    test('computes non-negative greatest common divisor', () {
      check(intGcd(48, 18)).equals(6);
      check(intGcd(-48, 18)).equals(6);
      check(intGcd(48, -18)).equals(6);
      check(intGcd(0, 5)).equals(5);
      check(intGcd(5, 0)).equals(5);
      check(intGcd(0, 0)).equals(0);
    });
  });

  group('normalizeComplexZero', () {
    test('normalizes negative zero components to positive zero', () {
      final norm = normalizeComplexZero(const Complex(-0.0, -0.0));
      check(norm.a.isNegative).isFalse;
      check(norm.b.isNegative).isFalse;
      check(norm).equals(Complex.zero);

      final preserved = normalizeComplexZero(const Complex(-2.5, 3.0));
      check(preserved).equals(const Complex(-2.5, 3.0));
    });
  });
}
