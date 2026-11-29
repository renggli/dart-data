import 'dart:math' as math;
import 'dart:typed_data';

import '../type/data_type.dart';
import 'bitmask.dart';
import 'series.dart';

/// Fixed-size sliding window aggregations over a numeric [Series].
///
/// For each element index `i`, considers valid (non-null) observations within
/// the trailing slice `[max(0, i - window + 1) .. i]`. Results where fewer than
/// [minPeriods] non-null values exist in the window are marked `null`.
///
/// ```dart
/// final s = Series<double>.fromList('x', [1.0, 2.0, 3.0, 4.0]);
/// final avg = s.rolling(2).mean();
/// print(avg.toList()); // [1.0, 1.5, 2.5, 3.5]
/// ```
class RollingSeries<T extends num> {
  /// Creates a [RollingSeries] over [series] with trailing window size
  /// [window] and minimum valid observation count [minPeriods].
  new(this.series, {required this.window, this.minPeriods = 1}) {
    if (window < 1) {
      throw ArgumentError.value(
        window,
        'window',
        'Window size must be at least 1.',
      );
    }
    if (minPeriods < 1 || minPeriods > window) {
      throw RangeError.range(
        minPeriods,
        1,
        window,
        'minPeriods',
        'minPeriods must be between 1 and window ($window).',
      );
    }
  }

  /// Source numeric series.
  final Series<T> series;

  /// Maximum number of trailing observations included in each window.
  final int window;

  /// Minimum number of non-null observations required to emit a non-null result.
  final int minPeriods;

  /// Computes the rolling sum over each window.
  TypedSeries<double> sum() => _rollingSumOrMean(isMean: false);

  /// Computes the rolling arithmetic mean over each window.
  TypedSeries<double> mean() => _rollingSumOrMean(isMean: true);

  /// Computes the rolling minimum over each window in O(n) time.
  TypedSeries<double> min() => _rollingExtremum(isMin: true);

  /// Computes the rolling maximum over each window in O(n) time.
  TypedSeries<double> max() => _rollingExtremum(isMin: false);

  /// Computes the rolling sample ([population] = `false`) or population
  /// ([population] = `true`) variance over each window.
  ///
  /// Emits `null` whenever fewer than [minPeriods] valid observations exist or
  /// the variance denominator (`n - 1` for sample, `n` for population) is `<= 0`.
  TypedSeries<double> variance({bool population = false}) =>
      _rollingVariance(population: population, isStd: false);

  /// Computes the rolling sample ([population] = `false`) or population
  /// ([population] = `true`) standard deviation over each window.
  TypedSeries<double> std({bool population = false}) =>
      _rollingVariance(population: population, isStd: true);

  TypedSeries<double> _rollingSumOrMean({required bool isMean}) {
    final len = series.length;
    if (len == 0) {
      return TypedSeries<double>(
        name: series.name,
        data: Float64List(0),
        dataType: DataType.float64,
      );
    }

    final extracted = _extractDoubles(series);
    final values = extracted.values;
    final srcMask = extracted.mask;

    final outData = Float64List(len);
    ValidityMask? outMask;

    var validCount = 0;
    var finiteSum = 0.0;
    var nanCount = 0;
    var posInfCount = 0;
    var negInfCount = 0;

    for (var i = 0; i < len; i++) {
      // Add entering observation at i.
      if (srcMask == null || !srcMask.isNull(i)) {
        validCount++;
        final v = values[i];
        if (v.isNaN) {
          nanCount++;
        } else if (v.isInfinite) {
          if (v > 0) {
            posInfCount++;
          } else {
            negInfCount++;
          }
        } else {
          finiteSum += v;
        }
      }

      // Remove leaving observation at i - window.
      final leave = i - window;
      if (leave >= 0 && (srcMask == null || !srcMask.isNull(leave))) {
        validCount--;
        final v = values[leave];
        if (v.isNaN) {
          nanCount--;
        } else if (v.isInfinite) {
          if (v > 0) {
            posInfCount--;
          } else {
            negInfCount--;
          }
        } else {
          finiteSum -= v;
        }
      }

      if (validCount < minPeriods) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
        continue;
      }

      if (nanCount > 0 || (posInfCount > 0 && negInfCount > 0)) {
        outData[i] = double.nan;
      } else if (posInfCount > 0) {
        outData[i] = double.infinity;
      } else if (negInfCount > 0) {
        outData[i] = double.negativeInfinity;
      } else if (!finiteSum.isFinite) {
        // Overflow recovery over current finite window slice.
        final start = leave >= 0 ? leave + 1 : 0;
        outData[i] = _recomputeWindowSumOrMean(
          values,
          srcMask,
          start,
          i,
          validCount,
          isMean: isMean,
        );
      } else {
        outData[i] = isMean ? finiteSum / validCount : finiteSum;
      }
    }

    return TypedSeries<double>(
      name: series.name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }

  TypedSeries<double> _rollingExtremum({required bool isMin}) {
    final len = series.length;
    if (len == 0) {
      return TypedSeries<double>(
        name: series.name,
        data: Float64List(0),
        dataType: DataType.float64,
      );
    }

    final extracted = _extractDoubles(series);
    final values = extracted.values;
    final srcMask = extracted.mask;

    final outData = Float64List(len);
    ValidityMask? outMask;

    // Circular monotonic deque storing indices within [i - window + 1 .. i].
    final cap = window;
    final deque = Int32List(cap);
    var head = 0;
    var size = 0;

    var validCount = 0;
    var nanCount = 0;

    for (var i = 0; i < len; i++) {
      final windowStart = i >= window ? i - window + 1 : 0;

      // Drop out-of-window front element.
      while (size > 0 && deque[head] < windowStart) {
        head++;
        if (head == cap) head = 0;
        size--;
      }

      final leave = i - window;
      if (leave >= 0 && (srcMask == null || !srcMask.isNull(leave))) {
        validCount--;
        if (values[leave].isNaN) {
          nanCount--;
        }
      }

      if (srcMask == null || !srcMask.isNull(i)) {
        validCount++;
        final v = values[i];
        if (v.isNaN) {
          nanCount++;
        } else {
          while (size > 0) {
            final backPos = (head + size - 1) % cap;
            final backVal = values[deque[backPos]];
            final shouldPop = isMin ? backVal >= v : backVal <= v;
            if (!shouldPop) break;
            size--;
          }
          final insertPos = (head + size) % cap;
          deque[insertPos] = i;
          size++;
        }
      }

      if (validCount < minPeriods) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else if (nanCount > 0) {
        outData[i] = double.nan;
      } else {
        outData[i] = values[deque[head]];
      }
    }

    return TypedSeries<double>(
      name: series.name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }

  TypedSeries<double> _rollingVariance({
    required bool population,
    required bool isStd,
  }) {
    final len = series.length;
    if (len == 0) {
      return TypedSeries<double>(
        name: series.name,
        data: Float64List(0),
        dataType: DataType.float64,
      );
    }

    final extracted = _extractDoubles(series);
    final values = extracted.values;
    final srcMask = extracted.mask;

    final outData = Float64List(len);
    ValidityMask? outMask;

    for (var i = 0; i < len; i++) {
      final start = i >= window ? i - window + 1 : 0;
      final v = _windowVariance(
        values,
        srcMask,
        start,
        i,
        minPeriods: minPeriods,
        population: population,
      );
      if (v == null) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else {
        outData[i] = isStd ? math.sqrt(v) : v;
      }
    }

    return TypedSeries<double>(
      name: series.name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }
}

/// Cumulative expanding window aggregations over a numeric [Series].
///
/// For each element index `i`, considers all valid (non-null) observations in
/// `[0 .. i]`. Results where fewer than [minPeriods] non-null values have been
/// seen are marked `null`.
///
/// ```dart
/// final s = Series<double>.fromList('x', [2.0, 4.0, 6.0]);
/// final avg = s.expanding().mean();
/// print(avg.toList()); // [2.0, 3.0, 4.0]
/// ```
class ExpandingSeries<T extends num> {
  /// Creates an [ExpandingSeries] over [series] requiring at least
  /// [minPeriods] non-null observations before emitting non-null results.
  new(this.series, {this.minPeriods = 1}) {
    if (minPeriods < 1) {
      throw ArgumentError.value(
        minPeriods,
        'minPeriods',
        'minPeriods must be at least 1.',
      );
    }
  }

  /// Source numeric series.
  final Series<T> series;

  /// Minimum number of non-null observations required to emit a non-null result.
  final int minPeriods;

  /// Computes the cumulative expanding sum.
  TypedSeries<double> sum() => _expandingSumOrMean(isMean: false);

  /// Computes the cumulative expanding arithmetic mean.
  TypedSeries<double> mean() => _expandingSumOrMean(isMean: true);

  /// Computes the cumulative expanding minimum.
  TypedSeries<double> min() => _expandingExtremum(isMin: true);

  /// Computes the cumulative expanding maximum.
  TypedSeries<double> max() => _expandingExtremum(isMin: false);

  /// Computes the cumulative expanding sample ([population] = `false`) or
  /// population ([population] = `true`) variance using Welford's algorithm.
  TypedSeries<double> variance({bool population = false}) =>
      _expandingVariance(population: population, isStd: false);

  /// Computes the cumulative expanding sample ([population] = `false`) or
  /// population ([population] = `true`) standard deviation.
  TypedSeries<double> std({bool population = false}) =>
      _expandingVariance(population: population, isStd: true);

  TypedSeries<double> _expandingSumOrMean({required bool isMean}) {
    final len = series.length;
    if (len == 0) {
      return TypedSeries<double>(
        name: series.name,
        data: Float64List(0),
        dataType: DataType.float64,
      );
    }

    final extracted = _extractDoubles(series);
    final values = extracted.values;
    final srcMask = extracted.mask;

    final outData = Float64List(len);
    ValidityMask? outMask;

    var validCount = 0;
    var finiteSum = 0.0;
    var nanCount = 0;
    var posInfCount = 0;
    var negInfCount = 0;

    for (var i = 0; i < len; i++) {
      if (srcMask == null || !srcMask.isNull(i)) {
        validCount++;
        final v = values[i];
        if (v.isNaN) {
          nanCount++;
        } else if (v.isInfinite) {
          if (v > 0) {
            posInfCount++;
          } else {
            negInfCount++;
          }
        } else {
          finiteSum += v;
        }
      }

      if (validCount < minPeriods) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
        continue;
      }

      if (nanCount > 0 || (posInfCount > 0 && negInfCount > 0)) {
        outData[i] = double.nan;
      } else if (posInfCount > 0) {
        outData[i] = double.infinity;
      } else if (negInfCount > 0) {
        outData[i] = double.negativeInfinity;
      } else if (!finiteSum.isFinite) {
        outData[i] = _recomputeWindowSumOrMean(
          values,
          srcMask,
          0,
          i,
          validCount,
          isMean: isMean,
        );
      } else {
        outData[i] = isMean ? finiteSum / validCount : finiteSum;
      }
    }

    return TypedSeries<double>(
      name: series.name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }

  TypedSeries<double> _expandingExtremum({required bool isMin}) {
    final len = series.length;
    if (len == 0) {
      return TypedSeries<double>(
        name: series.name,
        data: Float64List(0),
        dataType: DataType.float64,
      );
    }

    final extracted = _extractDoubles(series);
    final values = extracted.values;
    final srcMask = extracted.mask;

    final outData = Float64List(len);
    ValidityMask? outMask;

    var validCount = 0;
    var hasNan = false;
    var best = isMin ? double.infinity : double.negativeInfinity;

    for (var i = 0; i < len; i++) {
      if (srcMask == null || !srcMask.isNull(i)) {
        validCount++;
        final v = values[i];
        if (v.isNaN) {
          hasNan = true;
        } else if (!hasNan) {
          if (validCount == 1 || (isMin ? v < best : v > best)) {
            best = v;
          }
        }
      }

      if (validCount < minPeriods) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else if (hasNan) {
        outData[i] = double.nan;
      } else {
        outData[i] = best;
      }
    }

    return TypedSeries<double>(
      name: series.name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }

  TypedSeries<double> _expandingVariance({
    required bool population,
    required bool isStd,
  }) {
    final len = series.length;
    if (len == 0) {
      return TypedSeries<double>(
        name: series.name,
        data: Float64List(0),
        dataType: DataType.float64,
      );
    }

    final extracted = _extractDoubles(series);
    final values = extracted.values;
    final srcMask = extracted.mask;

    final outData = Float64List(len);
    ValidityMask? outMask;

    var validCount = 0;
    var mean = 0.0;
    var m2 = 0.0;
    var hasNonFinite = false;

    for (var i = 0; i < len; i++) {
      if (srcMask == null || !srcMask.isNull(i)) {
        final v = values[i];
        validCount++;
        if (v.isNaN || !v.isFinite) {
          hasNonFinite = true;
        } else if (!hasNonFinite) {
          final delta = v - mean;
          mean += delta / validCount;
          final delta2 = v - mean;
          m2 += delta * delta2;
        }
      }

      final divisor = population ? validCount : validCount - 1;
      if (validCount < minPeriods || divisor <= 0) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else if (hasNonFinite) {
        outData[i] = double.nan;
      } else {
        var v = m2.isFinite
            ? m2 / divisor
            : _windowVariance(
                values,
                srcMask,
                0,
                i,
                minPeriods: minPeriods,
                population: population,
              )!;
        if (v < 0.0) v = 0.0;
        outData[i] = isStd ? math.sqrt(v) : v;
      }
    }

    return TypedSeries<double>(
      name: series.name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }
}

({Float64List values, ValidityMask? mask}) _extractDoubles<T extends num>(
  Series<T> series,
) {
  final len = series.length;
  if (series is TypedSeries<T>) {
    final data = series.data;
    if (data is Float64List) {
      return (values: data as Float64List, mask: series.mask);
    }
    final out = Float64List(len);
    final mask = series.mask;
    for (var i = 0; i < len; i++) {
      if (mask == null || !mask.isNull(i)) {
        out[i] = data[i].toDouble();
      }
    }
    return (values: out, mask: mask);
  }

  final out = Float64List(len);
  final mask = series.mask;
  for (var i = 0; i < len; i++) {
    if (mask == null || !mask.isNull(i)) {
      final v = series[i];
      if (v != null) {
        out[i] = v.toDouble();
      }
    }
  }
  return (values: out, mask: mask);
}

double _recomputeWindowSumOrMean(
  Float64List values,
  ValidityMask? mask,
  int start,
  int end,
  int validCount, {
  required bool isMean,
}) {
  var maxAbs = 0.0;
  for (var j = start; j <= end; j++) {
    if (mask != null && mask.isNull(j)) continue;
    final a = values[j].abs();
    if (a > maxAbs) maxAbs = a;
  }
  if (maxAbs == 0.0) return 0.0;
  var scaled = 0.0;
  for (var j = start; j <= end; j++) {
    if (mask != null && mask.isNull(j)) continue;
    scaled += values[j] / maxAbs;
  }
  return isMean ? scaled * (maxAbs / validCount) : scaled * maxAbs;
}

double? _windowVariance(
  Float64List values,
  ValidityMask? mask,
  int start,
  int end, {
  required int minPeriods,
  required bool population,
}) {
  var validCount = 0;
  var mean = 0.0;
  var m2 = 0.0;
  var hasNonFinite = false;

  for (var j = start; j <= end; j++) {
    if (mask != null && mask.isNull(j)) continue;
    final v = values[j];
    validCount++;
    if (v.isNaN || !v.isFinite) {
      hasNonFinite = true;
      continue;
    }
    final delta = v - mean;
    mean += delta / validCount;
    final delta2 = v - mean;
    m2 += delta * delta2;
  }

  final divisor = population ? validCount : validCount - 1;
  if (validCount < minPeriods || divisor <= 0) return null;
  if (hasNonFinite) return double.nan;

  if (m2.isFinite) {
    final res = m2 / divisor;
    return res < 0.0 ? 0.0 : res;
  }

  final mu = _recomputeWindowSumOrMean(
    values,
    mask,
    start,
    end,
    validCount,
    isMean: true,
  );
  if (mu.isNaN) return double.nan;
  var maxDev = 0.0;
  for (var j = start; j <= end; j++) {
    if (mask != null && mask.isNull(j)) continue;
    final dev = (values[j] - mu).abs();
    if (dev > maxDev) maxDev = dev;
  }
  if (maxDev == 0.0) return 0.0;
  var scaledSumSq = 0.0;
  for (var j = start; j <= end; j++) {
    if (mask != null && mask.isNull(j)) continue;
    final ratio = (values[j] - mu) / maxDev;
    scaledSumSq += ratio * ratio;
  }
  final v = (scaledSumSq / divisor) * maxDev * maxDev;
  return v < 0.0 ? 0.0 : v;
}
