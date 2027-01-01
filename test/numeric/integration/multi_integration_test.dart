import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('integrate2D', () {
    test('integrates over curved non-rectangular and triangular domains', () {
      // Quarter unit disk has a vertical tangent at x = 1 (square-root endpoint
      // singularity): converges to < 1e-7 with depth warning callback handled.
      final quarterDisk = integrate2D(
        (x, y) => 1.0,
        0.0,
        1.0,
        (x) => 0.0,
        (x) => math.sqrt(math.max(0.0, 1.0 - x * x)),
        tolerance: 1e-7,
        onWarning: (_, _) {},
      );
      check(quarterDisk).isCloseTo(math.pi / 4.0, 1e-6);

      // Smooth curved domain without endpoint singularity:
      // int_0^1 int_0^{1 - x^2} x * y dy dx = int_0^1 0.5 * x * (1 - x^2)^2 dx = 1/12
      final parabolic = integrate2D(
        (x, y) => x * y,
        0.0,
        1.0,
        (x) => 0.0,
        (x) => 1.0 - x * x,
      );
      check(parabolic).isCloseTo(1.0 / 12.0, 1e-9);

      // Triangle: int_0^1 int_0^x (x * y) dy dx = int_0^1 (x^3 / 2) dx = 1/8
      final triangle = integrate2D(
        (x, y) => x * y,
        0.0,
        1.0,
        (x) => 0.0,
        (x) => x,
        method: IntegrationMethod.simpson,
      );
      check(triangle).isCloseTo(0.125, 1e-8);
    });

    test('handles degenerate, swapped, and improper domains', () {
      check(integrate2D((x, y) => x + y, 2.0, 2.0, (_) => 0.0, (_) => 1.0))
          .equals(0.0);

      final swapped = integrate2D(
        (x, y) => x * y,
        1.0,
        0.0,
        (_) => 0.0,
        (_) => 2.0,
      );
      // - int_0^1 x dx * int_0^2 y dy = -(0.5 * 2.0) = -1.0
      check(swapped).isCloseTo(-1.0, 1e-8);

      // Improper integral: int_0^inf int_0^inf exp(-x - y) dy dx = 1.0
      final improper = integrate2D(
        (x, y) => math.exp(-x - y),
        0.0,
        double.infinity,
        (_) => 0.0,
        (_) => double.infinity,
        tolerance: 1e-7,
      );
      check(improper).isCloseTo(1.0, 1e-6);
    });

    test('validates arguments', () {
      check(
        () => integrate2D((x, y) => 1.0, double.nan, 1.0, (_) => 0, (_) => 1),
      ).throws<ArgumentError>();
      check(
        () => integrate2D((x, y) => 1.0, 0.0, double.nan, (_) => 0, (_) => 1),
      ).throws<ArgumentError>();
      check(
        () => integrate2D(
          (x, y) => 1.0,
          0.0,
          1.0,
          (_) => 0,
          (_) => 1,
          tolerance: 0.0,
        ),
      ).throws<ArgumentError>();
      check(
        () => integrate2D(
          (x, y) => 1.0,
          0.0,
          1.0,
          (_) => 0,
          (_) => 1,
          maxDepth: -1,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('integrateN', () {
    test('integrates 1D, 2D, 3D, and 4D polynomial and transcendental functions', () {
      // 1D delegation
      final i1 = integrateN(
        (x) => math.sin(x[0]),
        Vector<double>.fromList([0.0]),
        Vector<double>.fromList([math.pi]),
      );
      check(i1).isCloseTo(2.0, 1e-8);

      // 3D coupled integrand: int_[0,1]^3 exp(x + y + z) = (e - 1)^3
      final e3 = math.pow(math.e - 1.0, 3);
      final i3 = integrateN(
        (x) => math.exp(x[0] + x[1] + x[2]),
        Vector<double>.fromList([0.0, 0.0, 0.0]),
        Vector<double>.fromList([1.0, 1.0, 1.0]),
        tolerance: 1e-8,
      );
      check(i3).isCloseTo(e3, 1e-7);

      // 4D degree-4 polynomial (exact in both degree-7 and embedded degree-5):
      // int_[-1,1]^4 (x0^4 + x1^2*x2^2 + x3^2) = 16*(1/5 + 1/9 + 1/3)
      const exactPoly = 16.0 * (1.0 / 5.0 + 1.0 / 9.0 + 1.0 / 3.0);
      final i4 = integrateN(
        (x) =>
            x[0] * x[0] * x[0] * x[0] + x[1] * x[1] * x[2] * x[2] + x[3] * x[3],
        Vector<double>.fromList([-1.0, -1.0, -1.0, -1.0]),
        Vector<double>.fromList([1.0, 1.0, 1.0, 1.0]),
        tolerance: 1e-12,
      );
      check(i4).isCloseTo(exactPoly, 1e-12);

      // 3D degree-6 polynomial exercises adaptive error convergence:
      // int_[-1,1]^3 (x0^6 + x0^4*x1^2 + x0^2*x1^2*x2^2) = 8/7 + 8/15 + 8/27
      const exactDeg6 = 8.0 / 7.0 + 8.0 / 15.0 + 8.0 / 27.0;
      final i3Deg6 = integrateN(
        (x) =>
            math.pow(x[0], 6) +
            math.pow(x[0], 4) * x[1] * x[1] +
            x[0] * x[0] * x[1] * x[1] * x[2] * x[2],
        Vector<double>.fromList([-1.0, -1.0, -1.0]),
        Vector<double>.fromList([1.0, 1.0, 1.0]),
        tolerance: 1e-6,
      );
      check(i3Deg6).isCloseTo(exactDeg6, 1e-10);

      // Adaptive subdivision on sharp 2D Gaussian peak:
      final peak = integrateN(
        (x) => math.exp(-50.0 * (x[0] * x[0] + x[1] * x[1])),
        Vector<double>.fromList([-1.0, -1.0]),
        Vector<double>.fromList([1.0, 1.0]),
        tolerance: 1e-6,
      );
      check(peak).isCloseTo(math.pi / 50.0, 1e-5);
    });

    test('supports > 10 dimensions via adaptive Stroud cubature', () {
      // 11D separable integral over [0, 1]^11 of sum_{i=0..10} x_i^4 + 1 -> 11/5 + 1 = 3.2
      final lo = Vector<double>.filled(11, 0.0);
      final hi = Vector<double>.filled(11, 1.0);
      final res = integrateN(
        (x) {
          var sum = 1.0;
          for (var i = 0; i < 11; i++) {
            final v = x[i];
            sum += v * v * v * v;
          }
          return sum;
        },
        lo,
        hi,
        tolerance: 1e-8,
      );
      check(res).isCloseTo(3.2, 1e-7);

      // Adaptive subdivision on 11D non-polynomial function:
      final resExp = integrateN(
        (x) => math.exp(0.2 * (x[0] + x[1])),
        lo,
        hi,
        tolerance: 1e-6,
      );
      final expected = math.pow((math.exp(0.2) - 1.0) / 0.2, 2).toDouble();
      check(resExp).isCloseTo(expected, 1e-5);
    });

    test('handles degenerate/reversed bounds, warnings, and validation', () {
      check(
        integrateN(
          (x) => 1.0,
          Vector<double>.fromList([1.0, 2.0]),
          Vector<double>.fromList([1.0, 3.0]),
        ),
      ).equals(0.0);

      // Reversed bounds flip sign once per swapped dimension:
      final rev = integrateN(
        (x) => 1.0,
        Vector<double>.fromList([2.0, 0.0]),
        Vector<double>.fromList([0.0, 3.0]),
      );
      check(rev).isCloseTo(-6.0, 1e-10);

      // Warning and error when maxEvaluations is tight on discontinuous integrand:
      IntegrationWarning? seen;
      final warned = integrateN(
        (x) => x[0] + x[1] > 0.7 ? 1.0 : 0.0,
        Vector<double>.fromList([0.0, 0.0]),
        Vector<double>.fromList([1.0, 1.0]),
        tolerance: 1e-12,
        maxEvaluations: 100,
        onWarning: (w, _) => seen = w,
      );
      check(seen).equals(IntegrationWarning.doesNotConverge);
      check(warned).isFinite;

      check(
        () => integrateN(
          (x) => x[0] + x[1] > 0.7 ? 1.0 : 0.0,
          Vector<double>.fromList([0.0, 0.0]),
          Vector<double>.fromList([1.0, 1.0]),
          tolerance: 1e-12,
          maxEvaluations: 100,
        ),
      ).throws<IntegrationError>();

      check(
        () => integrateN(
          (x) => 1.0,
          Vector<double>.filled(0, 0.0),
          Vector<double>.filled(0, 0.0),
        ),
      ).throws<ArgumentError>();
      check(
        () => integrateN(
          (x) => 1.0,
          Vector<double>.fromList([0.0]),
          Vector<double>.fromList([1.0, 2.0]),
        ),
      ).throws<ArgumentError>();
      check(
        () => integrateN(
          (x) => 1.0,
          Vector<double>.fromList([0.0, double.infinity]),
          Vector<double>.fromList([1.0, 2.0]),
        ),
      ).throws<ArgumentError>();
      check(
        () => integrateN(
          (x) => 1.0,
          Vector<double>.fromList([0.0, 0.0]),
          Vector<double>.fromList([1.0, 1.0]),
          tolerance: -1.0,
        ),
      ).throws<ArgumentError>();
      check(
        () => integrateN(
          (x) => 1.0,
          Vector<double>.fromList([0.0, 0.0]),
          Vector<double>.fromList([1.0, 1.0]),
          maxEvaluations: 0,
        ),
      ).throws<ArgumentError>();
    });
  });
}
