/// Performance benchmarks for univariate polynomials, rational functions,
/// and Chebyshev spectral approximation.
///
/// Measures throughput across FFT-accelerated dense polynomial multiplication,
/// balanced companion-matrix root finding, Newton interpolation, Padé
/// rational approximation, and DCT/FFT-accelerated [ChebyshevSeries]
/// construction, multiplication, and colleague-matrix root isolation.
library;

import 'dart:math' as math;

import 'package:data/polynomial.dart';

import 'benchmark_suite.dart';

/// Univariate polynomial and spectral approximation benchmark suite.
final BenchmarkSuite polynomialSuite = BenchmarkSuite(
  name: 'polynomial',
  title: 'Polynomial & Spectral Approximation Benchmark',
  description: 'Evaluates dense FFT multiplication, balanced companion roots, Newton interpolation, Padé approximants, and ChebyshevSeries operations.',
  compareModes: true,
  buildSpecs: _buildSpecs,
);

List<BenchmarkSpec> _buildSpecs() {
  final rng = math.Random(42);

  final pA = Polynomial<double>.generate(512, (_) => rng.nextDouble() - 0.5);
  final pB = Polynomial<double>.generate(512, (_) => rng.nextDouble() - 0.5);
  final pRoots20 = Polynomial<double>.fromRoots([
    for (var i = 1; i <= 20; i++) i * 0.5,
  ]);
  final xs30 = [for (var i = 0; i <= 30; i++) -1.0 + 2.0 * i / 30.0];
  final ys30 = [for (final x in xs30) math.cos(x)];

  // exp(x) Taylor coefficients through degree 12
  final expTaylor = <double>[1.0];
  for (var k = 1; k <= 12; k++) {
    expTaylor.add(expTaylor.last / k);
  }

  double runge(double x) => 1.0 / (1.0 + 25.0 * x * x);
  final cheb128A = ChebyshevSeries.fromFunction(runge, 128);
  final cheb128B = ChebyshevSeries.fromFunction(math.sin, 128);
  final chebWave30 = ChebyshevSeries.fromFunction(
    (x) => math.sin(10.0 * x),
    30,
  );

  return [
    BenchmarkSpec(name: 'Dense FFT multiply (deg 512)', action: () => pA * pB),
    BenchmarkSpec(
      name: 'Companion roots (deg 20)',
      action: () => pRoots20.roots,
    ),
    BenchmarkSpec(
      name: 'Polynomial.interpolate (deg 30)',
      action: () => Polynomial<double>.interpolate(xs30, ys30),
    ),
    BenchmarkSpec(
      name: 'RationalFunction.pade [6/6] exp(x)',
      action: () => RationalFunction.pade(expTaylor, 6, 6),
    ),
    BenchmarkSpec(
      name: 'ChebyshevSeries.fromFunction (Runge deg 128)',
      action: () => ChebyshevSeries.fromFunction(runge, 128),
    ),
    BenchmarkSpec(
      name: 'ChebyshevSeries FFT multiply (deg 128)',
      action: () => cheb128A * cheb128B,
    ),
    BenchmarkSpec(
      name: 'ChebyshevSeries.realRoots (colleague deg 30)',
      action: chebWave30.realRoots,
    ),
  ];
}
