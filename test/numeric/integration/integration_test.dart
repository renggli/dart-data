import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/src/numeric/integration/integration.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Canonical Numerical Integration (integrate)', () {
    test(
      'adaptive Simpson on polynomial (method: IntegrationMethod.simpson)',
      () {
        // \int_0^2 (3x^2 + 2x + 1) dx = [x^3 + x^2 + x]_0^2 = 8 + 4 + 2 = 14
        double function(double x) => 3.0 * x * x + 2.0 * x + 1.0;
        check(integrate(function, 0.0, 2.0, method: IntegrationMethod.simpson))
            .isCloseTo(14.0, 1e-8);
      },
    );

    test('Gauss-Kronrod (GK15) default on Gaussian integral', () {
      // \int_0^1 exp(-x^2) dx = sqrt(pi)/2 * erf(1)
      double function(double x) => math.exp(-x * x);
      final result = integrate(function, 0.0, 1.0);
      check(result).isCloseTo(0.746824132812427, 1e-8);
    });

    test('integration with a > b inverts sign and a == b is zero', () {
      double function(double x) => x * x;
      check(integrate(function, 2.0, 0.0, method: IntegrationMethod.simpson))
          .isCloseTo(-8.0 / 3.0, 1e-8);
      check(
        integrate(function, 2.0, 0.0, method: IntegrationMethod.gaussKronrod),
      ).isCloseTo(-8.0 / 3.0, 1e-8);

      check(integrate(function, 2.0, 2.0, method: IntegrationMethod.simpson))
          .equals(0.0);
      check(
        integrate(function, 2.0, 2.0, method: IntegrationMethod.gaussKronrod),
      ).equals(0.0);
    });

    test('Gauss-Kronrod adaptive recursion on oscillatory function', () {
      // High frequency oscillation triggers recursive subdivision
      double fOsc(double x) => math.sin(50.0 * x);
      final res = integrate(fOsc, 0.0, math.pi, tolerance: 1e-12);
      check(res).isCloseTo((1.0 - math.cos(50.0 * math.pi)) / 50.0, 1e-8);
    });

    test('integration with interior poles decomposes interval', () {
      // Abs(x - 1) on [0, 2] has a derivative discontinuity at x = 1
      double f(double x) => (x - 1.0).abs();
      final res = integrate(f, 0.0, 2.0, poles: [1.0]);
      check(res).isCloseTo(1.0, 1e-8);
    });

    test('improper integrals over semi-infinite and infinite domains', () {
      // \int_0^\infty exp(-x) dx = 1.0
      double expDecay(double x) => math.exp(-x);
      check(integrate(expDecay, 0.0, double.infinity)).isCloseTo(1.0, 1e-7);
      check(
        integrate(
          expDecay,
          0.0,
          double.infinity,
          method: IntegrationMethod.simpson,
        ),
      ).isCloseTo(1.0, 1e-7);

      // \int_{-\infty}^0 exp(x) dx = 1.0
      double expGrowth(double x) => math.exp(x);
      check(integrate(expGrowth, double.negativeInfinity, 0.0))
          .isCloseTo(1.0, 1e-7);

      // \int_{-\infty}^\infty exp(-x^2) dx = sqrt(pi)
      double gaussian(double x) => math.exp(-x * x);
      check(integrate(gaussian, double.negativeInfinity, double.infinity))
          .isCloseTo(math.sqrt(math.pi), 1e-7);

      // \int_0^\infty 1 / (1 + x^2) dx = pi / 2
      double rational(double x) => 1.0 / (1.0 + x * x);
      check(integrate(rational, 0.0, double.infinity))
          .isCloseTo(math.pi / 2.0, 1e-7);

      // Slowly decaying algebraic tail: \int_1^\infty x^(-3/2) dx = 2.0
      double slowDecay(double x) => math.pow(x, -1.5).toDouble();
      check(integrate(slowDecay, 1.0, double.infinity, tolerance: 1e-9))
          .isCloseTo(2.0, 1e-8);
    });

    test('integration with singular pole and principal value', () {
      // 1 / sqrt(|x - 1|) on [0, 2]: singular at x = 1, anti-derivative is 2 *
      // sqrt(|x - 1|)
      // \int_0^1 (1 - x)^(-1/2) dx + \int_1^2 (x - 1)^(-1/2) dx = 2 + 2 = 4.0
      double singular(double x) {
        final diff = (x - 1.0).abs();
        if (diff == 0.0) return double.infinity;
        return 1.0 / math.sqrt(diff);
      }

      final res = integrate(singular, 0.0, 2.0, poles: [1.0], tolerance: 1e-5);
      check(res).isCloseTo(4.0, 0.01);
    });

    test('warnings and convergence errors', () {
      // 1 / x on [0, 1] diverges
      double fDivergent(double x) => x == 0.0 ? double.infinity : 1.0 / x;

      check(
        () => integrate(
          fDivergent,
          0.0,
          1.0,
          maxDepth: 3,
          method: IntegrationMethod.simpson,
        ),
      ).throws<IntegrationError>();

      // onWarning intercepts warning without throwing
      final warnings = <IntegrationWarning>[];
      final handled = integrate(
        fDivergent,
        0.0,
        1.0,
        maxDepth: 3,
        method: IntegrationMethod.simpson,
        onWarning: (type, x) => warnings.add(type),
      );
      check(warnings).isNotEmpty;
      check(handled.isNaN).isFalse;

      // NaN bounds throw ArgumentError
      check(() => integrate((x) => x, double.nan, 1.0)).throws<ArgumentError>();
      check(() => integrate((x) => x, 0.0, double.nan)).throws<ArgumentError>();

      // NaN inside semi-infinite integrand throws IntegrationError or produces NaN
      check(
        () => integrate((x) => double.nan, 0.0, double.infinity, maxDepth: 1),
      ).throws<IntegrationError>();
    });

    test('IntegrationError formatting and edge cases', () {
      final err = IntegrationError(IntegrationWarning.doesNotConverge, 0.5);
      check(err.toString()).equals(
        'IntegrationError: IntegrationWarning.doesNotConverge near x = 0.5',
      );

      // NaN integrand causes doesNotConverge warning/error
      check(() => integrate((x) => double.nan, 0.0, 1.0))
          .throws<IntegrationError>();

      final warnings = <IntegrationWarning>[];
      integrate(
        (x) => double.nan,
        0.0,
        1.0,
        onWarning: (type, x) => warnings.add(type),
      );
      check(warnings).contains(IntegrationWarning.doesNotConverge);

      // Gauss-Kronrod depth too shallow with onWarning
      final gkWarnings = <IntegrationWarning>[];
      integrate(
        (x) => math.sin(100.0 * x),
        0.0,
        1.0,
        maxDepth: 1,
        tolerance: 1e-15,
        onWarning: (type, x) => gkWarnings.add(type),
      );
      check(gkWarnings).contains(IntegrationWarning.depthTooShallow);

      // Overlapping interior poles merge intervals
      final mergedRes = integrate(
        (x) => (x - 1.0).abs(),
        0.0,
        2.0,
        poles: [1.0, 1.0000001],
      );
      check(mergedRes).isCloseTo(1.0, 1e-5);

      // Exterior poles are ignored
      final extRes = integrate((x) => x, 0.0, 1.0, poles: [5.0, -2.0]);
      check(extRes).isCloseTo(0.5, 1e-8);

      // Infinite domain with exterior poles outside [0, infinity)
      double nonNegFunc(double x) {
        if (x < 0.0) throw StateError('x must be non-negative: $x');
        return math.exp(-x);
      }

      final infResPos = integrate(
        nonNegFunc,
        0.0,
        double.infinity,
        poles: [-5.0, -2.0],
      );
      check(infResPos).isCloseTo(1.0, 1e-4);

      // Infinite domain with exterior poles outside (-infinity, 0]
      double nonPosFunc(double x) {
        if (x > 0.0) throw StateError('x must be non-positive: $x');
        return math.exp(x);
      }

      final infResNeg = integrate(
        nonPosFunc,
        double.negativeInfinity,
        0.0,
        poles: [2.0, 5.0],
      );
      check(infResNeg).isCloseTo(1.0, 1e-4);
    });

    test('algebraic pole transformation converges accurately', () {
      // \int_{-1}^1 1 / sqrt(|x|) dx = 2 * [2 * sqrt(x)]_0^1 = 4.0
      double invSqrt(double x) {
        if (x == 0.0) return double.infinity;
        return 1.0 / math.sqrt(x.abs());
      }

      final resGK = integrate(invSqrt, -1.0, 1.0, poles: [0.0]);
      check(resGK).isCloseTo(4.0, 1e-8);

      final resSimp = integrate(
        invSqrt,
        -1.0,
        1.0,
        poles: [0.0],
        method: IntegrationMethod.simpson,
      );
      check(resSimp).isCloseTo(4.0, 1e-4);
    });

    test('divergent endpoint singularities throw IntegrationError or invoke onWarning', () {
      double divX(double x) => x == 0.0 ? double.infinity : 1.0 / x;

      // Without onWarning, divergent integral throws IntegrationError
      check(() => integrate(divX, 0.0, 1.0, poles: [0.0]))
          .throws<IntegrationError>();

      // With onWarning, warning callback is invoked
      var warningTriggered = false;
      integrate(
        divX,
        0.0,
        1.0,
        poles: [0.0],
        onWarning: (warning, x) {
          warningTriggered = true;
          check(warning).anyOf([
            .it()..equals(IntegrationWarning.doesNotConverge),
            .it()..equals(IntegrationWarning.depthTooShallow),
          ]);
        },
      );
      check(warningTriggered).isTrue;

      // Test divergent 1/x^2 singularity at upper endpoint
      double divX2(double x) =>
          x == 1.0 ? double.infinity : 1.0 / math.pow(1.0 - x, 2);
      check(() => integrate(divX2, 0.0, 1.0, poles: [1.0]))
          .throws<IntegrationError>();
    });

    test('validates bounds, tolerance, and maxDepth arguments', () {
      check(() => integrate((x) => x, 0.0, 1.0, tolerance: 0.0))
          .throws<ArgumentError>();
      check(() => integrate((x) => x, 0.0, 1.0, tolerance: double.infinity))
          .throws<ArgumentError>();
      check(() => integrate((x) => x, 0.0, 1.0, maxDepth: -1))
          .throws<ArgumentError>();
    });

    test(
      'splits multiple interior poles and handles ArgumentError near pole',
      () {
        check(integrate((x) => 1.0, 0.0, 2.0, poles: [0.5, 1.5]))
            .isCloseTo(2.0, 1e-8);

        // Integrand throws ArgumentError right at endpoint pole; transformed integral recovers
        check(
          integrate(
            (x) {
              if (x <= 0.0) throw ArgumentError('x <= 0');
              return 1.0 / math.sqrt(x);
            },
            0.0,
            1.0,
            poles: [0.0],
          ),
        ).isCloseTo(2.0, 1e-6);

        // Large-coordinate endpoint pole (x = 1e4) still moves delta off pole
        final shiftedPole = integrate(
          (x) => 1.0 / math.sqrt((x - 1e4).abs()),
          1e4,
          1e4 + 1.0,
          poles: [1e4],
        );
        check(shiftedPole).isCloseTo(2.0, 1e-6);
      },
    );

    test('Simpson depthTooShallow throws or invokes onWarning', () {
      check(
        () => integrate(
          math.sin,
          0.0,
          10.0,
          method: IntegrationMethod.simpson,
          maxDepth: 0,
          tolerance: 1e-15,
        ),
      ).throws<IntegrationError>();

      var simpWarned = false;
      integrate(
        math.sin,
        0.0,
        10.0,
        method: IntegrationMethod.simpson,
        maxDepth: 0,
        tolerance: 1e-15,
        onWarning: (w, x) => simpWarned = true,
      );
      check(simpWarned).isTrue;
    });

    test('improper integrals with poles at boundary and tight tolerances', () {
      // \int_{-\infty}^0 1 / (sqrt(-x) * (1 + x^2)) dx = pi / sqrt(2)
      final resNegInfinite = integrate(
        (x) => 1.0 / (math.sqrt(-x) * (1.0 + x * x)),
        double.negativeInfinity,
        0.0,
        poles: [0.0],
      );
      check(resNegInfinite).isCloseTo(math.pi / math.sqrt(2.0), 1e-4);

      // \int_0^{+\infty} 1 / (sqrt(x) * (1 + x^2)) dx = pi / sqrt(2)
      final resPosInfinite = integrate(
        (x) => 1.0 / (math.sqrt(x) * (1.0 + x * x)),
        0.0,
        double.infinity,
        poles: [0.0],
      );
      check(resPosInfinite).isCloseTo(math.pi / math.sqrt(2.0), 1e-4);

      // Compact support semi-infinite integrand (returns 0 on tail without NaN)
      final compactTail = integrate(
        (x) => x > 100.0 ? 0.0 : math.exp(-x),
        0.0,
        double.infinity,
      );
      check(compactTail).isCloseTo(1.0, 1e-6);

      // Tight tolerance 1e-12 on large-magnitude integral (> 100)
      final largeVal = integrate(
        (x) => 1000.0 * math.cos(x),
        0.0,
        1.0,
        tolerance: 1e-12,
      );
      check(largeVal).isCloseTo(1000.0 * math.sin(1.0), 1e-10);

      // Endpoint-pole transform handles overflow in 2*t*f(x) cleanly
      var overflowWarned = false;
      final overflowPole = integrate(
        (x) => x > 0.5 ? 1e308 : 1.0 / math.sqrt(x),
        0.0,
        2.0,
        poles: [0.0],
        onWarning: (_, _) => overflowWarned = true,
      );
      check(overflowPole.isNaN).isTrue;
      check(overflowWarned).isTrue;

      // Endpoint-pole transform handles ArgumentError thrown by integrand
      var argErrWarned = false;
      final argErrPole = integrate(
        (x) => x > 0.5 ? (throw ArgumentError('bad')) : 1.0 / math.sqrt(x),
        0.0,
        2.0,
        poles: [0.0],
        onWarning: (_, _) => argErrWarned = true,
      );
      check(argErrPole.isNaN).isTrue;
      check(argErrWarned).isTrue;
    });
  });
}
