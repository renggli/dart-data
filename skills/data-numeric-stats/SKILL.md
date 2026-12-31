---
name: data-numeric-stats
description: Solution-oriented numerical algorithms (integrate, solve, minimize, solveOde, rfft), polynomials and ChebyshevSeries, 30 probability distributions, hypothesis tests, regression, KDE, and time-series diagnostics.
---

# Numerical Methods, Polynomials & Statistics

## Numerical Analysis (`package:data/numeric.dart`)

Use solution-oriented top-level entrypoints parameterized by typed method enums rather than algorithm-specific names:

- **Roots & Systems**: `solve(f, a, b: ..., method: RootMethod.brent)` (`newtonRaphson`, `bisection`) and `solveSystem(f, initialPoint)`.
- **Quadrature**: `integrate(f, a, b, method: IntegrationMethod.gaussKronrod)` (handles infinite/semi-infinite bounds & singularities), `integrate2D`, `integrateN`.
- **Differentiation & Grids**: `derivative(f, x, order: 1)`, `gradient`, `hessian`, `jacobian`, `linearSpaced`, `logarithmicSpaced`, `geometricSpaced`, and discontinuity-splitting `sampleCurve`.
- **Optimization, LP & QP**: `minimize` (`OptimizationMethod`: `brent`, `nelderMead`, `bfgs`, `lbfgs`, `differentialEvolution`; pass `BoxBound` `bounds` with `lbfgs` for active-set L-BFGS-B, `differentialEvolution` for global search, or general constraints for augmented Lagrangian), revised simplex `solveLinearProgram`, and active-set convex `solveQuadraticProgram`.
- **ODEs, DAEs, BVPs & Curve Fitting**: `solveOde(f: ..., t0: ..., tEnd: ..., y0: ..., method: OdeMethod.dormandPrince45, massMatrix: ...)` (`rk4`, `bdf2`, `radau5` with `OdeEvent`s, index-1 mass-matrix DAE support, & continuous `sol.at(t)`), two-point `solveBvp`, `curveFit`, `leastSquares`, `linearRegression`, `polynomialRegression`, `fitNonlinear`.
- **Signals**: `fft`, `rfft`/`irfft`, `dct`/`idct`, `window`, `stft`/`istft`, `welchPsd`, `designButterworth`, `designFir`, `convolve`, `correlate`, `filterSignal`, `filterZeroPhase`.

## Polynomials (`package:data/polynomial.dart`)

- Immutable dense/sparse `Polynomial<T>` with `Polynomial.fromCoefficients`, `fromRoots`, `interpolate`, FFT `*`, companion `.roots`, and `chebyshevT`/`legendreP`/`hermiteH`/`laguerreL`.
- Rational approximation (`RationalFunction.pade`) and spectral `[a, b]` approximation (`ChebyshevSeries.fromFunction`, `.derivative()`, `.integrate()`, `.realRoots()`, `.toPolynomial()`).

## Statistics & Distributions (`package:data/stats.dart`)

- **30 Probability Distributions**: 16 continuous + 9 discrete univariate (including `CategoricalDistribution`) and 5 multivariate (`MultivariateNormalDistribution`, `DirichletDistribution`, `MultinomialDistribution`, `MultivariateStudentDistribution`, `WishartDistribution`), with `.probability`, `.logProbability`, `.cumulativeProbability`, `.survival`, `.inverseCumulativeProbability`, `.sample()`, and MLE `.fit(...)` factories.
- **Hypothesis & Multiple Testing**: `oneSampleTTest`, `twoSampleTTest`, `pairedTTest`, `oneWayAnovaTest`, `kruskalWallisTest`, `chiSquaredTest`, `fisherExactTest`, `shapiroWilkTest`, `mannWhitneyUTest`, `kolmogorovSmirnovTest`, `wilcoxonSignedRankTest`, `jarqueBeraTest`, and `adjustPValues` (`MultipleTestingMethod.benjaminiHochberg`, `holm`, `bonferroni`, `benjaminiYekutieli`).
- **Regression, KDE, Time Series & Resampling**: `OrdinaryLeastSquares.fit`, `GeneralizedLinearModel.fit` (`GlmFamily`: `gaussian`, `binomial`, `poisson`, `gamma`, `negativeBinomial`), `RegularizedRegression.fitRidge` / `fitLasso` / `fitElasticNet` with k-fold CV, `KernelDensity.fit`, FFT-accelerated `autocorrelation`/`partialAutocorrelation`/`ljungBoxTest`, `pca`, `Bootstrap`, and `Jackknife`.

```dart
import 'dart:math' as math;

import 'package:data/numeric.dart';
import 'package:data/stats.dart';

void main() {
  final integral = integrate(math.sin, 0.0, math.pi);
  final adj = adjustPValues(const [0.005, 0.03, 0.2]);
  final kde = KernelDensity.fit(const [1.0, 1.5, 2.0, 2.2, 2.8]);
  assert((integral - 2.0).abs() < 1e-9 && adj.length == 3 && kde.density(2.0) > 0);
}
```
