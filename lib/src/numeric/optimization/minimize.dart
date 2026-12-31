import '../../linear/vector.dart';
import '../../type/data_type.dart';
import 'brent.dart';
import 'constrained.dart';
import 'differential_evolution.dart';
import 'nelder_mead.dart';
import 'optimization_types.dart';
import 'quasi_newton.dart';

/// 1D and multivariate numerical optimization algorithms.

/// Minimizes a scalar-valued function [function] starting from [initialPoint]
/// or within an interval `[a, b]`.
///
/// Supports unconstrained and constrained optimization using
/// [OptimizationMethod]:
/// - [OptimizationMethod.brent]: 1D bounded minimization (Brent's method).
/// - [OptimizationMethod.nelderMead]: derivative-free simplex search for
///   unconstrained problems.
/// - [OptimizationMethod.bfgs]: quasi-Newton method with line search for smooth
///   problems.
/// - [OptimizationMethod.lbfgs]: limited-memory BFGS for higher dimensions.
/// - [OptimizationMethod.differentialEvolution]: stochastic global optimization
///   over finite [bounds] (or 1D `[a, b]`) with local L-BFGS-B polish.
///
/// When [bounds], [inequalities], or [equalities] are supplied, augmented
/// Lagrangian and box-transformation methods are automatically applied. For 1D
/// problems, [a] and [b] can be provided to specify the bounded interval.
///
/// ```dart
/// final min = minimize(
///   (v) => (v[0] - 2.0) * (v[0] - 2.0) + (v[1] - 3.0) * (v[1] - 3.0),
///   initialPoint: Vector<double>.fromList([0.0, 0.0]),
/// );
/// print(min.point); // Vector([2.0, 3.0])
/// ```
OptimizationResult minimize(
  double Function(Vector<double>) function, {
  Vector<double>? initialPoint,
  OptimizationMethod? method,
  Vector<double> Function(Vector<double>)? gradient,
  List<BoxBound>? bounds,
  List<double Function(Vector<double>)>? inequalities,
  List<double Function(Vector<double>)>? equalities,
  double? a,
  double? b,
  double tolerance = 1e-8,
  int maxIterations = 500,
  double step = 1.0,
  int memorySize = 7,
  int? populationSize,
  int? seed,
}) {
  if (tolerance <= 0 || !tolerance.isFinite) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite.',
    );
  }
  if (maxIterations <= 0) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'Max iterations must be positive.',
    );
  }
  if (step <= 0 || !step.isFinite) {
    throw ArgumentError.value(
      step,
      'step',
      'Step must be positive and finite.',
    );
  }
  if (memorySize <= 0) {
    throw ArgumentError.value(
      memorySize,
      'memorySize',
      'Memory size must be positive.',
    );
  }
  if (a != null && !a.isFinite) {
    throw ArgumentError.value(a, 'a', 'Lower interval bound must be finite.');
  }
  if (b != null && !b.isFinite) {
    throw ArgumentError.value(b, 'b', 'Upper interval bound must be finite.');
  }

  var init = initialPoint;
  var bnds = bounds;
  var resolvedMethod = method;

  if (resolvedMethod == OptimizationMethod.differentialEvolution) {
    if ((bnds == null || bnds.isEmpty) && a != null && b != null) {
      bnds = [BoxBound(lower: a, upper: b)];
    }
    if (bnds == null || bnds.isEmpty) {
      throw ArgumentError(
        'OptimizationMethod.differentialEvolution requires finite bounds (or 1D interval [a, b]).',
      );
    }
    return minimizeDifferentialEvolution(
      function,
      bounds: bnds,
      initialPoint: init,
      gradient: gradient,
      inequalities: inequalities,
      equalities: equalities,
      tolerance: tolerance,
      maxIterations: maxIterations,
      populationSize: populationSize,
      seed: seed,
    );
  }

  if (init == null) {
    if (a != null && b != null) {
      init = Vector<double>.fromList([
        a + 0.5 * (b - a),
      ], type: DataType.float64);
      bnds ??= [BoxBound(lower: a, upper: b)];
      final hasExtraConstraints =
          (inequalities != null && inequalities.isNotEmpty) ||
          (equalities != null && equalities.isNotEmpty);
      if (!hasExtraConstraints) {
        resolvedMethod ??= OptimizationMethod.brent;
      }
    } else {
      throw ArgumentError(
        'Either initialPoint or both interval bounds a and b must be provided.',
      );
    }
  }

  if (init.length == 0) {
    throw ArgumentError('Initial point cannot be empty.');
  }

  final hasGeneralConstraints =
      (inequalities != null && inequalities.isNotEmpty) ||
      (equalities != null && equalities.isNotEmpty);
  final hasBoxBounds = bnds != null && bnds.isNotEmpty;
  final hasConstraints = hasBoxBounds || hasGeneralConstraints;

  resolvedMethod ??= hasConstraints
      ? OptimizationMethod.bfgs
      : OptimizationMethod.nelderMead;

  if (hasConstraints &&
      (resolvedMethod != OptimizationMethod.brent || hasGeneralConstraints)) {
    final res = minimizeConstrained(
      function,
      init,
      gradient: gradient,
      bounds: bnds,
      inequalities: inequalities,
      equalities: equalities,
      method: resolvedMethod == OptimizationMethod.brent
          ? OptimizationMethod.bfgs
          : resolvedMethod,
      step: step,
      memorySize: memorySize,
      tolerance: tolerance,
      maxIterations: maxIterations,
    );
    return OptimizationResult(
      point: res.point,
      value: res.value,
      iterations: res.iterations,
      gradientNorm: res.gradientNorm,
      converged: res.converged,
    );
  }

  switch (resolvedMethod) {
    case OptimizationMethod.brent:
      if (init.length != 1) {
        throw ArgumentError(
          'OptimizationMethod.brent only supports 1D problems, got dimension ${init.length}.',
        );
      }
      if (bnds != null && bnds.isNotEmpty) {
        if (bnds.length != 1) {
          throw ArgumentError(
            'Bounds length (${bnds.length}) must match dimension (1).',
          );
        }
        final b0 = bnds[0];
        final lo = b0.lower;
        final hi = b0.upper;
        if (lo != null && lo.isNaN) {
          throw ArgumentError('Lower bound cannot be NaN.');
        }
        if (hi != null && hi.isNaN) {
          throw ArgumentError('Upper bound cannot be NaN.');
        }
        if (lo != null && hi != null && lo >= hi) {
          throw ArgumentError(
            'Lower bound ($lo) must be strictly less than upper bound ($hi).',
          );
        }
      }
      final low =
          a ??
          (bnds != null && bnds.isNotEmpty ? bnds[0].lower : null) ??
          (init[0] - 1.0);
      final high =
          b ??
          (bnds != null && bnds.isNotEmpty ? bnds[0].upper : null) ??
          (init[0] + 1.0);
      final res = brentMinimize(
        (x) => function(Vector<double>.fromList([x], type: DataType.float64)),
        a: low,
        b: high,
        tolerance: tolerance,
        maxIterations: maxIterations,
      );
      return OptimizationResult(
        point: Vector<double>.fromList([res.point], type: DataType.float64),
        value: res.value,
        iterations: res.iterations,
        converged: res.converged,
      );
    case OptimizationMethod.nelderMead:
      final res = nelderMead(
        function,
        init,
        step: step,
        tolerance: tolerance,
        maxIterations: maxIterations,
      );
      return OptimizationResult(
        point: res.point,
        value: res.value,
        iterations: res.iterations,
        converged: res.converged,
      );
    case OptimizationMethod.bfgs:
      final res = bfgs(
        function,
        init,
        gradient: gradient,
        tolerance: tolerance,
        maxIterations: maxIterations,
      );
      return OptimizationResult(
        point: res.point,
        value: res.value,
        iterations: res.iterations,
        gradientNorm: res.gradientNorm,
        converged: res.converged,
      );
    case OptimizationMethod.lbfgs:
      final res = lbfgs(
        function,
        init,
        gradient: gradient,
        memorySize: memorySize,
        tolerance: tolerance,
        maxIterations: maxIterations,
      );
      return OptimizationResult(
        point: res.point,
        value: res.value,
        iterations: res.iterations,
        gradientNorm: res.gradientNorm,
        converged: res.converged,
      );
    case OptimizationMethod.differentialEvolution:
      // Handled above before initialPoint requirement.
      throw StateError('Unreachable differentialEvolution dispatch.');
  }
}
