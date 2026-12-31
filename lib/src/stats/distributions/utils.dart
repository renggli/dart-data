import 'dart:math';

/// Shared default pseudo-random number generator for distribution sampling.
final Random defaultRandom = Random();

/// Evaluates `exp(x) - 1.0` without catastrophic cancellation near zero.
double expm1(double x) {
  if (x.isNaN) return double.nan;
  if (x == 0.0) return 0.0;
  if (x.abs() < 1e-4) {
    return x * (1.0 + x * (0.5 + x * (1.0 / 6.0 + x / 24.0)));
  }
  return exp(x) - 1.0;
}

/// Draws a pseudo-random value strictly in the open interval `(0.0, 1.0)`.
double nextOpenUnit(Random random) {
  var u = random.nextDouble();
  while (u == 0.0) {
    u = random.nextDouble();
  }
  return u;
}

/// Draws a pair of independent standard normal `N(0, 1)` variates using the
/// Marsaglia polar method.
({double z0, double z1}) nextStandardNormalPair(Random random) {
  double xVal, yVal, rSq;
  do {
    xVal = 2.0 * random.nextDouble() - 1.0;
    yVal = 2.0 * random.nextDouble() - 1.0;
    rSq = xVal * xVal + yVal * yVal;
  } while (rSq >= 1.0 || rSq == 0.0);
  final factor = sqrt(-2.0 * log(rSq) / rSq);
  return (z0: xVal * factor, z1: yVal * factor);
}

/// Draws a single standard normal `N(0, 1)` variate using the Marsaglia polar
/// method.
double nextStandardNormal(Random random) => nextStandardNormalPair(random).z0;

/// Fills [target] with independent standard normal `N(0, 1)` variates.
void fillStandardNormal(List<double> target, Random random) {
  final n = target.length;
  for (var i = 0; i < n; i += 2) {
    final pair = nextStandardNormalPair(random);
    target[i] = pair.z0;
    if (i + 1 < n) {
      target[i + 1] = pair.z1;
    }
  }
}

/// Validates finite [location] and strictly positive finite [scale] parameters
/// for location-scale distributions.
void validateLocationScale(double location, double scale) {
  if (!location.isFinite) {
    throw ArgumentError.value(location, 'location', 'Location must be finite');
  }
  if (!scale.isFinite || scale <= 0) {
    throw ArgumentError.value(scale, 'scale', 'Scale must be positive');
  }
}

/// Converts a log-probability density or mass [logP] to probability scale,
/// propagating `NaN` and mapping `-infinity` to `0.0`.
double probabilityFromLog(double logP) {
  if (logP.isNaN) return double.nan;
  return logP == double.negativeInfinity ? 0.0 : exp(logP);
}

/// Validates and copies finite numeric [samples] into a mutable `List<double>`.
///
/// Optionally applies a validity predicate [isValid], normalizes `-0.0` to
/// `0.0` when [normalizeZero] is `true`, and enforces at least [minCount]
/// samples.
List<double> extractValidatedSamples(
  Iterable<num> samples, {
  bool Function(double value)? isValid,
  String invalidMessage = 'Samples must be finite',
  int minCount = 1,
  String? minCountMessage,
  bool normalizeZero = false,
}) {
  final list = <double>[];
  for (final sample in samples) {
    final value = sample.toDouble();
    if (!value.isFinite || (isValid != null && !isValid(value))) {
      throw ArgumentError.value(sample, 'samples', invalidMessage);
    }
    list.add(normalizeZero && value == 0.0 ? 0.0 : value);
  }
  if (list.length < minCount) {
    throw ArgumentError.value(
      samples,
      'samples',
      minCountMessage ??
          (minCount == 1
              ? 'Cannot fit empty samples'
              : 'At least $minCount samples required'),
    );
  }
  return list;
}

/// Returns the median of a non-empty ascending-sorted list [sorted].
double sortedMedian(List<double> sorted) {
  final n = sorted.length;
  return n.isOdd ? sorted[n ~/ 2] : 0.5 * (sorted[n ~/ 2 - 1] + sorted[n ~/ 2]);
}

/// Validates integer [samples] (optionally within `[minAllowed, maxAllowed]`)
/// and computes `count`, `sum`, `min`, and `max` in a single pass.
({int count, double sum, int min, int max}) summarizeIntSamples(
  Iterable<num> samples, {
  int? minAllowed,
  int? maxAllowed,
  String invalidMessage = 'Samples must be integers',
  String? maxAllowedMessage,
}) {
  var count = 0;
  var sum = 0.0;
  var minVal = 0;
  var maxVal = 0;
  for (final x in samples) {
    if (!x.isFinite || x.roundToDouble() != x) {
      throw ArgumentError.value(x, 'samples', invalidMessage);
    }
    final intVal = x.round();
    if (minAllowed != null && intVal < minAllowed) {
      throw ArgumentError.value(x, 'samples', invalidMessage);
    }
    if (maxAllowed != null && intVal > maxAllowed) {
      throw ArgumentError.value(
        x,
        'samples',
        maxAllowedMessage ?? invalidMessage,
      );
    }
    if (count == 0) {
      minVal = intVal;
      maxVal = intVal;
    } else {
      if (intVal < minVal) minVal = intVal;
      if (intVal > maxVal) maxVal = intVal;
    }
    count++;
    sum += intVal;
  }
  if (count == 0) {
    throw ArgumentError.value(samples, 'samples', 'Cannot fit empty samples');
  }
  return (count: count, sum: sum, min: minVal, max: maxVal);
}

/// Computes count, sample mean, and unbiased sample variance in a single pass
/// using Welford's online algorithm.
///
/// Validates finiteness and optional [isValid] predicate for every element,
/// optionally transforms each validated value via [transform] before
/// accumulation, and throws [ArgumentError] if fewer than [minCount] elements
/// are provided.
({int count, double mean, double variance}) welfordSampleStats(
  Iterable<num> samples, {
  bool Function(double value)? isValid,
  double Function(double value)? transform,
  String invalidMessage = 'Samples must be finite',
  int minCount = 1,
}) {
  var count = 0;
  var mean = 0.0;
  var m2 = 0.0;
  for (final sample in samples) {
    final value = sample.toDouble();
    if (!value.isFinite || (isValid != null && !isValid(value))) {
      throw ArgumentError.value(sample, 'samples', invalidMessage);
    }
    final target = transform != null ? transform(value) : value;
    count++;
    final delta = target - mean;
    mean += delta / count;
    final delta2 = target - mean;
    m2 += delta * delta2;
  }
  if (count < minCount) {
    throw ArgumentError.value(
      samples,
      'samples',
      minCount == 1
          ? 'Cannot fit empty samples'
          : 'At least $minCount samples required',
    );
  }
  return (
    count: count,
    mean: mean,
    variance: count > 1 ? m2 / (count - 1) : 0.0,
  );
}
