/// Performance benchmarks for applied statistics, regression, KDE,
/// time-series diagnostics, and multivariate probability distributions.
library;

import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:data/type.dart';

import 'benchmark_suite.dart';

/// Applied statistics, regression, KDE, time-series, and distribution suite.
final BenchmarkSuite statsSuite = BenchmarkSuite(
  name: 'stats',
  title: 'Statistics, Regression & Time-Series Benchmark',
  description: 'Evaluates OLS, GLM, Ridge/Lasso CV, KDE evaluation, FFT ACF/PACF, and multivariate distribution fitting/sampling.',
  compareModes: true,
  buildSpecs: _buildSpecs,
);

List<BenchmarkSpec> _buildSpecs() {
  final rng = math.Random(42);
  const n = 250;
  const p = 12;

  final xOls = Matrix<double>.generate(
    n,
    p,
    (r, c) => (rng.nextDouble() - 0.5) * 2.0,
    type: DataType.float64,
  );
  final yOls = Vector<double>.generate(
    n,
    (r) =>
        1.5 +
        2.0 * xOls.getUnchecked(r, 0) -
        1.2 * xOls.getUnchecked(r, 1) +
        0.5 * xOls.getUnchecked(r, 2) +
        (rng.nextDouble() - 0.5) * 0.2,
    type: DataType.float64,
  );

  // Non-separable binary and count responses for GLM benchmarks.
  final yBinom = Vector<double>.generate(n, (r) {
    final z = 0.6 * xOls.getUnchecked(r, 0) - 0.5 * xOls.getUnchecked(r, 1);
    final prob = 1.0 / (1.0 + math.exp(-z));
    return rng.nextDouble() < prob ? 1.0 : 0.0;
  }, type: DataType.float64);
  final yPois = Vector<double>.generate(n, (r) {
    final eta = 0.4 + 0.3 * xOls.getUnchecked(r, 0);
    return math.exp(eta).roundToDouble().clamp(0.0, 20.0);
  }, type: DataType.float64);

  final regAlphas = [0.01, 0.1, 1.0, 10.0];

  final kdeTrain = [for (var i = 0; i < 400; i++) rng.nextDouble() * 4.0 - 2.0];
  final kdeFit = KernelDensity.fit(kdeTrain);
  final kdeQueries = [for (var i = 0; i < 200; i++) -2.0 + 4.0 * i / 199.0];

  final ts = <double>[0.0];
  for (var i = 1; i < 1024; i++) {
    ts.add(0.65 * ts[i - 1] + (rng.nextDouble() - 0.5));
  }

  final dirichletSamples = [
    for (var i = 0; i < 200; i++)
      Vector<double>.fromList([
        0.2 + 0.1 * rng.nextDouble(),
        0.3 + 0.1 * rng.nextDouble(),
        0.4 + 0.1 * rng.nextDouble(),
        0.1 + 0.1 * rng.nextDouble(),
      ], type: DataType.float64),
  ];
  for (var i = 0; i < dirichletSamples.length; i++) {
    final v = dirichletSamples[i];
    final sum = v[0] + v[1] + v[2] + v[3];
    dirichletSamples[i] = Vector<double>.fromList([
      v[0] / sum,
      v[1] / sum,
      v[2] / sum,
      v[3] / sum,
    ], type: DataType.float64);
  }

  final wishartScale = Matrix<double>.fromRows([
    [2.0, 0.4, 0.2],
    [0.4, 1.5, -0.1],
    [0.2, -0.1, 1.2],
  ], type: DataType.float64);
  final wishart = WishartDistribution(wishartScale, 8.0);
  final wishartRng = math.Random(99);
  final wishartObs = wishart.sample(random: wishartRng);

  return [
    BenchmarkSpec(
      name: 'OrdinaryLeastSquares.fit (250x12)',
      action: () => OrdinaryLeastSquares.fit(xOls, yOls),
    ),
    BenchmarkSpec(
      name: 'GeneralizedLinearModel.fit binomial + poisson (250x12)',
      action: () {
        final b = GeneralizedLinearModel.fit(
          xOls,
          yBinom,
          family: GlmFamily.binomial,
        );
        final p = GeneralizedLinearModel.fit(
          xOls,
          yPois,
          family: GlmFamily.poisson,
        );
        return b.iterations + p.iterations;
      },
    ),
    BenchmarkSpec(
      name: 'RegularizedRegression.fitRidge 5-fold CV (250x12)',
      action: () => RegularizedRegression.fitRidge(
        xOls,
        yOls,
        alphas: regAlphas,
        crossValidationFolds: 5,
      ),
    ),
    BenchmarkSpec(
      name: 'RegularizedRegression.fitLasso 5-fold CV (250x12)',
      action: () => RegularizedRegression.fitLasso(
        xOls,
        yOls,
        alphas: regAlphas,
        crossValidationFolds: 5,
      ),
    ),
    BenchmarkSpec(
      name: 'KernelDensity fit + 200 evals',
      action: () {
        final kde = KernelDensity.fit(kdeTrain);
        var acc = 0.0;
        for (final q in kdeQueries) {
          acc += kde.logDensity(q);
        }
        return acc;
      },
    ),
    BenchmarkSpec(
      name: 'KernelDensity.density (200 queries)',
      action: () {
        var acc = 0.0;
        for (final q in kdeQueries) {
          acc += kdeFit.density(q);
        }
        return acc;
      },
    ),
    BenchmarkSpec(
      name: 'FFT autocorrelation + partialAutocorrelation (n=1024, lag=64)',
      action: () {
        autocorrelation(ts, maxLag: 64);
        return partialAutocorrelation(ts, maxLag: 64);
      },
    ),
    BenchmarkSpec(
      name: 'DirichletDistribution.fit (200x4)',
      action: () => DirichletDistribution.fit(dirichletSamples),
    ),
    BenchmarkSpec(
      name: 'Wishart sample + logProbability (3x3)',
      action: () {
        final draw = wishart.sample(random: wishartRng);
        return wishart.logProbability(draw) +
            wishart.logProbability(wishartObs);
      },
    ),
  ];
}
