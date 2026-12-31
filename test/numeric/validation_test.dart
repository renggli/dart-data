import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/src/numeric/validation.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('validateSolverParams', () {
    test('accepts valid solver parameters', () {
      validateSolverParams(
        initialPoint: Vector<double>.fromList([1.0, 2.0]),
        tolerance: 1e-6,
        maxIterations: 100,
        step: 1.0,
        memorySize: 7,
        boundsLength: 2,
      );
      validateSolverParams(
        initialPoint: Vector<double>.fromList([1.0]),
        boundsLength: 0,
      );
    });

    test('rejects invalid initialPoint, tolerance, maxIterations, step, memorySize, and bounds', () {
      check(
        () => validateSolverParams(initialPoint: Vector<double>.fromList([])),
      ).throws<ArgumentError>();
      check(() => validateSolverParams(tolerance: 0.0)).throws<ArgumentError>();
      check(() => validateSolverParams(tolerance: double.nan))
          .throws<ArgumentError>();
      check(() => validateSolverParams(maxIterations: 0))
          .throws<ArgumentError>();
      check(() => validateSolverParams(step: -1.0)).throws<ArgumentError>();
      check(() => validateSolverParams(step: double.infinity))
          .throws<ArgumentError>();
      check(() => validateSolverParams(memorySize: 0)).throws<ArgumentError>();
      check(
        () => validateSolverParams(
          initialPoint: Vector<double>.fromList([1.0, 2.0]),
          boundsLength: 3,
        ),
      ).throws<ArgumentError>();
    });
  });
}
