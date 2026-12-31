/// Comprehensive statistical analysis, probability distributions, hypothesis
/// testing, and resampling algorithms.
///
/// Designed to model uncertainty, calculate descriptive summaries, perform
/// statistical inference, and evaluate experimental hypotheses.
///
/// ## Core Modules
///
/// - **Descriptive Statistics**: [mean], [geometricMean], [harmonicMean],
///   [median], [variance], [standardDeviation], [quantile], [quantiles], [interquartileRange],
///   [medianAbsoluteDeviation], [skewness], [kurtosis], [covariance],
///   [pearsonCorrelation], [spearmanCorrelation], [kendallCorrelation],
///   [covarianceMatrix], [pearsonCorrelationMatrix],
///   [spearmanCorrelationMatrix], [kendallCorrelationMatrix], [weightedMean],
///   [weightedVariance], [weightedStandardDeviation], [pca], [movingAverage],
///   and [exponentialMovingAverage].
/// - **Density Estimation & Time-Series Diagnostics**: [KernelDensity]
///   ([KernelType.gaussian], [KernelType.epanechnikov]), [autocorrelation],
///   [partialAutocorrelation], and [ljungBoxTest].
/// - **Univariate Continuous Distributions**: [ContinuousDistribution] base
///   class, [NormalDistribution], [StudentDistribution], [FDistribution],
///   [ChiSquaredDistribution], [ExponentialDistribution], [GammaDistribution],
///   [InverseGammaDistribution], [BetaDistribution], [LogNormalDistribution],
///   [WeibullDistribution], [CauchyDistribution], [LaplaceDistribution],
///   [LogisticDistribution], [ParetoDistribution], [DegenerateDistribution],
///   and [UniformDistribution].
/// - **Univariate Discrete Distributions**: [DiscreteDistribution] base class,
///   [BinomialDistribution], [CategoricalDistribution], [PoissonDistribution],
///   [BernoulliDistribution], [GeometricDistribution],
///   [HypergeometricDistribution], [NegativeBinomialDistribution],
///   [RademacherDistribution], and [DiscreteUniformDistribution].
/// - **Multivariate Distributions**: [MultivariateDistribution] base class,
///   [MultivariateNormalDistribution], [MultivariateStudentDistribution],
///   [DirichletDistribution], [MultinomialDistribution], and
///   [WishartDistribution].
/// - **Hypothesis Testing**: [oneSampleTTest], [twoSampleTTest] (Student's and
///   Welch's t-tests), [pairedTTest], [oneWayAnovaTest] (F-test),
///   [kruskalWallisTest], [chiSquaredTest], [chiSquaredContingencyTest],
///   [mannWhitneyUTest], [wilcoxonSignedRankTest], [kolmogorovSmirnovTest],
///   [kolmogorovSmirnovTwoSampleTest], [jarqueBeraTest], [shapiroWilkTest],
///   [fisherExactTest], and multiple-testing correction ([adjustPValues],
///   [MultipleTestingMethod]).
/// - **Resampling & Inference**: [Bootstrap] (normal, basic, percentile, and
///   BCa confidence intervals) and [Jackknife].
/// - **Regression & Statistical Modeling**: [OrdinaryLeastSquares] with full
///   parameter inference, leverage, confidence intervals, and VIF diagnostics;
///   Generalized Linear Models ([GeneralizedLinearModel], [GlmFamily]); and
///   L2/L1/Elastic Net regularized regression ([RegularizedRegression]).
/// - **Distribution Infrastructure**: [Distribution] abstract contract and
///   [InvalidProbabilityError] validation error.
///
/// ## Example
///
/// ```dart
/// import 'package:data/stats.dart';
///
/// void main() {
///   // 1. Calculate descriptive statistics
///   final scores = [88.0, 92.5, 79.0, 95.0, 85.5, 91.0];
///   print('Mean: ${scores.mean()}');
///   print('Std Dev: ${scores.standardDeviation()}');
///
///   // 2. Standard normal distribution probabilities
///   const normal = NormalDistribution.standard();
///   print('P(Z <= 1.96) ~= ${normal.cumulativeProbability(1.96)}');
///
///   // 3. Two-sample t-test comparing treatment vs control
///   final treatment = [12.1, 14.3, 13.8, 15.2, 14.9];
///   final control = [10.2, 11.5, 10.8, 12.0, 11.1];
///   final test = twoSampleTTest(treatment, control);
///   print('p-value: ${test.pValue}, significant: ${test.isSignificant}');
/// }
/// ```
///
/// @docImport 'src/stats/descriptive.dart';
/// @docImport 'src/stats/distribution.dart';
/// @docImport 'src/stats/distributions/continuous.dart';
/// @docImport 'src/stats/distributions/continuous/beta.dart';
/// @docImport 'src/stats/distributions/continuous/cauchy.dart';
/// @docImport 'src/stats/distributions/continuous/chi_squared.dart';
/// @docImport 'src/stats/distributions/continuous/degenerate.dart';
/// @docImport 'src/stats/distributions/continuous/exponential.dart';
/// @docImport 'src/stats/distributions/continuous/f.dart';
/// @docImport 'src/stats/distributions/continuous/gamma.dart';
/// @docImport 'src/stats/distributions/continuous/inverse_gamma.dart';
/// @docImport 'src/stats/distributions/continuous/laplace.dart';
/// @docImport 'src/stats/distributions/continuous/log_normal.dart';
/// @docImport 'src/stats/distributions/continuous/logistic.dart';
/// @docImport 'src/stats/distributions/continuous/normal.dart';
/// @docImport 'src/stats/distributions/continuous/pareto.dart';
/// @docImport 'src/stats/distributions/continuous/student.dart';
/// @docImport 'src/stats/distributions/continuous/uniform.dart';
/// @docImport 'src/stats/distributions/continuous/weibull.dart';
/// @docImport 'src/stats/distributions/discrete.dart';
/// @docImport 'src/stats/distributions/discrete/bernoulli.dart';
/// @docImport 'src/stats/distributions/discrete/binomial.dart';
/// @docImport 'src/stats/distributions/discrete/categorical.dart';
/// @docImport 'src/stats/distributions/discrete/geometric.dart';
/// @docImport 'src/stats/distributions/discrete/hypergeometric.dart';
/// @docImport 'src/stats/distributions/discrete/negative_binomial.dart';
/// @docImport 'src/stats/distributions/discrete/poisson.dart';
/// @docImport 'src/stats/distributions/discrete/rademacher.dart';
/// @docImport 'src/stats/distributions/discrete/uniform.dart';
/// @docImport 'src/stats/distributions/errors.dart';
/// @docImport 'src/stats/distributions/multivariate.dart';
/// @docImport 'src/stats/distributions/multivariate/dirichlet.dart';
/// @docImport 'src/stats/distributions/multivariate/multinomial.dart';
/// @docImport 'src/stats/distributions/multivariate/multivariate_normal.dart';
/// @docImport 'src/stats/distributions/multivariate/multivariate_student.dart';
/// @docImport 'src/stats/distributions/multivariate/wishart.dart';
/// @docImport 'src/stats/hypothesis/anova.dart';
/// @docImport 'src/stats/hypothesis/chi_squared.dart';
/// @docImport 'src/stats/hypothesis/fisher_exact.dart';
/// @docImport 'src/stats/hypothesis/jarque_bera.dart';
/// @docImport 'src/stats/hypothesis/kolmogorov_smirnov.dart';
/// @docImport 'src/stats/hypothesis/kruskal_wallis.dart';
/// @docImport 'src/stats/hypothesis/mann_whitney.dart';
/// @docImport 'src/stats/hypothesis/multiple_testing.dart';
/// @docImport 'src/stats/hypothesis/shapiro_wilk.dart';
/// @docImport 'src/stats/hypothesis/t_test.dart';
/// @docImport 'src/stats/hypothesis/wilcoxon.dart';
/// @docImport 'src/stats/kde.dart';
/// @docImport 'src/stats/pca.dart';
/// @docImport 'src/stats/regression/glm.dart';
/// @docImport 'src/stats/regression/ordinary_least_squares.dart';
/// @docImport 'src/stats/regression/regularized.dart';
/// @docImport 'src/stats/resampling/bootstrap.dart';
/// @docImport 'src/stats/resampling/jackknife.dart';
/// @docImport 'src/stats/time_series.dart';
library;

export 'src/stats/descriptive.dart';
export 'src/stats/distribution.dart';
export 'src/stats/distributions/continuous.dart';
export 'src/stats/distributions/continuous/beta.dart';
export 'src/stats/distributions/continuous/cauchy.dart';
export 'src/stats/distributions/continuous/chi_squared.dart';
export 'src/stats/distributions/continuous/degenerate.dart';
export 'src/stats/distributions/continuous/exponential.dart';
export 'src/stats/distributions/continuous/f.dart';
export 'src/stats/distributions/continuous/gamma.dart';
export 'src/stats/distributions/continuous/inverse_gamma.dart';
export 'src/stats/distributions/continuous/laplace.dart';
export 'src/stats/distributions/continuous/log_normal.dart';
export 'src/stats/distributions/continuous/logistic.dart';
export 'src/stats/distributions/continuous/normal.dart';
export 'src/stats/distributions/continuous/pareto.dart';
export 'src/stats/distributions/continuous/student.dart';
export 'src/stats/distributions/continuous/uniform.dart';
export 'src/stats/distributions/continuous/weibull.dart';
export 'src/stats/distributions/discrete.dart';
export 'src/stats/distributions/discrete/bernoulli.dart';
export 'src/stats/distributions/discrete/binomial.dart';
export 'src/stats/distributions/discrete/categorical.dart';
export 'src/stats/distributions/discrete/geometric.dart';
export 'src/stats/distributions/discrete/hypergeometric.dart';
export 'src/stats/distributions/discrete/negative_binomial.dart';
export 'src/stats/distributions/discrete/poisson.dart';
export 'src/stats/distributions/discrete/rademacher.dart';
export 'src/stats/distributions/discrete/uniform.dart';
export 'src/stats/distributions/errors.dart';
export 'src/stats/distributions/multivariate.dart';
export 'src/stats/distributions/multivariate/dirichlet.dart';
export 'src/stats/distributions/multivariate/multinomial.dart';
export 'src/stats/distributions/multivariate/multivariate_normal.dart';
export 'src/stats/distributions/multivariate/multivariate_student.dart';
export 'src/stats/distributions/multivariate/wishart.dart';
export 'src/stats/hypothesis/anova.dart';
export 'src/stats/hypothesis/chi_squared.dart';
export 'src/stats/hypothesis/fisher_exact.dart';
export 'src/stats/hypothesis/hypothesis_test_result.dart';
export 'src/stats/hypothesis/jarque_bera.dart';
export 'src/stats/hypothesis/kolmogorov_smirnov.dart';
export 'src/stats/hypothesis/kruskal_wallis.dart';
export 'src/stats/hypothesis/mann_whitney.dart';
export 'src/stats/hypothesis/multiple_testing.dart';
export 'src/stats/hypothesis/shapiro_wilk.dart';
export 'src/stats/hypothesis/t_test.dart';
export 'src/stats/hypothesis/wilcoxon.dart';
export 'src/stats/kde.dart';
export 'src/stats/pca.dart';
export 'src/stats/regression/glm.dart';
export 'src/stats/regression/ordinary_least_squares.dart';
export 'src/stats/regression/regularized.dart';
export 'src/stats/resampling/bootstrap.dart';
export 'src/stats/resampling/jackknife.dart';
export 'src/stats/time_series.dart';
