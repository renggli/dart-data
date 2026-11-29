# Design: Applied Statistical Modeling, Multiple Testing & Multivariate Extensions

## 1. Context & Current State

`package:data/stats.dart` (`lib/src/stats/`) provides descriptive statistics, probability distributions, hypothesis tests, PCA, and resampling:

- **Descriptive & Correlation** (`lib/src/stats/descriptive.dart`): `mean`, `geometricMean`, `harmonicMean`, `median`, `variance`, `standardDeviation`, `quantile`, `quantiles`, `iqr`, `medianAbsoluteDeviation`, `skewness`, `kurtosis`, `covariance`, Pearson/Spearman/Kendall correlations and matrices, and weighted statistics.
- **Dimensionality Reduction** (`lib/src/stats/pca.dart`): `pca` returning `PcaResult` (`components`, `explainedVariance`, `explainedVarianceRatio`, `singularValues`, `transform`, `inverseTransform`).
- **Distributions** (`lib/src/stats/distributions/`): 16 continuous distributions (`BetaDistribution`, `CauchyDistribution`, `ChiSquaredDistribution`, `DegenerateDistribution`, `ExponentialDistribution`, `FDistribution`, `GammaDistribution`, `InverseGammaDistribution`, `LaplaceDistribution`, `LogNormalDistribution`, `LogisticDistribution`, `NormalDistribution`, `ParetoDistribution`, `StudentDistribution`, `UniformDistribution`, `WeibullDistribution`), 8 discrete distributions (`BernoulliDistribution`, `BinomialDistribution`, `GeometricDistribution`, `HypergeometricDistribution`, `NegativeBinomialDistribution`, `PoissonDistribution`, `RademacherDistribution`, `UniformDiscreteDistribution`), and 3 multivariate distributions (`DirichletDistribution`, `MultinomialDistribution`, `MultivariateNormalDistribution`).
- **Hypothesis Testing** (`lib/src/stats/hypothesis/`): `oneWayAnova`, `chiSquaredTest`, `fisherExactTest`, `jarqueBeraTest`, `kolmogorovSmirnovTest`, `kruskalWallisTest`, `mannWhitneyUTest`, `shapiroWilkTest`, `tTestOneSample`, `tTestTwoSample`, `wilcoxonSignedRankTest`.
- **Resampling** (`lib/src/stats/resampling/`): `Bootstrap` and `Jackknife`.

## 2. Problem & Gaps

1. **No statistical regression/modeling with inference**:
   - `package:data/numeric.dart` has `linearRegression` and `curveFit` for point fitting, but `stats` lacks `OrdinaryLeastSquares` (standard errors, t-statistics, p-values, R², adjusted R², F-statistic, confidence intervals, residuals, leverage/VIF), Generalized Linear Models (`fitGlm` with Gaussian, Binomial/logistic, and Poisson families), and Ridge/Lasso regularized regression.
2. **No multiple-testing correction**:
   - Running multiple hypothesis tests (`tTestTwoSample`, `oneWayAnova`, etc.) lacks standard family-wise error rate and false discovery rate adjustments (`bonferroni`, `holm`, `benjaminiHochberg`, `benjaminiYekutieli`).
3. **No non-parametric density or time-series diagnostics**:
   - Missing Kernel Density Estimation (`KernelDensity`) and autocorrelation/partial autocorrelation diagnostics (`acf`, `pacf`, `ljungBoxTest`).
4. **Multivariate distribution gaps**:
   - Missing `WishartDistribution`, `MultivariateStudentDistribution`, and `CategoricalDistribution`, as well as `.fit()` factories on multivariate distributions.

## 3. Proposed API & Architecture

### 3.1 Linear & Generalized Linear Modeling (`lib/src/stats/regression/`)

Keep `stats` strictly decoupled from `symbolic` and `dataframe` (`test/deps_test.dart`): operate directly on `Matrix<double>` and `Vector<double>` (using QR/SVD from `linear`):

```dart
class OrdinaryLeastSquares {
  factory OrdinaryLeastSquares.fit(
    Matrix<num> x,
    Vector<num> y, {
    bool intercept = true,
  });

  Vector<double> get coefficients;
  Vector<double> get standardErrors;
  Vector<double> get tStatistics;
  Vector<double> get pValues;
  double get rSquared;
  double get adjustedRSquared;
  double get fStatistic;
  double get fPValue;
  Vector<double> get residuals;
  Vector<double> predict(Matrix<num> x);
}

enum GlmFamily { gaussian, binomial, poisson }

class GlmResult {
  // Fitted via Iteratively Reweighted Least Squares (IRLS)
  Vector<double> get coefficients;
  Vector<double> get standardErrors;
  Vector<double> get pValues;
  double get deviance;
  double get aic;
  Vector<double> predict(Matrix<num> x);
}
```

Also expose `fitRidge` and `fitLasso` (coordinate descent) returning coefficient vectors and cross-validated penalty metrics.

### 3.2 Multiple-Testing Correction (`lib/src/stats/hypothesis/`)

```dart
enum MultipleTestingMethod {
  bonferroni,
  holm,
  benjaminiHochberg,
  benjaminiYekutieli,
}

List<double> adjustPValues(
  Iterable<double> pValues, {
  MultipleTestingMethod method = MultipleTestingMethod.benjaminiHochberg,
});
```

### 3.3 Kernel Density Estimation & Time-Series (`lib/src/stats/`)

```dart
enum KernelType { gaussian, epanechnikov }

class KernelDensity {
  factory KernelDensity.fit(
    Iterable<num> samples, {
    KernelType kernel = KernelType.gaussian,
    double? bandwidth, // defaults to Silverman's rule of thumb
  });

  double density(double x);
  double logDensity(double x);
}

Vector<double> acf(Iterable<num> series, {int? maxLag});
Vector<double> pacf(Iterable<num> series, {int? maxLag});
HypothesisTestResult ljungBoxTest(Iterable<num> series, {int lags = 10});
```

### 3.4 Multivariate Distribution Additions (`lib/src/stats/distributions/`)

- `CategoricalDistribution` (`DiscreteDistribution` over `0..k-1` with probabilities `p_0..p_{k-1}`).
- `MultivariateStudentDistribution` (`MultivariateDistribution<double>` with location `μ`, shape `Σ`, and `dof` ν).
- `WishartDistribution` (over positive-definite `Matrix<double>` scale `V` and `dof` ν, or Bartlett decomposition sampling).
- `.fit()` factories on `MultivariateNormalDistribution` and `DirichletDistribution`.

## 4. Implementation Plan / Phases

- **Phase 1 (1.0 Must-Have)**:
  1. Add `adjustPValues` (`MultipleTestingMethod`) in `lib/src/stats/hypothesis/`.
  2. Implement `OrdinaryLeastSquares.fit` using `QRDecomposition`/`SingularValueDecomposition` + `StudentDistribution`/`FDistribution` for p-values.
  3. Add `CategoricalDistribution` and `MultivariateNormalDistribution.fit`.
- **Phase 2 (GLM, KDE & Time-Series)**:
  1. Implement `fitGlm` (IRLS for `gaussian`, `binomial`, `poisson`), `fitRidge`, and `fitLasso`.
  2. Implement `KernelDensity`, `acf`, `pacf`, and `ljungBoxTest`.
- **Phase 3 (Advanced Multivariate)**:
  1. Add `MultivariateStudentDistribution` and `WishartDistribution`.

## 5. Verification & Benchmarks

- Cross-check `OrdinaryLeastSquares`, `fitGlm`, `adjustPValues`, `acf`/`pacf`, and `ljungBoxTest` against reference R / SciPy / statsmodels outputs to `1e-10` tolerance on both VM and Chrome.
- Verify `KernelDensity` numerical integrals (`integrate(kde.density, -∞, ∞) ≈ 1.0`).
- Ensure zero dependency violation in `test/deps_test.dart` (`stats` depends only on `type`, `special`, `acceleration`, `tensor`, `linear`).

## 6. Open Decisions / Risks

- **Formula/DataFrame bridge**: Keep `OrdinaryLeastSquares` and `fitGlm` DataFrame-free inside `stats` (accepting `Matrix<num>` and `Vector<num>`); if DataFrame convenience wrappers are added later, they belong in `dataframe` (which sits above `linear`/`stats` or uses `DataFrame.toMatrix`). Note that currently `test/deps_test.dart` does not list `stats` as a dependency of `dataframe`, so keeping `stats` matrix-based preserves clean layering.
