import 'dart:io';
import 'dart:math' as math;

import 'package:data/data.dart';

void main() {
  stdout.writeln('=== Package:Data Statistics & Analysis Demo ===\n');

  // 1. Descriptive Statistics & Covariance
  stdout.writeln('1. Descriptive Statistics & Correlation Matrix');
  final sampleA = [12.0, 14.5, 11.0, 16.2, 14.8, 15.1, 13.9, 17.5];
  final sampleB = [24.1, 28.9, 22.5, 32.0, 29.2, 30.1, 27.8, 35.2];
  stdout.writeln(
    '   Sample A mean: ${sampleA.mean()}, std: ${sampleA.standardDeviation()}',
  );
  stdout.writeln(
    '   Sample A median: ${sampleA.median()}, IQR: ${sampleA.interquartileRange()}',
  );
  stdout.writeln(
    '   Pearson correlation: ${pearsonCorrelation(sampleA, sampleB)}',
  );
  stdout.writeln(
    '   Spearman correlation: ${spearmanCorrelation(sampleA, sampleB)}\n',
  );

  // 2. Principal Component Analysis (PCA)
  stdout.writeln('2. Principal Component Analysis (PCA)');
  final featureMatrix = Matrix<double>.fromRows([
    [2.5, 2.4, 0.5],
    [0.5, 0.7, 0.1],
    [2.2, 2.9, 0.6],
    [1.9, 2.2, 0.4],
    [3.1, 3.0, 0.7],
    [2.3, 2.7, 0.5],
    [2.0, 1.6, 0.3],
    [1.0, 1.1, 0.2],
    [1.5, 1.6, 0.3],
    [1.1, 0.9, 0.2],
  ], type: DataType.float64);

  final pcaModel = pca(featureMatrix, componentCount: 2);
  stdout.writeln(
    '   Components shape: ${pcaModel.components.rowCount} x ${pcaModel.components.columnCount}',
  );
  stdout.writeln(
    '   Explained variance ratio: ${pcaModel.explainedVarianceRatio.toList()}',
  );
  final projected = pcaModel.transform(featureMatrix);
  stdout.writeln('   Projected 2D coordinates (first 3 rows):');
  for (var i = 0; i < 3; i++) {
    stdout.writeln(
      '     Row $i: [${projected.get(i, 0)}, ${projected.get(i, 1)}]',
    );
  }
  stdout.writeln();

  // 3. Hypothesis Testing
  stdout.writeln('3. Hypothesis Testing');
  final groupControl = [5.2, 5.5, 4.9, 5.1, 5.3, 5.0, 5.4, 4.8];
  final groupTreatment = [6.1, 6.4, 5.9, 6.3, 6.2, 5.8, 6.5, 6.0];

  final tTest = twoSampleTTest(groupControl, groupTreatment);
  stdout.writeln(
    '   Two-Sample Welch t-test: t = ${tTest.statistic}, p-value = ${tTest.pValue}',
  );
  stdout.writeln('   Significant difference? ${tTest.isSignificant}\n');

  // 4. Probability Distributions
  stdout.writeln('4. Probability Distributions');
  const normal = NormalDistribution.standard();
  stdout.writeln(
    '   Standard Normal P(-1.96 <= Z <= 1.96): ${normal.cumulativeProbability(1.96) - normal.cumulativeProbability(-1.96)}',
  );
  final student = StudentDistribution(5.0);
  stdout.writeln(
    '   Student-t (df=5) 97.5% quantile: ${student.inverseCumulativeProbability(0.975)}',
  );
  final fDist = FDistribution(3.0, 20.0);
  stdout.writeln('   F(3, 20) p-value for F = 3.5: ${fDist.survival(3.5)}\n');

  // 5. Bootstrap Resampling
  stdout.writeln('5. Non-Parametric Bootstrap Resampling');
  final boot = Bootstrap<double>(
    groupControl,
    (list) => list.mean(),
    resamples: 1000,
    confidenceLevel: 0.95,
    random: math.Random(42),
  );
  stdout.writeln('   Sample mean estimate: ${boot.estimate}');
  stdout.writeln('   Bootstrap standard error: ${boot.standardError}');
  stdout.writeln('   95% Percentile CI: ${boot.percentileInterval}');
  stdout.writeln('   95% BCa CI: ${boot.bcaInterval}');
  stdout.writeln();

  // 6. Multiple-Testing Correction & Regression
  stdout.writeln('6. Multiple-Testing Correction, Regression & Diagnostics');
  final adjustedP = adjustPValues(const [0.004, 0.025, 0.04, 0.25]);
  stdout.writeln('   BH adjusted p-values: $adjustedP');
  final designX = Matrix<double>.fromRows([
    [1.0],
    [2.0],
    [3.0],
    [4.0],
    [5.0],
    [6.0],
  ], type: DataType.float64);
  final responseY = Vector<double>.fromList([
    2.9,
    5.1,
    6.8,
    9.2,
    11.0,
    13.1,
  ], type: DataType.float64);
  final ols = OrdinaryLeastSquares.fit(designX, responseY);
  stdout.writeln(
    '   OLS coefficients: ${ols.coefficients}, R^2=${ols.rSquared.toStringAsFixed(4)}',
  );
  final logistic = GeneralizedLinearModel.fit(
    designX,
    Vector<double>.fromList([0, 0, 1, 0, 1, 1], type: DataType.float64),
    family: GlmFamily.binomial,
  );
  stdout.writeln(
    '   Binomial GLM converged: ${logistic.converged}, logLik=${logistic.logLikelihood.toStringAsFixed(3)}',
  );
  final kde = KernelDensity.fit(const [1.2, 1.5, 1.8, 2.0, 2.3, 2.7]);
  stdout.writeln('   KDE density(2.0): ${kde.density(2.0).toStringAsFixed(4)}');
  final series = [0.1, 0.4, 0.2, 0.5, 0.3, 0.6, 0.4, 0.7, 0.5, 0.8];
  final acfVals = autocorrelation(series, maxLag: 3);
  final lb = ljungBoxTest(series, lags: 3);
  stdout.writeln(
    '   ACF(0..3): $acfVals, Ljung-Box p=${lb.pValue.toStringAsFixed(4)}',
  );
  final mvt = MultivariateStudentDistribution.standard(2, 5.0);
  final wishart = WishartDistribution(
    Matrix<double>.identity(2, type: DataType.float64),
    5.0,
  );
  stdout.writeln(
    '   MVT logPDF([0,0])=${mvt.logProbability(Vector<double>.fromList([0.0, 0.0], type: DataType.float64)).toStringAsFixed(4)}, '
    'Wishart logPDF(I2)=${wishart.logProbability(Matrix<double>.identity(2, type: DataType.float64)).toStringAsFixed(4)}\n',
  );

  // 7. Elastic Net Regularization & Gamma / Negative Binomial GLMs
  stdout.writeln(
    '7. Elastic Net Regularization & Gamma / Negative Binomial GLMs',
  );
  final correlatedX = Matrix<double>.fromRows([
    [1.0, 1.05, 0.1],
    [2.0, 1.98, 0.8],
    [3.0, 3.04, 0.2],
    [4.0, 3.96, 0.9],
    [5.0, 5.02, 0.3],
    [6.0, 5.99, 0.7],
    [7.0, 7.03, 0.4],
    [8.0, 7.97, 0.6],
  ], type: DataType.float64);
  final correlatedY = Vector<double>.fromList([
    2.1,
    4.0,
    6.1,
    7.9,
    10.1,
    12.0,
    14.1,
    15.9,
  ], type: DataType.float64);
  final elasticNet = RegularizedRegression.fitElasticNet(
    correlatedX,
    correlatedY,
    alpha: 0.1,
    l1Ratio: 0.5,
    standardize: true,
  );
  stdout.writeln(
    '   Elastic Net (alpha=0.1, l1Ratio=0.5): '
    'coefs=${elasticNet.coefficients}, R^2=${elasticNet.rSquared.toStringAsFixed(4)}',
  );

  final gammaY = Vector<double>.fromList([
    math.exp(0.5 + 0.35 * 1.0),
    math.exp(0.5 + 0.35 * 2.0),
    math.exp(0.5 + 0.35 * 3.0),
    math.exp(0.5 + 0.35 * 4.0),
    math.exp(0.5 + 0.35 * 5.0),
    math.exp(0.5 + 0.35 * 6.0),
  ], type: DataType.float64);
  final gammaGlm = GeneralizedLinearModel.fit(
    designX,
    gammaY,
    family: GlmFamily.gamma,
  );
  stdout.writeln(
    '   Gamma GLM converged: ${gammaGlm.converged}, '
    'coefs=[${gammaGlm.coefficients[0].toStringAsFixed(3)}, ${gammaGlm.coefficients[1].toStringAsFixed(3)}], '
    'AIC=${gammaGlm.aic.toStringAsFixed(3)}',
  );

  final nbCounts = Vector<double>.fromList([
    2.0,
    5.0,
    8.0,
    19.0,
    27.0,
    61.0,
  ], type: DataType.float64);
  final nbGlm = GeneralizedLinearModel.fit(
    designX,
    nbCounts,
    family: GlmFamily.negativeBinomial,
    dispersion: 0.5,
  );
  stdout.writeln(
    '   Negative Binomial GLM converged: ${nbGlm.converged}, '
    'coefs=[${nbGlm.coefficients[0].toStringAsFixed(3)}, ${nbGlm.coefficients[1].toStringAsFixed(3)}], '
    'deviance=${nbGlm.deviance.toStringAsFixed(3)}',
  );
}
