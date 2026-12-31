import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:more/printer.dart' show ObjectPrinter, ToStringPrinter;

import '../../acceleration/blas/blas.dart';
import '../../linear/decomposition/svd.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../special/gamma.dart';
import '../../tensor/layout.dart';
import '../../tensor/tensor.dart';
import '../../type/data_type.dart';
import '../distributions/continuous/normal.dart';
import 'utils.dart';

/// Supported exponential-dispersion families for Generalized Linear Models.
enum GlmFamily {
  /// Gaussian distribution with identity link `g(μ) = μ`.
  gaussian,

  /// Binomial distribution with logit link `g(μ) = log(μ / (1 - μ))` for
  /// responses in `[0, 1]`.
  binomial,

  /// Poisson distribution with log link `g(μ) = log(μ)` for non-negative
  /// responses.
  poisson,

  /// Gamma distribution with log link `g(μ) = log(μ)` and quadratic variance
  /// `V(μ) = μ²` for strictly positive continuous responses (`y > 0`).
  gamma,

  /// Negative Binomial (NB2) distribution with log link `g(μ) = log(μ)` and
  /// overdispersed variance `V(μ) = μ + α * μ²` for non-negative count
  /// responses (`y >= 0`).
  negativeBinomial,
}

/// Fitted Generalized Linear Model (GLM) with parameter inference,
/// goodness-of-fit statistics, and prediction.
///
/// Conceptually, GLMs extend ordinary linear regression beyond normally
/// distributed responses to binary/proportion outcomes ([GlmFamily.binomial])
/// and count data ([GlmFamily.poisson]) via canonical link functions.
///
/// ```dart
/// final x = Matrix<double>.fromRows([[0.0], [1.0], [2.0], [3.0]]);
/// final y = Vector<double>.fromList([0.0, 0.0, 1.0, 1.0]);
/// final glm = GeneralizedLinearModel.fit(x, y, family: GlmFamily.binomial);
/// ```
@immutable
final class GeneralizedLinearModel with ToStringPrinter {
  /// Fits a Generalized Linear Model of [y] on [x] for the specified [family]
  /// using damped Iteratively Reweighted Least Squares (IRLS).
  ///
  /// For [GlmFamily.negativeBinomial], [dispersion] specifies the NB2
  /// overdispersion parameter `α > 0` in `Var(Y) = μ + α * μ²` (default `1.0`).
  ///
  /// Throws an [ArgumentError] if inputs are empty, mismatched, non-finite,
  /// underdetermined, violate domain constraints (`[0, 1]` for binomial, `>= 0`
  /// for poisson and negativeBinomial, `> 0` for gamma), or if [dispersion],
  /// [maxIterations], or [tolerance] are invalid.
  factory fit(
    Matrix<num> x,
    Vector<num> y, {
    required GlmFamily family,
    bool intercept = true,
    double dispersion = 1.0,
    int maxIterations = 100,
    double tolerance = 1e-10,
  }) => _fitGlm(
    x,
    y,
    family: family,
    intercept: intercept,
    nbAlpha: dispersion,
    maxIterations: maxIterations,
    tolerance: tolerance,
  );

  const new _({
    required this.family,
    required this.featureCount,
    required this.observationCount,
    required this.hasIntercept,
    required this.coefficients,
    required this.standardErrors,
    required this.zStatistics,
    required this.pValues,
    required this.deviance,
    required this.nullDeviance,
    required this.logLikelihood,
    required this.aic,
    required this.fittedValues,
    required this.residuals,
    required this.iterations,
    required this.converged,
  });

  /// The distribution family and canonical link used to fit the model.
  final GlmFamily family;

  /// Number of predictor features in `x`.
  final int featureCount;

  /// Number of observations used to fit the model.
  final int observationCount;

  /// Whether an intercept term was included.
  final bool hasIntercept;

  /// Maximum likelihood parameter estimates.
  final Vector<double> coefficients;

  /// Asymptotic standard errors computed from the Fisher information inverse.
  final Vector<double> standardErrors;

  /// Wald z-statistics `coefficients[j] / standardErrors[j]`.
  final Vector<double> zStatistics;

  /// Two-sided Wald p-values under the standard normal distribution.
  final Vector<double> pValues;

  /// Residual deviance `2 * (logLik(saturated) - logLik(fitted))`.
  final double deviance;

  /// Deviance of the intercept-only (or zero-predictor) null model.
  final double nullDeviance;

  /// Maximized log-likelihood at the fitted parameters.
  final double logLikelihood;

  /// Akaike Information Criterion (`-2 * logLikelihood + 2 * k`).
  final double aic;

  /// Fitted mean response vector `μ_hat = g^{-1}(X β)`.
  final Vector<double> fittedValues;

  /// Response residuals `y - μ_hat`.
  final Vector<double> residuals;

  /// Number of IRLS iterations executed.
  final int iterations;

  /// Whether IRLS met the convergence criteria before reaching `maxIterations`.
  final bool converged;

  /// Predicts linear predictors `η = X β` for a new predictor matrix [x].
  Vector<double> predictLinear(Matrix<num> x) => predictLinearFromDesign(
    x,
    coefficients,
    featureCount: featureCount,
    hasIntercept: hasIntercept,
  );

  /// Predicts mean responses `μ = g^{-1}(X β)` on the canonical link scale.
  Vector<double> predict(Matrix<num> x) {
    final linear = predictLinear(x);
    return Vector<double>.generate(
      linear.length,
      (i) => _linkInverse(family, linear.getUnchecked(i)),
      type: DataType.float64,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeneralizedLinearModel &&
          family == other.family &&
          featureCount == other.featureCount &&
          observationCount == other.observationCount &&
          hasIntercept == other.hasIntercept &&
          coefficients == other.coefficients &&
          deviance == other.deviance;

  @override
  int get hashCode => Object.hash(
    GeneralizedLinearModel,
    family,
    featureCount,
    observationCount,
    hasIntercept,
    coefficients,
    deviance,
  );

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(family.name, name: 'family')
    ..addValue(observationCount, name: 'n')
    ..addValue(coefficients.length, name: 'p')
    ..addValue(deviance, name: 'deviance')
    ..addValue(aic, name: 'aic')
    ..addValue(converged, name: 'converged');
}

GeneralizedLinearModel _fitGlm(
  Matrix<num> x,
  Vector<num> y, {
  required GlmFamily family,
  bool intercept = true,
  double nbAlpha = 1.0,
  int maxIterations = 100,
  double tolerance = 1e-10,
}) {
  if (!nbAlpha.isFinite || nbAlpha <= 0.0) {
    throw ArgumentError.value(
      nbAlpha,
      'dispersion',
      'Negative binomial dispersion must be finite and strictly positive.',
    );
  }
  if (maxIterations <= 0) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'maxIterations must be positive.',
    );
  }
  if (!tolerance.isFinite || tolerance <= 0.0) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'tolerance must be finite and strictly positive.',
    );
  }
  final validated = validateRegressionInputs(
    x,
    y,
    requireUnderdeterminedCheck: true,
    hasIntercept: intercept,
  );
  final n = validated.rows;
  final k = validated.cols;
  final p = intercept ? k + 1 : k;
  final yVals = validated.yValues;

  var ySum = 0.0;
  for (var i = 0; i < n; i++) {
    final yi = yVals[i];
    if (family == GlmFamily.binomial && (yi < 0.0 || yi > 1.0)) {
      throw ArgumentError.value(
        yi,
        'y[$i]',
        'Binomial GLM responses must lie in [0, 1].',
      );
    }
    if ((family == GlmFamily.poisson || family == GlmFamily.negativeBinomial) &&
        yi < 0.0) {
      throw ArgumentError.value(
        yi,
        'y[$i]',
        '${family.name} GLM responses must be non-negative.',
      );
    }
    if (family == GlmFamily.gamma && yi <= 0.0) {
      throw ArgumentError.value(
        yi,
        'y[$i]',
        'Gamma GLM responses must be strictly positive.',
      );
    }
    ySum += yi;
  }

  final design = buildDesignMatrix(x, intercept: intercept);
  final eta = Float64List(n);
  final mu = Float64List(n);

  for (var i = 0; i < n; i++) {
    final yi = yVals[i];
    switch (family) {
      case GlmFamily.gaussian:
        mu[i] = yi;
        eta[i] = yi;
      case GlmFamily.binomial:
        final initMu = (yi + 0.5) / 2.0;
        mu[i] = initMu;
        eta[i] = math.log(initMu / (1.0 - initMu));
      case GlmFamily.poisson || GlmFamily.negativeBinomial:
        final initMu = yi + 0.1;
        mu[i] = initMu;
        eta[i] = math.log(initMu);
      case GlmFamily.gamma:
        mu[i] = yi;
        eta[i] = math.log(yi);
    }
  }

  var beta = Float64List(p);
  var prevDev = double.infinity;
  var curDev = _deviance(family, yVals, mu, nbAlpha);
  var converged = false;
  var iterations = 0;
  final designData = design.tensor.data as Float64List;
  final weightedXBuf = Float64List(n * p);
  final weightedZ = Float64List(n);
  final normalMat = Float64List(p * p);
  final normalRhs = Float64List(p);

  for (var iter = 1; iter <= maxIterations; iter++) {
    iterations = iter;
    _buildWeightedFisher(
      family: family,
      n: n,
      p: p,
      nbAlpha: nbAlpha,
      designData: designData,
      mu: mu,
      weightedXBuf: weightedXBuf,
      normalMat: normalMat,
      eta: eta,
      yVals: yVals,
      weightedZ: weightedZ,
    );
    Blas.dgemv(
      transA: BlasTranspose.transpose,
      m: n,
      n: p,
      alpha: 1.0,
      a: weightedXBuf,
      lda: p,
      x: weightedZ,
      incX: 1,
      beta: 0.0,
      y: normalRhs,
      incY: 1,
    );

    Float64List nextBeta;
    if (factorWellConditionedCholeskyUpper(normalMat, p)) {
      nextBeta = solveCholeskyUpper(normalMat, normalRhs, p);
    } else {
      final weightedX = Matrix<double>(
        Tensor.internal(
          type: DataType.float64,
          layout: Layout(shape: [n, p]),
          data: weightedXBuf,
        ),
      );
      final svd = SingularValueDecomposition(weightedX, fullMatrices: false);
      final betaVec = svd.solveVector(
        Vector<double>.fromList(weightedZ, type: DataType.float64),
      );
      nextBeta = Float64List(p);
      for (var j = 0; j < p; j++) {
        nextBeta[j] = betaVec.getUnchecked(j);
      }
    }

    _updateEtaMu(design, nextBeta, family, eta, mu);
    var nextDev = _deviance(family, yVals, mu, nbAlpha);

    if (iter > 1 && nextDev > curDev + 1e-10 * math.max(1.0, curDev)) {
      final damped = Float64List(p);
      for (var half = 0; half < 10; half++) {
        for (var j = 0; j < p; j++) {
          damped[j] = 0.5 * (beta[j] + nextBeta[j]);
        }
        _updateEtaMu(design, damped, family, eta, mu);
        final dampedDev = _deviance(family, yVals, mu, nbAlpha);
        nextBeta = Float64List.fromList(damped);
        nextDev = dampedDev;
        if (nextDev <= curDev + 1e-10 * math.max(1.0, curDev)) {
          break;
        }
      }
    }

    var maxBetaDiff = 0.0;
    for (var j = 0; j < p; j++) {
      final d = (nextBeta[j] - beta[j]).abs();
      if (d > maxBetaDiff) maxBetaDiff = d;
    }

    prevDev = curDev;
    curDev = nextDev;
    beta = nextBeta;

    if (family == GlmFamily.gaussian) {
      converged = true;
      break;
    }
    final devRel = (curDev - prevDev).abs() / (0.1 + curDev.abs());
    if (devRel <= tolerance && maxBetaDiff <= tolerance) {
      converged = true;
      break;
    }
  }

  // Recompute final weighted Fisher information at converged parameters.
  _buildWeightedFisher(
    family: family,
    n: n,
    p: p,
    nbAlpha: nbAlpha,
    designData: designData,
    mu: mu,
    weightedXBuf: weightedXBuf,
    normalMat: normalMat,
  );

  final int rank;
  final Float64List covDiag;
  if (factorWellConditionedCholeskyUpper(normalMat, p)) {
    rank = p;
    covDiag = choleskyUpperInverseDiagonal(normalMat, p);
  } else {
    final fisherWeightedX = Matrix<double>(
      Tensor.internal(
        type: DataType.float64,
        layout: Layout(shape: [n, p]),
        data: weightedXBuf,
      ),
    );
    final finalSvd = SingularValueDecomposition(
      fisherWeightedX,
      fullMatrices: false,
    );
    final s = finalSvd.s;
    final vt = finalSvd.vt;
    final maxS = s.length > 0 ? s[0].abs() : 0.0;
    final tol = math.max(n, p) * maxS * 2.220446049250313e-16;
    var r = 0;
    for (var i = 0; i < s.length; i++) {
      if (s[i] > tol) r++;
    }
    rank = r;
    covDiag = Float64List(p);
    for (var j = 0; j < p; j++) {
      var diag = 0.0;
      for (var m = 0; m < s.length; m++) {
        if (s[m] > tol) {
          final v = vt.getUnchecked(m, j) / s[m];
          diag += v * v;
        }
      }
      covDiag[j] = diag;
    }
  }

  final resid = Float64List(n);
  var sse = 0.0;
  for (var i = 0; i < n; i++) {
    final r = yVals[i] - mu[i];
    resid[i] = r;
    sse += r * r;
  }

  final dfResid = n - rank;
  final double dispersion;
  if (family == GlmFamily.gaussian) {
    dispersion = dfResid > 0 ? sse / dfResid : double.nan;
  } else if (family == GlmFamily.gamma) {
    var pearson = 0.0;
    for (var i = 0; i < n; i++) {
      final rel = (yVals[i] - mu[i]) / math.max(mu[i], 1e-15);
      pearson += rel * rel;
    }
    dispersion = dfResid > 0 ? pearson / dfResid : double.nan;
  } else {
    dispersion = 1.0;
  }

  const normal = NormalDistribution.standard();
  final seVals = Float64List(p);
  final zVals = Float64List(p);
  final pVals = Float64List(p);
  for (var j = 0; j < p; j++) {
    if (!dispersion.isFinite) {
      seVals[j] = double.nan;
      zVals[j] = double.nan;
      pVals[j] = double.nan;
      continue;
    }
    final se = math.sqrt(dispersion * covDiag[j]);
    seVals[j] = se;
    final b = beta[j];
    if (se == 0.0) {
      zVals[j] = b == 0.0
          ? 0.0
          : (b > 0.0 ? double.infinity : double.negativeInfinity);
      pVals[j] = b == 0.0 ? 1.0 : 0.0;
    } else {
      final z = b / se;
      zVals[j] = z;
      pVals[j] = (2.0 * normal.survival(z.abs())).clamp(0.0, 1.0);
    }
  }

  final nullMean = intercept ? ySum / n : _linkInverse(family, 0.0);
  final muNull = Float64List(n)..fillRange(0, n, nullMean);
  final nullDev = _deviance(family, yVals, muNull, nbAlpha);

  final double logLik;
  final double aic;
  switch (family) {
    case GlmFamily.gaussian:
      if (sse == 0.0) {
        logLik = double.infinity;
        aic = double.negativeInfinity;
      } else {
        logLik = -0.5 * n * (math.log(2.0 * math.pi) + 1.0 + math.log(sse / n));
        aic = -2.0 * logLik + 2.0 * (p + 1);
      }
    case GlmFamily.binomial:
      var ll = 0.0;
      for (var i = 0; i < n; i++) {
        final yi = yVals[i];
        final mui = mu[i].clamp(1e-15, 1.0 - 1e-15);
        if (yi > 0.0) ll += yi * math.log(mui);
        if (yi < 1.0) ll += (1.0 - yi) * math.log(1.0 - mui);
      }
      logLik = ll;
      aic = -2.0 * ll + 2.0 * p;
    case GlmFamily.poisson:
      var ll = 0.0;
      for (var i = 0; i < n; i++) {
        final yi = yVals[i];
        final mui = math.max(mu[i], 1e-15);
        ll += yi * math.log(mui) - mui - logGamma(yi + 1.0);
      }
      logLik = ll;
      aic = -2.0 * ll + 2.0 * p;
    case GlmFamily.gamma:
      final phi = dispersion.isFinite && dispersion > 0.0
          ? dispersion
          : (curDev > 0.0 ? curDev / n : 0.0);
      if (phi == 0.0) {
        logLik = double.infinity;
        aic = double.negativeInfinity;
      } else {
        final shape = 1.0 / phi;
        final lgShape = logGamma(shape);
        var ll = 0.0;
        for (var i = 0; i < n; i++) {
          final yi = yVals[i];
          final mui = math.max(mu[i], 1e-15);
          ll +=
              shape * math.log(shape * yi / mui) -
              shape * yi / mui -
              math.log(yi) -
              lgShape;
        }
        logLik = ll;
        aic = -2.0 * ll + 2.0 * (p + 1);
      }
    case GlmFamily.negativeBinomial:
      final r = 1.0 / nbAlpha;
      final lgR = logGamma(r);
      var ll = 0.0;
      for (var i = 0; i < n; i++) {
        final yi = yVals[i];
        final mui = math.max(mu[i], 1e-15);
        ll +=
            logGamma(yi + r) -
            lgR -
            logGamma(yi + 1.0) +
            r * math.log(r / (r + mui)) +
            yi * math.log(mui / (r + mui));
      }
      logLik = ll;
      aic = -2.0 * ll + 2.0 * p;
  }

  return GeneralizedLinearModel._(
    family: family,
    featureCount: k,
    observationCount: n,
    hasIntercept: intercept,
    coefficients: Vector<double>.fromList(beta, type: DataType.float64),
    standardErrors: Vector<double>.fromList(seVals, type: DataType.float64),
    zStatistics: Vector<double>.fromList(zVals, type: DataType.float64),
    pValues: Vector<double>.fromList(pVals, type: DataType.float64),
    deviance: curDev,
    nullDeviance: nullDev,
    logLikelihood: logLik,
    aic: aic,
    fittedValues: Vector<double>.fromList(mu, type: DataType.float64),
    residuals: Vector<double>.fromList(resid, type: DataType.float64),
    iterations: iterations,
    converged: converged,
  );
}

void _updateEtaMu(
  Matrix<double> design,
  Float64List beta,
  GlmFamily family,
  Float64List eta,
  Float64List mu,
) {
  final n = design.rowCount;
  final p = design.columnCount;
  for (var i = 0; i < n; i++) {
    var acc = 0.0;
    for (var j = 0; j < p; j++) {
      acc += design.getUnchecked(i, j) * beta[j];
    }
    if (family != GlmFamily.gaussian) {
      acc = acc.clamp(-30.0, 30.0);
    }
    eta[i] = acc;
    mu[i] = _linkInverse(family, acc);
  }
}

double _linkInverse(GlmFamily family, double eta) {
  switch (family) {
    case GlmFamily.gaussian:
      return eta;
    case GlmFamily.binomial:
      final clamped = eta.clamp(-30.0, 30.0);
      if (clamped >= 0.0) {
        return 1.0 / (1.0 + math.exp(-clamped));
      }
      final e = math.exp(clamped);
      return e / (1.0 + e);
    case GlmFamily.poisson || GlmFamily.gamma || GlmFamily.negativeBinomial:
      return math.exp(eta.clamp(-30.0, 30.0));
  }
}

/// Derivative `d(eta)/d(mu)` of the link function.
double _linkDerivative(GlmFamily family, double mu) {
  switch (family) {
    case GlmFamily.gaussian:
      return 1.0;
    case GlmFamily.binomial:
      final clamped = mu.clamp(1e-12, 1.0 - 1e-12);
      return 1.0 / (clamped * (1.0 - clamped));
    case GlmFamily.poisson || GlmFamily.gamma || GlmFamily.negativeBinomial:
      return 1.0 / math.max(mu, 1e-12);
  }
}

/// IRLS working weight `(d(mu)/d(eta))^2 / V(mu)`.
double _irlsWeight(GlmFamily family, double mu, double nbAlpha) {
  switch (family) {
    case GlmFamily.gaussian:
      return 1.0;
    case GlmFamily.binomial:
      final clamped = mu.clamp(1e-12, 1.0 - 1e-12);
      return clamped * (1.0 - clamped);
    case GlmFamily.poisson:
      return math.max(mu, 1e-12);
    case GlmFamily.gamma:
      return 1.0;
    case GlmFamily.negativeBinomial:
      final m = math.max(mu, 1e-12);
      return m / (1.0 + nbAlpha * m);
  }
}

double _deviance(
  GlmFamily family,
  Float64List y,
  Float64List mu,
  double nbAlpha,
) {
  var dev = 0.0;
  switch (family) {
    case GlmFamily.gaussian:
      for (var i = 0; i < y.length; i++) {
        final d = y[i] - mu[i];
        dev += d * d;
      }
      return dev;
    case GlmFamily.binomial:
      for (var i = 0; i < y.length; i++) {
        final yi = y[i];
        final mui = mu[i].clamp(1e-15, 1.0 - 1e-15);
        if (yi > 0.0) dev += yi * math.log(yi / mui);
        if (yi < 1.0) dev += (1.0 - yi) * math.log((1.0 - yi) / (1.0 - mui));
      }
      return 2.0 * dev;
    case GlmFamily.poisson:
      for (var i = 0; i < y.length; i++) {
        final yi = y[i];
        final mui = math.max(mu[i], 1e-15);
        if (yi > 0.0) dev += yi * math.log(yi / mui);
        dev -= yi - mui;
      }
      return 2.0 * math.max(0.0, dev);
    case GlmFamily.gamma:
      for (var i = 0; i < y.length; i++) {
        final yi = y[i];
        final mui = math.max(mu[i], 1e-15);
        dev += (yi - mui) / mui - math.log(yi / mui);
      }
      return 2.0 * math.max(0.0, dev);
    case GlmFamily.negativeBinomial:
      final r = 1.0 / nbAlpha;
      for (var i = 0; i < y.length; i++) {
        final yi = y[i];
        final mui = math.max(mu[i], 1e-15);
        if (yi > 0.0) dev += yi * math.log(yi / mui);
        dev -= (yi + r) * math.log((yi + r) / (mui + r));
      }
      return 2.0 * math.max(0.0, dev);
  }
}

void _buildWeightedFisher({
  required GlmFamily family,
  required int n,
  required int p,
  required double nbAlpha,
  required Float64List designData,
  required Float64List mu,
  required Float64List weightedXBuf,
  required Float64List normalMat,
  Float64List? eta,
  Float64List? yVals,
  Float64List? weightedZ,
}) {
  for (var i = 0; i < n; i++) {
    final mui = mu[i];
    final sqrtW = math.sqrt(_irlsWeight(family, mui, nbAlpha));
    if (weightedZ != null) {
      final z = eta![i] + (yVals![i] - mui) * _linkDerivative(family, mui);
      weightedZ[i] = sqrtW * z;
    }
    final rowOff = i * p;
    for (var j = 0; j < p; j++) {
      weightedXBuf[rowOff + j] = sqrtW * designData[rowOff + j];
    }
  }
  Blas.dsyrk(
    uplo: MatrixTriangle.upper,
    trans: BlasTranspose.transpose,
    n: p,
    k: n,
    alpha: 1.0,
    a: weightedXBuf,
    lda: p,
    beta: 0.0,
    c: normalMat,
    ldc: p,
  );
}
