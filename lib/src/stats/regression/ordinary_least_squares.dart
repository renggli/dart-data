import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:more/printer.dart' show ObjectPrinter, ToStringPrinter;

import '../../acceleration/blas/blas.dart';
import '../../acceleration/blas/cblas_constants.dart';
import '../../linear/decomposition/svd.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import '../distributions/continuous/f.dart';
import '../distributions/continuous/student.dart';
import '../hypothesis/utils.dart';
import 'utils.dart';

/// Ordinary Least Squares (OLS) linear regression model with full statistical
/// inference, diagnostics, and prediction.
///
/// Conceptually, OLS fits the linear model `y = X β + ε` by finding parameter
/// estimates that minimize the sum of squared residuals `||y - X β||₂²`.
/// Formally, computation uses the Singular Value Decomposition `X = U Σ V^T` for
/// numerical stability under near-collinearity, deriving `(X^T X)^+`, hat
/// matrix diagonal `leverage`, Student's t-statistics and p-values, centered or
/// uncentered `R²`, model F-test, and variance inflation factors (VIF).
///
/// ```dart
/// final x = Matrix<double>.fromRows([[1.0], [2.0], [3.0], [4.0]]);
/// final y = Vector<double>.fromList([3.0, 5.0, 7.0, 9.0]);
/// final model = OrdinaryLeastSquares.fit(x, y);
/// print(model.coefficients); // [1.0, 2.0]
/// print(model.rSquared); // 1.0
/// ```
@immutable
final class OrdinaryLeastSquares with ToStringPrinter {
  /// Fits an OLS linear regression of [y] on predictor matrix [x].
  ///
  /// When [intercept] is true (the default), a leading column of `1.0`s is
  /// prepended to the design matrix so [coefficients] has length
  /// `x.columnCount + 1` with `coefficients[0]` being the intercept.
  ///
  /// Throws an [ArgumentError] if [x] or [y] is empty, mismatched in row count,
  /// contains non-finite values, or has fewer observations than parameters.
  factory fit(Matrix<num> x, Vector<num> y, {bool intercept = true}) {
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
    final yVec = Vector<double>.fromList(yVals, type: DataType.float64);

    final design = buildDesignMatrix(x, intercept: intercept);
    final svd = SingularValueDecomposition(design, fullMatrices: false);
    final s = svd.s;
    final uMat = svd.u;
    final vtMat = svd.vt;

    final maxS = s.length > 0 ? s[0].abs() : 0.0;
    final tol = math.max(n, p) * maxS * 2.220446049250313e-16;
    var rank = 0;
    for (var i = 0; i < s.length; i++) {
      if (s[i] > tol) rank++;
    }

    final beta = svd.solveVector(yVec, tolerance: tol);

    final fitted = Float64List(n);
    final resid = Float64List(n);
    var sse = 0.0;
    var ySum = 0.0;
    for (var i = 0; i < n; i++) {
      var fitVal = 0.0;
      for (var j = 0; j < p; j++) {
        fitVal += design.getUnchecked(i, j) * beta.getUnchecked(j);
      }
      final err = yVals[i] - fitVal;
      fitted[i] = fitVal;
      resid[i] = err;
      sse += err * err;
      ySum += yVals[i];
    }

    final dfResid = n - rank;
    final double sigma2;
    final double rse;
    if (dfResid > 0) {
      sigma2 = sse / dfResid;
      rse = math.sqrt(sigma2);
    } else {
      sigma2 = double.nan;
      rse = double.nan;
    }

    final seVals = Float64List(p);
    final tVals = Float64List(p);
    final pVals = Float64List(p);
    final tDist = dfResid > 0 ? StudentDistribution(dfResid.toDouble()) : null;

    for (var j = 0; j < p; j++) {
      if (dfResid <= 0) {
        seVals[j] = double.nan;
        tVals[j] = double.nan;
        pVals[j] = double.nan;
        continue;
      }
      var diag = 0.0;
      for (var m = 0; m < s.length; m++) {
        if (s[m] > tol) {
          final v = vtMat.getUnchecked(m, j) / s[m];
          diag += v * v;
        }
      }
      final se = math.sqrt(sigma2 * diag);
      seVals[j] = se;
      final b = beta.getUnchecked(j);
      if (se == 0.0) {
        tVals[j] = b == 0.0
            ? 0.0
            : (b > 0.0 ? double.infinity : double.negativeInfinity);
        pVals[j] = b == 0.0 ? 1.0 : 0.0;
      } else {
        final t = b / se;
        tVals[j] = t;
        pVals[j] = (2.0 * tDist!.survival(t.abs())).clamp(0.0, 1.0);
      }
    }

    final levVals = Float64List(n);
    for (var i = 0; i < n; i++) {
      var h = 0.0;
      for (var m = 0; m < s.length; m++) {
        if (s[m] > tol) {
          final u = uMat.getUnchecked(i, m);
          h += u * u;
        }
      }
      levVals[i] = h.clamp(0.0, 1.0);
    }

    var tss = 0.0;
    if (intercept) {
      final yMean = ySum / n;
      for (var i = 0; i < n; i++) {
        final d = yVals[i] - yMean;
        tss += d * d;
      }
    } else {
      for (var i = 0; i < n; i++) {
        tss += yVals[i] * yVals[i];
      }
    }

    final r2 = tss == 0.0
        ? (sse == 0.0 ? 1.0 : 0.0)
        : (1.0 - sse / tss).clamp(0.0, 1.0);
    final dfTotal = intercept ? n - 1 : n;
    final double adjR2;
    if (dfResid <= 0) {
      adjR2 = double.nan;
    } else if (tss == 0.0) {
      adjR2 = 1.0;
    } else {
      adjR2 = 1.0 - (sse / dfResid) / (tss / dfTotal);
    }

    final dfModel = intercept ? math.max(0, rank - 1) : rank;
    final double fStat;
    final double fPVal;
    if (dfModel <= 0 || dfResid <= 0) {
      fStat = double.nan;
      fPVal = double.nan;
    } else if (sse == 0.0) {
      final ssr = tss - sse;
      fStat = ssr > 0.0 ? double.infinity : 0.0;
      fPVal = ssr > 0.0 ? 0.0 : 1.0;
    } else {
      final msr = math.max(0.0, (tss - sse) / dfModel);
      final mse = sse / dfResid;
      fStat = msr / mse;
      fPVal = FDistribution(
        dfModel.toDouble(),
        dfResid.toDouble(),
      ).survival(fStat).clamp(0.0, 1.0);
    }

    final vifVals = _computeVif(x, n, k);

    return OrdinaryLeastSquares._(
      featureCount: k,
      observationCount: n,
      rank: rank,
      residualDegreesOfFreedom: dfResid,
      hasIntercept: intercept,
      coefficients: beta,
      standardErrors: Vector<double>.fromList(seVals, type: DataType.float64),
      tStatistics: Vector<double>.fromList(tVals, type: DataType.float64),
      pValues: Vector<double>.fromList(pVals, type: DataType.float64),
      rSquared: r2,
      adjustedRSquared: adjR2,
      fStatistic: fStat,
      fPValue: fPVal,
      residualStandardError: rse,
      fittedValues: Vector<double>.fromList(fitted, type: DataType.float64),
      residuals: Vector<double>.fromList(resid, type: DataType.float64),
      leverage: Vector<double>.fromList(levVals, type: DataType.float64),
      varianceInflationFactors: vifVals,
    );
  }

  const new _({
    required this.featureCount,
    required this.observationCount,
    required this.rank,
    required this.residualDegreesOfFreedom,
    required this.hasIntercept,
    required this.coefficients,
    required this.standardErrors,
    required this.tStatistics,
    required this.pValues,
    required this.rSquared,
    required this.adjustedRSquared,
    required this.fStatistic,
    required this.fPValue,
    required this.residualStandardError,
    required this.fittedValues,
    required this.residuals,
    required this.leverage,
    required this.varianceInflationFactors,
  });

  /// Number of predictor columns in the input matrix `x`.
  final int featureCount;

  /// Number of observations used to fit the model.
  final int observationCount;

  /// Effective numerical rank of the design matrix.
  final int rank;

  /// Residual degrees of freedom (`observationCount - rank`).
  final int residualDegreesOfFreedom;

  /// Whether an intercept term was included in the model.
  final bool hasIntercept;

  /// Fitted parameter estimates (intercept first when [hasIntercept] is true).
  final Vector<double> coefficients;

  /// Estimated standard errors of [coefficients].
  final Vector<double> standardErrors;

  /// Student t-statistics for testing `beta_j = 0`.
  final Vector<double> tStatistics;

  /// Two-sided p-values associated with [tStatistics].
  final Vector<double> pValues;

  /// Coefficient of determination `R²`.
  final double rSquared;

  /// Adjusted `R²` accounting for model degrees of freedom.
  final double adjustedRSquared;

  /// Overall model F-statistic testing joint significance of predictors.
  final double fStatistic;

  /// Upper-tail p-value associated with [fStatistic].
  final double fPValue;

  /// Residual standard error `sqrt(SSE / residualDegreesOfFreedom)`.
  final double residualStandardError;

  /// Fitted response values `y_hat`.
  final Vector<double> fittedValues;

  /// Ordinary residuals `y - y_hat`.
  final Vector<double> residuals;

  /// Diagonal entries of the hat projection matrix `H = X (X^T X)^+ X^T`.
  final Vector<double> leverage;

  /// Variance inflation factors `VIF_j = 1 / (1 - R_j^2)` for each predictor.
  final Vector<double> varianceInflationFactors;

  /// Number of fitted parameters (`coefficients.length`).
  int get parameterCount => coefficients.length;

  /// Computes two-sided `(1 - alpha)` confidence intervals for [coefficients].
  ///
  /// Throws an [ArgumentError] if [alpha] is not finite in `(0, 1)`.
  List<({double lower, double upper})> confidenceIntervals({
    double alpha = 0.05,
  }) {
    validateAlpha(alpha);
    if (residualDegreesOfFreedom <= 0) {
      return List<({double lower, double upper})>.filled(parameterCount, (
        lower: double.nan,
        upper: double.nan,
      ), growable: false);
    }
    final crit = StudentDistribution(residualDegreesOfFreedom.toDouble())
        .inverseSurvival(0.5 * alpha);
    return List<({double lower, double upper})>.generate(parameterCount, (j) {
      final b = coefficients.getUnchecked(j);
      final margin = crit * standardErrors.getUnchecked(j);
      return (lower: b - margin, upper: b + margin);
    }, growable: false);
  }

  /// Predicts response values for a new predictor matrix [x].
  ///
  /// Throws an [ArgumentError] if `x.columnCount != featureCount` or if [x]
  /// contains non-finite values.
  Vector<double> predict(Matrix<num> x) => predictLinearFromDesign(
    x,
    coefficients,
    featureCount: featureCount,
    hasIntercept: hasIntercept,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OrdinaryLeastSquares &&
          featureCount == other.featureCount &&
          observationCount == other.observationCount &&
          rank == other.rank &&
          hasIntercept == other.hasIntercept &&
          coefficients == other.coefficients &&
          residuals == other.residuals;

  @override
  int get hashCode => Object.hash(
    OrdinaryLeastSquares,
    featureCount,
    observationCount,
    rank,
    hasIntercept,
    coefficients,
    residuals,
  );

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(observationCount, name: 'n')
    ..addValue(parameterCount, name: 'p')
    ..addValue(rSquared, name: 'rSquared')
    ..addValue(coefficients, name: 'coefficients');

  static Vector<double> _computeVif(Matrix<num> x, int n, int k) {
    if (k == 1) {
      return Vector<double>.filled(1, 1.0, type: DataType.float64);
    }
    final vifs = Float64List(k);
    final means = Float64List(k);
    final norms = Float64List(k);
    final active = <int>[];

    for (var j = 0; j < k; j++) {
      var sum = 0.0;
      for (var i = 0; i < n; i++) {
        sum += x.getUnchecked(i, j).toDouble();
      }
      final mean = sum / n;
      means[j] = mean;
      var tss = 0.0;
      for (var i = 0; i < n; i++) {
        final d = x.getUnchecked(i, j).toDouble() - mean;
        tss += d * d;
      }
      if (tss == 0.0) {
        vifs[j] = double.infinity;
      } else {
        norms[j] = math.sqrt(tss);
        active.add(j);
      }
    }

    final m = active.length;
    if (m == 0) {
      return Vector<double>.fromList(vifs, type: DataType.float64);
    }
    if (m == 1) {
      vifs[active[0]] = 1.0;
      return Vector<double>.fromList(vifs, type: DataType.float64);
    }

    // Build standardized active predictor matrix Z (n x m) and R = Z^T * Z.
    final z = Float64List(n * m);
    for (var a = 0; a < m; a++) {
      final col = active[a];
      final mean = means[col];
      final invNorm = 1.0 / norms[col];
      for (var i = 0; i < n; i++) {
        z[i * m + a] = (x.getUnchecked(i, col).toDouble() - mean) * invNorm;
      }
    }
    final rMat = Float64List(m * m);
    Blas.dsyrk(
      uplo: cblasUpper,
      trans: cblasTrans,
      n: m,
      k: n,
      alpha: 1.0,
      a: z,
      lda: m,
      beta: 0.0,
      c: rMat,
      ldc: m,
    );

    if (factorWellConditionedCholeskyUpper(rMat, m)) {
      final invDiag = choleskyUpperInverseDiagonal(rMat, m);
      for (var a = 0; a < m; a++) {
        final v = invDiag[a];
        vifs[active[a]] = !v.isFinite || v >= 1e12
            ? double.infinity
            : (v < 1.0 ? 1.0 : v);
      }
      return Vector<double>.fromList(vifs, type: DataType.float64);
    }

    // Fallback for rank-deficient or near-collinear predictors: auxiliary thin SVD.
    for (final j in active) {
      final target = Float64List(n);
      final tss = norms[j] * norms[j];
      for (var i = 0; i < n; i++) {
        target[i] = x.getUnchecked(i, j).toDouble();
      }
      final aux = Matrix<double>.generate(n, k, (r, c) {
        if (c == 0) return 1.0;
        final srcCol = c <= j ? c - 1 : c;
        return x.getUnchecked(r, srcCol).toDouble();
      }, type: DataType.float64);

      final svd = SingularValueDecomposition(aux, fullMatrices: false);
      final b = svd.solveVector(
        Vector<double>.fromList(target, type: DataType.float64),
      );
      var sse = 0.0;
      for (var i = 0; i < n; i++) {
        var pred = 0.0;
        for (var c = 0; c < k; c++) {
          pred += aux.getUnchecked(i, c) * b.getUnchecked(c);
        }
        final err = target[i] - pred;
        sse += err * err;
      }
      final r2 = (1.0 - sse / tss).clamp(0.0, 1.0);
      vifs[j] = r2 >= 1.0 - 1e-12 ? double.infinity : 1.0 / (1.0 - r2);
    }
    return Vector<double>.fromList(vifs, type: DataType.float64);
  }
}
