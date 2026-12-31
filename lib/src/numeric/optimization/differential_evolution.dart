import 'dart:math' as math;

import '../../linear/vector.dart';
import '../../type/data_type.dart';
import 'constrained.dart';
import 'optimization_types.dart';

/// Global optimization via Differential Evolution (DE/best/1/bin with dithered
/// mutation) followed by local L-BFGS-B polish inside [bounds].
OptimizationResult minimizeDifferentialEvolution(
  double Function(Vector<double>) function, {
  required List<BoxBound> bounds,
  Vector<double>? initialPoint,
  Vector<double> Function(Vector<double>)? gradient,
  List<double Function(Vector<double>)>? inequalities,
  List<double Function(Vector<double>)>? equalities,
  double tolerance = 1e-8,
  int maxIterations = 500,
  int? populationSize,
  int? seed,
}) {
  final dim = bounds.length;
  if (dim == 0) {
    throw ArgumentError('bounds cannot be empty for differentialEvolution.');
  }
  final lowers = List<double>.filled(dim, 0.0);
  final uppers = List<double>.filled(dim, 0.0);
  for (var j = 0; j < dim; j++) {
    final lo = bounds[j].lower;
    final hi = bounds[j].upper;
    if (lo == null || hi == null || !lo.isFinite || !hi.isFinite || lo > hi) {
      throw ArgumentError(
        'differentialEvolution requires finite lower <= upper bounds on all '
        'coordinates; invalid bound at index $j: ${bounds[j]}.',
      );
    }
    lowers[j] = lo;
    uppers[j] = hi;
  }

  final popSize = math.max(
    4,
    populationSize ?? math.max(20, math.min(120, 15 * dim)),
  );
  final rng = math.Random(seed ?? 42);

  double penalizedObjective(Vector<double> x) {
    final fVal = function(x);
    if (!fVal.isFinite) return double.infinity;
    var penalty = 0.0;
    if (inequalities != null) {
      for (final g in inequalities) {
        final v = g(x);
        if (!v.isFinite) return double.infinity;
        if (v > 0.0) penalty += v * v;
      }
    }
    if (equalities != null) {
      for (final h in equalities) {
        final v = h(x);
        if (!v.isFinite) return double.infinity;
        penalty += v * v;
      }
    }
    return fVal + 1e6 * penalty;
  }

  // Stratified Latin-hypercube initialization for even box coverage.
  final population = List<List<double>>.generate(
    popSize,
    (_) => List<double>.filled(dim, 0.0),
  );
  for (var j = 0; j < dim; j++) {
    final perm = List<int>.generate(popSize, (i) => i)..shuffle(rng);
    final span = uppers[j] - lowers[j];
    for (var i = 0; i < popSize; i++) {
      final frac = (perm[i] + rng.nextDouble()) / popSize;
      population[i][j] = lowers[j] + frac * span;
    }
  }
  if (initialPoint != null && initialPoint.length == dim) {
    for (var j = 0; j < dim; j++) {
      population[0][j] = initialPoint
          .getUnchecked(j)
          .clamp(lowers[j], uppers[j]);
    }
  }

  final scores = List<double>.filled(popSize, double.infinity);
  var bestIdx = 0;
  for (var i = 0; i < popSize; i++) {
    final v = Vector<double>.fromList(population[i], type: DataType.float64);
    scores[i] = penalizedObjective(v);
    if (scores[i] < scores[bestIdx]) bestIdx = i;
  }

  const crossoverProb = 0.7;
  var converged = false;
  var generations = 0;

  for (var gen = 1; gen <= maxIterations; gen++) {
    generations = gen;
    // Dithered mutation factor F in [0.5, 1.0].
    final fMut = 0.5 + 0.5 * rng.nextDouble();

    for (var i = 0; i < popSize; i++) {
      // Pick distinct r1, r2 != i (and != bestIdx).
      var r1 = rng.nextInt(popSize);
      while (r1 == i) {
        r1 = rng.nextInt(popSize);
      }
      var r2 = rng.nextInt(popSize);
      while (r2 == i || r2 == r1) {
        r2 = rng.nextInt(popSize);
      }

      // Alternate DE/best/1/bin and DE/rand/1/bin for exploration + convergence.
      final int baseIdx;
      if (i.isEven) {
        baseIdx = bestIdx;
      } else {
        var r0 = rng.nextInt(popSize);
        while (r0 == i || r0 == r1 || r0 == r2) {
          r0 = rng.nextInt(popSize);
        }
        baseIdx = r0;
      }

      final jRand = rng.nextInt(dim);
      final trial = List<double>.filled(dim, 0.0);
      for (var j = 0; j < dim; j++) {
        if (j == jRand || rng.nextDouble() < crossoverProb) {
          var cand =
              population[baseIdx][j] +
              fMut * (population[r1][j] - population[r2][j]);
          if (cand < lowers[j] || cand > uppers[j]) {
            cand = lowers[j] + rng.nextDouble() * (uppers[j] - lowers[j]);
          }
          trial[j] = cand;
        } else {
          trial[j] = population[i][j];
        }
      }

      final trialVec = Vector<double>.fromList(trial, type: DataType.float64);
      final trialScore = penalizedObjective(trialVec);
      if (trialScore <= scores[i]) {
        population[i] = trial;
        scores[i] = trialScore;
        if (trialScore < scores[bestIdx]) {
          bestIdx = i;
        }
      }
    }

    // Check convergence: objective std dev across population <= tolerance.
    var mean = 0.0;
    var finiteCount = 0;
    for (final s in scores) {
      if (s.isFinite) {
        mean += s;
        finiteCount++;
      }
    }
    if (finiteCount == popSize) {
      mean /= popSize;
      var variance = 0.0;
      for (final s in scores) {
        final d = s - mean;
        variance += d * d;
      }
      final std = math.sqrt(variance / popSize);
      if (std <= tolerance * (1.0 + mean.abs())) {
        converged = true;
        break;
      }
    }
  }

  var bestPoint = Vector<double>.fromList(
    population[bestIdx],
    type: DataType.float64,
  );
  var bestVal = function(bestPoint);

  // Local L-BFGS-B polish inside bounds to reach high precision.
  final polished = minimizeConstrained(
    function,
    bestPoint,
    gradient: gradient,
    bounds: bounds,
    inequalities: inequalities,
    equalities: equalities,
    method: OptimizationMethod.lbfgs,
    tolerance: tolerance,
    maxIterations: 200,
  );
  if (polished.value.isFinite &&
      penalizedObjective(polished.point) <= penalizedObjective(bestPoint)) {
    bestPoint = polished.point;
    bestVal = polished.value;
    converged = converged || polished.converged;
  }

  return OptimizationResult(
    point: bestPoint,
    value: bestVal,
    iterations: generations,
    converged: converged,
  );
}
