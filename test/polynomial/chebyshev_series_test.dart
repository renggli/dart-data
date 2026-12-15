import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/polynomial.dart';
import 'package:test/scaffolding.dart';

import '../test_utils.dart';

void main() {
  group('ChebyshevSeries construction and properties', () {
    test(
      'fromCoefficients strips trailing zeros, normalizes -0.0, and indexes',
      () {
        final zero = ChebyshevSeries.fromCoefficients(const [0.0, -0.0]);
        check(zero.isZero).isTrue;
        check(zero.degree).equals(-1);
        check(zero.coefficients).isEmpty;
        check(zero[0]).equals(0.0);
        check(zero[-1]).equals(0.0);
        check(zero.evaluate(0.5)).equals(0.0);

        final s = ChebyshevSeries.fromCoefficients(
          [-0.0, 2.5, -1.0, 0.0, 0.0],
          a: -0.0,
          b: 2.0,
        );
        check(s.a).equals(0.0);
        check(s.a.isNegative).isFalse;
        check(s.b).equals(2.0);
        check(s.degree).equals(2);
        check(s[0].isNegative).isFalse;
        check(s[1]).equals(2.5);
        check(s[2]).equals(-1.0);
        check(s[5]).equals(0.0);
        check(() => s.coefficients[0] = 9.0).throws<UnsupportedError>();
      },
    );

    test('validates domains, degree, and finite coefficients or samples', () {
      check(() => ChebyshevSeries.fromCoefficients(const [1.0], a: 2.0, b: 1.0))
          .throws<ArgumentError>();
      check(() => ChebyshevSeries.fromCoefficients(const [1.0], a: 1.0, b: 1.0))
          .throws<ArgumentError>();
      check(() => ChebyshevSeries.fromCoefficients(const [1.0], a: double.nan))
          .throws<ArgumentError>();
      check(() => ChebyshevSeries.fromCoefficients(const [double.infinity]))
          .throws<ArgumentError>();

      check(() => ChebyshevSeries.fromFunction((x) => x, -1))
          .throws<RangeError>();
      check(() => ChebyshevSeries.fromFunction((_) => double.nan, 0))
          .throws<ArgumentError>();
      check(() => ChebyshevSeries.fromFunction((x) => 1.0 / (x - 1.0), 4))
          .throws<ArgumentError>();
    });
  });

  group('ChebyshevSeries spectral approximation and Clenshaw evaluation', () {
    accelerationTest(
      'Runge function achieves near machine epsilon accuracy and matches DCT',
      () {
        double runge(double x) => 1.0 / (1.0 + 25.0 * x * x);

        final series = ChebyshevSeries.fromFunction(runge, 180);
        var maxErr = 0.0;
        for (var i = 0; i <= 200; i++) {
          final x = -1.0 + 2.0 * i / 200.0;
          final err = (series.evaluate(x) - runge(x)).abs();
          if (err > maxErr) maxErr = err;
        }
        check(maxErr).isLessThan(1e-14);

        // Shifted domain [a, b] = [-2, 4]
        double shiftedFn(double x) => math.sin(0.5 * x) + math.cos(x);
        final shifted = ChebyshevSeries.fromFunction(
          shiftedFn,
          30,
          a: -2.0,
          b: 4.0,
        );
        for (var i = 0; i <= 60; i++) {
          final x = -2.0 + 6.0 * i / 60.0;
          check(shifted.evaluate(x)).isCloseTo(shiftedFn(x), 1e-14);
        }

        // Degree-0 and exact T_k recovery
        final c0 = ChebyshevSeries.fromFunction(
          (x) => x * 2.0,
          0,
          a: 1.0,
          b: 3.0,
        );
        check(c0.evaluate(2.5)).equals(4.0);

        final t4 = Polynomial.chebyshevT(4);
        final recT4 = ChebyshevSeries.fromFunction(t4.evaluate, 6);
        check(recT4.degree).isGreaterOrEqual(4);
        check(recT4[4]).isCloseTo(1.0, 1e-14);
        for (var k = 0; k <= 6; k++) {
          if (k != 4) {
            check(recT4[k]).isCloseTo(0.0, 1e-14);
          }
        }
      },
      isSupported: Fft.isAvailable,
    );
  });

  group('ChebyshevSeries arithmetic', () {
    test('addition, subtraction, negation, and scaling', () {
      final f = ChebyshevSeries.fromCoefficients([1.0, 2.0], a: 0.0, b: 2.0);
      final g = ChebyshevSeries.fromCoefficients(
        [3.0, -1.0, 4.0],
        a: 0.0,
        b: 2.0,
      );

      final sum = f + g;
      check(sum.coefficients).deepEquals([4.0, 1.0, 4.0]);
      check(sum.evaluate(1.3))
          .isCloseTo(f.evaluate(1.3) + g.evaluate(1.3), 1e-14);

      final diff = f - g;
      check(diff.evaluate(1.3))
          .isCloseTo(f.evaluate(1.3) - g.evaluate(1.3), 1e-14);

      check((-f).coefficients).deepEquals([-1.0, -2.0]);
      check((-ChebyshevSeries.fromCoefficients(const [])).isZero).isTrue;

      check(f.scale(2.5).coefficients).deepEquals([2.5, 5.0]);
      check(identical(f.scale(1.0), f)).isTrue;
      check(f.scale(0.0).isZero).isTrue;
      check(() => f.scale(double.nan)).throws<ArgumentError>();

      final otherDomain = ChebyshevSeries.fromCoefficients(
        [1.0],
        a: -1.0,
        b: 1.0,
      );
      check(() => f + otherDomain).throws<ArgumentError>();
      check(() => f - otherDomain).throws<ArgumentError>();
      check(() => f * otherDomain).throws<ArgumentError>();
    });

    accelerationTest(
      'multiplication matches pointwise product on direct and FFT paths',
      () {
        // Direct path: low degree
        final p = ChebyshevSeries.fromCoefficients([0.0, 1.0], a: -2.0, b: 3.0);
        final q = ChebyshevSeries.fromCoefficients([0.0, 1.0], a: -2.0, b: 3.0);
        final directProd = p * q;
        check(directProd.coefficients.length).equals(3);
        check(directProd[0]).isCloseTo(0.5, 1e-14);
        check(directProd[1]).isCloseTo(0.0, 1e-14);
        check(directProd[2]).isCloseTo(0.5, 1e-14);

        final zero = ChebyshevSeries.fromCoefficients(
          const [],
          a: -2.0,
          b: 3.0,
        );
        check((p * zero).isZero).isTrue;

        // FFT path: deg >= 16 and outDeg >= 64
        final s1 = ChebyshevSeries.fromFunction(math.sin, 40, a: 0.0, b: 3.0);
        final s2 = ChebyshevSeries.fromFunction(math.cos, 40, a: 0.0, b: 3.0);
        final fftProd = s1 * s2;
        check(fftProd.degree).isGreaterOrEqual(64);
        for (var i = 0; i <= 20; i++) {
          final x = 3.0 * i / 20.0;
          check(fftProd.evaluate(x))
              .isCloseTo(math.sin(x) * math.cos(x), 1e-13);
        }
      },
      isSupported: Fft.isAvailable,
    );
  });

  group('ChebyshevSeries calculus and polynomial conversion', () {
    test('derivative with order and shifted domains', () {
      final f = ChebyshevSeries.fromFunction(
        (x) => math.exp(0.5 * x),
        24,
        a: -1.0,
        b: 3.0,
      );
      check(f.derivative(order: 0)).equals(f);
      check(f.derivative(order: 30).isZero).isTrue;
      check(() => f.derivative(order: -1)).throws<RangeError>();

      final df = f.derivative();
      final d2f = f.derivative(order: 2);
      for (var i = 0; i <= 16; i++) {
        final x = -1.0 + 4.0 * i / 16.0;
        check(df.evaluate(x)).isCloseTo(0.5 * math.exp(0.5 * x), 1e-11);
        check(d2f.evaluate(x)).isCloseTo(0.25 * math.exp(0.5 * x), 1e-9);
      }

      // Derivative of degree-1 series (n == 1 edge case)
      final lin = ChebyshevSeries.fromCoefficients([2.0, 3.0], a: 0.0, b: 4.0);
      check(lin.derivative().coefficients).deepEquals([1.5]);
    });

    test('integrate satisfies fundamental theorem of calculus on [a, b]', () {
      final zero = ChebyshevSeries.fromCoefficients(const [], a: 1.0, b: 5.0);
      final intZero = zero.integrate(constant: 7.0);
      check(intZero.evaluate(3.0)).equals(7.0);

      check(() => zero.integrate(constant: double.infinity))
          .throws<ArgumentError>();

      // Constant integral
      final c = ChebyshevSeries.fromCoefficients([3.0], a: 1.0, b: 5.0);
      final intC = c.integrate(constant: 2.0);
      check(intC.evaluate(1.0)).isCloseTo(2.0, 1e-14);
      check(intC.evaluate(5.0)).isCloseTo(14.0, 1e-14);

      // General smooth function integral on [0, pi]
      final sinSeries = ChebyshevSeries.fromFunction(
        math.sin,
        24,
        a: 0.0,
        b: math.pi,
      );
      final antideriv = sinSeries.integrate(
        constant: -1.0,
      ); // -cos(x), F(0) = -1
      check(antideriv.evaluate(0.0)).isCloseTo(-1.0, 1e-14);
      check(antideriv.evaluate(math.pi)).isCloseTo(1.0, 1e-13);
      check(antideriv.evaluate(math.pi / 2.0)).isCloseTo(0.0, 1e-13);

      // Fundamental theorem: d/dx integrate(f) == f
      final recovered = antideriv.derivative();
      for (var i = 0; i <= 20; i++) {
        final x = math.pi * i / 20.0;
        check(recovered.evaluate(x)).isCloseTo(math.sin(x), 1e-11);
      }
    });

    test(
      'toPolynomial matches power-basis representation on [-1, 1] and [a, b]',
      () {
        final zero = ChebyshevSeries.fromCoefficients(const []);
        check(zero.toPolynomial().isZero).isTrue;

        final constant = ChebyshevSeries.fromCoefficients(
          [5.0],
          a: 2.0,
          b: 6.0,
        );
        check(constant.toPolynomial().coefficients).deepEquals([5.0]);

        // T_4(x) = 8x^4 - 8x^2 + 1
        final t4Series = ChebyshevSeries.fromCoefficients([
          0.0,
          0.0,
          0.0,
          0.0,
          1.0,
        ]);
        final t4Poly = t4Series.toPolynomial();
        check(t4Poly.coefficients).deepEquals([1.0, 0.0, -8.0, 0.0, 8.0]);

        // Shifted polynomial: 1 + 2x - x^2 + 0.5x^3 on [1, 5]
        final target = Polynomial<double>.fromCoefficients([
          1.0,
          2.0,
          -1.0,
          0.5,
        ]);
        final series = ChebyshevSeries.fromFunction(
          target.evaluate,
          3,
          a: 1.0,
          b: 5.0,
        );
        final back = series.toPolynomial();
        check(back.degree).equals(3);
        for (var k = 0; k <= 3; k++) {
          check(back[k]).isCloseTo(target[k], 1e-11);
        }

        final overspecified = ChebyshevSeries.fromFunction(
          target.evaluate,
          5,
          a: 1.0,
          b: 5.0,
        ).toPolynomial();
        for (var k = 0; k <= 5; k++) {
          check(overspecified[k]).isCloseTo(target[k], 1e-11);
        }
      },
    );
  });

  group('ChebyshevSeries realRoots, equality, and formatting', () {
    test(
      'realRoots finds roots via balanced colleague matrix across domains',
      () {
        check(ChebyshevSeries.fromCoefficients(const []).realRoots()).isEmpty;
        check(ChebyshevSeries.fromCoefficients([3.0]).realRoots()).isEmpty;
        check(
          () =>
              ChebyshevSeries.fromCoefficients([1.0])
                  .realRoots(tolerance: -1.0),
        ).throws<ArgumentError>();

        // Linear root in domain and outside domain
        final linIn = ChebyshevSeries.fromCoefficients(
          [0.5, 1.0],
          a: 0.0,
          b: 4.0,
        );
        // u = -0.5 -> x = 2 + 2*(-0.5) = 1.0
        check(linIn.realRoots().single).isCloseTo(1.0, 1e-14);
        final linOut = ChebyshevSeries.fromCoefficients(
          [2.0, 1.0],
          a: 0.0,
          b: 4.0,
        );
        check(linOut.realRoots()).isEmpty;

        // Exact cosine roots of Chebyshev T_6(x) = cos(6 arccos(x))
        final t6 = ChebyshevSeries.fromCoefficients([0, 0, 0, 0, 0, 0, 1]);
        final t6Roots = t6.realRoots();
        check(t6Roots.length).equals(6);
        final expectedT6 = [
          for (var k = 5; k >= 0; k--) math.cos((2 * k + 1) * math.pi / 12.0),
        ];
        for (var i = 0; i < 6; i++) {
          check(t6Roots[i]).isCloseTo(expectedT6[i], 1e-13);
        }

        // Roots of sin(4 * pi * x) on [0, 1]: x = 0, 0.25, 0.5, 0.75, 1.0 (overspecified degree 40)
        final wave = ChebyshevSeries.fromFunction(
          (x) => math.sin(4.0 * math.pi * x),
          40,
          a: 0.0,
          b: 1.0,
        );
        final waveRoots = wave.realRoots();
        check(waveRoots.length).equals(5);
        final expectedWave = [0.0, 0.25, 0.5, 0.75, 1.0];
        for (var i = 0; i < 5; i++) {
          check(waveRoots[i]).isCloseTo(expectedWave[i], 1e-12);
        }

        // No real roots in [a, b]: x^2 + 1
        final positive = ChebyshevSeries.fromFunction(
          (x) => x * x + 1.0,
          4,
          a: -2.0,
          b: 2.0,
        );
        check(positive.realRoots()).isEmpty;

        // Effective degree > 1000 throws UnsupportedError
        final tooHigh = ChebyshevSeries.fromCoefficients([
          ...List<double>.filled(1001, 0.0),
          1.0,
        ]);
        check(tooHigh.realRoots).throws<UnsupportedError>();
      },
    );

    test('equality, hashCode, and toString', () {
      final a = ChebyshevSeries.fromCoefficients([1.5, 2.5], a: 0.25, b: 1.5);
      final b = ChebyshevSeries.fromCoefficients(
        [1.5, 2.5, 0.0],
        a: 0.25,
        b: 1.5,
      );
      final c = ChebyshevSeries.fromCoefficients([1.5, 2.5], a: -1.0, b: 1.0);

      check(a == b).isTrue;
      check(a.hashCode).equals(b.hashCode);
      check(a == c).isFalse;
      check(a.toString()).contains('ChebyshevSeries');
      check(a.toString()).contains('[0.25, 1.5]');
    });

    test('FFT multiplication rejects overflowing non-finite coefficients', () {
      final huge = ChebyshevSeries.fromCoefficients(
        List<double>.filled(40, 1e200),
      );
      check(() => huge * huge).throws<ArgumentError>();
    });
  });
}
