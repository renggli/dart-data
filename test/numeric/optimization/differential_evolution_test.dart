import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('minimize with OptimizationMethod.differentialEvolution', () {
    test('finds global minimum of multimodal Rastrigin function', () {
      double rastrigin(Vector<double> v) {
        var sum = 10.0 * v.length;
        for (var i = 0; i < v.length; i++) {
          final x = v[i];
          sum += x * x - 10.0 * math.cos(2.0 * math.pi * x);
        }
        return sum;
      }

      final res = minimize(
        rastrigin,
        method: OptimizationMethod.differentialEvolution,
        bounds: const [
          BoxBound(lower: -5.12, upper: 5.12),
          BoxBound(lower: -5.12, upper: 5.12),
        ],
        tolerance: 1e-8,
        maxIterations: 300,
        seed: 7,
      );
      check(res.value).isCloseTo(0.0, 1e-6);
      check(res.point[0]).isCloseTo(0.0, 1e-4);
      check(res.point[1]).isCloseTo(0.0, 1e-4);
    });

    test('finds global minimum of 1D multimodal function via [a, b]', () {
      // Global min near x = -0.35 on [-4, 4] despite multiple local minima.
      double multimodal(Vector<double> v) {
        final x = v[0];
        return 0.1 * x * x + math.sin(3.0 * x) + 0.5 * math.cos(5.0 * x);
      }

      final res = minimize(
        multimodal,
        a: -4.0,
        b: 4.0,
        method: OptimizationMethod.differentialEvolution,
        seed: 13,
      );
      // Grid reference over [-4, 4].
      var refMin = double.infinity;
      for (var i = 0; i <= 2000; i++) {
        final x = -4.0 + 8.0 * i / 2000.0;
        final val = multimodal(
          Vector<double>.fromList([x], type: DataType.float64),
        );
        if (val < refMin) refMin = val;
      }
      check(res.value).isLessOrEqual(refMin + 1e-8);
      final grad =
          0.2 * res.point[0] +
          3.0 * math.cos(3.0 * res.point[0]) -
          2.5 * math.sin(5.0 * res.point[0]);
      check(grad).isCloseTo(0.0, 1e-6);
    });

    test('throws when bounds are missing or non-finite', () {
      check(
        () => minimize(
          (v) => v[0] * v[0],
          initialPoint: Vector<double>.fromList([1.0], type: DataType.float64),
          method: OptimizationMethod.differentialEvolution,
        ),
      ).throws<ArgumentError>();
      check(
        () => minimize(
          (v) => v[0] * v[0],
          bounds: const [BoxBound(lower: 0.0)],
          method: OptimizationMethod.differentialEvolution,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('minimizeDifferentialEvolution constraints and edge cases', () {
    test(
      'handles initialPoint, inequalities, equalities, and non-finite values',
      () {
        // Minimize (x - 1)^2 + (y - 1)^2 subject to x + y == 1 and x <= 0.6.
        final res = minimize(
          (v) => (v[0] - 1.0) * (v[0] - 1.0) + (v[1] - 1.0) * (v[1] - 1.0),
          initialPoint: Vector<double>.fromList([
            0.5,
            0.5,
          ], type: DataType.float64),
          bounds: const [
            BoxBound(lower: 0.0, upper: 2.0),
            BoxBound(lower: 0.0, upper: 2.0),
          ],
          inequalities: [(v) => v[0] > 1.9 ? double.nan : v[0] - 0.6],
          equalities: [(v) => v[1] > 1.9 ? double.infinity : v[0] + v[1] - 1.0],
          method: OptimizationMethod.differentialEvolution,
          maxIterations: 80,
          seed: 19,
        );
        check(res.point[0]).isCloseTo(0.5, 1e-2);
        check(res.point[1]).isCloseTo(0.5, 1e-2);
      },
    );

    test('throws ArgumentError on empty bounds', () {
      check(
        () => minimize(
          (v) => 0.0,
          bounds: const [],
          method: OptimizationMethod.differentialEvolution,
        ),
      ).throws<ArgumentError>();
    });
  });
}
