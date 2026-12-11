import 'dart:math';
import 'dart:typed_data';

import 'package:more/printer.dart';

import '../../../linear/matrix.dart';
import '../../../linear/vector.dart';
import '../../../special/digamma.dart';
import '../../../special/gamma.dart';
import '../../../type/data_type.dart';
import '../continuous/gamma.dart';
import '../multivariate.dart';
import '../utils.dart';

/// Dirichlet distribution parameterized by concentration vector [alpha] α.
///
/// See https://en.wikipedia.org/wiki/Dirichlet_distribution.
final class DirichletDistribution extends MultivariateDistribution<double> {
  /// Constructs a Dirichlet distribution with concentration vector [alpha].
  new(Vector<double> alpha) : _alpha = alpha.copy(), dimensions = alpha.length {
    if (dimensions < 2) {
      throw ArgumentError.value(
        dimensions,
        'alpha.length',
        'Dirichlet distribution requires at least 2 dimensions.',
      );
    }
    var sum = 0.0;
    var sumGammaLn = 0.0;
    for (var i = 0; i < dimensions; i++) {
      final a = _alpha.getUnchecked(i);
      if (!a.isFinite || a <= 0.0) {
        throw ArgumentError.value(
          a,
          'alpha[$i]',
          'Concentration parameters must be strictly positive.',
        );
      }
      sum += a;
      sumGammaLn += logGamma(a);
    }
    _alpha0 = sum;
    _logBeta = sumGammaLn - logGamma(_alpha0);
  }

  /// Constructs a symmetric Dirichlet distribution with [dimensions] and scalar
  /// concentration [alpha].
  factory symmetric(int dimensions, double alpha) {
    if (dimensions < 2) {
      throw ArgumentError.value(
        dimensions,
        'dimensions',
        'Dirichlet distribution requires at least 2 dimensions.',
      );
    }
    if (!alpha.isFinite || alpha <= 0.0) {
      throw ArgumentError.value(
        alpha,
        'alpha',
        'Concentration parameter must be strictly positive.',
      );
    }
    return DirichletDistribution(
      Vector<double>.filled(dimensions, alpha, type: DataType.float64),
    );
  }

  /// Fits a Dirichlet distribution to simplex [samples] via maximum likelihood
  /// estimation using Minka's O(d) Newton-Raphson algorithm.
  ///
  /// Throws an [ArgumentError] if fewer than 2 samples are provided, dimensions
  /// are `< 2` or inconsistent, entries are non-finite or non-positive, or row
  /// sums deviate significantly from `1.0`.
  factory fit(
    Iterable<Vector<num>> samples, {
    int maxIterations = 200,
    double tolerance = 1e-8,
  }) {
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
        'tolerance must be finite and positive.',
      );
    }
    final sampleList = samples.toList(growable: false);
    final n = sampleList.length;
    if (n < 2) {
      throw ArgumentError(
        'At least 2 samples are required to fit DirichletDistribution.',
      );
    }
    final d = sampleList[0].length;
    if (d < 2) {
      throw ArgumentError(
        'DirichletDistribution requires at least 2 dimensions.',
      );
    }

    final meanP = Float64List(d);
    final meanP2 = Float64List(d);
    final logMean = Float64List(d);
    for (var sIdx = 0; sIdx < n; sIdx++) {
      final vec = sampleList[sIdx];
      if (vec.length != d) {
        throw ArgumentError(
          'Sample vector length (${vec.length}) at index $sIdx must match $d.',
        );
      }
      var rowSum = 0.0;
      for (var j = 0; j < d; j++) {
        final v = vec.getUnchecked(j).toDouble();
        if (!v.isFinite || v <= 0.0) {
          throw ArgumentError(
            'Dirichlet MLE samples must be finite and strictly positive.',
          );
        }
        rowSum += v;
      }
      if ((rowSum - 1.0).abs() > 1e-5) {
        throw ArgumentError(
          'Dirichlet sample at index $sIdx must sum to 1.0 (got $rowSum).',
        );
      }
      for (var j = 0; j < d; j++) {
        final p = vec.getUnchecked(j).toDouble() / rowSum;
        meanP[j] += p;
        meanP2[j] += p * p;
        logMean[j] += log(p);
      }
    }

    for (var j = 0; j < d; j++) {
      meanP[j] /= n;
      meanP2[j] /= n;
      logMean[j] /= n;
    }

    // Method-of-moments initialization.
    var precisionSum = 0.0;
    var precisionCount = 0;
    for (var j = 0; j < d; j++) {
      final varJ = meanP2[j] - meanP[j] * meanP[j];
      if (varJ > 1e-15) {
        final s0 = (meanP[j] * (1.0 - meanP[j])) / varJ - 1.0;
        if (s0 > 0.0 && s0.isFinite) {
          precisionSum += s0;
          precisionCount++;
        }
      }
    }
    final initSum = precisionCount > 0
        ? max(0.5, precisionSum / precisionCount)
        : 1.0;
    var alpha = Float64List(d);
    for (var j = 0; j < d; j++) {
      alpha[j] = max(0.05, meanP[j] * initSum);
    }

    double logLik(Float64List a) {
      var aSum = 0.0;
      var gammaSum = 0.0;
      var dotLog = 0.0;
      for (var j = 0; j < d; j++) {
        aSum += a[j];
        gammaSum += logGamma(a[j]);
        dotLog += (a[j] - 1.0) * logMean[j];
      }
      return logGamma(aSum) - gammaSum + dotLog;
    }

    var curLl = logLik(alpha);
    final q = Float64List(d);
    final g = Float64List(d);
    for (var iter = 0; iter < maxIterations; iter++) {
      var aSum = 0.0;
      for (var j = 0; j < d; j++) {
        aSum += alpha[j];
      }
      final psiSum = digamma(aSum);
      final z = polygamma(1, aSum);

      var invSumQ = 0.0;
      var invQdotG = 0.0;
      var maxGrad = 0.0;
      for (var j = 0; j < d; j++) {
        final gi = psiSum - digamma(alpha[j]) + logMean[j];
        final qi = -polygamma(1, alpha[j]);
        g[j] = gi;
        q[j] = qi;
        invSumQ += 1.0 / qi;
        invQdotG += gi / qi;
        if (gi.abs() > maxGrad) maxGrad = gi.abs();
      }
      if (maxGrad <= tolerance) break;

      final b = invQdotG / (1.0 / z + invSumQ);
      final stepDir = Float64List(d);
      for (var j = 0; j < d; j++) {
        stepDir[j] = (g[j] - b) / q[j];
      }

      // Backtracking line search keeping alpha strictly positive and ascending log-likelihood.
      var step = 1.0;
      final candidate = Float64List(d);
      var accepted = false;
      for (var ls = 0; ls < 40; ls++) {
        var positive = true;
        for (var j = 0; j < d; j++) {
          final v = alpha[j] - step * stepDir[j];
          if (!v.isFinite || v <= 1e-12) {
            positive = false;
            break;
          }
          candidate[j] = v;
        }
        if (positive) {
          final candLl = logLik(candidate);
          if (candLl.isFinite && candLl >= curLl - 1e-12) {
            accepted = true;
            curLl = candLl;
            break;
          }
        }
        step *= 0.5;
      }
      if (!accepted) break;

      var maxDelta = 0.0;
      for (var j = 0; j < d; j++) {
        final delta = (candidate[j] - alpha[j]).abs() / max(1.0, alpha[j]);
        if (delta > maxDelta) maxDelta = delta;
      }
      alpha = candidate;
      if (maxDelta <= tolerance) break;
    }

    return DirichletDistribution(
      Vector<double>.fromList(alpha, type: DataType.float64),
    );
  }

  @override
  final int dimensions;

  final Vector<double> _alpha;
  late final double _alpha0;
  late final double _logBeta;

  /// The concentration vector α.
  Vector<double> get alpha => _alpha.copy();

  @override
  Vector<double> get mean => Vector<double>.generate(
    dimensions,
    (i) => _alpha.getUnchecked(i) / _alpha0,
    type: DataType.float64,
  );

  @override
  Matrix<double> get covariance {
    final denom = _alpha0 * _alpha0 * (_alpha0 + 1.0);
    return Matrix<double>.generate(dimensions, dimensions, (r, c) {
      final ar = _alpha.getUnchecked(r);
      if (r == c) {
        return (ar * (_alpha0 - ar)) / denom;
      } else {
        return (-ar * _alpha.getUnchecked(c)) / denom;
      }
    }, type: DataType.float64);
  }

  @override
  double logProbability(Vector<double> x) {
    if (x.length != dimensions) {
      throw ArgumentError(
        'Vector length (${x.length}) must match distribution dimensions ($dimensions).',
      );
    }
    var sum = 0.0;
    var hasNegative = false;
    var hasNonFinite = false;
    for (var i = 0; i < dimensions; i++) {
      final xi = x.getUnchecked(i);
      if (xi.isNaN) return double.nan;
      if (!xi.isFinite) hasNonFinite = true;
      if (xi < 0.0) hasNegative = true;
      sum += xi;
    }
    if (hasNegative || hasNonFinite || (sum - 1.0).abs() > 1e-5) {
      return double.negativeInfinity;
    }
    var hasPosInf = false;
    var hasNegInf = false;
    var logTerm = 0.0;
    for (var i = 0; i < dimensions; i++) {
      final xi = x.getUnchecked(i);
      final ai = _alpha.getUnchecked(i);
      if (xi == 0.0) {
        if (ai < 1.0) {
          hasPosInf = true;
        } else if (ai > 1.0) {
          hasNegInf = true;
        }
      } else {
        logTerm += (ai - 1.0) * log(xi);
      }
    }
    if (hasPosInf && hasNegInf) return double.nan;
    if (hasNegInf) return double.negativeInfinity;
    if (hasPosInf) return double.infinity;
    return logTerm - _logBeta;
  }

  @override
  double probability(Vector<double> x) {
    final logP = logProbability(x);
    if (logP.isNaN) return double.nan;
    return logP == double.negativeInfinity ? 0.0 : exp(logP);
  }

  @override
  Vector<double> sample({Random? random}) {
    final rng = random ?? defaultRandom;
    final gammas = List<double>.generate(
      dimensions,
      (i) => GammaDistribution(_alpha.getUnchecked(i), 1.0).sample(random: rng),
      growable: false,
    );
    var sum = 0.0;
    for (var i = 0; i < dimensions; i++) {
      sum += gammas[i];
    }
    if (sum > 0.0) {
      return Vector<double>.generate(
        dimensions,
        (i) => gammas[i] / sum,
        type: DataType.float64,
      );
    }
    // Exact log-space sampling when small alpha causes all Gamma draws to underflow.
    final logGammas = List<double>.generate(dimensions, (i) {
      final a = _alpha.getUnchecked(i);
      if (a < 1.0) {
        return log(GammaDistribution.shape(a + 1.0).sample(random: rng)) +
            log(nextOpenUnit(rng)) / a;
      }
      // coverage:ignore-start
      return log(GammaDistribution.shape(a).sample(random: rng));
      // coverage:ignore-end
    }, growable: false);
    var maxLog = logGammas[0];
    for (var i = 1; i < dimensions; i++) {
      if (logGammas[i] > maxLog) maxLog = logGammas[i];
    }
    var expSum = 0.0;
    final expShifted = List<double>.generate(dimensions, (i) {
      final e = exp(logGammas[i] - maxLog);
      expSum += e;
      return e;
    }, growable: false);
    return Vector<double>.generate(
      dimensions,
      (i) => expShifted[i] / expSum,
      type: DataType.float64,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DirichletDistribution &&
      dimensions == other.dimensions &&
      _alpha == other._alpha;

  @override
  int get hashCode => Object.hash(DirichletDistribution, _alpha);

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(dimensions, name: 'dimensions')
    ..addValue(_alpha, name: 'α');
}
