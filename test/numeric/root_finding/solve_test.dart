import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/numeric.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('solve', () {
    test('Brent-Dekker root solver on transcendental equation', () {
      // f(x) = cos(x) - x = 0 (Dottie number, approx 0.739085133215)
      double function(double x) => math.cos(x) - x;

      final root = solve(function, 0.0, b: 1.0);
      check(root).isCloseTo(0.739085133215, 1e-10);
      check(function(root)).isCloseTo(0.0, 1e-12);
    });

    test('Brent-Dekker root solver with method: RootMethod.brent', () {
      // x^3 - 2*x - 5 = 0, root around 2.0945514815
      double function(double x) => x * x * x - 2.0 * x - 5.0;

      final root = solve(function, 1.0, b: 3.0, method: RootMethod.brent);
      check(root).isCloseTo(2.0945514815, 1e-8);
    });

    test('Brent-Dekker with NaN returns NaN', () {
      check(solve((double x) => double.nan, 0.0, b: 1.0)).isNaN;

      // Function that returns NaN inside the iteration loop
      double fNanLoop(double x) => x < 0.5 ? -1.0 : double.nan;
      check(solve(fNanLoop, 0.0, b: 1.0)).isNaN;
    });

    test('Newton-Raphson root solver (method: RootMethod.newtonRaphson)', () {
      // x^2 - 2 = 0 => x = sqrt(2)
      double function(double x) => x * x - 2.0;

      final root = solve(function, 1.0, method: RootMethod.newtonRaphson);
      check(root).isCloseTo(math.sqrt(2.0), 1e-10);

      // Final step reaches root tolerance within maxIterations
      final root2 = solve(
        function,
        1.414,
        method: RootMethod.newtonRaphson,
        maxIterations: 1,
        tolerance: 1e-4,
      );
      check(root2).isCloseTo(math.sqrt(2.0), 1e-4);
    });

    test('Newton-Raphson throws StateError when maxIterations is exceeded', () {
      double fNoRoot(double x) => x * x + 1.0;
      check(
        () => solve(
          fNoRoot,
          1.0,
          method: RootMethod.newtonRaphson,
          maxIterations: 5,
        ),
      ).throws<StateError>();
    });

    test(
      'Newton-Raphson with explicit derivative and zero derivative error',
      () {
        double function(double x) => x * x - 4.0;
        double df(double x) => 2.0 * x;
        check(
          solve(
            function,
            1.0,
            method: RootMethod.newtonRaphson,
            derivative: df,
          ),
        ).isCloseTo(2.0, 1e-9);

        // Derivative near zero throws StateError
        double fZeroDeriv(double x) => x * x + 1.0;
        check(() => solve(fZeroDeriv, 0.0, method: RootMethod.newtonRaphson))
            .throws<StateError>();
      },
    );

    test('Newton-Raphson does not terminate prematurely on tiny step with large residual', () {
      double f(double x) => 10.0;
      double df(double x) => 1e15; // step = 10 / 1e15 = 1e-14 < tolerance
      check(
        () => solve(
          f,
          0.0,
          method: RootMethod.newtonRaphson,
          derivative: df,
          tolerance: 1e-8,
          maxIterations: 5,
        ),
      ).throws<StateError>();
    });

    test('Bisection root solver (method: RootMethod.bisection)', () {
      double function(double x) => x * x * x - 27.0; // root at 3.0
      final root = solve(function, 0.0, b: 5.0, method: RootMethod.bisection);
      check(root).isCloseTo(3.0, 1e-9);
    });

    test('Bisection returns endpoint early when f(a) == 0 or f(b) == 0', () {
      double function(double x) => (x - 2.0) * (x - 5.0);
      check(solve(function, 2.0, b: 4.0, method: RootMethod.bisection))
          .equals(2.0);
      check(solve(function, 0.0, b: 2.0, method: RootMethod.bisection))
          .equals(2.0);
    });

    test('Bisection with NaN returns NaN', () {
      check(
        solve(
          (double x) => double.nan,
          0.0,
          b: 1.0,
          method: RootMethod.bisection,
        ),
      ).isNaN;
    });

    test('Bracketed methods require bound b', () {
      double function(double x) => x * x - 4.0;
      check(() => solve(function, 1.0, method: RootMethod.brent))
          .throws<ArgumentError>();
      check(() => solve(function, 1.0, method: RootMethod.bisection))
          .throws<ArgumentError>();
    });

    test('Unbracketed root throws ArgumentError', () {
      double function(double x) => x * x + 1.0;
      check(() => solve(function, 1.0, b: 2.0, method: RootMethod.brent))
          .throws<ArgumentError>();
      check(() => solve(function, 1.0, b: 2.0, method: RootMethod.bisection))
          .throws<ArgumentError>();
    });

    test(
      'Tiny-scale function does not prematurely return bracket endpoint',
      () {
        double f(double x) => 1e-13 * (x - 5.0);
        check(solve(f, 0.0, b: 10.0, method: RootMethod.brent))
            .isCloseTo(5.0, 1e-8);
        check(solve(f, 0.0, b: 10.0, method: RootMethod.bisection))
            .isCloseTo(5.0, 1e-8);
        check(solve(f, 0.0, method: RootMethod.newtonRaphson))
            .isCloseTo(5.0, 1e-6);
      },
    );

    test('validates finite bounds, tolerance, and maxIterations', () {
      double f(double x) => x - 5.0;
      check(() => solve(f, double.nan, b: 10.0)).throws<ArgumentError>();
      check(() => solve(f, double.infinity)).throws<ArgumentError>();
      check(() => solve(f, 0.0, b: double.infinity)).throws<ArgumentError>();
      check(() => solve(f, 0.0, b: double.nan, method: RootMethod.bisection))
          .throws<ArgumentError>();
      check(() => solve(f, 0.0, b: 10.0, tolerance: 0.0))
          .throws<ArgumentError>();
      check(() => solve(f, 0.0, b: 10.0, tolerance: double.infinity))
          .throws<ArgumentError>();
      check(() => solve(f, 0.0, b: 10.0, maxIterations: 0))
          .throws<ArgumentError>();
    });

    test(
      'handles underflow-prone tiny brackets (1e-200) and large midpoints',
      () {
        double tinyBracketed(double x) => 1e-200 * (x - 3.0);
        double tinyUnbracketed(double x) => 1e-200 * (x * x + 1.0);

        check(solve(tinyBracketed, 0.0, b: 5.0, method: RootMethod.brent))
            .isCloseTo(3.0, 1e-9);
        check(solve(tinyBracketed, 0.0, b: 5.0, method: RootMethod.bisection))
            .isCloseTo(3.0, 1e-9);
        check(
          () => solve(tinyUnbracketed, 0.0, b: 5.0, method: RootMethod.brent),
        ).throws<ArgumentError>();
        check(
          () =>
              solve(tinyUnbracketed, 0.0, b: 5.0, method: RootMethod.bisection),
        ).throws<ArgumentError>();

        // Midpoint overflow avoidance near double.maxFinite
        final largeRoot = solve(
          (x) => x < 1.1e308 ? -1.0 : 1.0,
          1.0e308,
          b: 1.2e308,
          method: RootMethod.bisection,
          tolerance: 1e300,
        );
        check(largeRoot.isFinite).isTrue;
        check(largeRoot).isCloseTo(1.1e308, 1e301);
      },
    );

    test(
      'Newton-Raphson handles tiny-scale, large roots, and non-finite outputs',
      () {
        check(
          solve(
            (x) => 1e-18 * (x - 2.0),
            0.0,
            method: RootMethod.newtonRaphson,
            derivative: (_) => 1e-18,
          ),
        ).isCloseTo(2.0, 1e-9);

        final bigRoot = solve(
          (x) => (x - 1e6) * (x - 1e6) - 1.0,
          1e6 + 0.5,
          method: RootMethod.newtonRaphson,
          derivative: (x) => 2.0 * (x - 1e6),
          tolerance: 1e-12,
        );
        check(bigRoot).isCloseTo(1e6 + 1.0, 1e-6);

        check(
          () => solve(
            (x) => double.infinity,
            1.0,
            method: RootMethod.newtonRaphson,
          ),
        ).throws<StateError>();
        check(
          () => solve(
            (x) => 1.0,
            1.0,
            method: RootMethod.newtonRaphson,
            derivative: (_) => double.nan,
          ),
        ).throws<StateError>();
        check(
          () => solve(
            (x) => 1e300,
            1.0,
            method: RootMethod.newtonRaphson,
            derivative: (_) => 1e-20,
          ),
        ).throws<StateError>();
        check(
          solve(
            (x) => 1e-13,
            1.0,
            method: RootMethod.newtonRaphson,
            derivative: (_) => 1e-322,
            tolerance: 1e-12,
          ),
        ).equals(1.0);
        check(
          () => solve(
            (x) => -1e308,
            1e308,
            method: RootMethod.newtonRaphson,
            derivative: (_) => 0.5,
          ),
        ).throws<StateError>();
        check(
          () => solve(
            (x) => -1e308,
            1e308,
            method: RootMethod.newtonRaphson,
            derivative: (_) => 1.0,
          ),
        ).throws<StateError>();
        check(
          () => solve(
            (x) => x * x - 4.0,
            100.0,
            method: RootMethod.newtonRaphson,
            maxIterations: 1,
          ),
        ).throws<StateError>();
        check(
          solve(
            (x) => x * x - 4.0,
            0.0,
            b: 10.0,
            method: RootMethod.bisection,
            maxIterations: 2,
          ),
        ).isCloseTo(1.25, 1e-9);
      },
    );
  });
}
