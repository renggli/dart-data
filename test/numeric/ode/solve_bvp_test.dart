import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

double _cosh(double x) => 0.5 * (math.exp(x) + math.exp(-x));
double _sinh(double x) => 0.5 * (math.exp(x) - math.exp(-x));

List<double> _mesh(double a, double b, int count) {
  final v = linearSpaced(a, b, count: count);
  return [for (var i = 0; i < v.length; i++) v[i]];
}

void main() {
  group('solveBvp', () {
    test(
      'solves linear harmonic BVP y\'\' + y = 0 with exact sin(x) solution',
      () {
        final mesh = _mesh(0.0, math.pi / 2.0, 5);
        final guess = [
          for (var i = 0; i < mesh.length; i++)
            Vector<double>.fromList([0.5, 0.5], type: DataType.float64),
        ];
        final sol = solveBvp(
          f: (x, y) =>
              Vector<double>.fromList([y[1], -y[0]], type: DataType.float64),
          bc: (ya, yb) => Vector<double>.fromList([
            ya[0],
            yb[0] - 1.0,
          ], type: DataType.float64),
          x: mesh,
          yGuess: guess,
          tolerance: 1e-8,
        );
        check(sol.converged).isTrue;
        check(sol.maxResidual).isLessOrEqual(1e-8);
        for (final pt in [
          0.0,
          0.25,
          math.pi / 6.0,
          math.pi / 4.0,
          math.pi / 2.0,
        ]) {
          final v = sol.at(pt);
          check(v[0]).isCloseTo(math.sin(pt), 1e-7);
          check(v[1]).isCloseTo(math.cos(pt), 1e-7);
        }
      },
    );

    test(
      'solves nonlinear Bratu BVP y\'\' + exp(y) = 0 with y(0) = y(1) = 0',
      () {
        final theta = solve(
          (t) => t - math.sqrt2 * _cosh(0.25 * t),
          1.0,
          b: 2.0,
          tolerance: 1e-13,
        );
        double exactY(double x) =>
            -2.0 *
            math.log(_cosh((x - 0.5) * theta / 2.0) / _cosh(theta / 4.0));

        final mesh = _mesh(0.0, 1.0, 6);
        final guess = [
          for (var i = 0; i < mesh.length; i++)
            Vector<double>.fromList([0.1, 0.0], type: DataType.float64),
        ];
        final sol = solveBvp(
          f: (x, y) => Vector<double>.fromList([
            y[1],
            -math.exp(y[0]),
          ], type: DataType.float64),
          bc: (ya, yb) =>
              Vector<double>.fromList([ya[0], yb[0]], type: DataType.float64),
          x: mesh,
          yGuess: guess,
          tolerance: 1e-7,
        );
        check(sol.converged).isTrue;
        for (final pt in [0.1, 0.25, 0.5, 0.75, 0.9]) {
          check(sol.at(pt)[0]).isCloseTo(exactY(pt), 1e-6);
        }
      },
    );

    test('adaptively refines mesh on sharp boundary-layer BVP', () {
      const eps = 0.01;
      final k = 1.0 / math.sqrt(eps);
      final denom = _sinh(k);
      double exact(double x) => _sinh(k * (1.0 - x)) / denom;

      final mesh = _mesh(0.0, 1.0, 6);
      final guess = [
        for (final xi in mesh)
          Vector<double>.fromList([1.0 - xi, -1.0], type: DataType.float64),
      ];
      final sol = solveBvp(
        f: (x, y) =>
            Vector<double>.fromList([y[1], y[0] / eps], type: DataType.float64),
        bc: (ya, yb) => Vector<double>.fromList([
          ya[0] - 1.0,
          yb[0],
        ], type: DataType.float64),
        x: mesh,
        yGuess: guess,
        tolerance: 1e-5,
      );
      check(sol.converged).isTrue;
      check(sol.x.length).isGreaterThan(mesh.length);
      for (final pt in [0.05, 0.1, 0.25, 0.5, 0.8]) {
        check(sol.at(pt)[0]).isCloseTo(exact(pt), 1e-4);
      }
    });

    test('validates inputs and out-of-range evaluation', () {
      final mesh = [0.0, 1.0];
      final guess = [
        Vector<double>.fromList([0.0], type: DataType.float64),
        Vector<double>.fromList([0.0], type: DataType.float64),
      ];
      check(
        () => solveBvp(
          f: (x, y) => y,
          bc: (ya, yb) => ya,
          x: [0.0],
          yGuess: [guess.first],
        ),
      ).throws<ArgumentError>();
      check(
        () => solveBvp(
          f: (x, y) => y,
          bc: (ya, yb) => ya,
          x: [1.0, 0.0],
          yGuess: guess,
        ),
      ).throws<ArgumentError>();
      final sol = solveBvp(
        f: (x, y) => Vector<double>.fromList([1.0], type: DataType.float64),
        bc: (ya, yb) =>
            Vector<double>.fromList([ya[0]], type: DataType.float64),
        x: mesh,
        yGuess: guess,
      );
      check(() => sol.at(-0.5)).throws<RangeError>();
      check(() => sol.at(1.5)).throws<RangeError>();
    });
  });
}
