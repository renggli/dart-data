import 'dart:math' as math;
import 'dart:typed_data';

import 'package:collection/collection.dart' show ListEquality;
import 'package:meta/meta.dart';
import 'package:more/printer.dart' show ObjectPrinter, ToStringPrinter;

import '../../linear/decomposition/svd.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import 'utils.dart';

/// Fitted regularized linear regression model (Ridge, Lasso, or Elastic Net),
/// with optional k-fold cross-validation metrics and out-of-sample prediction.
@immutable
final class RegularizedRegression with ToStringPrinter {
  /// Fits L2-regularized (Ridge) linear regression minimizing
  /// `||y - β₀ - X β||₂² + α ||β||₂²` via SVD.
  ///
  /// When [alphas] is provided, selects the penalty with lowest k-fold
  /// cross-validation MSE across [crossValidationFolds] contiguous folds while
  /// reusing fold SVDs across all candidate penalties.
  ///
  /// Throws an [ArgumentError] if inputs are invalid, [alpha] or any candidate
  /// in [alphas] is negative or non-finite, or [crossValidationFolds] is not
  /// in `[2, n]`.
  factory fitRidge(
    Matrix<num> x,
    Vector<num> y, {
    double alpha = 1.0,
    Iterable<double>? alphas,
    int crossValidationFolds = 5,
    bool intercept = true,
    bool standardize = false,
  }) => _fitRidge(
    x,
    y,
    alpha: alpha,
    alphas: alphas,
    crossValidationFolds: crossValidationFolds,
    intercept: intercept,
    standardize: standardize,
  );

  /// Fits L1-regularized (Lasso) linear regression minimizing
  /// `(1 / (2 n)) ||y - β₀ - X β||₂² + α ||β||₁` via cyclic coordinate descent.
  ///
  /// When [alphas] is provided, selects the penalty with lowest k-fold
  /// cross-validation MSE across [crossValidationFolds] contiguous folds using
  /// warm-started descending penalty paths.
  ///
  /// Throws an [ArgumentError] if inputs are invalid, [alpha] or any candidate
  /// in [alphas] is negative or non-finite, [crossValidationFolds] is not in
  /// `[2, n]`, or [maxIterations] / [tolerance] are invalid.
  factory fitLasso(
    Matrix<num> x,
    Vector<num> y, {
    double alpha = 1.0,
    Iterable<double>? alphas,
    int crossValidationFolds = 5,
    bool intercept = true,
    bool standardize = false,
    int maxIterations = 1000,
    double tolerance = 1e-8,
  }) => _fitLasso(
    x,
    y,
    alpha: alpha,
    alphas: alphas,
    crossValidationFolds: crossValidationFolds,
    intercept: intercept,
    standardize: standardize,
    maxIterations: maxIterations,
    tolerance: tolerance,
  );

  /// Fits Elastic Net linear regression minimizing
  /// `(1 / (2 n)) ||y - β₀ - X β||₂² + α * l1Ratio * ||β||₁ + 0.5 * α * (1 - l1Ratio) * ||β||₂²`
  /// via cyclic coordinate descent.
  ///
  /// [l1Ratio] blends L1 (Lasso) and L2 (Ridge) penalties in `[0, 1]`,
  /// defaulting to `0.5` (`1.0` equals Lasso; `0.0` yields pure L2 shrinkage).
  /// When [alphas] is provided, selects the penalty with lowest k-fold
  /// cross-validation MSE across [crossValidationFolds] contiguous folds using
  /// warm-started descending penalty paths.
  ///
  /// Throws an [ArgumentError] if inputs are invalid, [l1Ratio] is outside
  /// `[0, 1]`, [alpha] or any candidate in [alphas] is negative or non-finite,
  /// or [crossValidationFolds] / [maxIterations] / [tolerance] are invalid.
  factory fitElasticNet(
    Matrix<num> x,
    Vector<num> y, {
    double alpha = 1.0,
    double l1Ratio = 0.5,
    Iterable<double>? alphas,
    int crossValidationFolds = 5,
    bool intercept = true,
    bool standardize = false,
    int maxIterations = 1000,
    double tolerance = 1e-8,
  }) => _fitCoordinateDescent(
    x,
    y,
    alpha: alpha,
    l1Ratio: l1Ratio,
    alphas: alphas,
    crossValidationFolds: crossValidationFolds,
    intercept: intercept,
    standardize: standardize,
    maxIterations: maxIterations,
    tolerance: tolerance,
  );

  const new _({
    required this.alpha,
    required this.l1Ratio,
    required this.featureCount,
    required this.observationCount,
    required this.hasIntercept,
    required this.intercept,
    required this.coefficients,
    required this.fittedValues,
    required this.residuals,
    required this.rSquared,
    required this.crossValidationMse,
    required this.crossValidationScores,
    required this.iterations,
    required this.converged,
  });

  /// Selected regularization penalty strength.
  final double alpha;

  /// L1 mixing ratio in `[0, 1]` (`0.0` for Ridge, `1.0` for Lasso, and the
  /// configured blend ratio for Elastic Net).
  final double l1Ratio;

  /// Number of predictor features in `x`.
  final int featureCount;

  /// Number of observations used to fit the model.
  final int observationCount;

  /// Whether an unpenalized intercept term was fitted.
  final bool hasIntercept;

  /// Fitted intercept scalar (`0.0` when [hasIntercept] is false).
  final double intercept;

  /// Fitted feature slope coefficients (length [featureCount]).
  final Vector<double> coefficients;

  /// Fitted response values `intercept + X * coefficients`.
  final Vector<double> fittedValues;

  /// Ordinary residuals `y - fittedValues`.
  final Vector<double> residuals;

  /// Coefficient of determination `R²` on the training data.
  final double rSquared;

  /// Mean cross-validated MSE of the chosen [alpha] when `alphas` was given.
  final double? crossValidationMse;

  /// Cross-validated mean MSE for each candidate penalty in `alphas`.
  final List<double>? crossValidationScores;

  /// Optimization iterations performed (`1` for closed-form SVD Ridge).
  final int iterations;

  /// Whether optimization converged within tolerance (`true` for Ridge).
  final bool converged;

  /// Predicts responses for new feature observations [x].
  Vector<double> predict(Matrix<num> x) {
    final linear = predictLinearFromDesign(
      x,
      coefficients,
      featureCount: featureCount,
      hasIntercept: false,
    );
    if (!hasIntercept || intercept == 0.0) return linear;
    return Vector<double>.generate(
      linear.length,
      (i) => linear.getUnchecked(i) + intercept,
      type: DataType.float64,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RegularizedRegression &&
          alpha == other.alpha &&
          l1Ratio == other.l1Ratio &&
          featureCount == other.featureCount &&
          observationCount == other.observationCount &&
          hasIntercept == other.hasIntercept &&
          intercept == other.intercept &&
          coefficients == other.coefficients &&
          const ListEquality<double>().equals(
            crossValidationScores,
            other.crossValidationScores,
          );

  @override
  int get hashCode => Object.hash(
    RegularizedRegression,
    alpha,
    l1Ratio,
    featureCount,
    observationCount,
    hasIntercept,
    intercept,
    coefficients,
    crossValidationScores == null
        ? null
        : Object.hashAll(crossValidationScores!),
  );

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(alpha, name: 'alpha')
    ..addValue(l1Ratio, name: 'l1Ratio')
    ..addValue(intercept, name: 'intercept')
    ..addValue(rSquared, name: 'rSquared')
    ..addValue(coefficients, name: 'coefficients')
    ..addValue(crossValidationMse, name: 'crossValidationMse');
}

RegularizedRegression _fitRidge(
  Matrix<num> x,
  Vector<num> y, {
  double alpha = 1.0,
  Iterable<double>? alphas,
  int crossValidationFolds = 5,
  bool intercept = true,
  bool standardize = false,
}) {
  final prepared = _validateAndExtract(x, y, hasIntercept: intercept);
  final candidates = _validatePenalties(alpha, alphas, allowZero: true);

  double chosenAlpha;
  double? bestCrossValidationMse;
  List<double>? crossValidationScores;

  if (candidates == null) {
    chosenAlpha = alpha;
  } else {
    _validateFolds(crossValidationFolds, prepared.rows);
    final folds = _splitFolds(prepared.rows, crossValidationFolds);
    final mseSums = Float64List(candidates.length);

    for (final fold in folds) {
      final split = _sliceFold(
        prepared.x,
        prepared.y,
        prepared.rows,
        prepared.cols,
        fold,
      );
      final trainPrep = _standardizeTrain(
        split.trainX,
        split.trainY,
        split.trainRows,
        prepared.cols,
        intercept: intercept,
        standardize: standardize,
      );
      final trainSvd = _prepareRidgeSvd(trainPrep);
      for (var aIdx = 0; aIdx < candidates.length; aIdx++) {
        final fit = _solveRidgeFromPrepared(
          trainPrep,
          trainSvd,
          candidates[aIdx],
          intercept: intercept,
        );
        mseSums[aIdx] += _foldSquaredError(
          split.valX,
          split.valY,
          split.valRows,
          prepared.cols,
          fit.intercept,
          fit.beta,
        );
      }
    }

    crossValidationScores = List<double>.generate(
      candidates.length,
      (i) => mseSums[i] / prepared.rows,
      growable: false,
    );
    var bestIdx = 0;
    for (var i = 1; i < crossValidationScores.length; i++) {
      if (crossValidationScores[i] < crossValidationScores[bestIdx]) {
        bestIdx = i;
      }
    }
    chosenAlpha = candidates[bestIdx];
    bestCrossValidationMse = crossValidationScores[bestIdx];
  }

  final fullPrep = _standardizeTrain(
    prepared.x,
    prepared.y,
    prepared.rows,
    prepared.cols,
    intercept: intercept,
    standardize: standardize,
  );
  final fullSvd = _prepareRidgeSvd(fullPrep);
  final fullFit = _solveRidgeFromPrepared(
    fullPrep,
    fullSvd,
    chosenAlpha,
    intercept: intercept,
  );
  return _buildResult(
    alpha: chosenAlpha,
    l1Ratio: 0.0,
    x: prepared.x,
    y: prepared.y,
    rows: prepared.rows,
    cols: prepared.cols,
    hasIntercept: intercept,
    intercept: fullFit.intercept,
    beta: fullFit.beta,
    crossValidationMse: bestCrossValidationMse,
    crossValidationScores: crossValidationScores,
    iterations: 1,
    converged: true,
  );
}

RegularizedRegression _fitLasso(
  Matrix<num> x,
  Vector<num> y, {
  double alpha = 1.0,
  Iterable<double>? alphas,
  int crossValidationFolds = 5,
  bool intercept = true,
  bool standardize = false,
  int maxIterations = 1000,
  double tolerance = 1e-8,
}) => _fitCoordinateDescent(
  x,
  y,
  alpha: alpha,
  l1Ratio: 1.0,
  alphas: alphas,
  crossValidationFolds: crossValidationFolds,
  intercept: intercept,
  standardize: standardize,
  maxIterations: maxIterations,
  tolerance: tolerance,
);

RegularizedRegression _fitCoordinateDescent(
  Matrix<num> x,
  Vector<num> y, {
  required double alpha,
  required double l1Ratio,
  Iterable<double>? alphas,
  int crossValidationFolds = 5,
  bool intercept = true,
  bool standardize = false,
  int maxIterations = 1000,
  double tolerance = 1e-8,
}) {
  if (!l1Ratio.isFinite || l1Ratio < 0.0 || l1Ratio > 1.0) {
    throw ArgumentError.value(
      l1Ratio,
      'l1Ratio',
      'l1Ratio must be finite and lie in [0, 1].',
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
  final prepared = _validateAndExtract(x, y, hasIntercept: intercept);
  final candidates = _validatePenalties(alpha, alphas, allowZero: true);

  double chosenAlpha;
  double? bestCrossValidationMse;
  List<double>? crossValidationScores;

  if (candidates == null) {
    chosenAlpha = alpha;
  } else {
    _validateFolds(crossValidationFolds, prepared.rows);
    final folds = _splitFolds(prepared.rows, crossValidationFolds);
    final mseSums = Float64List(candidates.length);
    final descOrder = List<int>.generate(
      candidates.length,
      (i) => i,
      growable: false,
    )..sort((a, b) => candidates[b].compareTo(candidates[a]));

    for (final fold in folds) {
      final split = _sliceFold(
        prepared.x,
        prepared.y,
        prepared.rows,
        prepared.cols,
        fold,
      );
      final trainPrep = _standardizeTrain(
        split.trainX,
        split.trainY,
        split.trainRows,
        prepared.cols,
        intercept: intercept,
        standardize: standardize,
      );
      final warmBetaS = Float64List(prepared.cols);
      for (final idx in descOrder) {
        final fit = _solveElasticNetCoordinateDescent(
          trainPrep,
          candidates[idx],
          l1Ratio: l1Ratio,
          intercept: intercept,
          maxIterations: maxIterations,
          tolerance: tolerance,
          warmBetaS: warmBetaS,
        );
        mseSums[idx] += _foldSquaredError(
          split.valX,
          split.valY,
          split.valRows,
          prepared.cols,
          fit.intercept,
          fit.beta,
        );
      }
    }

    crossValidationScores = List<double>.generate(
      candidates.length,
      (i) => mseSums[i] / prepared.rows,
      growable: false,
    );
    var bestIdx = 0;
    for (var i = 1; i < crossValidationScores.length; i++) {
      if (crossValidationScores[i] < crossValidationScores[bestIdx]) {
        bestIdx = i;
      }
    }
    chosenAlpha = candidates[bestIdx];
    bestCrossValidationMse = crossValidationScores[bestIdx];
  }

  final fullPrep = _standardizeTrain(
    prepared.x,
    prepared.y,
    prepared.rows,
    prepared.cols,
    intercept: intercept,
    standardize: standardize,
  );
  final fullFit = _solveElasticNetCoordinateDescent(
    fullPrep,
    chosenAlpha,
    l1Ratio: l1Ratio,
    intercept: intercept,
    maxIterations: maxIterations,
    tolerance: tolerance,
  );
  return _buildResult(
    alpha: chosenAlpha,
    l1Ratio: l1Ratio,
    x: prepared.x,
    y: prepared.y,
    rows: prepared.rows,
    cols: prepared.cols,
    hasIntercept: intercept,
    intercept: fullFit.intercept,
    beta: fullFit.beta,
    crossValidationMse: bestCrossValidationMse,
    crossValidationScores: crossValidationScores,
    iterations: fullFit.iterations,
    converged: fullFit.converged,
  );
}

typedef _StandardizedTrain = ({
  Matrix<double> xScaled,
  Float64List yCentered,
  Float64List xMeans,
  Float64List xScales,
  double yMean,
  int rows,
  int cols,
});

({Matrix<double> x, Float64List y, int rows, int cols}) _validateAndExtract(
  Matrix<num> x,
  Vector<num> y, {
  required bool hasIntercept,
}) {
  final validated = validateRegressionInputs(
    x,
    y,
    requireUnderdeterminedCheck: false,
    hasIntercept: hasIntercept,
  );
  final mat = Matrix<double>.generate(
    validated.rows,
    validated.cols,
    (r, c) => x.getUnchecked(r, c).toDouble(),
    type: DataType.float64,
  );
  return (
    x: mat,
    y: validated.yValues,
    rows: validated.rows,
    cols: validated.cols,
  );
}

List<double>? _validatePenalties(
  double alpha,
  Iterable<double>? alphas, {
  required bool allowZero,
}) {
  void checkSingle(double a, String name) {
    if (!a.isFinite || (allowZero ? a < 0.0 : a <= 0.0)) {
      throw ArgumentError.value(
        a,
        name,
        allowZero
            ? 'Penalty alpha must be finite and non-negative.'
            : 'Penalty alpha must be finite and positive.',
      );
    }
  }

  if (alphas == null) {
    checkSingle(alpha, 'alpha');
    return null;
  }
  final list = alphas.toList(growable: false);
  if (list.isEmpty) {
    throw ArgumentError.value(
      alphas,
      'alphas',
      'Candidate alphas must not be empty.',
    );
  }
  for (var i = 0; i < list.length; i++) {
    checkSingle(list[i], 'alphas[$i]');
  }
  return list;
}

void _validateFolds(int crossValidationFolds, int n) {
  if (crossValidationFolds < 2 || crossValidationFolds > n) {
    throw ArgumentError.value(
      crossValidationFolds,
      'crossValidationFolds',
      'crossValidationFolds must satisfy 2 <= crossValidationFolds <= observations ($n).',
    );
  }
}

List<({int start, int end})> _splitFolds(int n, int k) {
  final baseSize = n ~/ k;
  final remainder = n % k;
  final folds = <({int start, int end})>[];
  var cur = 0;
  for (var f = 0; f < k; f++) {
    final len = baseSize + (f < remainder ? 1 : 0);
    folds.add((start: cur, end: cur + len));
    cur += len;
  }
  return folds;
}

({
  Matrix<double> trainX,
  Float64List trainY,
  int trainRows,
  Matrix<double> valX,
  Float64List valY,
  int valRows,
})
_sliceFold(
  Matrix<double> x,
  Float64List y,
  int n,
  int k,
  ({int start, int end}) fold,
) {
  final valRows = fold.end - fold.start;
  final trainRows = n - valRows;
  final trainX = Matrix<double>.filled(
    trainRows,
    k,
    0.0,
    type: DataType.float64,
  );
  final trainY = Float64List(trainRows);
  final valX = Matrix<double>.filled(valRows, k, 0.0, type: DataType.float64);
  final valY = Float64List(valRows);

  var tr = 0;
  var vr = 0;
  for (var i = 0; i < n; i++) {
    if (i >= fold.start && i < fold.end) {
      valY[vr] = y[i];
      for (var j = 0; j < k; j++) {
        valX.setUnchecked(vr, j, x.getUnchecked(i, j));
      }
      vr++;
    } else {
      trainY[tr] = y[i];
      for (var j = 0; j < k; j++) {
        trainX.setUnchecked(tr, j, x.getUnchecked(i, j));
      }
      tr++;
    }
  }
  return (
    trainX: trainX,
    trainY: trainY,
    trainRows: trainRows,
    valX: valX,
    valY: valY,
    valRows: valRows,
  );
}

_StandardizedTrain _standardizeTrain(
  Matrix<double> x,
  Float64List y,
  int n,
  int k, {
  required bool intercept,
  required bool standardize,
}) {
  final xMeans = Float64List(k);
  final xScales = Float64List(k)..fillRange(0, k, 1.0);
  var yMean = 0.0;
  if (intercept) {
    var ySum = 0.0;
    for (var i = 0; i < n; i++) {
      ySum += y[i];
    }
    yMean = ySum / n;
    for (var j = 0; j < k; j++) {
      var sum = 0.0;
      for (var i = 0; i < n; i++) {
        sum += x.getUnchecked(i, j);
      }
      xMeans[j] = sum / n;
    }
  }
  if (standardize) {
    for (var j = 0; j < k; j++) {
      final mean = xMeans[j];
      var sq = 0.0;
      for (var i = 0; i < n; i++) {
        final d = x.getUnchecked(i, j) - mean;
        sq += d * d;
      }
      final std = math.sqrt(sq / n);
      xScales[j] = std > 0.0 ? std : 1.0;
    }
  }

  final xScaled = Matrix<double>.generate(
    n,
    k,
    (r, c) => (x.getUnchecked(r, c) - xMeans[c]) / xScales[c],
    type: DataType.float64,
  );
  final yCentered = Float64List(n);
  for (var i = 0; i < n; i++) {
    yCentered[i] = y[i] - yMean;
  }
  return (
    xScaled: xScaled,
    yCentered: yCentered,
    xMeans: xMeans,
    xScales: xScales,
    yMean: yMean,
    rows: n,
    cols: k,
  );
}

typedef _RidgeSvdCache = ({
  Vector<double> s,
  Matrix<double> vt,
  Float64List uTy,
  double tol,
});

_RidgeSvdCache _prepareRidgeSvd(_StandardizedTrain prep) {
  final n = prep.rows;
  final k = prep.cols;
  final svd = SingularValueDecomposition(prep.xScaled, fullMatrices: false);
  final s = svd.s;
  final u = svd.u;
  final vt = svd.vt;
  final maxS = s.length > 0 ? s[0].abs() : 0.0;
  final tol = math.max(n, k) * maxS * 2.220446049250313e-16;
  final mn = s.length;
  final uTy = Float64List(mn);
  for (var m = 0; m < mn; m++) {
    var dot = 0.0;
    for (var i = 0; i < n; i++) {
      dot += u.getUnchecked(i, m) * prep.yCentered[i];
    }
    uTy[m] = dot;
  }
  return (s: s, vt: vt, uTy: uTy, tol: tol);
}

({double intercept, Float64List beta}) _solveRidgeFromPrepared(
  _StandardizedTrain prep,
  _RidgeSvdCache cache,
  double alpha, {
  required bool intercept,
}) {
  final k = prep.cols;
  final s = cache.s;
  final vt = cache.vt;
  final uTy = cache.uTy;
  final tol = cache.tol;

  final mn = s.length;
  final scaledProjection = Float64List(mn);
  for (var m = 0; m < mn; m++) {
    final sm = s[m];
    if (sm <= tol && alpha == 0.0) continue;
    if (sm == 0.0) continue;
    scaledProjection[m] = (sm / (sm * sm + alpha)) * uTy[m];
  }

  final betaS = Float64List(k);
  for (var j = 0; j < k; j++) {
    var acc = 0.0;
    for (var m = 0; m < mn; m++) {
      acc += vt.getUnchecked(m, j) * scaledProjection[m];
    }
    betaS[j] = acc;
  }

  return _unstandardizeCoefficients(prep, betaS, intercept: intercept);
}

({double intercept, Float64List beta, int iterations, bool converged})
_solveElasticNetCoordinateDescent(
  _StandardizedTrain prep,
  double alpha, {
  required double l1Ratio,
  required bool intercept,
  required int maxIterations,
  required double tolerance,
  Float64List? warmBetaS,
}) {
  final n = prep.rows;
  final k = prep.cols;
  final xs = prep.xScaled;
  final yc = prep.yCentered;
  final betaS = warmBetaS ?? Float64List(k);
  final l1Penalty = alpha * l1Ratio;
  final l2Penalty = alpha * (1.0 - l1Ratio);

  final colNormSq = Float64List(k);
  for (var j = 0; j < k; j++) {
    var sumSq = 0.0;
    for (var i = 0; i < n; i++) {
      final v = xs.getUnchecked(i, j);
      sumSq += v * v;
    }
    colNormSq[j] = sumSq / n;
  }

  final r = Float64List(n);
  for (var i = 0; i < n; i++) {
    var pred = 0.0;
    for (var j = 0; j < k; j++) {
      pred += xs.getUnchecked(i, j) * betaS[j];
    }
    r[i] = yc[i] - pred;
  }

  var converged = false;
  var iterations = 0;
  for (var iter = 1; iter <= maxIterations; iter++) {
    iterations = iter;
    var maxDelta = 0.0;
    for (var j = 0; j < k; j++) {
      final normSq = colNormSq[j];
      final oldB = betaS[j];
      final denom = normSq + l2Penalty;
      final double newB;
      if (denom == 0.0) {
        newB = 0.0;
      } else {
        var dot = 0.0;
        for (var i = 0; i < n; i++) {
          dot += xs.getUnchecked(i, j) * r[i];
        }
        final rho = oldB * normSq + dot / n;
        newB = _softThreshold(rho, l1Penalty) / denom;
      }
      final delta = newB - oldB;
      if (delta != 0.0) {
        betaS[j] = newB;
        for (var i = 0; i < n; i++) {
          r[i] -= delta * xs.getUnchecked(i, j);
        }
        final absDelta = delta.abs();
        if (absDelta > maxDelta) maxDelta = absDelta;
      }
    }
    if (maxDelta <= tolerance) {
      converged = true;
      break;
    }
  }

  final unscaled = _unstandardizeCoefficients(
    prep,
    betaS,
    intercept: intercept,
  );
  return (
    intercept: unscaled.intercept,
    beta: unscaled.beta,
    iterations: iterations,
    converged: converged,
  );
}

double _softThreshold(double z, double lambda) {
  if (z > lambda) return z - lambda;
  if (z < -lambda) return z + lambda;
  return 0.0;
}

({double intercept, Float64List beta}) _unstandardizeCoefficients(
  _StandardizedTrain prep,
  Float64List betaS, {
  required bool intercept,
}) {
  final beta = Float64List(prep.cols);
  for (var j = 0; j < prep.cols; j++) {
    final b = betaS[j] / prep.xScales[j];
    beta[j] = b == 0.0 ? 0.0 : b;
  }
  var b0 = 0.0;
  if (intercept) {
    var dot = 0.0;
    for (var j = 0; j < prep.cols; j++) {
      dot += prep.xMeans[j] * beta[j];
    }
    b0 = prep.yMean - dot;
    if (b0 == 0.0) b0 = 0.0;
  }
  return (intercept: b0, beta: beta);
}

double _foldSquaredError(
  Matrix<double> valX,
  Float64List valY,
  int valRows,
  int cols,
  double intercept,
  Float64List beta,
) {
  var sqErr = 0.0;
  for (var i = 0; i < valRows; i++) {
    var pred = intercept;
    for (var j = 0; j < cols; j++) {
      pred += valX.getUnchecked(i, j) * beta[j];
    }
    final err = valY[i] - pred;
    sqErr += err * err;
  }
  return sqErr;
}

RegularizedRegression _buildResult({
  required double alpha,
  required double l1Ratio,
  required Matrix<double> x,
  required Float64List y,
  required int rows,
  required int cols,
  required bool hasIntercept,
  required double intercept,
  required Float64List beta,
  required double? crossValidationMse,
  required List<double>? crossValidationScores,
  required int iterations,
  required bool converged,
}) {
  final fitted = Float64List(rows);
  final resid = Float64List(rows);
  var sse = 0.0;
  var ySum = 0.0;
  for (var i = 0; i < rows; i++) {
    var pred = intercept;
    for (var j = 0; j < cols; j++) {
      pred += x.getUnchecked(i, j) * beta[j];
    }
    final err = y[i] - pred;
    fitted[i] = pred;
    resid[i] = err;
    sse += err * err;
    ySum += y[i];
  }

  var tss = 0.0;
  if (hasIntercept) {
    final yMean = ySum / rows;
    for (var i = 0; i < rows; i++) {
      final d = y[i] - yMean;
      tss += d * d;
    }
  } else {
    for (var i = 0; i < rows; i++) {
      tss += y[i] * y[i];
    }
  }
  final r2 = tss == 0.0 ? (sse == 0.0 ? 1.0 : 0.0) : (1.0 - sse / tss);

  return RegularizedRegression._(
    alpha: alpha,
    l1Ratio: l1Ratio,
    featureCount: cols,
    observationCount: rows,
    hasIntercept: hasIntercept,
    intercept: intercept,
    coefficients: Vector<double>.fromList(beta, type: DataType.float64),
    fittedValues: Vector<double>.fromList(fitted, type: DataType.float64),
    residuals: Vector<double>.fromList(resid, type: DataType.float64),
    rSquared: r2,
    crossValidationMse: crossValidationMse,
    crossValidationScores: crossValidationScores == null
        ? null
        : List<double>.unmodifiable(crossValidationScores),
    iterations: iterations,
    converged: converged,
  );
}
